import Foundation

enum Config {
    /// Create an app at https://developer.spotify.com/dashboard, add the redirect URI below,
    /// and paste its Client ID here. (PKCE flow — no client secret needed.)
    static let spotifyClientID = "c4626d62c8eb48afbe2f3b0da104dabc"
    static let redirectURI = "lyricsfy://callback"
    static let callbackScheme = "lyricsfy"
    static let scopes = "user-read-currently-playing user-read-playback-state"

    /// Shared between the app and the widget so both can use the Spotify tokens.
    static let appGroup = "group.com.closejin.lyricsfy"

    /// LRCLIB asks clients to identify themselves.
    static let userAgent = "Lyricsfy/0.1 (https://github.com/closejin/lyricsfy)"
}

enum LyricsfyError: Error, LocalizedError {
    case notLoggedIn
    case missingAuthCode
    case badStatus(Int)

    var errorDescription: String? {
        switch self {
        case .notLoggedIn: return "Not logged in to Spotify"
        case .missingAuthCode: return "Spotify login was cancelled"
        case .badStatus(let code): return "Server returned \(code)"
        }
    }
}
