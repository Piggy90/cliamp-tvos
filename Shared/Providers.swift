import AVFoundation
import Foundation

// Bronnen: Radio (vaste lijst + eigen URL), Lokaal (bestanden in de app-map),
// Jellyfin (eigen server op het thuisnetwerk).
enum Providers {

    // MARK: - Radio
    // Brightline: de cliamp-Radiolijst van omarchy (Radio.toml, 5 dec 2026) eerst,
    // daarna bewezen werkende aanvullingen. Sky-NSK538H gaf 404; SKYRADIO werkt.
    // BBC6 en de oude lofi-URL gaven HTML i.p.v. audio en zijn vervangen door Nightride FM.
    static let defaultStations: [RadioStation] = [
        RadioStation(id: "radio10", name: "Radio 10", url: "https://playerservices.streamtheworld.com/api/livestream-redirect/RADIO10.mp3", genre: "Pop", logoURL: logo("radio10")),
        RadioStation(id: "qmusic", name: "Qmusic", url: "https://stream.qmusic.nl/qmusic/mp3", genre: "Pop", logoURL: logo("qmusic")),
        RadioStation(id: "veronica", name: "Radio Veronica", url: "https://playerservices.streamtheworld.com/api/livestream-redirect/VERONICA.mp3", genre: "Pop", logoURL: logo("veronica")),
        RadioStation(id: "radio2", name: "NPO Radio 2", url: "https://icecast.omroep.nl/radio2-bb-mp3", genre: "Pop", logoURL: logo("radio2")),
        RadioStation(id: "sublime", name: "Sublime", url: "https://playerservices.streamtheworld.com/api/livestream-redirect/SUBLIME.mp3", genre: "Jazz", logoURL: logo("sublime")),
        RadioStation(id: "sky", name: "Sky Radio", url: "https://playerservices.streamtheworld.com/api/livestream-redirect/SKYRADIO.mp3", genre: "Pop", logoURL: logo("sky")),
        RadioStation(id: "3fm", name: "NPO 3FM", url: "https://icecast.omroep.nl/3fm-sb-mp3", genre: "Pop", logoURL: logo("3fm")),
        RadioStation(id: "radio5", name: "NPO Radio 5", url: "https://icecast.omroep.nl/radio5-sb-mp3", genre: "Klassiek", logoURL: logo("radio5")),
        RadioStation(id: "classic-fm", name: "Classic FM", url: "https://media-ssl.musicradio.com/ClassicFM", genre: "Klassiek", logoURL: logo("classic-fm")),
        RadioStation(id: "nightride", name: "Nightride FM", url: "https://stream.nightride.fm/nightride.mp3", genre: "Chill", logoURL: logo("nightride")),
    ]

    // Stationslogo's staan plat in de app-bundel (XcodeGen vlakt mappen af),
    // dus zoeken zonder submap. Met een submap geeft Bundle.main overal nil terug.
    private static func logo(_ naam: String) -> URL? {
        Bundle.main.url(forResource: naam, withExtension: "png", subdirectory: nil)
    }

    // MARK: - Radio Browser (radio-browser.info, ~68k stations)
    // Publieke API zonder sleutel. We gebruiken een vaste mirror-host met een
    // eigen User-Agent; bij een fout proberen we de volgende mirror.
    struct RBStation: Decodable {
        let stationuuid: String
        let name: String
        let url_resolved: String
        let favicon: String?
        let tags: String?
        let country: String?
        let clickcount: Int?
        let lastcheckok: Int?
        let bitrate: Int?
        let codec: String?
    }

    enum RBMode { case search(String), tag(String), country(String), topClick, topVote }

    static func radioBrowser(mode: RBMode, limit: Int = 60, offset: Int = 0) async throws -> [Track] {
        let mirrors = ["https://de1.api.radio-browser.info", "https://de2.api.radio-browser.info"]
        var lastError: Error?
        for mirror in mirrors {
            do {
                let path: String
                switch mode {
                case .search(let q):
                    var c = URLComponents(string: mirror + "/json/stations/search")!
                    c.queryItems = [
                        URLQueryItem(name: "name", value: q),
                        URLQueryItem(name: "hidebroken", value: "true"),
                        URLQueryItem(name: "order", value: "clickcount"),
                        URLQueryItem(name: "reverse", value: "true"),
                        URLQueryItem(name: "limit", value: "\(limit)"),
                        URLQueryItem(name: "offset", value: "\(offset)"),
                    ]
                    path = c.url!.path + "?" + (c.percentEncodedQuery ?? "")
                case .tag(let tag):
                    path = "/json/stations/bytag/" + tag.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!
                        + "?hidebroken=true&order=clickcount&reverse=true&limit=\(limit)&offset=\(offset)"
                case .country(let land):
                    path = "/json/stations/bycountry/" + land.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!
                        + "?hidebroken=true&order=clickcount&reverse=true&limit=\(limit)&offset=\(offset)"
                case .topClick:
                    path = "/json/stations/topclick/\(limit)?hidebroken=true&offset=\(offset)"
                case .topVote:
                    path = "/json/stations/topvote/\(limit)?hidebroken=true&offset=\(offset)"
                }
                guard let url = URL(string: mirror + path) else { throw ProviderError.badServer }
                var req = URLRequest(url: url)
                req.setValue("CliampTV/0.1.19 (radio-browser-client)", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: req)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    throw ProviderError.http((response as? HTTPURLResponse)?.statusCode ?? -1)
                }
                let stations = try JSONDecoder().decode([RBStation].self, from: data)
                return stations.compactMap { s in
                    guard let u = URL(string: s.url_resolved), s.lastcheckok != 0 else { return nil }
                    let fav = (s.favicon ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    // Genre eerst, land daarna: zo blijft het genre leesbaar
                    // als de rij rechts afkapt.
                    let artiest = [(s.tags ?? "").components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces), s.country]
                        .compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
                    return Track(id: "rb-" + s.stationuuid, title: s.name,
                                 artist: artiest.isEmpty ? "Radio Browser" : artiest,
                                 album: nil, duration: nil, streamURL: u,
                                 artworkURL: fav.isEmpty ? nil : URL(string: fav),
                                 artworkToken: nil, source: .radio,
                                 streamInfo: StreamInfo(bitrateKbps: s.bitrate,
                                                        codec: s.codec?.lowercased(),
                                                        nuSpeelt: nil))
                }
            } catch {
                lastError = error
            }
        }
        throw lastError ?? ProviderError.badServer
    }

    // MARK: - Lokaal
    // Muziekbestanden die in de app-map staan (via Files op de Apple TV, of later via delen).
    static func localTracks() -> [Track] {
        let dir = documentsDirectory()
        let exts: Set<String> = ["mp3", "m4a", "aac", "flac", "wav", "alac", "ogg"]
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) else { return [] }
        return files
            .filter { exts.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedCompare($1.lastPathComponent) == .orderedAscending }
            .map { url in
                let meta = embeddedMetadata(of: url)
                return Track(id: "local-" + url.lastPathComponent,
                             title: meta.titel ?? url.deletingPathExtension().lastPathComponent,
                             artist: meta.artiest ?? "Lokaal bestand",
                             album: meta.album, duration: nil,
                             streamURL: url, artworkURL: nil, artworkToken: nil,
                             source: .lokaal, embeddedArtwork: meta.artwork)
            }
    }


    struct EmbeddedMeta { var titel: String?; var artiest: String?; var album: String?; var artwork: Data? }

    /// ID3/embedded metadata van een lokaal bestand (titel, artiest, album, cover).
    /// Leest asset.metadata direct uit; zonder laadstap blijft dit synchroon en eenvoudig.
    static func embeddedMetadata(of url: URL) -> EmbeddedMeta {
        let asset = AVURLAsset(url: url)
        var meta = EmbeddedMeta(titel: nil, artiest: nil, album: nil, artwork: nil)
        for item in asset.metadata {
            guard let value = item.value as? String else { continue }
            switch item.commonKey {
            case .commonKeyTitle: meta.titel = value
            case .commonKeyArtist: meta.artiest = value
            case .commonKeyAlbumName: meta.album = value
            default: break
            }
        }
        if let art = asset.metadata.first(where: { $0.commonKey == .commonKeyArtwork }) {
            meta.artwork = art.dataValue
        }
        return meta
    }

    static func documentsDirectory() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    // MARK: - Jellyfin
    static func jellyfinTracks(settings: JellyfinSettings, search: String = "") async throws -> [Track] {
        let base = settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let baseURL = URL(string: base) else { throw ProviderError.badServer }
        var comps = URLComponents(url: baseURL.appendingPathComponent("Items"), resolvingAgainstBaseURL: false)!
        var items: [URLQueryItem] = [
            URLQueryItem(name: "IncludeItemTypes", value: "Audio"),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "SortBy", value: "SortName"),
            URLQueryItem(name: "SortOrder", value: "Ascending"),
            URLQueryItem(name: "Fields", value: "PrimaryImageAspectRatio,CanDelete,MediaSources,Album"),
            URLQueryItem(name: "Limit", value: "200"),
        ]
        if !search.isEmpty { items.append(URLQueryItem(name: "SearchTerm", value: search)) }
        // StartIndex wordt per pagina gezet in de lus hieronder.
        comps.queryItems = items
        var req = URLRequest(url: comps.url!)
        let token = settings.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if !apiKey.isEmpty {
            req.setValue(apiKey, forHTTPHeaderField: "X-Emby-Token")
        }
        struct Resp: Decodable {
            let Items: [JellyfinItem]?
            let TotalRecordCount: Int?
        }
        // Paginering: Limit=200 per pagina, StartIndex ophogen tot
        // TotalRecordCount bereikt is (of een pagina leeg terugkomt).
        // Zonder dit kapte de lijst bij 200 tracks af (reviewpunt 1).
        var alleItems: [JellyfinItem] = []
        var startIndex = 0
        var totaal: Int? = nil
        while true {
            var paginaItems = items
            paginaItems.append(URLQueryItem(name: "StartIndex", value: "\(startIndex)"))
            comps.queryItems = paginaItems
            req.url = comps.url
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw ProviderError.http((response as? HTTPURLResponse)?.statusCode ?? -1)
            }
            let pagina = try JSONDecoder().decode(Resp.self, from: data)
            let deel = pagina.Items ?? []
            alleItems.append(contentsOf: deel)
            if totaal == nil { totaal = pagina.TotalRecordCount }
            startIndex += deel.count
            if deel.isEmpty { break }
            if let totaal, startIndex >= totaal { break }
            if deel.count < 200 { break }
        }
        let decoded = Resp(Items: alleItems, TotalRecordCount: totaal)
        // AVPlayer kan geen Authorization-header zetten, dus het token moet
        // in de URL zelf staan (api_key).
        // LET OP: /Audio/<id>/universal crasht op Jellyfin 12.x met
        // "Guid can't be empty" zodra de aanroep alleen een ApiKey heeft
        // (geen ingelogde user). /Items/<id>/Download werkt met alleen
        // api_key in de query en geeft ranges + origineel formaat terug.
        let urlToken = !token.isEmpty ? token : apiKey
        return (decoded.Items ?? []).map { item in
            var sc = URLComponents(url: baseURL.appendingPathComponent("Items")
                .appendingPathComponent(item.Id).appendingPathComponent("Download"),
                resolvingAgainstBaseURL: false)!
            if !urlToken.isEmpty {
                sc.queryItems = [URLQueryItem(name: "api_key", value: urlToken)]
            }
            let stream = sc.url ?? baseURL

            // Albumcover: eerst de albumafbeelding (AlbumId), anders de
            // track-cover (Primary op het item). Het token gaat mee in de URL,
            // zodat een gewone URLSession-load zonder headers volstaat.
            var artwork: URL? = nil
            func coverURL(itemId: String) -> URL? {
                var cc = URLComponents(url: baseURL.appendingPathComponent("Items")
                    .appendingPathComponent(itemId).appendingPathComponent("Images")
                    .appendingPathComponent("Primary"), resolvingAgainstBaseURL: false)!
                if !urlToken.isEmpty {
                    cc.queryItems = [URLQueryItem(name: "api_key", value: urlToken),
                                     URLQueryItem(name: "fillWidth", value: "400"),
                                     URLQueryItem(name: "fillHeight", value: "400")]
                }
                return cc.url
            }
            if let albumId = item.AlbumId {
                artwork = coverURL(itemId: albumId)
            }
            if artwork == nil, item.ImageTags?["Primary"] != nil {
                artwork = coverURL(itemId: item.Id)
            }
            return Track(id: "jellyfin-" + item.Id, title: item.Name,
                         artist: (item.Artists ?? []).joined(separator: ", "),
                         album: item.Album,
                         duration: item.RunTimeTicks.map { Double($0) / 10_000_000 },
                         streamURL: stream, artworkURL: artwork,
                         artworkToken: nil, albumId: item.AlbumId, source: .jellyfin)
        }
    }

    /// Artiesten uit de bibliotheek, lokaal gegroepeerd op de
    /// artiestenvelden van de tracks. De server-hiërarchie
    /// (/Artists + ArtistIds) gaf op Jellyfin 12.0.9 geen albums
    /// terug (proef 2026-12-15), dus groeperen we uit de
    /// gepagineerde tracklijst; casing-varianten (Linkin Park /
    /// LINKIN PARK) smelten samen op lowercase-sleutel.
    static func jellyfinArtiesten(settings: JellyfinSettings) async throws -> [JellyfinArtiest] {
        let tracks = try await jellyfinTracks(settings: settings)
        var perSleutel: [String: (naam: String, albums: Set<String>, tracks: Int)] = [:]
        for track in tracks {
            let naam = track.artist.trimmingCharacters(in: .whitespaces)
            let eerste = naam.isEmpty ? "Onbekende artiest" : naam
            let eersteNaam = eerste.split(separator: ",").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? eerste
            let sleutel = eersteNaam.lowercased()
            var invoer = perSleutel[sleutel] ?? (naam: eersteNaam, albums: [], tracks: 0)
            if let album = track.album, !album.isEmpty { invoer.albums.insert(album) }
            invoer.tracks += 1
            perSleutel[sleutel] = invoer
        }
        return perSleutel.values
            .map { JellyfinArtiest(id: $0.naam.lowercased(), naam: $0.naam,
                                   aantalAlbums: $0.albums.count, aantalTracks: $0.tracks) }
            .sorted { $0.naam.localizedCaseInsensitiveCompare($1.naam) == .orderedAscending }
    }

    /// Albums (gegroepeerd op AlbumId waar bekend, anders albumnaam)
    /// van alle tracks, of alleen van één artiest als `artiest` is gegeven.
    static func jellyfinAlbums(settings: JellyfinSettings, artiest: String? = nil) async throws -> [JellyfinAlbum] {
        let tracks = try await jellyfinTracks(settings: settings)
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
            JellyfinAlbum(id: sleutel.albumId ?? sleutel.naam,
                          naam: sleutel.naam, artiest: invoer.artiest,
                          aantalTracks: invoer.tracks)
        }.sorted { $0.naam.localizedCaseInsensitiveCompare($1.naam) == .orderedAscending }
    }

    /// Tracks van één album: server-side via ParentId=<AlbumId> als die
    /// bekend is (bewezen in de proef), anders lokaal filteren op
    /// albumnaam uit de gepagineerde lijst.
    static func jellyfinTracks(vanAlbum album: JellyfinAlbum, settings: JellyfinSettings) async throws -> [Track] {
        if album.id != album.naam {
            // id is een server-AlbumId: ParentId-query.
            let base = settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let baseURL = URL(string: base) else { throw ProviderError.badServer }
            var comps = URLComponents(url: baseURL.appendingPathComponent("Items"), resolvingAgainstBaseURL: false)!
            comps.queryItems = [
                URLQueryItem(name: "ParentId", value: album.id),
                URLQueryItem(name: "IncludeItemTypes", value: "Audio"),
                URLQueryItem(name: "Recursive", value: "true"),
                URLQueryItem(name: "SortBy", value: "ParentIndexNumber,IndexNumber"),
                URLQueryItem(name: "Limit", value: "200"),
            ]
            var req = URLRequest(url: comps.url!)
            let token = settings.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
            let apiKey = settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if !token.isEmpty { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            if !apiKey.isEmpty { req.setValue(apiKey, forHTTPHeaderField: "X-Emby-Token") }
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw ProviderError.http((response as? HTTPURLResponse)?.statusCode ?? -1)
            }
            struct Resp: Decodable { let Items: [JellyfinItem]? }
            let decoded = try JSONDecoder().decode(Resp.self, from: data)
            // Zelfde mapping als jellyfinTracks: stream via Download.
            let urlToken = !token.isEmpty ? token : apiKey
            let serverTracks = (decoded.Items ?? []).map { item -> Track in
                var sc = URLComponents(url: baseURL.appendingPathComponent("Items")
                    .appendingPathComponent(item.Id).appendingPathComponent("Download"),
                    resolvingAgainstBaseURL: false)!
                if !urlToken.isEmpty {
                    sc.queryItems = [URLQueryItem(name: "api_key", value: urlToken)]
                }
                func coverURL(itemId: String) -> URL? {
                    var cc = URLComponents(url: baseURL.appendingPathComponent("Items")
                        .appendingPathComponent(itemId).appendingPathComponent("Images")
                        .appendingPathComponent("Primary"), resolvingAgainstBaseURL: false)!
                    if !urlToken.isEmpty {
                        cc.queryItems = [URLQueryItem(name: "api_key", value: urlToken),
                                         URLQueryItem(name: "fillWidth", value: "400"),
                                         URLQueryItem(name: "fillHeight", value: "400")]
                    }
                    return cc.url
                }
                var artwork: URL? = nil
                if let albumId = item.AlbumId { artwork = coverURL(itemId: albumId) }
                if artwork == nil, item.ImageTags?["Primary"] != nil { artwork = coverURL(itemId: item.Id) }
                return Track(id: "jellyfin-" + item.Id, title: item.Name,
                             artist: (item.Artists ?? []).joined(separator: ", "),
                             album: item.Album,
                             duration: item.RunTimeTicks.map { Double($0) / 10_000_000 },
                             streamURL: sc.url ?? baseURL, artworkURL: artwork,
                             artworkToken: nil, albumId: item.AlbumId, source: .jellyfin)
            }
            if !serverTracks.isEmpty { return serverTracks }
        }
        let alle = try await jellyfinTracks(settings: settings)
        return alle.filter { ($0.album ?? "") == album.naam }
    }

    /// Songtekst van een Jellyfin-track, of nil als de server er geen heeft.
    /// Endpoint: GET /Audio/<id>/Lyrics (Jellyfin 10.9+).
    static func jellyfinLyrics(settings: JellyfinSettings, track: Track) async -> String? {
        guard track.source == .jellyfin, track.id.hasPrefix("jellyfin-") else { return nil }
        let itemId = String(track.id.dropFirst("jellyfin-".count))
        let base = settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let baseURL = URL(string: base) else { return nil }
        var comps = URLComponents(url: baseURL.appendingPathComponent("Audio")
            .appendingPathComponent(itemId).appendingPathComponent("Lyrics"),
            resolvingAgainstBaseURL: false)!
        let token = settings.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let urlToken = !token.isEmpty ? token : apiKey
        if !urlToken.isEmpty {
            comps.queryItems = [URLQueryItem(name: "api_key", value: urlToken)]
        }
        guard let url = comps.url,
              let (data, response) = try? await URLSession.shared.data(from: url),
              let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
        struct LyricsResp: Decodable {
            struct Line: Decodable { let Text: String? }
            let Lyrics: [Line]?
        }
        guard let decoded = try? JSONDecoder().decode(LyricsResp.self, from: data) else { return nil }
        let tekst = (decoded.Lyrics ?? []).compactMap { $0.Text }.joined(separator: "\n")
        return tekst.isEmpty ? nil : tekst
    }

 

    enum ProviderError: LocalizedError {
        case badServer
        case http(Int)
        var errorDescription: String? {
            switch self {
            case .badServer: return "Ongeldig serveradres."
            case .http(let c): return "Server gaf HTTP \(c) terug. Controleer adres en token."
            }
        }
    }
}
