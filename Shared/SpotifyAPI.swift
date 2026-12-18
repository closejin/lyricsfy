import Foundation

struct NowPlaying: Hashable {
    let trackID: String
    let title: String
    let artist: String
    let album: String
    let durationMs: Int
    let progressMs: Int
    let isPlaying: Bool
    /// The moment `progressMs` was true (request start + half the round trip).
    let fetchedAt: Date
}

enum SpotifyAPI {
    private struct Response: Decodable {
        let is_playing: Bool
        let progress_ms: Int?
        let item: Item?

        struct Item: Decodable {
            let id: String?
            let name: String
            let duration_ms: Int
            let artists: [Artist]?
            let album: Album?
        }
        struct Artist: Decodable { let name: String }
        struct Album: Decodable { let name: String }
    }

    /// `nil` when nothing is playing (or an ad/podcast is playing).
    static func currentlyPlaying() async throws -> NowPlaying? {
        let token = try await SpotifyAuth.validAccessToken()
        var request = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/currently-playing")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let started = Date()
        let (data, response) = try await URLSession.shared.data(for: request)
        let fetchedAt = started.addingTimeInterval(Date().timeIntervalSince(started) / 2)

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 204 { return nil }
        if status == 401 { TokenStore.accessToken = nil }
        guard status == 200 else { throw LyricsfyError.badStatus(status) }

        let decoded = try JSONDecoder().decode(Response.self, from: data)
        guard let item = decoded.item else { return nil }
        return NowPlaying(
            trackID: item.id ?? "\(item.name)-\(item.duration_ms)",
            title: item.name,
            artist: item.artists?.map(\.name).first ?? "",
            album: item.album?.name ?? "",
            durationMs: item.duration_ms,
            progressMs: decoded.progress_ms ?? 0,
            isPlaying: decoded.is_playing,
            fetchedAt: fetchedAt
        )
    }
}
