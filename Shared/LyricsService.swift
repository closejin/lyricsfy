import Foundation

struct LyricLine: Codable, Hashable {
    let time: TimeInterval
    let text: String
}

struct Lyrics: Codable, Hashable {
    let lines: [LyricLine]
    /// false → plain lyrics with no timestamps.
    let isSynced: Bool
}

/// Lyrics come from LRCLIB (https://lrclib.net), a free, open database of synced lyrics.
enum LyricsService {
    private struct Record: Decodable {
        let duration: Double?
        let instrumental: Bool?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    static func lyrics(for track: NowPlaying) async throws -> Lyrics {
        if let cached = LyricsCache.load(trackID: track.trackID) { return cached }

        var record = try await fetchExact(track)
        if record == nil { record = try await fetchSearch(track) }

        let lyrics = record.map(makeLyrics) ?? Lyrics(lines: [], isSynced: false)
        LyricsCache.save(lyrics, trackID: track.trackID)
        return lyrics
    }

    private static func fetchExact(_ track: NowPlaying) async throws -> Record? {
        try await get("get", [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: track.artist),
            URLQueryItem(name: "album_name", value: track.album),
            URLQueryItem(name: "duration", value: String(Int((Double(track.durationMs) / 1000).rounded()))),
        ], as: Record.self)
    }

    private static func fetchSearch(_ track: NowPlaying) async throws -> Record? {
        let results = try await get("search", [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: track.artist),
        ], as: [Record].self) ?? []
        let duration = Double(track.durationMs) / 1000
        return results.first { $0.syncedLyrics != nil && abs(($0.duration ?? 0) - duration) < 5 }
            ?? results.first { $0.syncedLyrics != nil }
            ?? results.first
    }

    private static func makeLyrics(_ record: Record) -> Lyrics {
        if record.instrumental == true {
            return Lyrics(lines: [LyricLine(time: 0, text: "♪ Instrumental ♪")], isSynced: true)
        }
        if let synced = record.syncedLyrics {
            let lines = LRCParser.parse(synced)
            if !lines.isEmpty { return Lyrics(lines: lines, isSynced: true) }
        }
        let plain = (record.plainLyrics ?? "")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { LyricLine(time: 0, text: $0) }
        return Lyrics(lines: plain, isSynced: false)
    }

    private static func get<T: Decodable>(_ path: String, _ query: [URLQueryItem], as type: T.Type) async throws -> T? {
        var components = URLComponents(string: "https://lrclib.net/api/\(path)")!
        components.queryItems = query
        var request = URLRequest(url: components.url!)
        request.setValue(Config.userAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil }
        guard status == 200 else { throw LyricsfyError.badStatus(status) }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

/// Parses LRC text like "[01:23.45] line" (multiple timestamps per line supported).
enum LRCParser {
    private static let regex = try! NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]"#)

    static func parse(_ lrc: String) -> [LyricLine] {
        var result: [LyricLine] = []
        for raw in lrc.components(separatedBy: .newlines) {
            let ns = raw as NSString
            let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let text = ns.substring(from: last.range.location + last.range.length)
                .trimmingCharacters(in: .whitespaces)
            for match in matches {
                let minutes = Double(ns.substring(with: match.range(at: 1))) ?? 0
                let seconds = Double(ns.substring(with: match.range(at: 2))) ?? 0
                var fraction = 0.0
                if match.range(at: 3).location != NSNotFound {
                    let digits = ns.substring(with: match.range(at: 3))
                    fraction = (Double(digits) ?? 0) / pow(10, Double(digits.count))
                }
                result.append(LyricLine(time: minutes * 60 + seconds + fraction, text: text))
            }
        }
        return result.sorted { $0.time < $1.time }
    }
}

/// Remembers the last song's lyrics so re-syncs during the same song don't hit the network.
enum LyricsCache {
    private static var defaults: UserDefaults { UserDefaults(suiteName: Config.appGroup) ?? .standard }

    private struct Entry: Codable {
        let trackID: String
        let lyrics: Lyrics
    }

    static func load(trackID: String) -> Lyrics? {
        guard let data = defaults.data(forKey: "lyrics.cache"),
              let entry = try? JSONDecoder().decode(Entry.self, from: data),
              entry.trackID == trackID else { return nil }
        return entry.lyrics
    }

    static func save(_ lyrics: Lyrics, trackID: String) {
        if let data = try? JSONEncoder().encode(Entry(trackID: trackID, lyrics: lyrics)) {
            defaults.set(data, forKey: "lyrics.cache")
        }
    }
}
