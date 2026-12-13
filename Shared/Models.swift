import Foundation

// Eén muzieknummer uit welke bron dan ook. `streamURL` is wat AVPlayer afspeelt:
// een http-stream (radio), een Jellyfin-audiostream, of een lokaal bestand.
struct Track: Identifiable, Hashable {
    let id: String
    var title: String
    var artist: String
    var album: String?
    var duration: TimeInterval?
    var streamURL: URL
    var artworkURL: URL?
    /// Alleen voor Jellyfin-covers: het token waarmee de afbeelding geladen wordt.
    /// Staat nooit in de URL zelf en wordt nooit gelogd.
    var artworkToken: String?
    var source: Source
    /// Alleen voor lokale bestanden: de cover die in het bestand zelf zit.
    var embeddedArtwork: Data? = nil
    /// Info uit de stream zelf (ICY): bitrate, codec en nu-speelt-titel.
    var streamInfo: StreamInfo? = nil

    enum Source: String {
        case radio = "Radio"
        case lokaal = "Lokaal"
        case jellyfin = "Jellyfin"

        var symbool: String {
            switch self {
            case .radio: return "dot.radiowaves.left.and.right"
            case .lokaal: return "folder"
            case .jellyfin: return "play.rectangle.on.rectangle"
            }
        }
    }
}

/// Streamgegevens die de radiozender zelf meestuurt (ICY).
struct StreamInfo: Hashable {
    var bitrateKbps: Int?
    var codec: String?
    var nuSpeelt: String?
}

struct RadioStation: Identifiable, Hashable {
    let id: String
    var name: String
    var url: String
    var genre: String?
    /// Stationslogo voor lijst en Now Playing (favicon bij de zender zelf).
    var logoURL: URL?

    var track: Track {
        Track(id: "radio-" + id, title: name, artist: genre ?? "Radio",
              album: nil, duration: nil, streamURL: URL(string: url)!,
              artworkURL: logoURL, artworkToken: nil, source: .radio)
    }
}

struct JellyfinItem: Decodable {
    enum CodingKeys: String, CodingKey { case Id, Name, ItemType = "Type", Artists, Album, AlbumId, RunTimeTicks, ImageTags }
    let Id: String
    let Name: String
    let ItemType: String?
    let Artists: [String]?
    let Album: String?
    let AlbumId: String?
    let RunTimeTicks: Int64?
    let ImageTags: [String: String]?
}

// Opslag van de Jellyfin-instellingen (server + token blijven lokaal op de Apple TV).
// Bewaard als JSON in UserDefaults; het token komt nooit uit de code of een log.
struct JellyfinSettings: Codable, Equatable {
    var serverURL: String = "http://localhost:8096"
    var apiKey: String = ""
    var userId: String = ""
    var accessToken: String = ""

    var hasToken: Bool {
        !accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static let key = "cliampTV.jellyfinSettings"

    static func load() -> JellyfinSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let s = try? JSONDecoder().decode(JellyfinSettings.self, from: data)
        else { return JellyfinSettings() }
        return s
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
