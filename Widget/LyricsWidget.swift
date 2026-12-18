import WidgetKit
import SwiftUI
import AppIntents

@main
struct LyricsWidgetBundle: WidgetBundle {
    var body: some Widget {
        LyricsWidget()
    }
}

struct LyricsWidget: Widget {
    let kind = "LyricsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LyricsProvider()) { entry in
            LyricsWidgetView(entry: entry)
        }
        .configurationDisplayName("Lyrics")
        .description("Synced lyrics for what's playing on Spotify.")
        // systemSmall is the size CarPlay (iOS 26+) shows.
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

/// Tapping ↻ forces a re-sync (after skipping, seeking or resuming).
struct SyncLyricsIntent: AppIntent {
    static var title: LocalizedStringResource = "Sync lyrics"

    func perform() async throws -> some IntentResult {
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct LyricsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LyricsEntry

    var body: some View {
        content
            .containerBackground(for: .widget) {
                LinearGradient(
                    colors: [Color(red: 0.07, green: 0.45, blue: 0.22), .black],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
    }

    @ViewBuilder
    private var content: some View {
        switch entry.state {
        case .message(let title, let detail):
            VStack(alignment: .leading, spacing: 4) {
                header("Lyricsfy")
                Spacer(minLength: 0)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

        case .lyrics(let song, let previous, let current, let next):
            if family == .accessoryRectangular {
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.title)
                        .font(.caption2)
                        .lineLimit(1)
                        .opacity(0.7)
                    Text(current)
                        .font(.headline)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    header(song.title)
                    if family == .systemMedium, let previous {
                        Text(previous)
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.45))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text(current)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(4)
                        .minimumScaleFactor(0.5)
                    Spacer(minLength: 0)
                    if let next {
                        Text(next)
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(family == .systemSmall ? 1 : 2)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
    }

    private func header(_ text: String) -> some View {
        HStack(spacing: 4) {
            Text(text)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
            Spacer(minLength: 4)
            Button(intent: SyncLyricsIntent()) {
                Image(systemName: "arrow.clockwise")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
    }
}

#Preview(as: .systemSmall) {
    LyricsWidget()
} timeline: {
    LyricsEntry.sample
}
