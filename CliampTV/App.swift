import SwiftUI

@main
struct CliampTVApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

// Eén scherm tegelijk; de tabbalk zit verstopt achter de menuknop.
// Home = terminalprompt, daarachter de drie bronnen en Now Playing.
struct RootView: View {
    @StateObject private var player = PlayerEngine()
    @StateObject private var thema = ThemeStore.shared
    @State private var tab: Int = -1 // -1 = homeprompt
    @State private var radioTracks: [Track] = Providers.defaultStations.map { $0.track }
    @State private var localTracks: [Track] = []
    @State private var jellyTracks: [Track] = []
    @State private var jellyError: String?

    var body: some View {
        ZStack {
            Term.bg.ignoresSafeArea()
            Group {
                switch tab {
                case 0:
                    TrackListView(player: player, tab: $tab, title: "$ radio", prompt: "selecteer station om te spelen",
                                  tracks: $radioTracks, isLive: true)
                case 1:
                    TrackListView(player: player, tab: $tab, title: "$ lokaal", prompt: "bestanden in de app-map",
                                  tracks: $localTracks)
                case 2:
                    TvHubView(player: player, tab: $tab, tracks: $jellyTracks, foutmelding: jellyError)
                case 6:
                    TrackListView(player: player, tab: $tab, title: "$ lokaal", prompt: "bestanden in de app-map",
                                  tracks: $localTracks)
                case 3:
                    NowPlayingView(player: player, tab: $tab)
                case 4:
                    JellyfinSettingsView(tab: $tab) { refreshJellyfin() }
                case 5:
                    RadioBrowserView(player: player, tab: $tab)
                default:
                    HomeTerminalView(player: player, tab: $tab)
                }
            }
        }
        .environmentObject(thema)
        .onAppear { refreshLocal(); refreshJellyfin() }
        .onReceive(NotificationCenter.default.publisher(for: .cliampOpenNowPlaying)) { _ in
            tab = 3
        }
        .onExitCommand {
            // Menuknop: altijd terug naar de prompt, ook als een kindscherm
            // de knop al heeft opgevangen. Thuis blijven is dan een no-op.
            tab = -1
        }
        // Siri Remote: klik op de touchring rechts/links = volgend/vorige via Now Playing-knoppen is genoeg voor v1.
    }

    private var jellyfinScreen: some View {
        VStack(alignment: .leading, spacing: 20) {
            TrackListView(player: player, tab: $tab, title: "$ jellyfin", prompt: "jellyfin-server",
                          tracks: $jellyTracks)
            if let err = jellyError {
                Text("! \(err) — open Instellingen (tab of knop hierboven) om server en token in te vullen.")
                    .font(Term.small).foregroundStyle(Term.amber)
            }
        }
    }

    private func refreshLocal() { localTracks = Providers.localTracks() }

    private func refreshJellyfin() {
        let s = JellyfinSettings.load()
        guard !s.accessToken.isEmpty || !s.apiKey.isEmpty else {
            // Zonder token: toon alsnog een nette melding in plaats van te crashen.
            jellyError = "nog geen token ingesteld"
            return
        }
        Task {
            do {
                jellyTracks = try await Providers.jellyfinTracks(settings: s)
                jellyError = nil
            } catch {
                jellyError = error.localizedDescription
            }
        }
    }
}

extension Notification.Name {
    static let cliampOpenNowPlaying = Notification.Name("cliampOpenNowPlaying")
}
