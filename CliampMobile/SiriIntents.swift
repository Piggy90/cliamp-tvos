import AppIntents
import Foundation

// Siri / App Intents: "Speel Radio 538 in Cliamp".
// Zoekt eerst in eigen stations en favorieten, daarna in Radio Browser.
// Vorm (afgedwongen door Xcode 27-compiler + metadata-processor):
// gewone AppIntent met openAppWhenRun; de station-parameter gaat als
// $station mee in de phrases, de enige vorm waarin de processor een
// vrije-tekstparameter accepteert (String is geen AppEntity/AppEnum).
struct SpeelStationIntent: AppIntent {
    static var title: LocalizedStringResource = "Speel station"
    static var description = IntentDescription("Speelt een radiostation af in Cliamp.")
    static var openAppWhenRun = true

    @Parameter(title: "Station")
    var station: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let q = station.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lokaal = EigenStationsStore.shared.tracks + FavoritesStore.shared.tracks
        var gevonden = lokaal.first { $0.title.lowercased().contains(q) }
        if gevonden == nil {
            let resultaten = (try? await Providers.radioBrowser(mode: .search(station), limit: 10)) ?? []
            gevonden = resultaten.first
        }
        guard let track = gevonden else {
            return .result(dialog: "Ik kon geen station vinden voor \(station).")
        }
        PlayerEngine.shared.play(queue: [track], at: 0)
        return .result(dialog: "Nu speelt \(track.title) in Cliamp.")
    }
}

struct PauzeerIntent: AppIntent {
    static var title: LocalizedStringResource = "Pauzeer Cliamp"
    static var description = IntentDescription("Pauzeert de muziek in Cliamp.")

    @MainActor
    func perform() async throws -> some IntentResult {
        PlayerEngine.shared.pause()
        return .result()
    }
}

struct CliampShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SpeelStationIntent(),
            phrases: [
                "Speel $station in \(.applicationName)",
                "Zet $station aan in \(.applicationName)",
            ],
            shortTitle: "Speel station",
            systemImageName: "dot.radiowaves.left.and.right"
        )
        AppShortcut(
            intent: PauzeerIntent(),
            phrases: ["Pauzeer \(.applicationName)"],
            shortTitle: "Pauzeer",
            systemImageName: "pause.fill"
        )
    }
}
