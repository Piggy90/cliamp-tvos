import Foundation

// Bronnen: Radio (vaste lijst + eigen URL), Lokaal (bestanden in de app-map),
// Jellyfin (eigen server op het thuisnetwerk).
enum Providers {

    // MARK: - Radio
    // Brightline: de cliamp-Radiolijst van omarchy (Radio.toml, 5 dec 2026) eerst,
    // daarna bewezen werkende aanvullingen. Sky-NSK538H gaf 404; SKYRADIO werkt.
    // BBC6 en de oude lofi-URL gaven HTML i.p.v. audio en zijn vervangen door Nightride FM.
    static let defaultStations: [RadioStation] = [
        RadioStation(id: "radio10", name: "Radio 10", url: "https://playerservices.streamtheworld.com/api/livestream-redirect/RADIO10.mp3", genre: "Pop"),
        RadioStation(id: "qmusic", name: "Qmusic", url: "https://stream.qmusic.nl/qmusic/mp3", genre: "Pop"),
        RadioStation(id: "veronica", name: "Radio Veronica", url: "https://playerservices.streamtheworld.com/api/livestream-redirect/VERONICA.mp3", genre: "Pop"),
        RadioStation(id: "radio2", name: "NPO Radio 2", url: "https://icecast.omroep.nl/radio2-bb-mp3", genre: "Pop"),
        RadioStation(id: "sublime", name: "Sublime", url: "https://playerservices.streamtheworld.com/api/livestream-redirect/SUBLIME.mp3", genre: "Jazz"),
        RadioStation(id: "sky", name: "Sky Radio", url: "https://playerservices.streamtheworld.com/api/livestream-redirect/SKYRADIO.mp3", genre: "Pop"),
        RadioStation(id: "3fm", name: "NPO 3FM", url: "https://icecast.omroep.nl/3fm-sb-mp3", genre: "Pop"),
        RadioStation(id: "radio5", name: "NPO Radio 5", url: "https://icecast.omroep.nl/radio5-sb-mp3", genre: "Klassiek"),
        RadioStation(id: "classic-fm", name: "Classic FM", url: "https://media-ssl.musicradio.com/ClassicFM", genre: "Klassiek"),
        RadioStation(id: "nightride", name: "Nightride FM", url: "https://stream.nightride.fm/nightride.mp3", genre: "Chill"),
    ]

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
                Track(id: "local-" + url.lastPathComponent,
                      title: url.deletingPathExtension().lastPathComponent,
                      artist: "Lokaal bestand", album: nil, duration: nil,
                      streamURL: url, artworkURL: nil, source: .lokaal)
            }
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
            URLQueryItem(name: "Fields", value: "PrimaryImageAspectRatio,CanDelete,MediaSources"),
            URLQueryItem(name: "Limit", value: "200"),
        ]
        if !search.isEmpty { items.append(URLQueryItem(name: "SearchTerm", value: search)) }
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
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ProviderError.http((response as? HTTPURLResponse)?.statusCode ?? -1)
        }
        struct Resp: Decodable { let Items: [JellyfinItem]? }
        let decoded = try JSONDecoder().decode(Resp.self, from: data)
        return (decoded.Items ?? []).map { item in
            let stream = baseURL.appendingPathComponent("Audio").appendingPathComponent(item.Id).appendingPathComponent("universal")
            var artwork: URL? = nil
            if item.ImageTags?["Primary"] != nil {
                artwork = baseURL.appendingPathComponent("Items").appendingPathComponent(item.Id)
                    .appendingPathComponent("Images").appendingPathComponent("Primary")
            }
            return Track(id: "jellyfin-" + item.Id, title: item.Name,
                         artist: (item.Artists ?? []).joined(separator: ", "),
                         album: item.Album,
                         duration: item.RunTimeTicks.map { Double($0) / 10_000_000 },
                         streamURL: stream, artworkURL: artwork, source: .jellyfin)
        }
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
