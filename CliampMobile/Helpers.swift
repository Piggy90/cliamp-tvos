import SwiftUI
import UIKit

// ── Artwork-cache: logo's één keer laden, daarna direct uit geheugen ───────
enum ArtworkCache {
    static let cache = NSCache<NSURL, UIImage>()
    static func prefetch(_ urls: [URL]) {
        for url in urls where cache.object(forKey: url as NSURL) == nil {
            Task.detached(priority: .utility) {
                if let (data, _) = try? await URLSession.shared.data(from: url),
                   let img = UIImage(data: data) {
                    cache.setObject(img, forKey: url as NSURL)
                }
            }
        }
    }
}

// ── Artwork: lijstthumbnail en Now Playing-cover (URL of ingesloten data) ────
struct ArtworkImage: View {
    @ObservedObject private var thema = ThemeStore.shared
    var url: URL
    var token: String?
    /// Titel voor de initiaal-tegel als de afbeelding niet laadt.
    var fallbackTitel: String = "?"
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                // Expliciet kader + clipped: scaledToFill alleen liet
                // brede stationlogo's buiten de tegel (en schermrand)
                // uitsteken in de lijst.
                GeometryReader { geo in
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
            } else {
                InitialTile(titel: fallbackTitel)
            }
        }
        .task(id: url) { await laad() }
    }

    private func laad() async {
        if let cached = ArtworkCache.cache.object(forKey: url as NSURL) {
            image = cached
            return
        }
        var req = URLRequest(url: url)
        if let token, !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue(token, forHTTPHeaderField: "X-Emby-Token")
        }
        if let (data, _) = try? await URLSession.shared.data(for: req),
           let img = UIImage(data: data) {
            ArtworkCache.cache.setObject(img, forKey: url as NSURL)
            await MainActor.run { image = img }
        }
    }
}

struct TrackThumb: View {
    @ObservedObject private var thema = ThemeStore.shared
    var track: Track

    var body: some View {
        Group {
            if let data = track.embeddedArtwork, let ui = UIImage(data: data) {
                GeometryReader { geo in
                    Image(uiImage: ui).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
            } else if let url = track.artworkURL {
                ArtworkImage(url: url, token: track.artworkToken, fallbackTitel: track.title)
            } else {
                InitialTile(titel: track.title)
            }
        }
    }
}

/// Gethemede initiaal-tegel voor als er geen art is of laden mislukt.
/// Zelfde stijl als ArtPlaceholder, zodat lijst en mini-speler één lijn hebben.
struct InitialTile: View {
    var titel: String
    @ObservedObject private var thema = ThemeStore.shared

    private var initialen: String {
        let woorden = titel
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        let letters = Array(woorden.prefix(2)).map { String($0.prefix(1)).uppercased() }
        return letters.isEmpty ? "♪" : letters.joined()
    }

    var body: some View {
        GeometryReader { geo in
            let groot = max(geo.size.width, geo.size.height)
            ZStack {
                Term.panel
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Term.faint, lineWidth: 1)
                    .padding(1)
                Text(initialen)
                    .font(.system(size: groot * 0.42, weight: .bold, design: .monospaced))
                    .foregroundStyle(Term.green)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
        .background(Term.panel)
    }
}


// ── Visualizer: spectrum-balken op het live audioniveau ──────────────────────
struct SpectrumView: View {
    var level: Float
    var bars: Int
    // Random-walk per balk: elke balk beweegt onafhankelijk, zodat het
    // beeld levendig oogt in plaats van een vaste trap. De walk wordt
    // gedreven door het live audioniveau uit PlayerEngine.
    @State private var stappen: [Double] = []
    @State private var pieken: [Double] = []

    var body: some View {
        GeometryReader { geo in
            VStack {
                Spacer()
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(0..<bars, id: \.self) { i in
                        let profiel = 0.65 + 0.35 * cos(Double(i) / Double(max(bars - 1, 1)) * .pi)
                        let stap = stappen.count > i ? stappen[i] : 0.5
                        let h = max(8.0, min(geo.size.height, Double(level) * geo.size.height * profiel * (0.35 + stap) * 1.6))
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
        .onAppear {
            if stappen.count != bars { stappen = (0..<bars).map { _ in Double.random(in: 0.2...0.8) } }
            if pieken.count != bars { pieken = Array(repeating: 0, count: bars) }
        }
        .onChange(of: level) { _, nieuw in
            if stappen.count != bars { stappen = (0..<bars).map { _ in Double.random(in: 0.2...0.8) } }
            if pieken.count != bars { pieken = Array(repeating: 0, count: bars) }
            for i in 0..<bars {
                // Random walk met terugval naar het midden.
                stappen[i] = min(0.95, max(0.08, stappen[i] + Double.random(in: -0.22...0.22) + (0.5 - stappen[i]) * 0.08))
                let doel = Double(nieuw) * 120 * (0.35 + stappen[i])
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
