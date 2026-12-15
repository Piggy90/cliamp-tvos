import Foundation
import Combine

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
    /// Alleen Jellyfin: server-id van het album (voor bladeren per album).
    /// Leeg bij radio/lokaal; snapshots bewaren hem niet mee (herbouw bij spelen).
    var albumId: String? = nil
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

/// Artiest of album uit Jellyfin-bladeren: naam + server-id +
/// optioneel het aantal tracks. Bewust los van `Track`, zodat de
/// navigatie (artiest → album → tracks) geen streams hoeft te laden.
struct JellyfinArtiest: Identifiable, Hashable {
    let id: String
    var naam: String
    var aantalAlbums: Int? = nil
    var aantalTracks: Int? = nil
}

struct JellyfinAlbum: Identifiable, Hashable {
    let id: String
    var naam: String
    var artiest: String?
    var aantalTracks: Int? = nil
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

// ── Favorieten ───────────────────────────────────────────────────────────────
// Een favoriet is een snapshot van de track (zonder ingesloten artwork en
// zonder artwork-token: die blijven bewust buiten de opslag). Zo kan een
// favoriet uit Radio Browser ook afgespeeld worden als de zoeklijst
// inmiddels andere stations toont.
struct FavoriteTrack: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var artist: String
    var album: String?
    var duration: TimeInterval?
    var streamURL: String
    var artworkURL: String?
    var source: String

    init(track: Track) {
        id = track.id
        title = track.title
        artist = track.artist
        album = track.album
        duration = track.duration
        streamURL = track.streamURL.absoluteString
        artworkURL = track.artworkURL?.absoluteString
        source = track.source.rawValue
    }

    var track: Track? {
        guard let url = URL(string: streamURL) else { return nil }
        return Track(id: id, title: title, artist: artist, album: album,
                     duration: duration, streamURL: url,
                     artworkURL: artworkURL.flatMap { URL(string: $0) },
                     artworkToken: nil,
                     source: Track.Source(rawValue: source) ?? .radio)
    }
}

/// Favorieten-opslag in UserDefaults (JSON). Gedeeld door iOS en tvOS;
/// de UI zit voorlopig alleen op iOS (ster via swipe + Now Playing,
/// sectie bovenaan de radio-lijst).
@MainActor
final class FavoritesStore: ObservableObject {
    static let shared = FavoritesStore()

    @Published private(set) var favorites: [FavoriteTrack] = []

    private let key = "cliamp.favorites"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let lijst = try? JSONDecoder().decode([FavoriteTrack].self, from: data) {
            favorites = lijst
        }
    }

    var tracks: [Track] { favorites.compactMap { $0.track } }

    func isFavorite(_ track: Track) -> Bool {
        favorites.contains { $0.id == track.id }
    }

    func toggle(_ track: Track) {
        if isFavorite(track) {
            favorites.removeAll { $0.id == track.id }
        } else {
            favorites.append(FavoriteTrack(track: track))
        }
        if let data = try? JSONEncoder().encode(favorites) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}


/// Eigen station via stream-URL, door de gebruiker toegevoegd.
struct EigenStation: Codable, Identifiable, Hashable {
    var id: String
    var naam: String
    var url: String

    var track: Track? {
        guard let u = URL(string: url), u.scheme?.hasPrefix("http") == true else { return nil }
        return Track(id: "eigen-" + id, title: naam, artist: "eigen station",
                     album: nil, duration: nil, streamURL: u,
                     artworkURL: nil, artworkToken: nil, source: .radio)
    }
}

@MainActor
final class EigenStationsStore: ObservableObject {
    static let shared = EigenStationsStore()
    @Published private(set) var stations: [EigenStation] = []
    private let key = "cliamp.eigenStations"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let lijst = try? JSONDecoder().decode([EigenStation].self, from: data) {
            stations = lijst
        }
    }

    var tracks: [Track] { stations.compactMap { $0.track } }

    /// Voegt toe als naam en http(s)-URL kloppen; geeft fouttekst of nil.
    func voegToe(naam: String, url: String) -> String? {
        let n = naam.trimmingCharacters(in: .whitespaces)
        let u = url.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return "geef het station een naam" }
        guard let parsed = URL(string: u), parsed.scheme?.hasPrefix("http") == true,
              parsed.host != nil else { return "dat is geen geldige stream-URL (http/https)" }
        stations.append(EigenStation(id: UUID().uuidString, naam: n, url: u))
        bewaar()
        return nil
    }

    func verwijder(_ station: EigenStation) {
        stations.removeAll { $0.id == station.id }
        bewaar()
    }

    private func bewaar() {
        if let data = try? JSONEncoder().encode(stations) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}


/// Recent gespeeld: laatste 20 tracks, nieuwste eerst, zonder duplicaten.
@MainActor
final class RecentStore: ObservableObject {
    static let shared = RecentStore()
    @Published private(set) var recent: [FavoriteTrack] = []
    private let key = "cliamp.recent"
    private let maxAantal = 20

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let lijst = try? JSONDecoder().decode([FavoriteTrack].self, from: data) {
            recent = lijst
        }
    }

    var tracks: [Track] { recent.compactMap { $0.track } }

    func noteer(_ track: Track) {
        recent.removeAll { $0.id == track.id }
        recent.insert(FavoriteTrack(track: track), at: 0)
        if recent.count > maxAantal { recent = Array(recent.prefix(maxAantal)) }
        if let data = try? JSONEncoder().encode(recent) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

/// Stations die niet wilden starten, met tijdstip. Na 7 dagen vervalt
/// de markering vanzelf; opnieuw proberen mag altijd.
@MainActor
final class DodeStreamsStore: ObservableObject {
    static let shared = DodeStreamsStore()
    @Published private(set) var dood: [String: Date] = [:]
    private let key = "cliamp.dodeStreams"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let dict = try? JSONDecoder().decode([String: Date].self, from: data) {
            dood = dict.filter { Date().timeIntervalSince($0.value) < 7 * 24 * 3600 }
        }
    }

    func isDood(_ track: Track) -> Bool { dood[track.id] != nil }

    func markeer(_ track: Track) {
        dood[track.id] = Date()
        bewaar()
    }

    func wis(_ track: Track) {
        dood.removeValue(forKey: track.id)
        bewaar()
    }

    private func bewaar() {
        if let data = try? JSONEncoder().encode(dood) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}


/// Offline downloads van Jellyfin-tracks: bestand in Documents/Downloads,
/// afspelen gaat dan lokaal. Verwijderen kan altijd.
@MainActor
final class OfflineStore: ObservableObject {
    static let shared = OfflineStore()
    @Published private(set) var gedownload: Set<String> = []
    @Published private(set) var bezig: Set<String> = []

    private var map: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let d = docs.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    init() {
        let bestanden = (try? FileManager.default.contentsOfDirectory(atPath: map.path)) ?? []
        gedownload = Set(bestanden.map { ($0 as NSString).deletingPathExtension })
    }

    func lokaleURL(_ track: Track) -> URL? {
        guard gedownload.contains(track.id) else { return nil }
        let bestanden = (try? FileManager.default.contentsOfDirectory(atPath: map.path)) ?? []
        guard let naam = bestanden.first(where: { ($0 as NSString).deletingPathExtension == track.id })
        else { return nil }
        return map.appendingPathComponent(naam)
    }

    func download(_ track: Track) async {
        guard !gedownload.contains(track.id), !bezig.contains(track.id) else { return }
        bezig.insert(track.id)
        defer { bezig.remove(track.id) }
        guard let (tmp, response) = try? await URLSession.shared.download(from: track.streamURL),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode)
        else { return }
        let ext = response.suggestedFilename.map { ($0 as NSString).pathExtension } ?? "mp3"
        let doel = map.appendingPathComponent(track.id + "." + (ext.isEmpty ? "mp3" : ext))
        try? FileManager.default.removeItem(at: doel)
        if (try? FileManager.default.moveItem(at: tmp, to: doel)) != nil {
            gedownload.insert(track.id)
        }
    }

    func verwijder(_ track: Track) {
        if let url = lokaleURL(track) {
            try? FileManager.default.removeItem(at: url)
        }
        gedownload.remove(track.id)
    }
}
