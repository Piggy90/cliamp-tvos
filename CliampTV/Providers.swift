import Foundation

// Bronnen: Radio (vaste lijst + eigen URL), Lokaal (bestanden in de app-map),
// Jellyfin (eigen server op het thuisnetwerk).
enum Providers {

    // MARK: - Radio
    static let defaultStations: [RadioStation] = [
        RadioStation(id: "sky", name: "Sky Radio", url: "https://playerservices.streamtheworld.com/api/livestream-redirect/NSK538H.mp3", genre: "Pop"),
        RadioStation(id: "radio2", name: "NPO Radio 2", url: "https://icecast.omroep.nl/radio2-sb-mp3", genre: "Pop"),
        RadioStation(id: "radio5", name: "NPO Radio 5", url: "https://icecast.omroep.nl/radio5-sb-mp3", genre: "Klassiek"),
        RadioStation(id: "3fm", name: "NPO 3FM", url: "https://icecast.omroep.nl/3fm-sb-mp3", genre: "Pop"),
        RadioStation(id: "classic-fm", name: "Classic FM", url: "https://media-ssl.musicradio.com/ClassicFM", genre: "Klassiek"),
        RadioStation(id: "bbc6", name: "BBC Radio 6 Music", url: "https://stream.live.vc.bbcmedia.co.uk/bbc_6music", genre: "Alternatief"),
        RadioStation(id: "lofi", name: "Lofi Girl Radio", url: "https://play.streamafrica.net/lofigirl", genre: "Lo-fi"),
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
        req.setValue("Bearer \(settings.accessToken)", forHTTPHeaderField: "Authorization")
        req.setValue(settings.apiKey, forHTTPHeaderField: "X-Emby-Token")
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
