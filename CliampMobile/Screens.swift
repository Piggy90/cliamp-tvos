import SwiftUI
import AVKit

// ── Mobiele lijsten (radio favorieten / jellyfin / lokaal) ───────────────────
struct MobileTrackListView: View {
    var title: String
    var prompt: String
    var tracks: [Track]
    var laden: Bool = false
    var foutmelding: String? = nil
    var miniZichtbaar: Bool = false
    /// Toon bovenaan een favorieten-sectie (radio-tab).
    var toonFavorieten: Bool = false
    @ObservedObject var player: PlayerEngine
    @ObservedObject private var thema = ThemeStore.shared
    @ObservedObject private var favorieten = FavoritesStore.shared
    @State private var toonSpeler = false
    @State private var zoektekst = ""

    /// Gefilterde lijst op titel, artiest en album (leeg = alles).
    private func past(_ track: Track, bij q: String) -> Bool {
        track.title.lowercased().contains(q)
            || track.artist.lowercased().contains(q)
            || (track.album?.lowercased().contains(q) ?? false)
    }

    private var zichtbaar: [Track] {
        let q = zoektekst.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return tracks }
        return tracks.filter { past($0, bij: q) }
    }

    /// Favorieten filteren mee met de zoekterm, anders blijft de sectie
    /// volledig staan terwijl de lijst eronder leeg is.
    private var zichtbareFavorieten: [Track] {
        let q = zoektekst.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return favorieten.tracks }
        return favorieten.tracks.filter { past($0, bij: q) }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("$ " + title).font(.system(size: 26, weight: .bold, design: .monospaced)).foregroundStyle(Term.green)
                    Spacer()
                    Text(prompt).font(Term.small).foregroundStyle(Term.dim)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 22)
                if !tracks.isEmpty {
                    HStack(spacing: 8) {
                        Text("$ grep").font(Term.small).foregroundStyle(Term.green)
                        TextField("zoek titel, artiest of album", text: $zoektekst)
                            .font(Term.small).foregroundStyle(.white)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        if !zoektekst.isEmpty {
                            Button { zoektekst = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(Term.dim)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("wis zoekterm")
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Term.panel)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Term.faint, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal, 22)
                }
                if laden {
                    HStack(spacing: 10) {
                        ProgressView().tint(Term.green)
                        Text("laden…").font(Term.font).foregroundStyle(Term.dim)
                    }
                    .padding(.horizontal, 22).padding(.top, 40)
                    Spacer()
                } else if let foutmelding {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("kon jellyfin niet laden").font(Term.font).foregroundStyle(Term.amber)
                        Text(foutmelding).font(Term.small).foregroundStyle(Term.dim)
                        Text("controleer in instellingen het serveradres en de sleutels, dan bewaren en verversen").font(Term.tiny).foregroundStyle(Term.faint)
                    }
                    .padding(.horizontal, 22).padding(.top, 40)
                    Spacer()
                } else if tracks.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("$ ls jellyfin/").font(Term.font).foregroundStyle(Term.green)
                        Text("0 nummers — controleer de server in instellingen").font(Term.small).foregroundStyle(Term.faint)
                    }
                    .padding(.horizontal, 22).padding(.top, 40)
                    Spacer()
                } else {
                    List {
                        if toonFavorieten && !zichtbareFavorieten.isEmpty {
                            Section {
                                ForEach(Array(zichtbareFavorieten.enumerated()), id: \.element.id) { (i, track) in
                                    rij(track: track) {
                                        player.play(queue: zichtbareFavorieten, at: i)
                                        toonSpeler = true
                                    }
                                }
                            } header: {
                                Text("favorieten").font(Term.small).foregroundStyle(Term.dim)
                            }
                            .listRowBackground(Term.bg)
                        }
                        if zichtbaar.isEmpty {
                            Text("$ grep \"\(zoektekst)\" — 0 treffers")
                                .font(Term.small).foregroundStyle(Term.faint)
                                .listRowBackground(Term.bg)
                        }
                        ForEach(Array(zichtbaar.enumerated()), id: \.element.id) { (i, track) in
                            rij(track: track) {
                                player.play(queue: zichtbaar, at: i)
                                toonSpeler = true
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    // Onder-inset: zonder deze rij schuift de lijst door
                    // achter de tabbalk (en de zwevende mini-speler).
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        Color.clear.frame(height: miniZichtbaar ? 76 : 12)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Term.bg)
            .sheet(isPresented: $toonSpeler) {
                MobileNowPlayingView(player: player) { toonSpeler = false }
            }
        }
    }

    /// Eén lijst-rij met ster-indicator en swipe om te (ont)favorieten.
    @ViewBuilder
    private func rij(track: Track, actie: @escaping () -> Void) -> some View {
        Button(action: actie) {
            HStack(spacing: 12) {
                ArtPlaceholder(track: track).frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                    Text(track.artist).font(Term.small).foregroundStyle(Term.dim).lineLimit(1)
                }
                Spacer()
                if favorieten.isFavorite(track) {
                    Text("★").foregroundStyle(Term.amber)
                }
                if player.currentTrack?.id == track.id {
                    Text(player.isPlaying ? "▶" : "❚❚").foregroundStyle(Term.amber)
                } else if let d = track.duration {
                    Text(termTime(d)).font(Term.tiny).foregroundStyle(Term.faint)
                }
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .listRowSeparatorTint(Term.faint)
        .listRowBackground(Term.bg)
        .contextMenu {
            Section(track.title) {
                if !track.artist.isEmpty { Text(track.artist) }
                if let album = track.album, !album.isEmpty { Text(album) }
                if let info = track.streamInfo {
                    if let br = info.bitrateKbps, br > 0 { Text("\(br) kbps") }
                    if let codec = info.codec, !codec.isEmpty { Text(codec) }
                }
                if let eerder = player.eerderGehoord[track.id] {
                    Text("eerder: \(eerder)")
                }
                Text(track.source.rawValue.lowercased())
            }
            Button {
                favorieten.toggle(track)
            } label: {
                Label(favorieten.isFavorite(track) ? "verwijder favoriet" : "maak favoriet",
                      systemImage: favorieten.isFavorite(track) ? "star.slash" : "star.fill")
            }
        }
        .swipeActions(edge: .trailing) {
            Button {
                favorieten.toggle(track)
            } label: {
                Label(favorieten.isFavorite(track) ? "verwijder" : "favoriet",
                      systemImage: favorieten.isFavorite(track) ? "star.slash" : "star.fill")
            }
            .tint(Term.amber)
        }
    }
}

// ── Radio Browser mobiel: zoeken, chips, paginering ──────────────────────────
struct MobileRadioBrowserView: View {
    var miniZichtbaar: Bool = false
    @ObservedObject var player: PlayerEngine
    @ObservedObject private var thema = ThemeStore.shared
    @ObservedObject private var favorieten = FavoritesStore.shared
    @Binding var tracks: [Track]
    @State private var zoektekst = ""
    @State private var melding: String?
    @State private var laden = false
    @State private var offset = 0
    @State private var laatsteMode: Providers.RBMode = .topClick
    @State private var toonSpeler = false
    @ObservedObject private var eigen = EigenStationsStore.shared
    @State private var toonToevoegen = false
    @State private var nieuweNaam = ""
    @State private var nieuweURL = ""
    @State private var toevoegFout: String?

    private let categorieen: [(naam: String, tag: String)] = [
        ("pop", "pop"), ("rock", "rock"), ("jazz", "jazz"), ("classical", "classical"),
        ("dance", "dance"), ("lofi", "lofi"), ("chill", "chill"), ("80s", "80s"),
        ("nederland", "country:Netherlands"), ("duitsland", "country:Germany"),
        ("frankrijk", "country:France"), ("vs", "country:United States"),
    ]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("$ radio browser").font(.system(size: 26, weight: .bold, design: .monospaced)).foregroundStyle(Term.green)
                    Spacer()
                    Text("~68k").font(Term.tiny).foregroundStyle(Term.faint)
                }
                .padding(.horizontal, 22)
                TextField("zoek station, bijv. radio 538", text: $zoektekst)
                    .font(.system(size: 17, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(14)
                    .background(Term.panel)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Term.faint, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal, 22)
                    .submitLabel(.search)
                    .onSubmit { zoek() }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip(titel: "meest gespeeld") { laad(mode: .topClick) }
                        chip(titel: "hoogst gewaardeerd") { laad(mode: .topVote) }
                        ForEach(categorieen, id: \.naam) { cat in
                            chip(titel: cat.naam) {
                                if cat.tag.hasPrefix("country:") {
                                    laad(mode: .country(String(cat.tag.dropFirst(8))))
                                } else {
                                    laad(mode: .tag(cat.tag))
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 22)
                }
                // Fade aan de rechterrand: maakt zichtbaar dat de chips-rij
                // horizontaal scrollt.
                .overlay(alignment: .trailing) {
                    LinearGradient(colors: [Color.clear, Term.bg], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 44)
                        .allowsHitTesting(false)
                }

                if laden {
                    Text("laden…").font(Term.small).foregroundStyle(Term.dim).padding(.horizontal, 22)
                } else if let melding {
                    Text(melding).font(Term.small).foregroundStyle(Term.amber).padding(.horizontal, 22)
                }

                if tracks.isEmpty && !laden {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("$ radio --zoek").font(Term.font).foregroundStyle(Term.green)
                        Text("0 stations — zoek of kies hierboven").font(Term.small).foregroundStyle(Term.faint)
                    }
                    .padding(.horizontal, 22).padding(.top, 30)
                    Spacer()
                } else {
                    List {
                        if !eigen.stations.isEmpty {
                            Section {
                                ForEach(eigen.stations) { station in
                                    Button {
                                        if let t = station.track {
                                            player.play(queue: eigen.tracks,
                                                        at: eigen.tracks.firstIndex(of: t) ?? 0)
                                            toonSpeler = true
                                        }
                                    } label: {
                                        HStack(spacing: 12) {
                                            Text("$").font(Term.font).foregroundStyle(Term.green)
                                                .frame(width: 52, height: 52)
                                                .background(Term.panel)
                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(station.naam).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                                                Text(station.url).font(Term.tiny).foregroundStyle(Term.dim).lineLimit(1)
                                            }
                                            Spacer()
                                            Text("live").font(Term.tiny).foregroundStyle(Term.faint)
                                        }
                                        .padding(.vertical, 6)
                                    }
                                    .buttonStyle(.plain)
                                    .listRowSeparatorTint(Term.faint)
                                    .listRowBackground(Term.bg)
                                    .swipeActions(edge: .trailing) {
                                        Button(role: .destructive) {
                                            eigen.verwijder(station)
                                        } label: {
                                            Label("verwijder", systemImage: "trash")
                                        }
                                    }
                                }
                            } header: {
                                Text("eigen stations").font(Term.small).foregroundStyle(Term.dim)
                            }
                            .listRowBackground(Term.bg)
                        }
                        Button { toonToevoegen = true } label: {
                            Text("+ eigen station toevoegen").font(Term.small).foregroundStyle(Term.green)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Term.bg)
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { (i, track) in
                            Button {
                                player.play(queue: tracks, at: i)
                                toonSpeler = true
                            } label: {
                                HStack(spacing: 12) {
                                    ArtPlaceholder(track: track).frame(width: 52, height: 52)
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(track.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                                        Text(track.artist).font(Term.small).foregroundStyle(Term.dim).lineLimit(1)
                                    }
                                    Spacer()
                                    if favorieten.isFavorite(track) {
                                        Text("★").foregroundStyle(Term.amber)
                                    }
                                    if player.currentTrack?.id == track.id {
                                        Text(player.isPlaying ? "▶" : "❚❚").foregroundStyle(Term.amber)
                                    } else {
                                        Text("live").font(Term.tiny).foregroundStyle(Term.faint)
                                    }
                                }
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                            .listRowSeparatorTint(Term.faint)
                            .listRowBackground(Term.bg)
                            .swipeActions(edge: .trailing) {
                                Button {
                                    favorieten.toggle(track)
                                } label: {
                                    Label(favorieten.isFavorite(track) ? "verwijder" : "favoriet",
                                          systemImage: favorieten.isFavorite(track) ? "star.slash" : "star.fill")
                                }
                                .tint(Term.amber)
                            }
                        }
                        Button { meer() } label: {
                            Text("meer laden (+60)").font(Term.small).foregroundStyle(Term.green)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Term.bg)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        Color.clear.frame(height: miniZichtbaar ? 76 : 12)
                    }
                }
            }
            // Geen navigationTitle: de $ kop hierboven is de titel.
            .background(Term.bg)
            .sheet(isPresented: $toonSpeler) {
                MobileNowPlayingView(player: player) { toonSpeler = false }
            }
            .sheet(isPresented: $toonToevoegen) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("$ station --toevoegen")
                        .font(.system(size: 20, weight: .bold, design: .monospaced))
                        .foregroundStyle(Term.green)
                    TextField("naam, bijv. mijn zender", text: $nieuweNaam)
                        .font(Term.small).foregroundStyle(.white)
                        .padding(12).background(Term.panel)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    TextField("stream-URL, https://…", text: $nieuweURL)
                        .font(Term.small).foregroundStyle(.white)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .padding(12).background(Term.panel)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    if let toevoegFout {
                        Text(toevoegFout).font(Term.small).foregroundStyle(Term.amber)
                    }
                    HStack(spacing: 12) {
                        MechKey(titel: "annuleer") { toonToevoegen = false }
                        MechKey(titel: "bewaar", gevuld: true) {
                            if let fout = eigen.voegToe(naam: nieuweNaam, url: nieuweURL) {
                                toevoegFout = fout
                            } else {
                                nieuweNaam = ""; nieuweURL = ""; toevoegFout = nil
                                toonToevoegen = false
                            }
                        }
                    }
                    Spacer()
                }
                .padding(24)
                .background(Term.bg)
                .presentationDetents([.medium])
            }
            .task { if tracks.isEmpty { laad(mode: .topClick) } }
        }
    }

    private func chip(titel: String, actie: @escaping () -> Void) -> some View {
        Button(action: actie) {
            Text(titel).font(.system(size: 14, weight: .medium))
                .foregroundStyle(Term.green)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Term.panel)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Term.faint, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
    }

    private func zoek() {
        let q = zoektekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { melding = "typ eerst een zoekterm"; return }
        laad(mode: .search(q))
    }

    private func laad(mode: Providers.RBMode) {
        laatsteMode = mode; offset = 0; laden = true; melding = nil
        Task {
            do {
                let nieuw = try await Providers.radioBrowser(mode: mode, limit: 60, offset: 0)
                tracks = nieuw
                if nieuw.isEmpty { melding = "geen stations gevonden" }
            } catch {
                melding = "radio-browser niet bereikbaar: \(error.localizedDescription)"
            }
            laden = false
        }
    }

    private func meer() {
        offset += 60; laden = true
        Task {
            do {
                let extra = try await Providers.radioBrowser(mode: laatsteMode, limit: 60, offset: offset)
                tracks += extra
                if extra.isEmpty { melding = "geen verdere resultaten" }
            } catch {
                melding = "meer laden mislukt: \(error.localizedDescription)"
            }
            laden = false
        }
    }
}

// ── Now Playing mobiel met brick meter ───────────────────────────────────────
struct MobileNowPlayingView: View {
    @ObservedObject var player: PlayerEngine
    @ObservedObject private var offline = OfflineStore.shared
    @State private var toonLyrics = false
    @State private var lyrics: String?
    @ObservedObject private var thema = ThemeStore.shared
    @ObservedObject private var favorieten = FavoritesStore.shared
    var sluit: () -> Void

    /// Terminal-regel onder de titel: `128 kbps · mp3 · live` bij radio,
    /// anders de bronnaam. Bitrate/codec komen uit de ICY-probe of de
    /// Radio Browser-lijst in PlayerEngine.
    private var metaRegel: String {
        guard let t = player.currentTrack else { return "" }
        guard t.source == .radio else { return t.source.rawValue.lowercased() }
        var delen: [String] = []
        let info = player.streamInfo ?? t.streamInfo
        if let br = info?.bitrateKbps, br > 0 { delen.append("\(br) kbps") }
        if let codec = info?.codec, !codec.isEmpty { delen.append(codec) }
        delen.append("live")
        return delen.joined(separator: " · ")
    }

    /// Slaaptimer: maan + 15/30/60 minuten, of aftellen met uit-knop.
    /// De fade-out en pauze zelf zitten in PlayerEngine.setSleepTimer.
    private var slaapKnoppen: some View {
        HStack(spacing: 8) {
            Image(systemName: "moon")
                .foregroundStyle(player.sleepRemaining != nil ? Term.green : Term.dim)
            if let rest = player.sleepRemaining {
                Text(termTime(rest)).font(Term.small).foregroundStyle(Term.green)
                Button("uit") { player.setSleepTimer(minutes: nil) }
                    .font(Term.small).foregroundStyle(Term.amber)
                    .buttonStyle(.plain)
            } else {
                ForEach([15, 30, 60], id: \.self) { minuten in
                    Button("\(minuten)m") { player.setSleepTimer(minutes: minuten) }
                        .font(Term.small).foregroundStyle(Term.dim)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Term.panel)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Term.faint, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .buttonStyle(.plain)
                }
            }
        }
    }

    var body: some View {
        ScrollView {
        VStack(spacing: 14) {
            HStack {
                Text("$ now playing").font(.system(size: 22, weight: .bold, design: .monospaced)).foregroundStyle(Term.green)
                Spacer()
                Button { sluit() } label: {
                    Image(systemName: "chevron.down").font(.system(size: 20)).foregroundStyle(Term.dim)
                }
            }
            if let t = player.currentTrack {
                ZStack {
                    // Cover van het nummer dat nu speelt (zender-API) gaat
                    // vóór het stationslogo; zonder cover het logo.
                    if t.source == .radio, let cover = player.nuSpeeltCover {
                        AsyncImage(url: cover) { beeld in
                            beeld.resizable().scaledToFill()
                        } placeholder: {
                            ArtPlaceholder(track: t)
                        }
                    } else {
                        ArtPlaceholder(track: t)
                    }
                    // Geen echte art? Dan staat de brick meter in het vlak,
                    // zodat het geen leegte is.
                    if t.embeddedArtwork == nil && t.artworkURL == nil && player.nuSpeeltCover == nil {
                        BrickMeterView(level: player.isPlaying ? 1 : 0, columns: 18)
                            .padding(18)
                    }
                }
                .frame(width: 200, height: 200)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Term.faint, lineWidth: 1))
                VStack(spacing: 6) {
                    Text(t.title).font(.system(size: 26, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Text(t.artist).font(Term.font).foregroundStyle(Term.dim)
                        .multilineTextAlignment(.center)
                    if t.source == .radio, let nu = player.nuSpeelt, !nu.isEmpty {
                        Text("nu: \(nu)").font(Term.small).foregroundStyle(Term.green)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                    if let status = player.statusRegel {
                        Text("$ \(status)").font(Term.small).foregroundStyle(Term.amber)
                    }
                    Text(metaRegel).font(Term.tiny).foregroundStyle(Term.faint)
                }
                BrickMeterView(level: player.isPlaying ? 1 : 0, columns: 24)
                    .frame(height: 70)
                HStack {
                    Text(termTime(player.progress)).font(Term.small).foregroundStyle(Term.dim)
                    Spacer()
                    Text(player.duration > 0 ? termTime(player.duration) : "live").font(Term.small).foregroundStyle(Term.dim)
                }
                HStack(spacing: 16) {
                    MechKey(titel: "|<<", label: "vorige") { player.previous() }
                    MechKey(titel: player.isPlaying ? "pauze" : "speel", gevuld: true) { player.togglePlayPause() }
                    MechKey(titel: ">>|", label: "volgende") { player.next() }
                }
                if player.queue.count > 1 {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("$ queue (\(player.currentIndex + 1)/\(player.queue.count))")
                            .font(Term.small).foregroundStyle(Term.green)
                        ScrollView {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(Array(player.queue.enumerated()), id: \.element.id) { (i, qt) in
                                    Button {
                                        player.play(queue: player.queue, at: i)
                                    } label: {
                                        HStack(spacing: 8) {
                                            Text(i == player.currentIndex ? "▶" : " ")
                                                .font(Term.small).foregroundStyle(Term.amber)
                                            Text(qt.title).font(Term.small)
                                                .foregroundStyle(i == player.currentIndex ? .white : Term.dim)
                                                .lineLimit(1)
                                            Spacer()
                                            Text(qt.artist).font(Term.tiny).foregroundStyle(Term.faint)
                                                .lineLimit(1)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .frame(maxHeight: 100)
                    }
                }
                HStack(spacing: 12) {
                    Button { favorieten.toggle(t) } label: {
                        Image(systemName: favorieten.isFavorite(t) ? "star.fill" : "star")
                            .font(.system(size: 20))
                            .foregroundStyle(favorieten.isFavorite(t) ? Term.amber : Term.dim)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(favorieten.isFavorite(t) ? "verwijder favoriet" : "maak favoriet")
                    AirPlayKnop()
                        .frame(width: 28, height: 28)
                    if t.source == .jellyfin {
                        Button {
                            toonLyrics = true
                            lyrics = nil
                            Task {
                                lyrics = await Providers.jellyfinLyrics(
                                    settings: JellyfinSettings.load(), track: t)
                                    ?? "geen songtekst op de server"
                            }
                        } label: {
                            Text("tekst").font(Term.small).foregroundStyle(Term.dim)
                        }
                        .buttonStyle(.plain)
                        Button {
                            if offline.gedownload.contains(t.id) {
                                offline.verwijder(t)
                            } else {
                                Task { await offline.download(t) }
                            }
                        } label: {
                            Text(offline.bezig.contains(t.id) ? "↓…"
                                 : (offline.gedownload.contains(t.id) ? "↓✓" : "↓"))
                                .font(Term.font)
                                .foregroundStyle(offline.gedownload.contains(t.id) ? Term.green : Term.dim)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(offline.gedownload.contains(t.id)
                                            ? "verwijder download" : "download voor offline")
                    }
                    Button { player.shuffleOn.toggle() } label: {
                        Text(player.shuffleOn ? "⇄*" : "⇄")
                            .font(Term.font)
                            .foregroundStyle(player.shuffleOn ? Term.green : Term.dim)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(player.shuffleOn ? "shuffle aan" : "shuffle uit")
                    Button { player.cycleRepeat() } label: {
                        Text(player.repeatMode == .one ? "↺¹" : (player.repeatMode == .all ? "↺*" : "↺"))
                            .font(Term.font)
                            .foregroundStyle(player.repeatMode == .off ? Term.dim : Term.green)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(player.repeatMode == .one ? "herhaal één"
                                        : (player.repeatMode == .all ? "herhaal alles" : "herhaal uit"))
                    Spacer()
                    slaapKnoppen
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("$ cliamp --nu").font(Term.font).foregroundStyle(Term.green)
                    Text("niets speelt — kies een station of nummer").font(Term.small).foregroundStyle(Term.faint)
                }
                Spacer()
            }
        }
        .padding(24)
        }
        .background(Term.bg)
        .sheet(isPresented: $toonLyrics) {
            VStack(alignment: .leading, spacing: 16) {
                Text("$ lyrics").font(.system(size: 20, weight: .bold, design: .monospaced))
                    .foregroundStyle(Term.green)
                ScrollView {
                    Text(lyrics ?? "laden…").font(Term.small).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(24)
            .background(Term.bg)
        }
    }
}

// ── Instellingen mobiel (thema + jellyfin) ───────────────────────────────────
struct MobileSettingsView: View {
    @Binding var tab: Int
    var onSaved: () async -> String
    @StateObject private var thema = ThemeStore.shared
    @ObservedObject private var spectrumInst = StreamSpectrum.shared
    @ObservedObject private var geluidsInst = PlayerEngine.shared
    @State private var server = JellyfinSettings.load().serverURL
    @State private var token = JellyfinSettings.load().accessToken
    @State private var apiKey = JellyfinSettings.load().apiKey
    @State private var fout: String?
    @State private var bezig = false
    @State private var gelukt: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("thema").font(Term.small).foregroundStyle(Term.dim)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(AppTheme.allCases) { optie in
                            Button {
                                thema.huidig = optie
                            } label: {
                                VStack(spacing: 8) {
                                    HStack(spacing: 5) {
                                        ForEach(optie.voorbeeld.indices, id: \.self) { i in
                                            RoundedRectangle(cornerRadius: 3).fill(optie.voorbeeld[i])
                                                .frame(width: 18, height: 18)
                                        }
                                    }
                                    Text(optie.naam).font(Term.tiny)
                                        .foregroundStyle(thema.huidig == optie ? optie.accent : Term.dim)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(Term.panel)
                                .overlay(RoundedRectangle(cornerRadius: 10)
                                    .stroke(thema.huidig == optie ? optie.accent : Term.faint,
                                            lineWidth: thema.huidig == optie ? 2 : 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("wekker-radio").font(Term.small).foregroundStyle(Term.dim)
                    WekkerSectie(player: PlayerEngine.shared)
                    Text("geluid").font(Term.small).foregroundStyle(Term.dim)
                    Toggle(isOn: $geluidsInst.limiterAan) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("volume-normalisatie").font(Term.small).foregroundStyle(.white)
                            Text("zachte limiter tussen stations; voorkomt schrikken")
                                .font(Term.tiny).foregroundStyle(Term.faint)
                        }
                    }
                    .tint(Term.green)
                    Toggle(isOn: $geluidsInst.crossfadeAan) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("crossfade bij wissel").font(Term.small).foregroundStyle(.white)
                            Text("twee seconden zacht binnenkomen i.p.v. een harde knip")
                                .font(Term.tiny).foregroundStyle(Term.faint)
                        }
                    }
                    .tint(Term.green)

                    Text("visualizer").font(Term.small).foregroundStyle(Term.dim)
                    Toggle(isOn: $spectrumInst.echtAan) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("echt spectrum").font(Term.small).foregroundStyle(.white)
                            Text("meet de stream apart; uit = nep-puls, bespaart data")
                                .font(Term.tiny).foregroundStyle(Term.faint)
                        }
                    }
                    .tint(Term.green)

                    Text("jellyfin").font(Term.small).foregroundStyle(Term.dim)
                    veld(titel: "serveradres", tekst: $server)
                    veld(titel: "access-token", tekst: $token)
                    veld(titel: "api-sleutel (x-emby-token)", tekst: $apiKey)
                    MechKey(titel: bezig ? "bezig…" : "bewaren en verversen", gevuld: true) { bewaar() }
                    if bezig {
                        HStack(spacing: 10) {
                            ProgressView().tint(Term.green)
                            Text("opslaan en jellyfin verversen…").font(Term.small).foregroundStyle(Term.dim)
                        }
                    }
                    MechKey(titel: "token wissen") {
                        JellyfinSettings.clear()
                        token = ""
                        apiKey = ""
                        fout = nil
                        gelukt = "token en api-sleutel gewist op dit toestel"
                        Task { _ = await onSaved() }
                    }
                    if let fout {
                        Text(fout).font(Term.small).foregroundStyle(Term.amber)
                    }
                    if let gelukt {
                        Text("✓ \(gelukt)").font(Term.small).foregroundStyle(Term.green)
                    }
                    Text("het token blijft alleen op dit toestel").font(Term.tiny).foregroundStyle(Term.faint)
                    Text(appVersieRegel()).font(Term.tiny).foregroundStyle(Term.faint)
                    Spacer(minLength: 40)
                }
                .padding(22)
            }
            .navigationTitle("instellingen")
            .background(Term.bg)
        }
    }

    private func veld(titel: String, tekst: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titel).font(Term.small).foregroundStyle(Term.dim)
            TextField("", text: tekst)
                .font(.system(size: 16, design: .monospaced))
                .foregroundStyle(.white)
                .padding(12)
                .background(Term.panel)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Term.faint, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }

    private func bewaar() {
        gelukt = nil
        var s = JellyfinSettings.load()
        s.serverURL = server.trimmingCharacters(in: .whitespacesAndNewlines)
        s.accessToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        s.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.serverURL.isEmpty else {
            fout = "mislukt: vul een serveradres in"
            return
        }
        // Eerst opslaan, dan pas verversen: de laadstatus blijft zichtbaar
        // tot jellyfin antwoordt; de melding toont het echte resultaat.
        s.save()
        // Controleer dat de waarden echt zijn opgeslagen.
        let terug = JellyfinSettings.load()
        guard terug.serverURL == s.serverURL,
              terug.accessToken == s.accessToken,
              terug.apiKey == s.apiKey else {
            fout = "mislukt: opslaan op dit toestel is niet gelukt"
            return
        }
        fout = nil
        bezig = true
        Task {
            let melding = await onSaved()
            bezig = false
            if melding.hasPrefix("mislukt") {
                fout = melding
            } else {
                gelukt = melding
            }
        }
    }
}


// ── AirPlay: systeemknop (AVRoutePickerView) in SwiftUI ─────────────────────

struct AirPlayKnop: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = UIColor(Term.dim)
        picker.activeTintColor = UIColor(Term.green)
        picker.accessibilityLabel = "AirPlay"
        return picker
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}


// ── Wekker-radio (iOS): station kiezen + tijd, lokale notificatie als vangnet ──
struct WekkerSectie: View {
    @ObservedObject var player: PlayerEngine
    @State private var gekozen: Track?
    @State private var tijd = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var melding: String?
    @State private var bezig = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                DatePicker("", selection: $tijd, displayedComponents: [.hourAndMinute])
                    .labelsHidden()
                Button {
                    zetWekker()
                } label: {
                    Text(bezig ? "bezig…" : "zet wekker").font(Term.small).foregroundStyle(Term.green)
                }
                .disabled(gekozen == nil || bezig)
                if player.wekkerTijd != nil {
                    Button("wekker uit") { annuleer() }
                }
            }
            if let gekozen {
                Text("station: \(gekozen.title)").font(Term.tiny).foregroundStyle(Term.faint)
            } else {
                Text("kies eerst een station hierboven of in de radio-tab").font(Term.tiny).foregroundStyle(Term.faint)
            }
            if let melding {
                Text(melding).font(Term.tiny).foregroundStyle(Term.dim)
            }
            if let wt = player.wekkerTijd {
                Text("wekker aan: \(wt.formatted(date: .omitted, time: .shortened))")
                    .font(Term.tiny).foregroundStyle(Term.green)
            }
        }
        .onAppear {
            // Laatst gespeelde radio-track als standaardkeuze.
            gekozen = player.currentTrack
        }
    }

    private func zetWekker() {
        guard let track = gekozen else { return }
        bezig = true
        melding = nil
        Task {
            let toegestaan = await WekkerMelding.vraagToestemming()
            var datum = tijd
            if datum <= Date() {
                datum = Calendar.current.date(byAdding: .day, value: 1, to: datum) ?? datum
            }
            player.zetWekker(op: datum, track: track)
            if toegestaan {
                WekkerMelding.plan(tijd: datum, station: track.title)
                melding = "wekker gezet voor \(track.title)"
            } else {
                melding = "wekker gezet (geen notificatie-toestemming; stuurt af als de app open/leeft)"
            }
            bezig = false
        }
    }

    private func annuleer() {
        player.annuleerWekker()
        WekkerMelding.annuleer()
        melding = "wekker uit"
    }
}
