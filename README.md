# Lyricsfy

An iPhone widget that shows **synced lyrics for the song playing on Spotify**. It works on the Home Screen, the Lock Screen and **CarPlay** (CarPlay widgets need iOS 26 or later).

```
┌──────────────────────┐
│ Song title         ↻ │
│                      │
│ The line being sung  │
│ right now            │
│                      │
│ the next line…       │
└──────────────────────┘
```

## How it works

- **What's playing:** the Spotify Web API (`/me/player/currently-playing`), which gives the track and the playback position.
- **Lyrics:** [LRCLIB](https://lrclib.net), a free, open database of time-synced (LRC) lyrics. Spotify's own lyrics API is private, so it isn't used.
- **The timing trick:** iOS lets a widget *reload* only about 40–70 times a day, which is far too few for live lyrics. A single reload, though, can schedule many *timeline entries*. Each reload gets the song position once and schedules one entry per lyric line, timed to when it's sung. iOS then switches lines on its own, without the app running and without network calls. The next reload happens when the song ends.

### Limits

- If you **skip, seek, or pause/resume**, the widget drifts until the next reload. Tap **↻** on the widget, or open the app, to re-sync.
- About one reload per song uses up the daily budget after a few hours of listening. After that, iOS slows down reloads. Opening the app always re-syncs, and those reloads don't count against the budget.
- Some songs aren't on LRCLIB. Songs with only plain (untimed) lyrics are spread evenly across the track as a rough guess.

> ⚠️ Please be careful in the car. Use the widget for a quick glance, or let a passenger read it. Don't read along while driving.

## Setup

### 1. Spotify app (free)
1. Go to https://developer.spotify.com/dashboard and choose **Create app**.
2. Add the Redirect URI **`lyricsfy://callback`** and tick **Web API**.
3. Copy the **Client ID** into `Shared/Config.swift` (`spotifyClientID`).
4. In **User Management**, add your Spotify account's email. Apps in development mode only work for users listed there, and Spotify may require the app owner to have Premium.

### 2. Build and install

**Option A: with a Mac (easiest)**
```bash
brew install xcodegen
xcodegen generate
open Lyricsfy.xcodeproj
```
In Xcode, under *Signing & Capabilities*, pick your team for **both** targets: `Lyricsfy` and `LyricsWidget`. If the bundle IDs or the App Group (`group.com.closejin.lyricsfy`) are taken, change them in `project.yml` and `Shared/Config.swift`. Then run the app on your iPhone.

**Option B: Windows only**
Every push runs the GitHub Actions workflow (`.github/workflows/build.yml`). It compiles the app on a macOS runner and uploads **`Lyricsfy-unsigned.ipa`** as an artifact. Download it and install it with [Sideloadly](https://sideloadly.io) and your Apple ID. With a free Apple ID, the app has to be re-signed every 7 days. A paid developer account ($99/yr) lasts a year.

### 3. Use it
1. Open Lyricsfy and tap **Log in with Spotify**.
2. Add the widget to the Home Screen: long-press → Edit → Add Widget → Lyricsfy.
3. **CarPlay:** on the iPhone, go to Settings → General → CarPlay → your car → **Widgets** and add Lyricsfy. CarPlay uses the small size.

## Project layout

| Path | What it does |
|---|---|
| `project.yml` | XcodeGen spec (the `.xcodeproj` is generated) |
| `Shared/` | Spotify login (PKCE), Spotify API, LRCLIB lyrics, LRC parser. Used by the app and the widget |
| `Widget/LyricsTimeline.swift` | Builds the per-line timeline |
| `Widget/LyricsWidget.swift` | Widget UI and the ↻ sync button |
| `App/LyricsfyApp.swift` | Companion app: login, lyrics preview, setup help |
