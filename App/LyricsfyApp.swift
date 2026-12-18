import SwiftUI
import AuthenticationServices
import WidgetKit

@main
struct LyricsfyApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Environment(\.scenePhase) private var scenePhase

    @State private var loggedIn = TokenStore.isLoggedIn
    @State private var nowPlaying: NowPlaying?
    @State private var lyrics: Lyrics?
    @State private var status: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if loggedIn {
                        Button("Log out", role: .destructive) {
                            TokenStore.clear()
                            loggedIn = false
                            nowPlaying = nil
                            lyrics = nil
                            WidgetCenter.shared.reloadAllTimelines()
                        }
                    } else {
                        Button("Log in with Spotify") {
                            Task { await login() }
                        }
                    }
                } footer: {
                    if let status { Text(status) }
                }

                if let nowPlaying {
                    Section("Now playing") {
                        VStack(alignment: .leading) {
                            Text(nowPlaying.title).font(.headline)
                            Text(nowPlaying.artist).foregroundStyle(.secondary)
                        }
                    }
                }

                if let lyrics, !lyrics.lines.isEmpty {
                    Section(lyrics.isSynced ? "Lyrics (synced)" : "Lyrics (not synced)") {
                        ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { _, line in
                            Text(line.text.isEmpty ? "♪" : line.text)
                        }
                    }
                }

                Section("Add the widget") {
                    Text("iPhone: long-press the Home Screen → Edit → Add Widget → Lyricsfy.")
                    Text("CarPlay (iOS 26+): on the iPhone go to Settings → General → CarPlay → your car → Widgets, and add Lyricsfy.")
                    Text("Tap ↻ on the widget after skipping or seeking to re-sync.")
                }
            }
            .navigationTitle("Lyricsfy")
            .refreshable { await refresh() }
        }
        .task { await refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refresh() } }
        }
    }

    private func login() async {
        let verifier = SpotifyAuth.makeVerifier()
        let url = SpotifyAuth.authorizeURL(challenge: SpotifyAuth.challenge(for: verifier))
        do {
            let callback = try await webAuthenticationSession.authenticate(
                using: url,
                callbackURLScheme: Config.callbackScheme,
                preferredBrowserSession: .shared
            )
            try await SpotifyAuth.handleCallback(callback, verifier: verifier)
            loggedIn = true
            status = nil
            await refresh()
        } catch {
            status = "Login failed: \(error.localizedDescription)"
        }
    }

    private func refresh() async {
        loggedIn = TokenStore.isLoggedIn
        guard loggedIn else { return }
        do {
            nowPlaying = try await SpotifyAPI.currentlyPlaying()
            if let nowPlaying {
                lyrics = try await LyricsService.lyrics(for: nowPlaying)
                status = (lyrics?.lines.isEmpty ?? true) ? "No lyrics found for this song." : nil
            } else {
                lyrics = nil
                status = "Nothing is playing on Spotify."
            }
        } catch {
            status = error.localizedDescription
            loggedIn = TokenStore.isLoggedIn
        }
        // Reloads triggered while the app is in the foreground don't count against the widget's budget.
        WidgetCenter.shared.reloadAllTimelines()
    }
}
