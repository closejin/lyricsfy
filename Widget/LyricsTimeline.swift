import WidgetKit
import Foundation

struct SongInfo: Hashable {
    let title: String
    let artist: String
}

struct LyricsEntry: TimelineEntry {
    enum State {
        case lyrics(SongInfo, previous: String?, current: String, next: String?)
        case message(String, detail: String?)
    }

    let date: Date
    let state: State

    static let sample = LyricsEntry(
        date: Date(),
        state: .lyrics(SongInfo(title: "Song title", artist: "Artist"),
                       previous: "The line before",
                       current: "The line being sung right now",
                       next: "The next line")
    )
}

struct LyricsProvider: TimelineProvider {
    func placeholder(in context: Context) -> LyricsEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (LyricsEntry) -> Void) {
        completion(.sample)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LyricsEntry>) -> Void) {
        Task {
            completion(await LyricsTimelineBuilder.build())
        }
    }
}

/// The trick that makes "live" lyrics possible in a widget:
/// widgets can only *reload* a few dozen times a day, but one reload can schedule many
/// timeline entries. We fetch the song position once, then schedule one entry per lyric line
/// at the exact moment it's sung. iOS swaps the lines on its own — no network, no app running.
/// The next reload happens when the song ends.
enum LyricsTimelineBuilder {
    static func build(now: Date = Date()) async -> Timeline<LyricsEntry> {
        guard TokenStore.isLoggedIn else {
            return single(now, .message("Log in", detail: "Open Lyricsfy and connect Spotify"), policy: .never)
        }
        do {
            guard let playing = try await SpotifyAPI.currentlyPlaying() else {
                return single(now, .message("Nothing playing", detail: "Tap ↻ after starting Spotify"),
                              policy: .after(now.addingTimeInterval(15 * 60)))
            }

            let song = SongInfo(title: playing.title, artist: playing.artist)
            let remaining = Double(max(playing.durationMs - playing.progressMs, 0)) / 1000
            let songEnd = playing.fetchedAt.addingTimeInterval(remaining)

            let lyrics = try await LyricsService.lyrics(for: playing)
            guard !lyrics.lines.isEmpty else {
                return single(now, .lyrics(song, previous: nil, current: "No lyrics found", next: playing.artist),
                              policy: .after(songEnd.addingTimeInterval(2)))
            }

            let duration = Double(playing.durationMs) / 1000
            let lines = lyrics.isSynced ? lyrics.lines : spread(lyrics.lines, over: duration)
            let progress = Double(playing.progressMs) / 1000
            let currentIndex = lines.lastIndex { $0.time <= progress }

            func entry(_ index: Int?, at date: Date) -> LyricsEntry {
                let current = index.map { display(lines[$0].text) } ?? "♪"
                let previous = index.flatMap { $0 > 0 ? display(lines[$0 - 1].text) : nil }
                let nextIndex = (index ?? -1) + 1
                let next = nextIndex < lines.count ? display(lines[nextIndex].text) : nil
                return LyricsEntry(date: date, state: .lyrics(song, previous: previous, current: current, next: next))
            }

            guard playing.isPlaying else {
                // Paused: show where we are and check back in a few minutes.
                return Timeline(entries: [entry(currentIndex, at: now)],
                                policy: .after(now.addingTimeInterval(5 * 60)))
            }

            var entries = [entry(currentIndex, at: now)]
            for index in ((currentIndex ?? -1) + 1)..<lines.count {
                let date = playing.fetchedAt.addingTimeInterval(lines[index].time - progress)
                entries.append(entry(index, at: max(date, now)))
            }
            return Timeline(entries: entries, policy: .after(songEnd.addingTimeInterval(1)))
        } catch LyricsfyError.notLoggedIn {
            return single(now, .message("Log in", detail: "Open Lyricsfy and connect Spotify"), policy: .never)
        } catch {
            return single(now, .message("Couldn't sync", detail: "Tap ↻ to retry"),
                          policy: .after(now.addingTimeInterval(5 * 60)))
        }
    }

    private static func single(_ date: Date, _ state: LyricsEntry.State, policy: TimelineReloadPolicy) -> Timeline<LyricsEntry> {
        Timeline(entries: [LyricsEntry(date: date, state: state)], policy: policy)
    }

    /// Plain (unsynced) lyrics: spread lines evenly across the song as a rough guess.
    private static func spread(_ lines: [LyricLine], over duration: TimeInterval) -> [LyricLine] {
        lines.enumerated().map { index, line in
            LyricLine(time: duration * Double(index) / Double(lines.count), text: line.text)
        }
    }

    private static func display(_ text: String) -> String {
        text.isEmpty ? "♪" : text
    }
}
