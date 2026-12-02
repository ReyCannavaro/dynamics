<p align="center">
  <img src=".github/social-preview.png" alt="Dynamics — Cloud & Offline Music Player" width="100%" />
</p>

# dynamics.

**Dynamics** is an ad-free Cloud & Offline music player built with **Flutter** for **Android**, **iOS**, and **Windows Desktop**, backed by **Cloudflare R2 + D1** for audio streaming and **Hive** for permanent offline playback.

<p align="left">
  <a href="https://github.com/ReyCannavaro/dynamics/releases/latest/download/app-release.apk">
    <img src="https://img.shields.io/badge/Download_APK-Android_Release-1ED760?style=for-the-badge&logo=android&logoColor=121212" alt="Download Android APK" />
  </a>
  &nbsp;
  <a href="https://github.com/ReyCannavaro/dynamics/releases/latest/download/dynamics-windows-x64.zip">
    <img src="https://img.shields.io/badge/Download_ZIP-Windows_x64-0078D6?style=for-the-badge&logo=windows&logoColor=FFFFFF" alt="Download Windows x64" />
  </a>
  &nbsp;
  <a href="https://github.com/ReyCannavaro/dynamics/releases/latest/download/dynamics-ios-unsigned.ipa">
    <img src="https://img.shields.io/badge/Download_IPA-iOS_Sideload-FFFFFF?style=for-the-badge&logo=apple&logoColor=121212" alt="Download iOS IPA" />
  </a>
  &nbsp;
  <a href="https://github.com/ReyCannavaro/dynamics/releases/latest">
    <img src="https://img.shields.io/badge/GitHub_Releases-v1.2.0-181818?style=for-the-badge&logo=github&logoColor=FFFFFF" alt="GitHub Releases" />
  </a>
</p>

> **Direct Downloads:** Android **[app-release.apk](https://github.com/ReyCannavaro/dynamics/releases/latest/download/app-release.apk)** · Windows **[dynamics-windows-x64.zip](https://github.com/ReyCannavaro/dynamics/releases/latest/download/dynamics-windows-x64.zip)** · iOS **[dynamics-ios-unsigned.ipa](https://github.com/ReyCannavaro/dynamics/releases/latest/download/dynamics-ios-unsigned.ipa)** · View all builds on **[Releases](https://github.com/ReyCannavaro/dynamics/releases/latest)**
>
> **Windows Desktop Note:** Extract `dynamics-windows-x64.zip` and run `dynamics.exe` (uses `just_audio_media_kit` / `libmpv` with Spotify-style sidebar, bottom player bar, volume slider, and keyboard shortcuts `Space` / `Ctrl+F` / `Alt+←→`).
>
> **iPhone / iPad (iOS) Note:** Because `dynamics-ios-unsigned.ipa` is built unsigned via GitHub Actions (free, without a paid Apple Developer account), install it onto your iPhone using **[Sideloadly](https://sideloadly.io/)** or **[AltStore](https://altstore.io/)** / **SideStore** with your free Apple ID (or **TrollStore** if supported). Free Apple ID sideloads expire every 7 days unless refreshed.

---

## Core Features

- **Cloud-First Global Library (`Cloudflare R2 + D1`)**: Syncs the shared catalog automatically over HTTPS and streams audio immediately with HTTP `206 Partial Content` range seeking.
- **One-Tap Offline Downloads**: Save individual tracks or download the catalog into the app's internal storage (`cloud_downloads`) with live progress tracking and an offline-only `Downloaded` filter.
- **Synchronized Karaoke Lyrics (`LRCLIB`)**: Multi-tier lyrics lookup (`/api/get` exact → relaxed without album → `/api/search` ranked matching + local `.lrc` sidecar check), cached permanently in Hive for offline karaoke scrolling.
- **Audio DSP & Transitions**: 5-band Android hardware Equalizer with presets, playback speed control (`0.75x`–`2.0x`), equal-power cos/sin Crossfade (`Off` / `2s`–`10s`), and Sleep Timer with smooth fade-out.
- **Background Playback & Gestures**: Native Android lock-screen media controls via `just_audio` & `just_audio_background`, adaptive album art backdrops, swipe-to-queue gestures, Artists & Albums hubs.
- **Offline Profile, Wrapped & Backup**: Local listening stats, Top Played Tracks, shareable **Dynamics Wrapped** PNG card, and portable JSON backup/restore.

---

## Architecture

```text
lib/
├── core/         # Design tokens (theme.dart), API & Hive constants, album color extractor
├── models/       # Song (cloud + offline paths), Playlist, LyricLine, UserProfile
├── services/     # AudioPlayerService, CloudSyncService, LyricsService, StorageService, BackupService
├── providers/    # LibraryProvider, PlayerProvider, PlaylistProvider, ProfileProvider
└── ui/           # Screens (Home, Search, Queue, Player, Lyrics, Profile) & widgets

cloudflare-worker/
├── src/index.js  # Cloudflare Worker API (/api/tracks, /stream/:id with Range 206, /cover/:id)
├── schema.sql    # D1 SQLite tracks schema
└── wrangler.jsonc
```

---

## Build From Source

```bash
flutter pub get
flutter analyze
flutter build apk --release
```

The release APK is output to `build/app/outputs/flutter-apk/app-release.apk`.
