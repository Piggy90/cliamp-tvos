import SwiftUI

// Het terminal-gevoel van Cliamp, vertaald naar tvOS:
// zwart scherm, monospace, groen accent, scanline-achtige regels, hoekige blokken.
enum Term {
    static let bg = Color.black
    static let panel = Color(red: 0.02, green: 0.05, blue: 0.02)
    static let green = Color(red: 0.20, green: 0.95, blue: 0.35)
    static let dim = Color(red: 0.45, green: 0.70, blue: 0.45)
    static let faint = Color(red: 0.25, green: 0.40, blue: 0.25)
    static let amber = Color(red: 1.0, green: 0.75, blue: 0.25)
    static let font = Font.system(size: 28, design: .monospaced)
    static let small = Font.system(size: 22, design: .monospaced)
    static let tiny = Font.system(size: 18, design: .monospaced)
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

func termTime(_ s: TimeInterval) -> String {
    guard s.isFinite, s >= 0 else { return "0:00" }
    let t = Int(s)
    return String(format: "%d:%02d", t / 60, t % 60)
}
