import Foundation
import CryptoKit

/// Tokens live in the App Group so the widget extension can refresh and use them.
enum TokenStore {
    private static var defaults: UserDefaults { UserDefaults(suiteName: Config.appGroup) ?? .standard }

    static var accessToken: String? {
        get { defaults.string(forKey: "spotify.accessToken") }
        set { defaults.set(newValue, forKey: "spotify.accessToken") }
    }
    static var refreshToken: String? {
        get { defaults.string(forKey: "spotify.refreshToken") }
        set { defaults.set(newValue, forKey: "spotify.refreshToken") }
    }
    static var expiresAt: Date? {
        get { defaults.object(forKey: "spotify.expiresAt") as? Date }
        set { defaults.set(newValue, forKey: "spotify.expiresAt") }
    }
    static var isLoggedIn: Bool { refreshToken != nil }

    static func clear() {
        accessToken = nil
        refreshToken = nil
        expiresAt = nil
    }
}

/// Spotify Authorization Code flow with PKCE.
enum SpotifyAuth {
    static func makeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 48)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64URLEncoded()
    }

    static func challenge(for verifier: String) -> String {
        Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncoded()
    }

    static func authorizeURL(challenge: String) -> URL {
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: Config.spotifyClientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Config.redirectURI),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "scope", value: Config.scopes),
        ]
        return components.url!
    }

    static func handleCallback(_ url: URL, verifier: String) async throws {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let code = items.first(where: { $0.name == "code" })?.value else {
            throw LyricsfyError.missingAuthCode
        }
        try await requestToken([
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": Config.redirectURI,
            "client_id": Config.spotifyClientID,
            "code_verifier": verifier,
        ])
    }

    /// Returns a usable access token, refreshing it if it's about to expire.
    static func validAccessToken() async throws -> String {
        if let token = TokenStore.accessToken,
           let expiry = TokenStore.expiresAt,
           expiry > Date().addingTimeInterval(60) {
            return token
        }
        guard let refresh = TokenStore.refreshToken else { throw LyricsfyError.notLoggedIn }
        try await requestToken([
            "grant_type": "refresh_token",
            "refresh_token": refresh,
            "client_id": Config.spotifyClientID,
        ])
        guard let token = TokenStore.accessToken else { throw LyricsfyError.notLoggedIn }
        return token
    }

    private struct TokenResponse: Decodable {
        let access_token: String
        let expires_in: Int
        let refresh_token: String?
    }

    private static func requestToken(_ params: [String: String]) async throws {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formEncode(params).data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            if status == 400 { TokenStore.clear() } // refresh token revoked/invalid → force re-login
            throw LyricsfyError.badStatus(status)
        }
        let token = try JSONDecoder().decode(TokenResponse.self, from: data)
        TokenStore.accessToken = token.access_token
        TokenStore.expiresAt = Date().addingTimeInterval(TimeInterval(token.expires_in))
        if let refresh = token.refresh_token { TokenStore.refreshToken = refresh }
    }

    private static func formEncode(_ params: [String: String]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return params.map { key, value in
            "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value)"
        }.joined(separator: "&")
    }
}

extension Data {
    func base64URLEncoded() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
