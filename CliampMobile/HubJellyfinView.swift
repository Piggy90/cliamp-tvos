import SwiftUI

// Jellyfin-bladeren fase 1 (iOS): artiesten -> albums -> tracks,
// met "alle nummers" als platte lijst ernaast. De datalaag
// (Providers.jellyfinArtiesten/Albums/Tracks) groepeert lokaal
// uit de gepagineerde tracklijst; tracks van een album komen
// via ParentId van de server, met fallback op de platte lijst.
struct HubJellyfinView: View {
    var tracks: [Track]
    var laden: Bool = false
    var foutmelding: String? = nil
    var miniZichtbaar: Bool = false
    @ObservedObject var player: PlayerEngine
    @ObservedObject private var thema = ThemeStore.shared
    @ObservedObject private var favorieten = FavoritesStore.shared

    @State private var artiesten: [JellyfinArtiest] = []
    @State private var albumsVanArtiest: [String: [JellyfinAlbum]] = [:]
    @State private var albumsAlle: [JellyfinAlbum] = []
    @State private var tracksVanAlbum: [String: [Track]] = [:]
    @State private var ladenDetails = false
    @State private var toonSpeler = false
    @State private var zoektekst = ""

    private var artiestenZichtbaar: [JellyfinArtiest] {
        let q = zoektekst.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return artiesten }
        return artiesten.filter { $0.naam.lowercased().contains(q) }
    }

    private var heeftTracks: Bool { !tracks.isEmpty }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("$ jellyfin").font(.system(size: 26, weight: .bold, design: .monospaced)).foregroundStyle(Term.green)
                    Spacer()
                    Text("je muziekserver").font(Term.small).foregroundStyle(Term.dim)
                }
                .padding(.horizontal, 22)
                zoekveld
                inhoud
                    .safeAreaInset(edge: .bottom) {
                        Color.clear.frame(height: miniZichtbaar ? 76 : 12)
                    }
            }
            .background(Term.bg)
            .task(id: tracks.map(\.id).joined(separator: ",")) {
                await bouwHiërarchie()
            }
            .sheet(isPresented: $toonSpeler) {
                MobileNowPlayingView(player: player) { toonSpeler = false }
            }
        }
    }

    private var zoekveld: some View {
        HStack(spacing: 8) {
            Text("$ grep").font(Term.small).foregroundStyle(Term.green)
            TextField("zoek artiest", text: $zoektekst)
                .font(Term.small).foregroundStyle(.white)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !zoektekst.isEmpty {
                Button { zoektekst = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Term.dim)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(Term.panel)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Term.faint, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 22)
    }

    @ViewBuilder
    private var inhoud: some View {
        if laden {
            HStack(spacing: 10) {
                ProgressView().tint(Term.green)
                Text("laden…").font(Term.font).foregroundStyle(Term.dim)
            }
            .padding(.horizontal, 22).padding(.top, 40)
        } else if let foutmelding {
            VStack(alignment: .leading, spacing: 8) {
                Text("kon jellyfin niet laden").font(Term.font).foregroundStyle(Term.amber)
                Text(foutmelding).font(Term.small).foregroundStyle(Term.dim)
                Text("controleer in instellingen het serveradres en de sleutels, dan bewaren en verversen").font(Term.tiny).foregroundStyle(Term.faint)
            }
            .padding(.horizontal, 22).padding(.top, 40)
        } else if !heeftTracks {
            VStack(alignment: .leading, spacing: 6) {
                Text("$ ls jellyfin/").font(Term.font).foregroundStyle(Term.green)
                Text("0 nummers — controleer de server in instellingen").font(Term.small).foregroundStyle(Term.faint)
            }
            .padding(.horizontal, 22).padding(.top, 40)
        } else {
            List {
                Section {
                    NavigationLink {
                        alleNummers
                    } label: {
                        rijTitel("alle nummers", ondertitel: "\(tracks.count) tracks")
                    }
                    .listRowBackground(Term.bg)
                    ForEach(artiestenZichtbaar) { artiest in
                        NavigationLink {
                            albumsScherm(voor: artiest)
                        } label: {
                            rijTitel(artiest.naam, ondertitel: ondertitel(artiest))
                        }
                        .listRowBackground(Term.bg)
                    }
                    if artiestenZichtbaar.isEmpty && !zoektekst.isEmpty {
                        Text("$ grep \"\(zoektekst)\" — 0 treffers")
                            .font(Term.small).foregroundStyle(Term.faint)
                            .listRowBackground(Term.bg)
                    }
                } header: {
                    Text("artiesten").font(Term.small).foregroundStyle(Term.dim)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .listRowSeparatorTint(Term.faint)
            .background(Term.bg)
        }
        Spacer(minLength: 0)
    }

    private func ondertitel(_ artiest: JellyfinArtiest) -> String {
        var delen: [String] = []
        if let n = artiest.aantalAlbums { delen.append("\(n) albums") }
        if let n = artiest.aantalTracks { delen.append("\(n) nummers") }
        return delen.joined(separator: " · ")
    }

    private func rijTitel(_ titel: String, ondertitel: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titel).font(Term.font).foregroundStyle(Term.green).lineLimit(1)
            if !ondertitel.isEmpty {
                Text(ondertitel).font(Term.small).foregroundStyle(Term.dim).lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var alleNummers: some View {
        MobileTrackListView(title: "jellyfin · alle nummers", prompt: "vlakke lijst",
                            tracks: tracks, miniZichtbaar: miniZichtbaar, player: player)
            .navigationTitle("alle nummers")
    }

    @ViewBuilder
    private func albumsScherm(voor artiest: JellyfinArtiest) -> some View {
        let albums = albumsVanArtiest[artiest.id] ?? []
        List {
            Section {
                ForEach(albums) { album in
                    NavigationLink {
                        tracksScherm(album: album)
                    } label: {
                        HStack(spacing: 12) {
                            AlbumTegel(album: album, tracks: tracks)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(album.naam).font(Term.font).foregroundStyle(Term.green).lineLimit(1)
                                Text(album.aantalTracks.map { "\($0) nummers" } ?? (album.artiest ?? ""))
                                    .font(Term.small).foregroundStyle(Term.dim).lineLimit(1)
                            }
                        }
                    }
                    .listRowBackground(Term.bg)
                }
                if albums.isEmpty && !ladenDetails {
                    Text("$ geen albums voor \(artiest.naam)")
                        .font(Term.small).foregroundStyle(Term.faint)
                        .listRowBackground(Term.bg)
                }
            } header: {
                Text(artiest.naam).font(Term.small).foregroundStyle(Term.dim)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .listRowSeparatorTint(Term.faint)
        .background(Term.bg)
        .task { await laadAlbums(voor: artiest) }
    }

    @ViewBuilder
    private func tracksScherm(album: JellyfinAlbum) -> some View {
        let lijst = tracksVanAlbum[album.id] ?? tracks.filter { $0.album == album.naam }
        MobileTrackListView(title: album.naam, prompt: album.artiest ?? "",
                            tracks: lijst, miniZichtbaar: miniZichtbaar, player: player)
            .task { await laadTracks(album: album) }
    }

    // MARK: - Laden

    private func bouwHiërarchie() async {
        artiesten = groepeerArtiesten(tracks)
        albumsAlle = groepeerAlbums(tracks, artiest: nil)
    }

    private func laadAlbums(voor artiest: JellyfinArtiest) async {
        guard albumsVanArtiest[artiest.id] == nil else { return }
        ladenDetails = true
        defer { ladenDetails = false }
        // Eerst lokaal uit de al geladen tracks; dat dekt de proefdata
        // volledig. De servervariant (jellyfinAlbums met artiestfilter)
        // doet dezelfde groepering op een verse lijst.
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

    // MARK: - Groeperen (spiegelt Providers, op de al geladen lijst)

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

// Albumtegel: cover van de eerste track van het album, anders initiaal.
private struct AlbumTegel: View {
    var album: JellyfinAlbum
    var tracks: [Track]

    var body: some View {
        Group {
            if let eerste = tracks.first(where: { $0.album == album.naam }),
               let url = eerste.artworkURL {
                AsyncImage(url: url) { img in
                    img.resizable().scaledToFill()
                } placeholder: {
                    tegel
                }
            } else {
                tegel
            }
        }
        .frame(width: 44, height: 44)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private var tegel: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(Term.panel)
            Text(String(album.naam.prefix(1)).uppercased())
                .font(Term.font).foregroundStyle(Term.green)
        }
    }
}
