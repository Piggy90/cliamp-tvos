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
    @StateObject private var player = PlayerEngine()
    @StateObject private var thema = ThemeStore.shared
    @State private var tab = 0
    @State private var radioTracks: [Track] = Providers.defaultStations.map { $0.track }
    @State private var browserTracks: [Track] = []
    @State private var localTracks: [Track] = []
    @State private var jellyTracks: [Track] = []
    @State private var jellyError: String?
    @State private var jellyLaden = false
    @State private var miniZichtbaar = true

    var body: some View {
        TabView(selection: $tab) {
            MobileRadioBrowserView(player: player, tracks: $browserTracks)
                .tabItem { Label("radio browser", systemImage: "magnifyingglass") }
                .tag(0)
            MobileTrackListView(title: "radio", prompt: "10 stations · live",
                                tracks: radioTracks, player: player)
                .tabItem { Label("radio", systemImage: "dot.radiowaves.left.and.right") }
                .tag(1)
            MobileTrackListView(title: "jellyfin", prompt: "je muziekserver",
                                tracks: jellyTracks, laden: jellyLaden,
                                foutmelding: jellyError, player: player)
                .tabItem { Label("jellyfin", systemImage: "play.rectangle.on.rectangle") }
                .tag(2)
            MobileTrackListView(title: "lokaal", prompt: "bestanden in de app-map",
                                tracks: localTracks, player: player)
                .tabItem { Label("lokaal", systemImage: "folder") }
                .tag(3)
            MobileSettingsView(tab: $tab, onSaved: { await refreshJellyfin() })
                .tabItem { Label("instellingen", systemImage: "gearshape") }
                .tag(4)
        }
        .tint(Term.green)
        .environmentObject(thema)
        .overlay(alignment: .bottom) {
            if player.currentTrack != nil && tab != 5 && miniZichtbaar {
                miniPlayer()
                    // Net boven de tabbalk: de balk dekt de mini-speler niet
                    // af en Jellyfin/Instellingen blijven bereikbaar.
                    .padding(.bottom, 98)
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
                        Text(t.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                        Text(t.artist).font(Term.tiny).foregroundStyle(Term.dim).lineLimit(1)
                    }
                    Spacer()
                    Button { player.togglePlayPause() } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 20)).foregroundStyle(Term.green)
                    }
                    .buttonStyle(.plain)
                    Button { miniZichtbaar = false } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(Term.dim)
                            .padding(6)
                    }
                    .buttonStyle(.plain)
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
    var actie: () -> Void
    @State private var ingedrukt = false

    var body: some View {
        Button(action: { actie() }) {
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
    var level: Float
    var columns: Int = 24
    @State private var pieken: [Double] = []

    var body: some View {
        GeometryReader { geo in
            let beschikbareHoogte = geo.size.height
            let rijen = 10
            let gap: CGFloat = 3
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(0..<columns, id: \.self) { i in
                    let profiel = 0.7 + 0.3 * cos(Double(i) / Double(max(columns - 1, 1)) * .pi)
                    let lit = Int((Double(level) * profiel * Double(rijen)).rounded())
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
        .onAppear { if pieken.count != columns { pieken = Array(repeating: 0, count: columns) } }
        .onChange(of: level) { _, nieuw in
            if pieken.count != columns { pieken = Array(repeating: 0, count: columns) }
            for i in 0..<columns {
                let doel = Double(nieuw) * 10 * (0.7 + 0.3 * cos(Double(i) / Double(max(columns - 1, 1)) * .pi))
                pieken[i] = max(doel, pieken[i] * 0.94)
            }
        }
    }
}

/// Placeholder-art: gestreept veld met mono-opschrift, nooit verzonnen covers.
struct ArtPlaceholder: View {
    var track: Track
    var body: some View {
        Group {
            if let data = track.embeddedArtwork, let ui = UIImage(data: data) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else if let url = track.artworkURL {
                ArtworkImage(url: url, token: track.artworkToken)
            } else {
                ZStack {
                    Rectangle().fill(Term.panel)
                    Text("[ geen art ]").font(Term.tiny).foregroundStyle(Term.faint)
                }
            }
        }
    }
}
