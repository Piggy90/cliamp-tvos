import SwiftUI

// Launchescherm voor CliampMobile (programmatisch i.p.v. storyboard:
// een handgeschreven storyboard crashte ibtool op de bouw-Mac).
struct LaunchScreenView: View {
    var body: some View {
        ZStack {
            Term.bg.ignoresSafeArea()
            VStack(spacing: 10) {
                Text("cliamp").font(.system(size: 34, weight: .bold, design: .monospaced))
                    .foregroundStyle(Term.green)
                Text("radio · jellyfin · lokaal").font(Term.small).foregroundStyle(Term.dim)
            }
        }
    }
}
