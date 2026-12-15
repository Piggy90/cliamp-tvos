import SwiftUI

// Het terminal-gevoel van Cliamp, vertaald naar tvOS.
// Vijf paletten; Instellingen kiest er een en bewaart hem in UserDefaults.
enum AppTheme: String, CaseIterable, Identifiable {
    case terminalGroen = "terminal"
    case zachtGroen = "zacht"
    case amber = "amber"
    case blauw = "blauw"
    case paars = "paars"

    var id: String { rawValue }

    var naam: String {
        switch self {
        case .terminalGroen: return "Terminal groen"
        case .zachtGroen: return "Zacht groen (Linux)"
        case .amber: return "Amber"
        case .blauw: return "Blauw"
        case .paars: return "Paars"
        }
    }

    var accent: Color {
        switch self {
        case .terminalGroen: return Color(red: 0.20, green: 0.95, blue: 0.35)
        case .zachtGroen: return Color(red: 0.65, green: 0.75, blue: 0.50)
        case .amber: return Color(red: 1.00, green: 0.70, blue: 0.25)
        case .blauw: return Color(red: 0.40, green: 0.75, blue: 1.00)
        case .paars: return Color(red: 0.75, green: 0.55, blue: 1.00)
        }
    }

    var panel: Color {
        switch self {
        case .terminalGroen: return Color(red: 0.02, green: 0.05, blue: 0.02)
        case .zachtGroen: return Color(red: 0.10, green: 0.12, blue: 0.10)
        case .amber: return Color(red: 0.07, green: 0.04, blue: 0.01)
        case .blauw: return Color(red: 0.02, green: 0.05, blue: 0.09)
        case .paars: return Color(red: 0.06, green: 0.03, blue: 0.09)
        }
    }

    var dim: Color { accent.opacity(0.65) }
    var faint: Color { accent.opacity(0.38) }

    /// Accent voor waarschuwingen; blijft amber, behalve in het amber-thema zelf.
    var warn: Color {
        self == .amber ? Color(red: 1.0, green: 0.85, blue: 0.45) : Color(red: 1.0, green: 0.75, blue: 0.25)
    }

    /// Tweelingkleuren voor het gekleurde voorbeeldblok in Instellingen.
    var voorbeeld: [Color] {
        switch self {
        case .terminalGroen: return [accent, dim, faint]
        case .zachtGroen: return [accent, dim, faint]
        case .amber: return [accent, dim, faint]
        case .blauw: return [accent, dim, faint]
        case .paars: return [accent, dim, faint]
        }
    }
}

final class ThemeStore: ObservableObject {
    @Published var huidig: AppTheme {
        didSet { UserDefaults.standard.set(huidig.rawValue, forKey: Self.sleutel) }
    }

    private static let sleutel = "cliampTV.thema"

    init() {
        let opgeslagen = UserDefaults.standard.string(forKey: Self.sleutel)
        huidig = opgeslagen.flatMap(AppTheme.init(rawValue:)) ?? .zachtGroen
    }
}

enum Term {
    static let bg = Color.black
    static var green: Color { huidig.accent }
    static var dim: Color { huidig.dim }
    static var faint: Color { huidig.faint }
    static var amber: Color { huidig.warn }
    static var panel: Color { huidig.panel }

    static var huidig: AppTheme { ThemeStore.shared.huidig }

    // Fonts veranderen niet per thema.
    static let font = Font.system(size: 28, design: .monospaced)
    static let small = Font.system(size: 22, design: .monospaced)
    static let tiny = Font.system(size: 18, design: .monospaced)
}

extension ThemeStore {
    static let shared = ThemeStore()
}

extension View {
    func termPanel(focused: Bool = false) -> some View {
        self
            .padding(24)
            .background(Term.panel)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(focused ? Term.green : Term.faint, lineWidth: focused ? 3 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Versie- + buildregel zoals de geïnstalleerde bundle ze draagt
/// (CFBundleShortVersionString / CFBundleVersion uit project.yml).
func appVersieRegel() -> String {
    let info = Bundle.main.infoDictionary
    let versie = info?["CFBundleShortVersionString"] as? String ?? "?"
    let build = info?["CFBundleVersion"] as? String ?? "?"
    return "versie \(versie) (build \(build))"
}

func termTime(_ s: TimeInterval) -> String {
    guard s.isFinite, s >= 0 else { return "0:00" }
    let t = Int(s)
    return String(format: "%d:%02d", t / 60, t % 60)
}
