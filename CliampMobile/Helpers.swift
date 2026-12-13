import SwiftUI
import UIKit

// ── Artwork: lijstthumbnail en Now Playing-cover (URL of ingesloten data) ────
struct ArtworkImage: View {
    @ObservedObject private var thema = ThemeStore.shared
    var url: URL
    var token: String?
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text("♫").font(.system(size: 44)).foregroundStyle(Term.green)
            }
        }
        .task { await laad() }
    }

    private func laad() async {
        var req = URLRequest(url: url)
        if let token, !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue(token, forHTTPHeaderField: "X-Emby-Token")
        }
        if let (data, _) = try? await URLSession.shared.data(for: req) {
            await MainActor.run { image = UIImage(data: data) }
        }
    }
}

struct TrackThumb: View {
    @ObservedObject private var thema = ThemeStore.shared
    var track: Track

    var body: some View {
        Group {
            if let data = track.embeddedArtwork, let ui = UIImage(data: data) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else if let url = track.artworkURL {
                ArtworkImage(url: url, token: track.artworkToken)
            } else {
                ZStack {
                    Term.panel
                    Image(systemName: track.source.symbool)
                        .font(.system(size: 28)).foregroundStyle(Term.dim)
                }
            }
        }
    }
}


// ── Visualizer: spectrum-balken op het live audioniveau ──────────────────────
struct SpectrumView: View {
    var level: Float
    var bars: Int
    @State private var fase: Double = 0
    @State private var pieken: [Double] = []

    var body: some View {
        GeometryReader { geo in
            VStack {
                Spacer()
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(0..<bars, id: \.self) { i in
                        let profiel = 0.65 + 0.35 * cos(Double(i) / Double(max(bars - 1, 1)) * .pi)
                        let golf = 0.55 + 0.45 * sin(fase + Double(i) * 0.85)
                        let h = max(8.0, min(geo.size.height, Double(level) * geo.size.height * profiel * golf * 2.2))
                        let piek = pieken.count > i ? pieken[i] : h
                        VStack(spacing: 3) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Term.amber)
                                .frame(maxWidth: .infinity)
                                .frame(height: 5)
                                .opacity(piek > 14 ? 1 : 0)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Term.green)
                                .frame(maxWidth: .infinity)
                                .frame(height: max(3, h - 8))
                        }
                        .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { if pieken.count != bars { pieken = Array(repeating: 0, count: bars) } }
        .onChange(of: level) { _, nieuw in
            fase += 0.8
            withAnimation(.easeOut(duration: 0.14)) { fase += 0.2 }
            // piekmarkeringen langzaam laten zakken, snel stijgen
            if pieken.count != bars { pieken = Array(repeating: 0, count: bars) }
            for i in 0..<bars {
                let doel = Double(nieuw) * 120 * (0.6 + 0.4 * sin(fase + Double(i) * 0.85))
                pieken[i] = max(doel, pieken[i] * 0.94)
            }
        }
    }
}


// ── Radio Browser: zoeken en bladeren in ~68.000 stations ────────────────────
struct RadioBrowserView: View {
    @ObservedObject var player: PlayerEngine
    @Binding var tab: Int
    @FocusState private var focus: Int?
    @State private var zoektekst = ""
    @State private var tracks: [Track] = []
    @State private var melding: String?
    @State private var laden = false
    @State private var offset = 0
    @State private var laatsteMode: Providers.RBMode = .topClick

    private let categorieen: [(naam: String, tag: String)] = [
        ("Pop", "pop"), ("Rock", "rock"), ("Jazz", "jazz"), ("Classical", "classical"),
        ("Dance", "dance"), ("Lofi", "lofi"), ("Chill", "chill"), ("80s", "80s"),
        ("Nederland", "country:Netherlands"), ("Duitsland", "country:Germany"),
        ("Frankrijk", "country:France"), ("Wereld", "country:United States"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("$ radio browser").font(.system(size: 36, weight: .bold, design: .monospaced)).foregroundStyle(Term.green)
                Spacer()
                Text("~68.000 stations · radio-browser.info").font(Term.small).foregroundStyle(Term.dim)
            }
            Text("menu = terug naar home").font(Term.tiny).foregroundStyle(Term.faint)

            // Zoekveld (tvOS-toetsenbord)
            TextField("zoek op naam, bijv. Radio 538 of BBC", text: $zoektekst)
                .font(Term.font).foregroundStyle(.white)
                .focused($focus, equals: 100)
                .padding(18).background(Term.panel)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(focus == 100 ? Term.green : Term.faint, lineWidth: focus == 100 ? 3 : 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .onSubmit { zoek() }

            // Categorieknoppen
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    knop(tag: 101, titel: "Meest gespeeld") { laad(mode: .topClick) }
                    knop(tag: 102, titel: "Hoogst gewaardeerd") { laad(mode: .topVote) }
                    ForEach(Array(categorieen.enumerated()), id: \.offset) { idx, cat in
                        knop(tag: 110 + idx, titel: cat.naam) {
                            if cat.tag.hasPrefix("country:") {
                                laad(mode: .country(String(cat.tag.dropFirst(8))))
                            } else {
                                laad(mode: .tag(cat.tag))
                            }
                        }
                    }
                }
            }

            if laden {
                Text("laden…").font(Term.small).foregroundStyle(Term.dim)
            } else if let melding {
                Text(melding).font(Term.small).foregroundStyle(Term.amber)
            }

            if tracks.isEmpty && !laden {
                Text("$ nog geen resultaten — typ een naam of kies een categorie hierboven")
                    .font(Term.font).foregroundStyle(Term.faint).padding(.top, 24)
            } else {
                List {
                    ForEach(Array(tracks.enumerated()), id: \.element.id) { (i, track) in
                        Button {
                            player.play(queue: tracks, at: i)
                            NotificationCenter.default.post(name: .cliampOpenNowPlaying, object: nil)
                        } label: {
                            HStack(spacing: 20) {
                                Text(String(format: "%02d", i + 1)).font(Term.small).foregroundStyle(Term.faint)
                                TrackThumb(track: track).frame(width: 64, height: 64)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.title).font(Term.font).foregroundStyle(.white)
                                    Text(track.artist).font(Term.tiny).foregroundStyle(Term.dim)
                                }
                                Spacer()
                                if player.currentTrack?.id == track.id {
                                    Text(player.isPlaying ? "▶ speelt" : "❚❚ gepauzeerd")
                                        .font(Term.small).foregroundStyle(Term.amber)
                                } else {
                                    Text("LIVE").font(Term.small).foregroundStyle(Term.faint)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Term.panel)
                    }
                    if !tracks.isEmpty {
                        Button { meer() } label: {
                            Text("meer laden (+60)").font(Term.small).foregroundStyle(Term.green)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Term.panel)
                    }
                }
                .listStyle(.plain)
            }
            Spacer()
        }
        .padding(64)
        .background(Term.bg)
        .task { if tracks.isEmpty { laad(mode: .topClick) } }
    }

    private func knop(tag: Int, titel: String, actie: @escaping () -> Void) -> some View {
        let actief = (focus == tag)
        return Button(action: actie) {
            Text(titel).font(Term.small)
                .foregroundStyle(actief ? .black : Term.green)
                .padding(.horizontal, 24).padding(.vertical, 14)
                .background(actief ? Term.green : Term.panel)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Term.faint, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .focused($focus, equals: tag)
    }

    private func zoek() {
        let q = zoektekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { melding = "typ eerst een zoekterm"; return }
        laad(mode: .search(q))
    }

    private func laad(mode: Providers.RBMode) {
        laatsteMode = mode
        offset = 0
        laden = true
        melding = nil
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
        offset += 60
        laden = true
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

// ── Mobiel: melding om de speler te openen (zelfde naam als op tv) ───────────
extension Notification.Name {
    static let cliampOpenNowPlaying = Notification.Name("cliampOpenNowPlaying")
}
