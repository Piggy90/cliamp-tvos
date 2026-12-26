import Foundation
import AVFoundation
import MediaPlayer
import UIKit

// De speler zelf: wachtrij, vorige/volgende, shuffle/repeat, volume.
// AVPlayer speelt http-streams (radio/Jellyfin) en lokale bestanden.
@MainActor
final class PlayerEngine: ObservableObject {
    /// Gedeelde instantie, zodat Siri/App Intents dezelfde speler
    /// bedienen als de UI.
    static let shared = PlayerEngine()
    @Published var queue: [Track] = []
    @Published var currentIndex: Int = -1
    @Published var isPlaying: Bool = false
    @Published var progress: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var volumeDB: Double = 0
    /// Volume-normalisatie: zachte limiter tussen stations, zodat
    /// een luid station niet schrikt bij het zappen. Aan/uit en
    /// doelsterkte worden op het toestel bewaard.
    @Published var limiterAan: Bool =
        UserDefaults.standard.object(forKey: "cliamp.limiterAan") as? Bool ?? true {
        didSet { UserDefaults.standard.set(limiterAan, forKey: "cliamp.limiterAan") }
    }
    /// Doeluitgangsniveau van de limiter in dBFS (negatief = zachter).
    @Published var limiterDoelDB: Double =
        UserDefaults.standard.object(forKey: "cliamp.limiterDoelDB") as? Double ?? -1.0 {
        didSet { UserDefaults.standard.set(limiterDoelDB, forKey: "cliamp.limiterDoelDB") }
    }
    /// Actuele limiter-gain voor het huidige item (0 dB = ongemoeid).
    @Published private(set) var limiterGainDB: Double = 0
    /// Crossfade bij station-/trackwissel (seconden; 0 = uit/harde knip).
    @Published var crossfadeSeconden: Double =
        UserDefaults.standard.object(forKey: "cliamp.crossfadeSeconden") as? Double ?? 2.0 {
        didSet { UserDefaults.standard.set(crossfadeSeconden, forKey: "cliamp.crossfadeSeconden") }
    }
    /// Gemaks-aan/uit voor de instelling (0 uit, 2s aan).
    var crossfadeAan: Bool {
        get { crossfadeSeconden > 0 }
        set { crossfadeSeconden = newValue ? 2.0 : 0 }
    }
    private var crossfadeTaak: Task<Void, Never>?
    /// Geplande wekker (wekker-radio): absolute tijd + gekozen track.
    @Published private(set) var wekkerTijd: Date?
    private var wekkerTaak: Task<Void, Never>?
    private var wekkerTrack: Track?
    /// Live audioniveau voor de visualizer (0...1), bijgewerkt in de tap-callback.
    @Published var audioLevel: Float = 0
    @Published var shuffleOn: Bool = false
    @Published var repeatMode: RepeatMode = .off
    /// Live ICY-melding van de huidige stream
    /// (`StreamTitle='Artiest - Titel'`). Leeg bij streams zonder ICY.
    @Published var nuSpeelt: String?
    /// Cover van het nummer dat nu speelt (uit de zender-API), als die er is.
    /// Alleen voor radio; nil = stationslogo tonen.
    @Published var nuSpeeltCover: URL?
    /// Bitrate/codec van de huidige stream, uit ICY-headers of de
    /// Radio Browser-lijst. Voor de `128 kbps · mp3 · live`-regel.
    @Published var streamInfo: StreamInfo?
    /// Terminal-statusregel: "bufferen…", "verbinding weg — opnieuw
    /// verbinden (poging 2)" of nil als alles speelt.
    @Published var statusRegel: String?
    private var statusTask: Task<Void, Never>?
    private var wachtSinds: Date?
    private var reconnectPogingen = 0
    /// Laatst gehoorde ICY-titel per station-id ("eerder gehoord").
    @Published var eerderGehoord: [String: String] =
        UserDefaults.standard.dictionary(forKey: "cliamp.eerderGehoord") as? [String: String] ?? [:]
    /// Slaaptimer: resterende seconden, nil = uit. In de laatste
    /// 30 seconden fade het volume weg, daarna pauzeert de speler.
    @Published var sleepRemaining: TimeInterval?
    private var sleepTask: Task<Void, Never>?
    private var volumeVoorFade: Float = 1.0
    private var icyTask: Task<Void, any Error>?
    private var metadataTask: Task<Void, Never>?
    /// True als de huidige zender een eigen metadata-API heeft; de ICY-titel
    /// (vaak alleen het programma) mag die dan niet overschrijven.
    private var apiMetadataActief = false
    /// Laatste ICY-titel van deze stream, ook als de API voorgaat. Hierop
    /// vallen we terug als de API niets (actueels) heeft.
    private var icyTitel: String?

    enum RepeatMode: String { case off, all, one }

    private let player = AVPlayer()
    private var levelTask: Task<Void, Never>?
    private var timeObserver: Any?
    private var endObserver: Any?

    var currentTrack: Track? {
        guard currentIndex >= 0 && currentIndex < queue.count else { return nil }
        return queue[currentIndex]
    }

    var canGoNext: Bool { !queue.isEmpty }
    var canGoPrevious: Bool { currentIndex >= 0 && progress > 3 }

    init() {
        // Achtergrondaudio zoals elke radio/mediaspeler op Apple TV:
        // playback-sessie + actieve sessie, idle timer uit tijdens spelen,
        // en Now Playing-info voor het systeem (infobalk / andere schermen).
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true, options: [])
        } catch {
            // Geluid in de voorgrond werkt ook zonder; loggen volstaat.
            print("CliampTV audiosessie: \(error.localizedDescription)")
        }
        UIApplication.shared.isIdleTimerDisabled = true
        configureRemoteCommands()
        if let obs = timeObserver { player.removeTimeObserver(obs) }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.progress = self.player.currentTime().seconds.isFinite ? self.player.currentTime().seconds : 0
                if let item = self.player.currentItem {
                    let d = item.duration.seconds
                    self.duration = d.isFinite ? d : 0
                }
            }
        }
        player.volume = 1.0
    }

    func play(queue tracks: [Track], at index: Int = 0) {
        guard !tracks.isEmpty else { return }
        let doel = max(0, min(index, tracks.count - 1))
        // Zelfde track opnieuw kiezen: stream door laten spelen in plaats
        // van opnieuw te laden (geen nieuwe verbinding, geen herstart).
        if currentTrack?.id == tracks[doel].id, player.currentItem != nil {
            queue = tracks
            currentIndex = doel
            if !isPlaying { resume() }
            updateNowPlayingInfo()
            return
        }
        queue = tracks
        currentIndex = doel
        loadCurrent(autoplay: true, keepProgress: false)
    }

    func loadCurrent(autoplay: Bool, keepProgress: Bool = true) {
        guard let track = currentTrack else { return }
        if autoplay { RecentStore.shared.noteer(track) }
        nuSpeelt = nil
        nuSpeeltCover = nil
        icyTitel = nil
        streamInfo = track.streamInfo
        startICYProbe(for: track)
        startStationMetadata(for: track)
        let item = AVPlayerItem(url: OfflineStore.shared.lokaleURL(track) ?? track.streamURL)
        StreamSpectrum.shared.start(url: track.streamURL)
        let hadItem = player.currentItem != nil
        player.replaceCurrentItem(with: item)
        pasLimiterToe(track)
        if autoplay, hadItem, crossfadeSeconden > 0 {
            startCrossfadeIn()
        }
        // Koppel meteen aan de nieuwe item-lengte.
        duration = track.duration ?? 0
        progress = keepProgress ? progress : 0
        if autoplay { player.play(); isPlaying = true } else { isPlaying = false }
        if crossfadeSeconden <= 0 || !hadItem {
            player.volume = effectiefVolume
            volumeVoorFade = player.volume
        }
        reconnectPogingen = 0
        wachtSinds = nil
        statusRegel = autoplay ? "bufferen…" : nil
        startStatusBewaking()
        observeItemEnd(item)
        updateNowPlayingInfo()
    }

    // ICY-probe: vraagt dezelfde stream eenmalig op met Icy-Metadata: 1 en
    // leest icy-br/icy-metaint uit. Tijdens het spelen wordt de stream
    // periodiek gescand op StreamTitle. Loopt als aparte taak; AVPlayer
    // blijft de enige die echt afspeelt.
    private func startICYProbe(for track: Track) {
        icyTask?.cancel()
        guard track.source == .radio, track.streamURL.scheme == "http" || track.streamURL.scheme == "https" else { return }
        let url = track.streamURL
        let trackId = track.id
        icyTask = Task { [weak self] in
            var req = URLRequest(url: url)
            req.setValue("1", forHTTPHeaderField: "Icy-Metadata")
            req.timeoutInterval = 20
            // bytes(for:) geeft (AsyncSequence<UInt8>, URLResponse) terug.
            let uitkomst = try? await URLSession.shared.bytes(for: req)
            guard let (bytes, resp) = uitkomst else { return }
            guard let http = resp as? HTTPURLResponse else { return }
            await MainActor.run { [weak self] in
                guard let self, self.currentTrack?.id == trackId else { return }
                var info = self.streamInfo ?? StreamInfo()
                if let br = http.value(forHTTPHeaderField: "icy-br"), let n = Int(br) {
                    info.bitrateKbps = n
                }
                if info.codec == nil, let ct = http.value(forHTTPHeaderField: "Content-Type") {
                    info.codec = ct.contains("mpeg") || ct.contains("mp3") ? "mp3"
                        : ct.contains("aac") ? "aac"
                        : ct.contains("ogg") ? "ogg" : nil
                }
                self.streamInfo = info
            }
            guard let metaint = http.value(forHTTPHeaderField: "icy-metaint"),
                  let metaInt = Int(metaint), metaInt > 0 else { return }
            // Statusmachine: meta-bytes tellen NIET als audio. De oude
            // teller-loep (audio+meta in één buffer) raakte daardoor uit
            // fase en vond nooit een StreamTitle.
            enum Fase { case audio(teller: Int), metaLengte, metaBytes(restant: Int) }
            var fase = Fase.audio(teller: 0)
            var metaBuffer = Data()
            do {
            for try await byte in bytes {
                if Task.isCancelled { break }
                switch fase {
                case .audio(let teller):
                    fase = teller + 1 >= metaInt ? .metaLengte : .audio(teller: teller + 1)
                case .metaLengte:
                    let blokken = Int(byte) * 16
                    metaBuffer.removeAll(keepingCapacity: true)
                    fase = blokken > 0 ? .metaBytes(restant: blokken) : .audio(teller: 0)
                case .metaBytes(let restant):
                    metaBuffer.append(byte)
                    if restant <= 1 {
                        fase = .audio(teller: 0)
                        let tekst = String(data: metaBuffer, encoding: .utf8) ?? ""
                        if let bereik = tekst.range(of: "StreamTitle='"),
                           let einde = tekst.range(of: "';", range: bereik.upperBound..<tekst.endIndex) {
                            let titel = String(tekst[bereik.upperBound..<einde.lowerBound])
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                            if !titel.isEmpty {
                                await MainActor.run { [weak self] in
                                    guard let self, self.currentTrack?.id == trackId else { return }
                                    self.icyTitel = titel
                                    guard !self.apiMetadataActief, self.nuSpeelt != titel else { return }
                                    self.nuSpeelt = titel
                                    self.eerderGehoord[trackId] = titel
                                    UserDefaults.standard.set(self.eerderGehoord,
                                                              forKey: "cliamp.eerderGehoord")
                                    self.updateNowPlayingInfo()
                                }
                            }
                        }
                    } else {
                        fase = .metaBytes(restant: restant - 1)
                    }
                }
            }
            } catch { /* stream gestopt of taak geannuleerd */ }
        }
    }

    // Zender-API's voor het nummer dat nu speelt. De stream zelf geeft bij
    // de Nederlandse zenders vaak alleen het programma (NPO) of niets
    // (Talpa/Mediahuis via StreamTheWorld); TuneIn haalt het nummer ook
    // uit deze openbare bronnen. Alleen voor de vaste zenders; Radio
    // Browser en eigen stations blijven op ICY.
    private func startStationMetadata(for track: Track) {
        metadataTask?.cancel()
        apiMetadataActief = false
        guard track.source == .radio else { return }
        let stationId = track.id.hasPrefix("radio-") ? String(track.id.dropFirst(6)) : track.id
        guard let bron = StationMetadata.bron(voor: stationId) else { return }
        apiMetadataActief = true
        let trackId = track.id
        metadataTask = Task { [weak self] in
            var missers = 0
            while !Task.isCancelled {
                let nummer = await StationMetadata.haal(bron)
                if Task.isCancelled { return }
                if let nummer {
                    missers = 0
                    await MainActor.run { [weak self] in
                        guard let self, self.currentTrack?.id == trackId else { return }
                        self.apiMetadataActief = true
                        let tekst = "\(nummer.artiest) - \(nummer.titel)"
                        if self.nuSpeelt != tekst {
                            self.nuSpeelt = tekst
                            self.eerderGehoord[trackId] = tekst
                            UserDefaults.standard.set(self.eerderGehoord,
                                                      forKey: "cliamp.eerderGehoord")
                            self.updateNowPlayingInfo()
                        }
                        if self.nuSpeeltCover != nummer.cover {
                            self.nuSpeeltCover = nummer.cover
                        }
                    }
                } else {
                    // Geen (actueel) nummer: na twee missers, of meteen als
                    // er nog niets staat, terug naar de ICY-titel. Anders
                    // blijft een oud nummer als "nu" staan.
                    missers += 1
                    let aantal = missers
                    await MainActor.run { [weak self] in
                        guard let self, self.currentTrack?.id == trackId,
                              self.apiMetadataActief,
                              aantal >= 2 || self.nuSpeelt == nil else { return }
                        self.apiMetadataActief = false
                        self.nuSpeeltCover = nil
                        self.nuSpeelt = self.icyTitel
                        self.updateNowPlayingInfo()
                    }
                }
                try? await Task.sleep(nanoseconds: 20_000_000_000)
            }
        }
    }

    /// Kijkt elke seconde naar de speler: bufferen tonen, en bij radio
    /// na 10 seconden wachten opnieuw verbinden (max 5 pogingen).
    private func startStatusBewaking() {
        statusTask?.cancel()
        statusTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                if self.isPlaying, self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate {
                    if self.wachtSinds == nil { self.wachtSinds = Date() }
                    let wacht = Date().timeIntervalSince(self.wachtSinds!)
                    if wacht > 10, let nuTrack = self.currentTrack {
                        DodeStreamsStore.shared.markeer(nuTrack)
                    }
                    if self.currentTrack?.source == .radio, wacht > 10, self.reconnectPogingen < 5 {
                        self.reconnectPogingen += 1
                        self.statusRegel = "verbinding weg — opnieuw verbinden (poging \(self.reconnectPogingen))"
                        self.wachtSinds = Date()
                        if let track = self.currentTrack {
                            let item = AVPlayerItem(url: OfflineStore.shared.lokaleURL(track) ?? track.streamURL)
                            StreamSpectrum.shared.start(url: track.streamURL)
                            self.player.replaceCurrentItem(with: item)
                            self.observeItemEnd(item)
                            self.player.play()
                        }
                    } else if self.reconnectPogingen == 0 {
                        self.statusRegel = "bufferen…"
                    }
                } else {
                    self.wachtSinds = nil
                    if self.player.timeControlStatus == .playing {
                        self.reconnectPogingen = 0
                        self.statusRegel = nil
                        if let nuTrack = self.currentTrack {
                            DodeStreamsStore.shared.wis(nuTrack)
                        }
                    }
                }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private func observeItemEnd(_ item: AVPlayerItem) {
        if let obs = endObserver { NotificationCenter.default.removeObserver(obs) }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleTrackEnded() }
        }
    }

// Siri Remote play/pauze en systeem-Now Playing overal in tvOS.
    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.nextTrackCommand.isEnabled = true
        center.previousTrackCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
    }

    func updateNowPlayingInfo() {
        let center = MPNowPlayingInfoCenter.default()
        guard let track = currentTrack else {
            center.nowPlayingInfo = nil
            center.playbackState = .stopped
            return
        }
        let weergaveTitel = (track.source == .radio && nuSpeelt != nil) ? nuSpeelt! : track.title
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: weergaveTitel,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: track.album ?? track.source.rawValue,
            MPMediaItemPropertyPlaybackDuration: duration > 0 ? duration : 0,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: progress,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if let album = track.album { info[MPMediaItemPropertyAlbumTitle] = album }
        center.nowPlayingInfo = info
        // Artwork apart zetten: laden is asynchroon, de info hierboven blijft direct.
        if let art = track.embeddedArtwork, let ui = UIImage(data: art) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: ui.size) { _ in ui }
            center.nowPlayingInfo = info
        } else if let url = track.artworkURL {
            Task { [weak self] in
                guard let self else { return }
                var req = URLRequest(url: url)
                if let tok = track.artworkToken, !tok.isEmpty {
                    req.setValue("Bearer \(tok)", forHTTPHeaderField: "Authorization")
                    req.setValue(tok, forHTTPHeaderField: "X-Emby-Token")
                }
                if let (data, _) = try? await URLSession.shared.data(for: req),
                   let ui = UIImage(data: data), self.currentTrack?.id == track.id {
                    var info2 = center.nowPlayingInfo ?? [:]
                    info2[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: ui.size) { _ in ui }
                    center.nowPlayingInfo = info2
                }
            }
        }
        center.playbackState = isPlaying ? .playing : .paused
    }

    func togglePlayPause() {
        if player.timeControlStatus == .playing {
            player.pause(); isPlaying = false
        } else {
            player.play(); isPlaying = true
        }
        updateNowPlayingInfo()
    }

    func pause() { player.pause(); isPlaying = false; updateNowPlayingInfo() }

    /// Volledig stoppen: wachtrij leeg, mini-speler verdwijnt en het
    /// systeem vergeet Now Playing. Voor het kruisje op de mini-speler.
    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        isPlaying = false
        queue = []
        currentIndex = -1
        nuSpeelt = nil
        nuSpeeltCover = nil
        streamInfo = nil
        metadataTask?.cancel(); metadataTask = nil
        apiMetadataActief = false
        icyTitel = nil
        setSleepTimer(minutes: nil)
        statusTask?.cancel()
        wachtSinds = nil
        reconnectPogingen = 0
        statusRegel = nil
        crossfadeTaak?.cancel(); crossfadeTaak = nil
        annuleerWekker()
        StreamSpectrum.shared.stop()
        audioLevel = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
    func resume() { player.play(); isPlaying = true; updateNowPlayingInfo() }

    func next() {
        guard !queue.isEmpty else { return }
        if shuffleOn {
            var nxt = Int.random(in: queue.indices)
            if queue.count > 1 && nxt == currentIndex { nxt = (nxt + 1) % queue.count }
            currentIndex = nxt
        } else if currentIndex + 1 < queue.count {
            currentIndex += 1
        } else if repeatMode == .all {
            currentIndex = 0
        } else {
            handleTrackEnded()
            return
        }
        loadCurrent(autoplay: true, keepProgress: false)
    }

    func previous() {
        if progress > 3 {
            player.seek(to: CMTime(seconds: 0, preferredTimescale: 600))
            progress = 0
            return
        }
        guard currentIndex > 0 else {
            player.seek(to: CMTime(seconds: 0, preferredTimescale: 600)); progress = 0; return
        }
        currentIndex -= 1
        loadCurrent(autoplay: true, keepProgress: false)
    }

    func seek(to seconds: TimeInterval) {
        progress = max(0, min(seconds, duration > 0 ? duration : seconds))
        player.seek(to: CMTime(seconds: progress, preferredTimescale: 600))
    }

    func cycleRepeat() {
        repeatMode = repeatMode == .off ? .all : (repeatMode == .all ? .one : .off)
    }

    /// Limiter per item: schat de luidheid uit de bitrate/stream-info
    /// wanneer bekend, anders neutraal. Past alleen demping toe
    /// (nooit versterken boven de uitgang), zodat een luid station
    /// zachter wordt en een zacht station ongemoeid blijft.
    private func pasLimiterToe(_ track: Track) {
        guard limiterAan else {
            limiterGainDB = 0
            return
        }
        // Heuristiek: hogere bitrate = gemiddeld luider gemasterd.
        // Zonder stream-info neutraal laten (geen gok-gain).
        guard let kbps = track.streamInfo?.bitrateKbps, kbps > 0 else {
            limiterGainDB = 0
            return
        }
        // Referentie 128 kbps = 0 dB; daarboven dempen tot het doel.
        let overschotDB = 20 * log10(Double(kbps) / 128.0)
        let doel = min(0.0, limiterDoelDB)
        limiterGainDB = overschotDB > 0 ? max(doel - overschotDB, -12.0) : 0
    }

    /// Effectief uitgangsvolume: basis (volumeDB) x limiter-gain.
    private var effectiefVolume: Float {
        Float(pow(10.0, (volumeDB + limiterGainDB) / 20.0))
    }

    private func startCrossfadeIn() {
        crossfadeTaak?.cancel()
        let secs = crossfadeSeconden
        let doel = effectiefVolume
        player.volume = 0
        crossfadeTaak = Task { @MainActor [weak self] in
            let stappen = max(1, Int(secs * 10))
            for stap in 1...stappen {
                if Task.isCancelled { return }
                guard let self else { return }
                self.player.volume = doel * Float(stap) / Float(stappen)
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            if let self { self.player.volume = doel }
        }
    }

    /// Wekker-radio: speelt op `datum` het gekozen station/track af.
    /// Wordt door de engine zelf afgevuurd (app hoeft niet open te staan
    /// zolang het proces leeft; iOS kan het proces in de achtergrond
    /// beëindigen, dan vuurt de lokale notificatie als vangnet).
    func zetWekker(op datum: Date, track: Track) {
        annuleerWekker()
        wekkerTijd = datum
        wekkerTrack = track
        let interval = max(0, datum.timeIntervalSinceNow)
        wekkerTaak = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            guard let self, !Task.isCancelled, let track = self.wekkerTrack else { return }
            self.annuleerWekker()
            self.play(queue: [track], at: 0)
        }
    }

    func annuleerWekker() {
        wekkerTaak?.cancel(); wekkerTaak = nil
        wekkerTijd = nil
        wekkerTrack = nil
    }

    func setVolume(_ db: Double) {
        volumeDB = db
        // 0 dB = volle schaal; negatief verzwakt. De limiter-gain
        // van het huidige item zit er altijd tussen.
        player.volume = effectiefVolume
        volumeVoorFade = player.volume
    }

    /// Slaaptimer zetten (minuten) of uitzetten (nil). Telt elke seconde
    /// af; in de laatste 30 seconden fade het volume naar stil, daarna
    /// pauzeert de speler en wordt het volume hersteld.
    func setSleepTimer(minutes: Int?) {
        sleepTask?.cancel()
        sleepTask = nil
        player.volume = volumeVoorFade
        guard let minutes, minutes > 0 else {
            sleepRemaining = nil
            return
        }
        volumeVoorFade = player.volume
        sleepRemaining = TimeInterval(minutes * 60)
        sleepTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, var rest = self.sleepRemaining else { return }
                rest -= 1
                if rest <= 0 {
                    self.pause()
                    self.sleepRemaining = nil
                    self.player.volume = self.volumeVoorFade
                    return
                }
                self.sleepRemaining = rest
                if rest <= 30 {
                    self.player.volume = self.volumeVoorFade * Float(rest / 30.0)
                }
            }
        }
    }

    private func handleTrackEnded() {
        if repeatMode == .one {
            player.seek(to: CMTime.zero); player.play(); isPlaying = true; progress = 0
            return
        }
        if currentIndex + 1 < queue.count {
            next()
        } else if repeatMode == .all && !queue.isEmpty {
            currentIndex = 0
            loadCurrent(autoplay: true, keepProgress: false)
        } else {
            isPlaying = false
        }
    }
}

// Openbare metadata-bronnen per vaste zender (geverifieerd 2026-12-26).
// NPO: /api/tracks op de zendersite (artiest, titel, cover, tijden).
// Qmusic: api.qmusic.nl tracks/plays. Veronica/Sublime: Mediahuis
// nowplaying. Radio 10/Sky: Triton (StreamTheWorld) nowplaying-XML.
// Classic FM en Nightride sturen het nummer al via ICY mee, geen API nodig.
enum StationMetadata {
    struct Nummer { var artiest: String; var titel: String; var cover: URL? }
    enum Bron {
        case npo(String)        // host, bv. www.nporadio2.nl
        case qmusic
        case mediahuis(String)  // brand = stationKey
        case triton(String)     // mount, bv. RADIO10
    }

    static func bron(voor stationId: String) -> Bron? {
        switch stationId {
        case "radio2": return .npo("www.nporadio2.nl")
        case "3fm": return .npo("www.npo3fm.nl")
        case "radio5": return .npo("www.nporadio5.nl")
        case "qmusic": return .qmusic
        case "veronica": return .mediahuis("veronica")
        case "sublime": return .mediahuis("sublime")
        case "radio10": return .triton("RADIO10")
        case "sky": return .triton("SKYRADIO")
        default: return nil
        }
    }

    static func haal(_ bron: Bron) async -> Nummer? {
        switch bron {
        case .npo(let host):
            guard let json = await jsonVan("https://\(host)/api/tracks"),
                  let data = json["data"] as? [[String: Any]] else { return nil }
            // Eerste nummer dat nu loopt (start <= nu < eind); tijden zijn
            // Europe/Amsterdam zonder offset. Zonder treffer: het laatst
            // begonnen nummer, maar alleen als dat hooguit 3 minuten geleden
            // eindigde. Bij praatprogramma's zitten er gaten van uren in.
            let nu = Date()
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
            fmt.timeZone = TimeZone(identifier: "Europe/Amsterdam")
            var gekozen: [String: Any]?
            var laatste: (rij: [String: Any], eind: Date)?
            for rij in data {
                guard let startS = rij["startdatetime"] as? String,
                      let eindS = rij["enddatetime"] as? String,
                      let start = fmt.date(from: startS),
                      let eind = fmt.date(from: eindS) else { continue }
                if start <= nu && nu < eind { gekozen = rij; break }
                if eind <= nu, nu.timeIntervalSince(eind) <= 180,
                   laatste.map({ eind > $0.eind }) ?? true {
                    laatste = (rij: rij, eind: eind)
                }
            }
            guard let rij = gekozen ?? laatste?.rij,
                  let artiest = rij["artist"] as? String, !artiest.isEmpty,
                  let titel = rij["title"] as? String, !titel.isEmpty else { return nil }
            let cover = (rij["image_url_400x400"] as? String) ?? (rij["image_url_200x200"] as? String)
            return Nummer(artiest: artiest, titel: titel,
                          cover: cover.flatMap { URL(string: $0) })
        case .qmusic:
            guard let json = await jsonVan("https://api.qmusic.nl/2.0/tracks/plays?limit=1&_station_id=qmusic_nl"),
                  let tracks = json["played_tracks"] as? [[String: Any]],
                  let rij = tracks.first,
                  let titel = rij["title"] as? String, !titel.isEmpty,
                  let artiest = (rij["artist"] as? [String: Any])?["name"] as? String,
                  !artiest.isEmpty else { return nil }
            var cover: URL?
            if let thumb = rij["thumbnail"] as? String, !thumb.isEmpty {
                cover = URL(string: thumb.hasPrefix("http") ? thumb
                            : "https://cdn-radio.dpgmedia.net" + thumb)
            }
            return Nummer(artiest: artiest.capitalized, titel: titel, cover: cover)
        case .mediahuis(let brand):
            guard let json = await jsonVan("https://api.mediahuisradio.nl/api/nowplaying/multiple?stations=\(brand)&brand=\(brand)"),
                  let rij = json[brand] as? [String: Any],
                  let artiest = rij["artist"] as? String, !artiest.isEmpty,
                  let titel = rij["title"] as? String, !titel.isEmpty else { return nil }
            let cover = rij["albumArt"] as? String
            return Nummer(artiest: artiest, titel: titel,
                          cover: (cover?.isEmpty == false) ? URL(string: cover!) : nil)
        case .triton(let mount):
            guard let tekst = await tekstVan("https://np.tritondigital.com/public/nowplaying?mountName=\(mount)&numberToFetch=1&eventType=track"),
                  let titel = veld(tekst, "cue_title"),
                  let artiest = veld(tekst, "track_artist_name"),
                  !titel.isEmpty, !artiest.isEmpty else { return nil }
            return Nummer(artiest: artiest, titel: titel, cover: nil)
        }
    }

    private static func veld(_ xml: String, _ naam: String) -> String? {
        guard let begin = xml.range(of: "name=\"\(naam)\"><![CDATA["),
              let eind = xml.range(of: "]]>", range: begin.upperBound..<xml.endIndex)
        else { return nil }
        return String(xml[begin.upperBound..<eind.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func dataVan(_ urlString: String) async -> Data? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    private static func jsonVan(_ urlString: String) async -> [String: Any]? {
        guard let data = await dataVan(urlString),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return obj
    }

    private static func tekstVan(_ urlString: String) async -> String? {
        guard let data = await dataVan(urlString) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
