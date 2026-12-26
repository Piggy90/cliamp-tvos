import SwiftUI
import UIKit

// ── Beginscherm in terminalstijl ─────────────────────────────────────────────
struct HomeTerminalView: View {
    @ObservedObject var player: PlayerEngine
    @Binding var tab: Int
    @FocusState private var focus: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 36) {
            HStack(alignment: .firstTextBaseline) {
                Text("cliamp@appletv:~$")
                    .font(.system(size: 30, design: .monospaced)).foregroundStyle(Term.dim)
                Text(" ./cliamp --tv")
                    .font(.system(size: 30, design: .monospaced)).foregroundStyle(Term.green)
                Spacer()
                Text("v0.1.22").font(Term.tiny).foregroundStyle(Term.faint)
            }
            Text("┌─ wat wil je horen? ──────────────────────────┐")
                .font(Term.small).foregroundStyle(Term.faint)

            HStack(spacing: 36) {
                menuCard(icon: "dot.radiowaves.left.and.right", title: "RADIO",
                         sub: "10 stations · live", focusedTag: 0, selectedTab: 0)
                menuCard(icon: "magnifyingglass", title: "RADIO BROWSER",
                         sub: "zoeken in ~68.000 stations", focusedTag: 5, selectedTab: 5)
                menuCard(icon: "music.note.list", title: "MUZIEK",
                         sub: "jellyfin + lokaal, per artiest/album", focusedTag: 2, selectedTab: 2)
                menuCard(icon: "gearshape", title: "INSTELLINGEN",
                         sub: "server + token voor Jellyfin", focusedTag: 4, selectedTab: 4)
            }

            nowPlayingStrip(player: player, tab: $tab)

            Text("▸ select = openen · NU SPEELT-strip = bediening · menu = terug · muziek speelt door op de achtergrond")
                .font(Term.tiny).foregroundStyle(Term.faint)
            Text("└──────────────────────────────────────────────┘")
                .font(Term.small).foregroundStyle(Term.faint)
            Spacer()
        }
        .padding(72)
        .background(Term.bg)
    }

    private func menuCard(icon: String, title: String, sub: String, focusedTag: Int, selectedTab: Int) -> some View {
        let focused = (focus == focusedTag)
        return Button {
            tab = selectedTab
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: icon).font(.system(size: 44)).foregroundStyle(Term.green)
                Text(title).font(.system(size: 34, weight: .bold, design: .monospaced)).foregroundStyle(Term.green)
                Text(sub).font(Term.small).foregroundStyle(Term.dim)
                Text(focused ? "▸ selecteer mij" : " ").font(Term.tiny).foregroundStyle(Term.amber)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .termPanel(focused: focused)
        }
        .buttonStyle(.plain)
        .focused($focus, equals: focusedTag)
    }
}

struct nowPlayingStrip: View {
    @ObservedObject var player: PlayerEngine
    @Binding var tab: Int
    @FocusState private var stripFocus: Bool

    var body: some View {
        Group {
            if let t = player.currentTrack {
                Button {
                    tab = 3
                } label: {
                    HStack(spacing: 24) {
                        TrackThumb(track: t)
                            .frame(width: 80, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        SpectrumView(level: player.isPlaying ? 1 : 0, bars: 18)
                            .frame(width: 340, height: 80)
                        Text(player.isPlaying ? "▶" : "❚❚").font(.system(size: 34, design: .monospaced)).foregroundStyle(Term.green)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(t.title).font(.system(size: 28, weight: .semibold, design: .monospaced)).foregroundStyle(.white)
                            Text("\(t.artist) · \(t.source.rawValue)").font(Term.small).foregroundStyle(Term.dim)
                        }
                        Spacer()
                        Text(stripFocus ? "▸ open bediening" : "\(termTime(player.progress)) / \(termTime(player.duration))")
                            .font(Term.small).foregroundStyle(stripFocus ? Term.amber : Term.dim)
                    }
                    .termPanel(focused: stripFocus)
                }
                .buttonStyle(.plain)
                .focused($stripFocus)
            } else {
                Text("$ niets speelt nog — kies hierboven een bron")
                    .font(Term.small).foregroundStyle(Term.faint)
            }
        }
    }
}

// ── Lijstscherm (radio / lokaal / jellyfin) ──────────────────────────────────
struct TrackListView: View {
    @ObservedObject var player: PlayerEngine
    @ObservedObject private var favorieten = FavoritesStore.shared
    @ObservedObject private var recent = RecentStore.shared
    @ObservedObject private var eigen = EigenStationsStore.shared
    @ObservedObject private var dodeStreams = DodeStreamsStore.shared
    @Binding var tab: Int
    var title: String
    var prompt: String
    @Binding var tracks: [Track]
    var isLive: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Text(title).font(.system(size: 36, weight: .bold, design: .monospaced)).foregroundStyle(Term.green)
                Spacer()
                Text(prompt).font(Term.small).foregroundStyle(Term.dim)
            }
            Text("menu = terug naar home").font(Term.tiny).foregroundStyle(Term.faint)
            if tracks.isEmpty {
                Text("$ (leeg) — nog geen nummers gevonden")
                    .font(Term.font).foregroundStyle(Term.faint)
                    .padding(.top, 40)
            } else {
                List {
                    if isLive && !eigen.tracks.isEmpty {
                        Section("eigen stations") {
                            ForEach(Array(eigen.tracks.enumerated()), id: \.element.id) { (i, track) in
                                rij(track: track, queue: eigen.tracks, index: i)
                            }
                        }
                    }
                    if isLive && !favorieten.tracks.isEmpty {
                        Section("favorieten") {
                            ForEach(Array(favorieten.tracks.enumerated()), id: \.element.id) { (i, track) in
                                rij(track: track, queue: favorieten.tracks, index: i)
                            }
                        }
                    }
                    if isLive && !recent.tracks.isEmpty {
                        Section("recent gespeeld") {
                            ForEach(Array(recent.tracks.enumerated()), id: \.element.id) { (i, track) in
                                rij(track: track, queue: recent.tracks, index: i)
                            }
                        }
                    }
                    ForEach(Array(tracks.enumerated()), id: \.element.id) { (i, track) in
                        Button {
                            player.play(queue: tracks, at: i)
                            NotificationCenter.default.post(name: .cliampOpenNowPlaying, object: nil)
                        } label: {
                            HStack(spacing: 20) {
                                Text(String(format: "%02d", i + 1)).font(Term.small).foregroundStyle(Term.faint)
                                TrackThumb(track: track)
                                    .frame(width: 64, height: 64)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                Text(track.title).font(Term.font).foregroundStyle(.white)
                                Text(dodeStreams.isDood(track) ? "✘ startte niet" : track.artist)
                                    .font(Term.small)
                                    .foregroundStyle(dodeStreams.isDood(track) ? Term.amber : Term.dim)
                                if favorieten.isFavorite(track) {
                                    Text("★").foregroundStyle(Term.amber)
                                }
                                Spacer()
                                if player.currentTrack?.id == track.id {
                                    Text(player.isPlaying ? "▶ speelt" : "❚❚ gepauzeerd")
                                        .font(Term.small).foregroundStyle(Term.amber)
                                } else if let d = track.duration {
                                    Text(termTime(d)).font(Term.small).foregroundStyle(Term.faint)
                                } else if isLive {
                                    Text("LIVE").font(Term.small).foregroundStyle(Term.faint)
                                }
                            }
                            .padding(.vertical, 8)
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
        .onExitCommand { tab = -1 }
    }

    @ViewBuilder
    private func rij(track: Track, queue: [Track], index: Int) -> some View {
        Button {
            player.play(queue: queue, at: index)
            NotificationCenter.default.post(name: .cliampOpenNowPlaying, object: nil)
        } label: {
            HStack(spacing: 20) {
                Text("★").font(Term.small).foregroundStyle(Term.amber)
                Text(track.title).font(Term.font).foregroundStyle(.white)
                Text(dodeStreams.isDood(track) ? "✘ startte niet" : track.artist)
                    .font(Term.small)
                    .foregroundStyle(dodeStreams.isDood(track) ? Term.amber : Term.dim)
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
}

// ── Hubscherm tvOS (fase 2): Jellyfin bladeren per artiest/album ─────────────
// Zelfde datalaag als iOS fase 1: lokaal groeperen uit de gepagineerde
// tracklijst, tracks per album via ParentId met lokale fallback.
// Focusbare rijen; Menu = terug naar home.
struct TvHubView: View {
    @ObservedObject var player: PlayerEngine
    @Binding var tab: Int
    @Binding var tracks: [Track]
    var foutmelding: String? = nil

    @State private var artiesten: [JellyfinArtiest] = []
    @State private var albumsVanArtiest: [String: [JellyfinAlbum]] = [:]
    @State private var niveau: Niveau = .artiesten
    @State private var gekozenArtiest: JellyfinArtiest?
    @State private var gekozenAlbum: JellyfinAlbum?
    @State private var tracksVanAlbum: [String: [Track]] = [:]
    @State private var ladenDetails = false

    private enum Niveau { case artiesten, albums, tracks }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Text("$ jellyfin").font(.system(size: 36, weight: .bold, design: .monospaced)).foregroundStyle(Term.green)
                Spacer()
                Text(breadcrumb).font(Term.small).foregroundStyle(Term.dim)
            }
            Text("menu = terug naar home").font(Term.tiny).foregroundStyle(Term.faint)
            inhoud
            Spacer()
        }
        .padding(64)
        .background(Term.bg)
        .onExitCommand { tab = -1 }
        .task(id: tracks.map(\.id).joined(separator: ",")) {
            artiesten = groepeerArtiesten(tracks)
        }
    }

    private var breadcrumb: String {
        switch niveau {
        case .artiesten: return "artiesten"
        case .albums: return gekozenArtiest?.naam ?? "artiesten"
        case .tracks: return gekozenAlbum?.naam ?? "tracks"
        }
    }

    @ViewBuilder
    private var inhoud: some View {
        if let foutmelding, tracks.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("kon jellyfin niet laden").font(Term.font).foregroundStyle(Term.amber)
                Text(foutmelding).font(Term.small).foregroundStyle(Term.dim)
                Text("open Instellingen om server en token in te vullen, dan hier opnieuw").font(Term.tiny).foregroundStyle(Term.faint)
            }
        } else if tracks.isEmpty {
            Text("$ (leeg) — nog geen nummers gevonden")
                .font(Term.font).foregroundStyle(Term.faint)
        } else {
            switch niveau {
            case .artiesten: artiestenLijst
            case .albums: albumsLijst
            case .tracks: tracksLijst
            }
        }
    }

    private var artiestenLijst: some View {
        List {
            Section {
                Button {
                    gekozenAlbum = nil
                    niveau = .tracks
                } label: {
                    rij(label: "alle nummers", onder: "\(tracks.count) tracks")
                }
                .buttonStyle(.plain)
                .listRowBackground(Term.panel)
                ForEach(artiesten) { artiest in
                    Button {
                        gekozenArtiest = artiest
                        niveau = .albums
                        Task { await laadAlbums(voor: artiest) }
                    } label: {
                        rij(label: artiest.naam, onder: ondertitel(artiest))
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Term.panel)
                }
            } header: {
                Text("artiesten").font(Term.small).foregroundStyle(Term.dim)
            }
        }
        .listStyle(.plain)
    }

    @ViewBuilder
    private var albumsLijst: some View {
        let albums = gekozenArtiest.flatMap { albumsVanArtiest[$0.id] } ?? []
        List {
            Section {
                ForEach(albums) { album in
                    Button {
                        gekozenAlbum = album
                        niveau = .tracks
                        Task { await laadTracks(album: album) }
                    } label: {
                        HStack(spacing: 20) {
                            TvAlbumTegel(album: album, tracks: tracks)
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(album.naam).font(Term.font).foregroundStyle(Term.green).lineLimit(1)
                                Text(album.aantalTracks.map { "\($0) nummers" } ?? (album.artiest ?? ""))
                                    .font(Term.small).foregroundStyle(Term.dim).lineLimit(1)
                            }
                            Spacer()
                            Text("▸").font(Term.small).foregroundStyle(Term.faint)
                        }
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Term.panel)
                }
                if albums.isEmpty && !ladenDetails {
                    Text("$ geen albums voor \(gekozenArtiest?.naam ?? "")")
                        .font(Term.small).foregroundStyle(Term.faint)
                        .listRowBackground(Term.panel)
                }
            } header: {
                Text(gekozenArtiest?.naam ?? "").font(Term.small).foregroundStyle(Term.dim)
            }
            Button {
                niveau = .artiesten
            } label: {
                Text("‹ artiesten").font(Term.small).foregroundStyle(Term.dim)
            }
            .buttonStyle(.plain)
            .listRowBackground(Term.panel)
        }
        .listStyle(.plain)
    }

    @ViewBuilder
    private var tracksLijst: some View {
        let album = gekozenAlbum
        let lijst = album.flatMap { tracksVanAlbum[$0.id] } ?? tracks.filter { $0.album == album?.naam }
        List {
            Section {
                ForEach(Array(lijst.enumerated()), id: \.element.id) { (i, track) in
                    Button {
                        player.play(queue: lijst, at: i)
                        NotificationCenter.default.post(name: .cliampOpenNowPlaying, object: nil)
                    } label: {
                        HStack(spacing: 20) {
                            Text(String(format: "%02d", i + 1)).font(Term.small).foregroundStyle(Term.faint)
                            TrackThumb(track: track)
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            Text(track.title).font(Term.font).foregroundStyle(.white).lineLimit(1)
                            Text(track.artist).font(Term.small).foregroundStyle(Term.dim).lineLimit(1)
                            Spacer()
                            if player.currentTrack?.id == track.id {
                                Text(player.isPlaying ? "▶ speelt" : "❚❚ gepauzeerd")
                                    .font(Term.small).foregroundStyle(Term.amber)
                            } else if let d = track.duration {
                                Text(termTime(d)).font(Term.small).foregroundStyle(Term.faint)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Term.panel)
                }
                if lijst.isEmpty {
                    Text("$ geen nummers in dit album")
                        .font(Term.small).foregroundStyle(Term.faint)
                        .listRowBackground(Term.panel)
                }
            } header: {
                Text(album?.naam ?? "alle nummers").font(Term.small).foregroundStyle(Term.dim)
            }
            Button {
                niveau = album != nil ? .albums : .artiesten
            } label: {
                Text(album != nil ? "‹ albums" : "‹ artiesten").font(Term.small).foregroundStyle(Term.dim)
            }
            .buttonStyle(.plain)
            .listRowBackground(Term.panel)
        }
        .listStyle(.plain)
    }

    private func rij(label: String, onder: String) -> some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(Term.font).foregroundStyle(Term.green).lineLimit(1)
                if !onder.isEmpty {
                    Text(onder).font(Term.small).foregroundStyle(Term.dim).lineLimit(1)
                }
            }
            Spacer()
            Text("▸").font(Term.small).foregroundStyle(Term.faint)
        }
        .padding(.vertical, 8)
    }

    private func ondertitel(_ artiest: JellyfinArtiest) -> String {
        var delen: [String] = []
        if let n = artiest.aantalAlbums { delen.append("\(n) albums") }
        if let n = artiest.aantalTracks { delen.append("\(n) nummers") }
        return delen.joined(separator: " · ")
    }

    // MARK: - Laden (spiegelt iOS HubJellyfinView)

    private func laadAlbums(voor artiest: JellyfinArtiest) async {
        guard albumsVanArtiest[artiest.id] == nil else { return }
        ladenDetails = true
        defer { ladenDetails = false }
        albumsVanArtiest[artiest.id] = groepeerAlbums(tracks, artiest: artiest.naam)
    }

    private func laadTracks(album: JellyfinAlbum) async {
        guard tracksVanAlbum[album.id] == nil else { return }
        ladenDetails = true
        defer { ladenDetails = false }
        if let vanServer = try? await Providers.jellyfinTracks(vanAlbum: album, settings: JellyfinSettings.load()),
           !vanServer.isEmpty {
            tracksVanAlbum[album.id] = vanServer
        } else {
            tracksVanAlbum[album.id] = tracks.filter { $0.album == album.naam }
        }
    }

    private func groepeerArtiesten(_ tracks: [Track]) -> [JellyfinArtiest] {
        var perSleutel: [String: (naam: String, albums: Set<String>, tracks: Int)] = [:]
        for track in tracks {
            let eerste = track.artist.split(separator: ",").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
            let naam = eerste.isEmpty ? "Onbekende artiest" : eerste
            let sleutel = naam.lowercased()
            var invoer = perSleutel[sleutel] ?? (naam: naam, albums: [], tracks: 0)
            if let album = track.album, !album.isEmpty { invoer.albums.insert(album) }
            invoer.tracks += 1
            invoer.naam = naam
            perSleutel[sleutel] = invoer
        }
        return perSleutel.values
            .map { JellyfinArtiest(id: $0.naam.lowercased(), naam: $0.naam,
                                   aantalAlbums: $0.albums.count, aantalTracks: $0.tracks) }
            .sorted { $0.naam.localizedCaseInsensitiveCompare($1.naam) == .orderedAscending }
    }

    private func groepeerAlbums(_ tracks: [Track], artiest: String?) -> [JellyfinAlbum] {
        let gefilterd = artiest.map { a in
            tracks.filter { $0.artist.lowercased().contains(a.lowercased()) }
        } ?? tracks
        struct Sleutel: Hashable { let albumId: String?; let naam: String }
        var perSleutel: [Sleutel: (artiest: String?, tracks: Int)] = [:]
        for track in gefilterd {
            guard let naam = track.album, !naam.isEmpty else { continue }
            let sleutel = Sleutel(albumId: track.albumId, naam: naam)
            var invoer = perSleutel[sleutel] ?? (artiest: track.artist, tracks: 0)
            invoer.tracks += 1
            perSleutel[sleutel] = invoer
        }
        return Array(perSleutel).map { sleutel, invoer in
            JellyfinAlbum(id: sleutel.albumId ?? sleutel.naam, naam: sleutel.naam,
                          artiest: invoer.artiest, aantalTracks: invoer.tracks)
        }.sorted { $0.naam.localizedCaseInsensitiveCompare($1.naam) == .orderedAscending }
    }
}

// Albumtegel tvOS: cover van de eerste track van het album, anders initiaal.
private struct TvAlbumTegel: View {
    var album: JellyfinAlbum
    var tracks: [Track]

    var body: some View {
        Group {
            if let eerste = tracks.first(where: { $0.album == album.naam }),
               let url = eerste.artworkURL {
                ArtworkImage(url: url, token: eerste.artworkToken)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(Term.panel)
                    Text(String(album.naam.prefix(1)).uppercased())
                        .font(Term.font).foregroundStyle(Term.green)
                }
            }
        }
    }
}

// ── Now-playing scherm: groot, rustig, terminal ─────────────────────────────
struct NowPlayingView: View {
    @ObservedObject var player: PlayerEngine
    @ObservedObject private var favorieten = FavoritesStore.shared
    @Binding var tab: Int
    @FocusState private var focus: Int?

    var body: some View {
        VStack(spacing: 40) {
            if let t = player.currentTrack {
                HStack(spacing: 48) {
                    artwork(t)
                    VStack(alignment: .leading, spacing: 16) {
                        Text("♫ NU SPEELT").font(Term.small).foregroundStyle(Term.amber)
                        Text(t.title).font(.system(size: 54, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                        Text(t.artist).font(.system(size: 34, design: .monospaced)).foregroundStyle(Term.dim)
                        Text("\(t.source.rawValue)\(t.album.map { " · " + $0 } ?? "")")
                            .font(Term.small).foregroundStyle(Term.faint)
                        Text(player.isPlaying ? "▶ aan het spelen…" : "❚❚ gepauzeerd")
                            .font(Term.font).foregroundStyle(Term.green)
                        if let nu = player.nuSpeelt, !nu.isEmpty {
                            Text("nu: \(nu)").font(Term.font).foregroundStyle(Term.green)
                        }
                        if let status = player.statusRegel {
                            Text("$ \(status)").font(Term.font).foregroundStyle(Term.amber)
                        }
                    }
                    Spacer()
                }
                SpectrumView(level: player.isPlaying ? 1 : 0, bars: 32)
                    .frame(height: 120)
                progressBar
                transportRow
                Text("▸ select = play/pauze · play/pauze-knop remote = speelt door · ◀▶ = vorige/volgende · ↺ = herhaal")
                    .font(Term.tiny).foregroundStyle(Term.faint)
            } else {
                Text("$ niets speelt\n\nKies eerst een nummer bij Radio, Lokaal of Jellyfin.")
                    .font(Term.font).foregroundStyle(Term.dim)
                    .multilineTextAlignment(.center)
            }
            Spacer()
        }
        .padding(72)
        .background(Term.bg)
        .onExitCommand { tab = -1 }
    }

    @ViewBuilder private func artwork(_ t: Track) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Term.panel)
                .frame(width: 320, height: 320)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Term.green, lineWidth: 2))
            if t.source == .radio, let cover = player.nuSpeeltCover {
                // Cover van het nummer dat nu speelt; tot die er is het logo.
                AsyncImage(url: cover) { beeld in
                    beeld.resizable().scaledToFill()
                } placeholder: {
                    if let logo = t.artworkURL {
                        ArtworkImage(url: logo, token: t.artworkToken)
                    } else {
                        Text("♫").font(.system(size: 110)).foregroundStyle(Term.green)
                    }
                }
                .frame(width: 320, height: 320)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            } else if let data = t.embeddedArtwork, let ui = UIImage(data: data) {
                Image(uiImage: ui).resizable().scaledToFill()
                    .frame(width: 320, height: 320)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            } else if let url = t.artworkURL {
                ArtworkImage(url: url, token: t.artworkToken)
                    .frame(width: 320, height: 320)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                Text("♫").font(.system(size: 110)).foregroundStyle(Term.green)
            }
        }
    }

    private var progressBar: some View {
        let frac = player.duration > 0 ? player.progress / player.duration : 0
        return VStack(spacing: 8) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4).fill(Term.faint).frame(height: 10)
                    RoundedRectangle(cornerRadius: 4).fill(Term.green)
                        .frame(width: geo.size.width * CGFloat(min(max(frac, 0), 1)), height: 10)
                }
            }
            .frame(height: 10)
            HStack {
                Text(termTime(player.progress))
                Spacer()
                Text(player.duration > 0 ? termTime(player.duration) : "∞ live")
            }
            .font(Term.small).foregroundStyle(Term.dim)
        }
    }

    private var transportRow: some View {
        HStack(spacing: 36) {
            transportButton(tag: 0, label: "|<<", hint: "vorige") { player.previous() }
            transportButton(tag: 1, label: player.isPlaying ? "❚❚" : "▶", hint: player.isPlaying ? "pauze" : "speel") { player.togglePlayPause() }
            transportButton(tag: 2, label: ">>|", hint: "volgende") { player.next() }
            transportButton(tag: 3, label: player.shuffleOn ? "⇄*" : "⇄", hint: "shuffle") { player.shuffleOn.toggle() }
            transportButton(tag: 4, label: repeatLabel, hint: "herhaal") { player.cycleRepeat() }
            if let t = player.currentTrack {
                transportButton(tag: 5,
                                label: favorieten.isFavorite(t) ? "★" : "☆",
                                hint: favorieten.isFavorite(t) ? "favoriet" : "maak favoriet") {
                    favorieten.toggle(t)
                }
            }
            transportButton(tag: 6,
                            label: player.sleepRemaining != nil ? "☾*" : "☾",
                            hint: player.sleepRemaining != nil ? "slaap uit" : "slaap 30m") {
                player.setSleepTimer(minutes: player.sleepRemaining != nil ? nil : 30)
            }
        }
    }

    private var repeatLabel: String {
        switch player.repeatMode { case .off: return "↺"; case .all: return "↺*"; case .one: return "↺¹" }
    }

    private func transportButton(tag: Int, label: String, hint: String, action: @escaping () -> Void) -> some View {
        let focused = (focus == tag)
        return Button(action: action) {
            VStack(spacing: 6) {
                Text(label).font(.system(size: 40, design: .monospaced)).foregroundStyle(focused ? .black : Term.green)
                Text(hint).font(Term.tiny).foregroundStyle(focused ? .black : Term.dim)
            }
            .frame(width: 150, height: 120)
            .background(focused ? Term.green : Term.panel)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Term.faint, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .focused($focus, equals: tag)
    }
}

// ── Instellingen: Jellyfin-server + token (opslag in UserDefaults) ───────────
struct JellyfinSettingsView: View {
    @Binding var tab: Int
    var onSaved: () -> Void
    @FocusState private var focus: Int?
    @StateObject private var thema = ThemeStore.shared
    @State private var server = JellyfinSettings.load().serverURL
    @State private var token = JellyfinSettings.load().accessToken
    @State private var apiKey = JellyfinSettings.load().apiKey
    @State private var melding: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 36) {
            HStack {
                Text("$ instellingen").font(.system(size: 36, weight: .bold, design: .monospaced)).foregroundStyle(Term.green)
                Spacer()
                Text("jellyfin · server + token").font(Term.small).foregroundStyle(Term.dim)
            }

            themakeuze

            veld(titel: "serveradres", tekst: $server, focusTag: 5,
                 hint: "bijv. http://192.168.1.100:8096 (adres van je eigen Jellyfin-server)")
            veld(titel: "access-token (Bearer)", tekst: $token, focusTag: 6,
                 hint: "uit Jellyfin: Dashboard, API-sleutels, of je login-token")
            veld(titel: "apiKey (X-Emby-Token)", tekst: $apiKey, focusTag: 7,
                 hint: "leeg laten als je een access-token gebruikt")

            HStack(spacing: 36) {
                actieknop(tag: 8, titel: "BEWAREN EN VERVERSEN") { bewaar() }
                actieknop(tag: 9, titel: "token wissen") { wis() }
            }

            if let melding {
                Text(melding).font(Term.small).foregroundStyle(Term.amber)
            }

            Text("select = bewerken/invoeren · menu = terug naar home · het token blijft alleen op deze Apple TV")
                .font(Term.tiny).foregroundStyle(Term.faint)
            Text(appVersieRegel()).font(Term.tiny).foregroundStyle(Term.faint)
            Spacer()
        }
        .padding(72)
        .background(Term.bg)
        .onExitCommand { tab = -1 }
    }

    private func veld(titel: String, tekst: Binding<String>, focusTag: Int, hint: String) -> some View {
        let actief = (focus == focusTag)
        return VStack(alignment: .leading, spacing: 10) {
            Text(titel).font(Term.small).foregroundStyle(Term.dim)
            TextField("", text: tekst)
                .font(Term.font)
                .foregroundStyle(.white)
                .focused($focus, equals: focusTag)
                .padding(18)
                .background(Term.panel)
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .stroke(actief ? Term.green : Term.faint, lineWidth: actief ? 3 : 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            Text(hint).font(Term.tiny).foregroundStyle(Term.faint)
        }
    }

    private func actieknop(tag: Int, titel: String, actie: @escaping () -> Void) -> some View {
        let actief = (focus == tag)
        return Button(action: actie) {
            Text(titel).font(Term.font)
                .foregroundStyle(actief ? .black : Term.green)
                .padding(.horizontal, 36).padding(.vertical, 20)
                .background(actief ? Term.green : Term.panel)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Term.faint, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .focused($focus, equals: tag)
    }

    private var themakeuze: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("thema (kleur) — wordt direct toegepast en bewaard").font(Term.small).foregroundStyle(Term.dim)
            HStack(spacing: 24) {
                ForEach(Array(AppTheme.allCases.enumerated()), id: \.offset) { idx, themaOptie in
                    Button {
                        thema.huidig = themaOptie
                        melding = "thema: \(themaOptie.naam)"
                    } label: {
                        let actief = (focus == idx)
                        let gekozen = (thema.huidig == themaOptie)
                        VStack(spacing: 10) {
                            HStack(spacing: 6) {
                                ForEach(themaOptie.voorbeeld.indices, id: \.self) { i in
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(themaOptie.voorbeeld[i])
                                        .frame(width: 22, height: 22)
                                }
                            }
                            Text(themaOptie.naam)
                                .font(Term.tiny)
                                .foregroundStyle(actief ? .black : (gekozen ? themaOptie.accent : Term.dim))
                        }
                        .padding(.horizontal, 22).padding(.vertical, 16)
                        .background(actief ? themaOptie.accent : Term.panel)
                        .overlay(RoundedRectangle(cornerRadius: 12)
                            .stroke(gekozen ? themaOptie.accent : Term.faint, lineWidth: gekozen ? 3 : 1))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .focused($focus, equals: idx)
                }
            }
            Text("huidig thema: \(thema.huidig.naam)").font(Term.tiny).foregroundStyle(Term.faint)
        }
    }

    private func bewaar() {
        var s = JellyfinSettings.load()
        s.serverURL = server.trimmingCharacters(in: .whitespacesAndNewlines)
        s.accessToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        s.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.serverURL.isEmpty else {
            melding = "! vul een serveradres in"
            return
        }
        s.save()
        melding = "bewaard — Jellyfin wordt ververst"
        onSaved()
    }

    private func wis() {
        JellyfinSettings.clear()
        server = JellyfinSettings().serverURL
        token = ""; apiKey = ""
        melding = "! opgeslagen server en token gewist"
        onSaved()
    }
}


// ── Artwork: lijstthumbnail en Now Playing-cover (URL of ingesloten data) ────
struct ArtworkImage: View {
    var url: URL
    var token: String?
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                // Expliciet kader + clipped, net als op iOS: anders
                // steken brede stationlogo's buiten de tegel uit.
                GeometryReader { geo in
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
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
    @ObservedObject private var spectrum = StreamSpectrum.shared
    @State private var fase: Double = 0
    @State private var pieken: [Double] = []

    var body: some View {
        GeometryReader { geo in
            VStack {
                Spacer()
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(0..<bars, id: \.self) { i in
                        // Echte FFT-band (laag links, hoog rechts); de oude
                        // profiel*golf-vorm was de nep-puls van vroeger.
                        let bandIndex = min(StreamSpectrum.bandAantal - 1,
                                            i * StreamSpectrum.bandAantal / max(bars, 1))
                        let band = Double(spectrum.banden[bandIndex])
                        let h = max(8.0, min(geo.size.height, band * geo.size.height))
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
        .onExitCommand { tab = -1 }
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
