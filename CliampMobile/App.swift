import SwiftUI
import UIKit

// CliampMobile — iPhone/iPad-client in de Kleeamp-stijl:
// haarlijnen i.p.v. kaarten, lowercase-copy, mechanische knoppen (MechKey),
// brick meter als visualizer. Gedeelde logica: Shared/ (Providers, Models,
// PlayerEngine, TerminalTheme).

@main
struct CliampMobileApp: App {
    var body: some Scene {
        WindowGroup {
            MobileRootView()
        }
    }
}

struct MobileRootView: View {
    @StateObject private var player = PlayerEngine.shared
    @StateObject private var thema = ThemeStore.shared
    @State private var tab = 0
    @State private var radioTracks: [Track] = Providers.defaultStations.map { $0.track }
    @State private var browserTracks: [Track] = []
    @State private var localTracks: [Track] = []
    @State private var jellyTracks: [Track] = []
    @State private var jellyError: String?
    @State private var jellyLaden = false
    @State private var miniZichtbaar = true
    // Is de zwevende mini-speler nu zichtbaar? De lijsten gebruiken dit
    // om onderaan ruimte vrij te houden (zie lijst-inset).
    private var miniToont: Bool { player.currentTrack != nil && tab != 5 && miniZichtbaar }

    var body: some View {
        TabView(selection: $tab) {
            MobileRadioBrowserView(miniZichtbaar: miniToont, player: player, tracks: $browserTracks)
                .tabItem { Label("radio browser", systemImage: "magnifyingglass") }
                .tag(0)
            MobileTrackListView(title: "radio", prompt: "10 stations · live",
                                tracks: radioTracks, miniZichtbaar: miniToont,
                                toonFavorieten: true, player: player)
                .tabItem { Label("radio", systemImage: "dot.radiowaves.left.and.right") }
                .tag(1)
            MobileTrackListView(title: "jellyfin", prompt: "je muziekserver",
                                tracks: jellyTracks, laden: jellyLaden,
                                foutmelding: jellyError, miniZichtbaar: miniToont, player: player)
                .tabItem { Label("jellyfin", systemImage: "play.rectangle.on.rectangle") }
                .tag(2)
            MobileTrackListView(title: "lokaal", prompt: "bestanden in de app-map",
                                tracks: localTracks, miniZichtbaar: miniToont, player: player)
                .tabItem { Label("lokaal", systemImage: "folder") }
                .tag(3)
            MobileSettingsView(tab: $tab, onSaved: { await refreshJellyfin() })
                .tabItem { Label("instellingen", systemImage: "gearshape") }
                .tag(4)
        }
        .tint(Term.green)
        .environmentObject(thema)
        .overlay(alignment: .bottom) {
            if miniToont {
                miniPlayer()
                    // Direct boven de tabbalk, met alleen een kleine
                    // marge. Was 98: dat liet een zichtbaar zwart gat
                    // tussen mini-speler en tabbalk (screenshot-review
                    // 2026-12-13). De lijst-inset (76) blijft staan;
                    // die geeft alleen wat extra ademruimte onderaan.
                    .padding(.bottom, 72)
            }
        }
        .onAppear { refreshLocal(); Task { _ = await refreshJellyfin() } }
        .onReceive(NotificationCenter.default.publisher(for: .cliampOpenNowPlaying)) { _ in
            tab = 5
        }
        .onChange(of: player.currentTrack?.id) { _, _ in
            miniZichtbaar = true
        }
        .sheet(isPresented: Binding(
            get: { tab == 5 },
            set: { if !$0 { tab = 0 } }
        )) {
            MobileNowPlayingView(player: player) { tab = 0 }
        }
    }

    private func miniPlayer() -> some View {
        Button { tab = 5 } label: {
            HStack(spacing: 12) {
                if let t = player.currentTrack {
                    TrackThumb(track: t).frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.source == .radio && player.nuSpeelt != nil ? player.nuSpeelt! : t.title)
                            .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                        Text(t.artist).font(Term.tiny).foregroundStyle(Term.dim).lineLimit(1)
                    }
                    Spacer()
                    if let rest = player.sleepRemaining {
                        HStack(spacing: 4) {
                            Image(systemName: "moon").font(.system(size: 12))
                            Text(termTime(rest)).font(Term.tiny)
                        }
                        .foregroundStyle(Term.green)
                    }
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        player.togglePlayPause()
                    } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 20)).foregroundStyle(Term.green)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(player.isPlaying ? "pauzeer" : "speel af")
                    Button { player.stop(); miniZichtbaar = false } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(Term.dim)
                            .padding(6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("stop en sluit mini-speler")
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Term.panel)
            .overlay(Rectangle().fill(Term.faint).frame(height: 1), alignment: .top)
        }
        .buttonStyle(.plain)
    }

    private func refreshLocal() { localTracks = Providers.localTracks() }

    private func refreshJellyfin() async -> String {
        let s = JellyfinSettings.load()
        jellyError = nil
        jellyLaden = true
        do {
            let tracks = try await Providers.jellyfinTracks(settings: s)
            jellyTracks = tracks
            jellyLaden = false
            return tracks.isEmpty
                ? "opgeslagen, maar jellyfin gaf geen nummers terug"
                : "gelukt: \(tracks.count) nummers geladen"
        } catch {
            jellyLaden = false
            jellyError = "jellyfin: \(error.localizedDescription)"
            jellyTracks = []
            return "mislukt: \(error.localizedDescription)"
        }
    }
}

// ── Gedeelde mobiele bouwstenen (Kleeamp-stijl) ───────────────────────────────

/// Mechanische toets: drukt letterlijk in (3pt) met veer-terugslag.
struct MechKey: View {
    @ObservedObject private var thema = ThemeStore.shared
    var titel: String
    var gevuld: Bool = false
    var label: String? = nil
    var actie: () -> Void
    @State private var ingedrukt = false

    var body: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            actie()
        }) {
            Text(titel)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(gevuld ? .black : Term.green)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(gevuld ? Term.green : Term.panel)
                .overlay(RoundedRectangle(cornerRadius: 11)
                    .stroke(Term.faint, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 11))
                .offset(y: ingedrukt ? 3 : 0)
                .animation(.spring(response: 0.18, dampingFraction: 0.6), value: ingedrukt)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label ?? titel)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in ingedrukt = true }
                .onEnded { _ in ingedrukt = false }
        )
    }
}

/// Brick meter: gestapelde blokjes met piekmarkering (zoals Kleeamp).
struct BrickMeterView: View {
    @ObservedObject private var thema = ThemeStore.shared
    @ObservedObject private var spectrum = SpectrumAnalyzer.shared
    var level: Float
    var columns: Int = 24
    @State private var pieken: [Double] = []
    // Random-walk per kolom, gedreven door het live audioniveau.
    @State private var stappen: [Double] = []

    var body: some View {
        GeometryReader { geo in
            let beschikbareHoogte = geo.size.height
            let rijen = 10
            let gap: CGFloat = 3
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(0..<columns, id: \.self) { i in
                    // Echte FFT-band voor deze kolom (laag links, hoog rechts).
                    let bandIndex = min(SpectrumAnalyzer.bandAantal - 1,
                                        i * SpectrumAnalyzer.bandAantal / max(columns, 1))
                    let band = level > 0 ? Double(spectrum.banden[bandIndex]) : 0
                    let lit = Int((band * Double(rijen)).rounded())
                    let piekRij = pieken.count > i ? pieken[i] : 0
                    VStack(spacing: gap) {
                        ForEach(0..<rijen, id: \.self) { rij in
                            let vanBoven = rijen - 1 - rij
                            let aan = vanBoven < lit
                            let isPiek = Double(vanBoven) == piekRij.rounded()
                            RoundedRectangle(cornerRadius: 1)
                                .fill(isPiek && !aan ? Term.amber : (aan ? Term.green : Term.faint.opacity(0.35)))
                                .frame(maxWidth: .infinity)
                                .frame(height: max(3, (beschikbareHoogte - CGFloat(rijen - 1) * gap) / CGFloat(rijen)))
                        }
                    }
                }
            }
        }
        .onAppear {
            if pieken.count != columns { pieken = Array(repeating: 0, count: columns) }
            if stappen.count != columns { stappen = (0..<columns).map { _ in Double.random(in: 0.2...0.8) } }
        }
        .onChange(of: level) { _, nieuw in
            if pieken.count != columns { pieken = Array(repeating: 0, count: columns) }
            if stappen.count != columns { stappen = (0..<columns).map { _ in Double.random(in: 0.2...0.8) } }
            for i in 0..<columns {
                stappen[i] = min(0.95, max(0.08, stappen[i] + Double.random(in: -0.22...0.22) + (0.5 - stappen[i]) * 0.08))
                let doel = Double(nieuw) * 10 * (0.7 + 0.3 * cos(Double(i) / Double(max(columns - 1, 1)) * .pi)) * (0.45 + stappen[i])
                pieken[i] = max(doel, pieken[i] * 0.94)
            }
        }
    }
}

/// Geen echte art? Dan een gethemede tegel met de initialen van de titel
/// in monospace. Schaal mee met het vlak: in de lijst zijn dat 1-2 letters,
/// op Now Playing de volledige initialen plus een bron-symbool eronder.
struct ArtPlaceholder: View {
    var track: Track
    @ObservedObject private var thema = ThemeStore.shared

    private var initialen: String {
        let woorden = track.title
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        let gekozen = Array(woorden.prefix(2))
        let letters = gekozen.map { String($0.prefix(1)).uppercased() }
        return letters.isEmpty ? "♪" : letters.joined()
    }

    var body: some View {
        Group {
            if let data = track.embeddedArtwork, let ui = UIImage(data: data) {
                // Expliciet kader + clipped: scaledToFill alleen liet
                // brede stationlogo's buiten de tegel (en schermrand)
                // uitsteken in de lijst.
                GeometryReader { geo in
                    Image(uiImage: ui).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
            } else if let url = track.artworkURL {
                ArtworkImage(url: url, token: track.artworkToken, fallbackTitel: track.title)
            } else {
                tegel
            }
        }
    }

    private var tegel: some View {
        GeometryReader { geo in
            let groot = max(geo.size.width, geo.size.height)
            ZStack {
                Term.panel
                // Haarlijn-rand in accentkleur, zodat de tegel als cover oogt.
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Term.faint, lineWidth: 1)
                    .padding(1)
                if groot >= 120 {
                    VStack(spacing: 6) {
                        Text(initialen)
                            .font(.system(size: groot * 0.34, weight: .bold, design: .monospaced))
                            .foregroundStyle(Term.green)
                        Image(systemName: track.source.symbool)
                            .font(.system(size: groot * 0.07))
                            .foregroundStyle(Term.dim)
                    }
                } else {
                    Text(initialen)
                        .font(.system(size: groot * 0.42, weight: .bold, design: .monospaced))
                        .foregroundStyle(Term.green)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            }
        }
        .background(Term.panel)
    }
}
