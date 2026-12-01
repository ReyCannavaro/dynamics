# Dynamics — Spotify Parity Enhancement Plan (7 Pengembangan Lanjutan)

Dokumen ini merancang **7 pengembangan lanjutan** untuk membawa **Dynamics** (offline-first Flutter music player) ke level pengalaman pengguna (*UX polish*, audio control, navigasi koleksi, dan personalisasi) yang semakin mendekati aplikasi **Spotify** resmi—tanpa mengorbankan prinsip **100% Offline-First**, **Zero Ads**, dan kepatuhan ketat pada [DESIGN.md](DESIGN.md) & [AGENTS.md](AGENTS.md).

---

## Ringkasan Peta Pengembangan

| No | Nama Pengembangan | Kategori | Kompleksitas | Estimasi File Terdampak |
|---:|---|---|---:|---|
| 1 | **Adaptive Album Art Background** | Visual & Immersion | Rendah–Sedang | `core/`, `player_screen.dart`, `lyrics_screen.dart` |
| 2 | **Sleep Timer & Smooth Fade-Out** | Playback Utility | Rendah | `player_provider.dart`, `player_screen.dart`, `widgets/` |
| 3 | **Artists & Albums Hub + Go to Artist** | Library Organization | Sedang | `library_provider.dart`, `home_screen.dart`, `artist_detail_screen.dart`, `song_tile.dart` |
| 4 | **Spotify Swipe Gestures (Swipe-to-Queue & Artwork Skip)** | Touch Ergonomics | Rendah–Sedang | `song_tile.dart`, `player_screen.dart` |
| 5 | **Audio Equalizer (EQ) & Playback Speed** | Audio Engine | Sedang | `constants.dart`, `storage_service.dart`, `audio_player_service.dart`, `player_provider.dart`, `widgets/` |
| 6 | **Crossfade & Seamless Transition Engine** | Audio Engine | Tinggi | `audio_player_service.dart`, `player_provider.dart`, `profile_screen.dart` |
| 7 | **Shareable "Dynamics Wrapped" Card & Local Backup** | Personalization & Portability | Sedang | `storage_service.dart`, `profile_screen.dart`, `pubspec.yaml` |

---

## 1. Adaptive Album Art Dynamic Background (Now Playing & Lyrics)

### Konsep
Di Spotify, warna background layar *Now Playing*, *Lyrics*, dan *Playlist* terasa "hidup" karena memantulkan warna dominan dari *cover art* album yang sedang diputar. Di Dynamics saat ini, `PlayerScreen` dan `LyricsScreen` masih menggunakan background solid `DynamicsTheme.nearBlack` (`#121212`).

Fitur ini mengekstrak warna dominan langsung dari `song.coverArtBytes` di memori HP secara 100% offline, lalu menampilkan gradasi halus dari warna cover (yang digelapkan agar kontras teks putih tetap terjaga) menuju `#121212`.

### Spesifikasi UI & Design System
- **Layar Target:**
  - `PlayerScreen`: Gradient vertikal `Alignment.topCenter -> Alignment.bottomCenter` dari `dominantColor (darkened)` ke `DynamicsTheme.nearBlack` (`#121212`).
  - `LyricsScreen`: Background warna solid/gradient lembut yang mengikuti cover lagu aktif, menggantikan `#121212` polos—membuat tampilan lirik karaoke identik dengan Spotify Lyrics card.
- **Animasi Transisi:** Gunakan `AnimatedContainer` dengan `duration: Duration(milliseconds: 500)` dan `curve: Curves.easeOutCubic` saat berpindah lagu.
- **Aturan Kontras (`DESIGN.md`):**
  - Warna hasil ekstraksi **wajib** melalui fungsi normalisasi luminance (`clampLuminance` / `HSLColor.withLightness(...) <= 0.28` dan saturasi terukur) supaya teks `DynamicsTheme.textBase` (`#FFFFFF`) dan `DynamicsTheme.textMuted` (`#B3B3B3`) selalu terbaca jelas dan tidak pernah menyilaukan.

### Rancangan Teknis
1. **Color Extractor Helper (`lib/core/color_extractor.dart`):**
   - Implementasi pure-Dart menggunakan `dart:ui` (`decodeImageFromList` -> `toByteData` dengan sampling grid 16×16 piksel) agar **tidak perlu menambah dependency eksternal** dan prosesnya `< 10 ms`.
   - Abaikan piksel terlalu gelap (`l < 0.08`), terlalu terang (`l > 0.92`), atau hampir abu-abu (`s < 0.15`), lalu pilih cluster warna paling representatif.
   - Cache in-memory `Map<String, Color>` berdasarkan `song.id` agar lagu yang sama tidak pernah dihitung ulang.
   - Fallback ke `DynamicsTheme.darkSurface` (`#181818`) jika `coverArtBytes == null`.
2. **Integrasi UI:**
   - `lib/ui/screens/player_screen.dart`: Bungkus body dengan `AnimatedContainer` gradient dinamis saat `_lastSongId != song.id`.
   - `lib/ui/screens/lyrics_screen.dart`: Gunakan warna dominan dengan brightness gelap lembut untuk background daftar lirik (`activeLine` tetap `#FFFFFF` bold, `inactiveLine` pakai `Colors.white.withValues(alpha: 0.45)` agar kontras dengan warna cover apa pun).

### Checklist Verifikasi
- [ ] Perpindahan warna background mulus saat Next/Prev track tanpa drop FPS.
- [ ] Teks putih tetap memiliki rasio kontras tinggi meski cover album berwarna terang/putih.
- [ ] Lagu tanpa cover art fallback dengan aman ke `#121212` / `#181818`.

---

## 2. Sleep Timer & Smooth Fade-Out

### Konsep
Saat mendengarkan musik menjelang tidur, pengguna Spotify selalu memakai **Sleep Timer** agar musik berhenti otomatis dan baterai HP tidak habis semalaman.

### Spesifikasi UI & Design System
- **Pemicu:**
  - Icon bulan (`Icons.bedtime_outlined` / `Icons.bedtime_rounded`) di bottom action bar atau header `PlayerScreen`.
  - Saat timer aktif, icon berubah menjadi `DynamicsTheme.spotifyGreen` (`#1ED760`) dengan badge teks hitung mundur (`14:22` atau `End of track`).
- **Bottom Sheet Pilihan (`SleepTimerSheet`):**
  - Surface `DynamicsTheme.darkSurface` (`#181818`), handle bar atas, daftar opsi standar Spotify:
    - `5 minutes`
    - `10 minutes`
    - `15 minutes`
    - `30 minutes`
    - `45 minutes`
    - `1 hour`
    - `End of track` *(berhenti otomatis tepat saat lagu yang sedang diputar selesai)*
    - `Turn off timer` *(muncul dengan `DynamicsTheme.negativeRed` jika timer sedang aktif)*

### Rancangan Teknis
1. **`lib/providers/player_provider.dart`:**
   - Tambah state:
     - `Timer? _sleepTimer;`
     - `Duration? _sleepRemaining;` (`Duration? get sleepRemaining`)
     - `bool _stopAfterCurrentTrack = false;` (`bool get stopAfterCurrentTrack`)
   - Method `setSleepTimer(Duration duration)` dan `setSleepAtEndOfTrack()` dan `cancelSleepTimer()`.
   - Ticker per 1 detik untuk update `sleepRemaining` (`notifyListeners()`).
   - **Smooth Fade-Out:** Pada 5 detik terakhir sebelum `sleepRemaining == Duration.zero`, turunkan volume bertahap (`1.0 -> 0.0`) lewat `AudioPlayerService.setVolume()`, panggil `pause()`, lalu **reset volume ke `1.0`** agar saat pengguna menekan Play keesokan paginya suara tetap normal.
   - Pada `_onTrackChanged` / `_onSongCompleted`: jika `_stopAfterCurrentTrack == true`, otomatis `pause()` di pergantian lagu dan reset flag.

### Checklist Verifikasi
- [ ] Countdown akurat dan ter-update real-time di UI `PlayerScreen`.
- [ ] Mode `End of track` berhenti tepat di akhir lagu aktif tanpa masuk ke lagu berikutnya.
- [ ] Volume kembali ke `1.0` setelah timer selesai mem-pause lagu.

---

## 3. Artists & Albums Hub ("Browse by Artist / Album" + Go to Artist)

### Konsep
Koleksi lokal pengguna kini sudah mencapai **328 lagu dari 140+ artis/band**. Menampilkan seluruh lagu dalam 1 daftar datar menyulitkan navigasi saat ingin mendengarkan diskografi satu band saja (misalnya hanya lagu *Perunggu*, *The Adams*, atau *Bernadya*). Fitur ini mengelompokkan library otomatis berdasarkan **Artis** dan **Album** seperti tab Library di Spotify.

### Spesifikasi UI & Design System
- **Update `HomeScreen` Filter Chips (`lib/ui/screens/home_screen.dart`):**
  - Tambah chip baru di bar filter horizontal: `All`, `Playlists`, `Artists`, `Albums`, `Favorites`, `Most Played`.
  - Mode **Artists**: Menampilkan daftar artis dengan avatar bundar (diambil dari cover salah satu lagu milik artis tsb), nama artis (bold `#FFFFFF`), dan subteks jumlah lagu (`13 songs • 58 min`).
  - Mode **Albums**: Grid 2 kolom card album (`#181818`, radius `8px`) dengan cover album, nama album, dan artis.
- **Layar Baru (`lib/ui/screens/artist_detail_screen.dart`):**
  - Layout mirip `PlaylistDetailScreen`: cover hero di atas, nama band/artis, total lagu & durasi, tombol hijau Play/Shuffle, serta daftar lagu milik artis tersebut menggunakan `SongTile`.
- **Integrasi "Go to Artist":**
  - Tambah opsi `"Go to Artist"` di menu titik tiga pada `SongTile` (`lib/ui/widgets/song_tile.dart`) dan `PlayerScreen` (`lib/ui/screens/player_screen.dart`) untuk langsung melompat ke halaman diskografi artis tersebut.

### Rancangan Teknis
1. **`lib/providers/library_provider.dart`:**
   - Tambah model ringkas `ArtistSummary { name, songs, coverArtBytes, totalDurationMs }` dan `AlbumSummary { name, artist, songs, coverArtBytes }`.
   - Tambah computed getters `List<ArtistSummary> get artists` (dikelompokkan dari `_songs`, diurutkan berdasarkan jumlah lagu terbanyak atau abjad) dan `List<AlbumSummary> get albums`.
   - Dukungan pencarian artis kolaborasi (opsional helper: lagu `Biru Baru, Feby Putri` tetap bisa ditemukan di halaman `Biru Baru` maupun `Feby Putri` dengan memisahkan delimiter `,` atau mencocokkan primary artist).
   - Helper `List<Song> getSongsByArtist(String artistName)` dan `List<Song> getSongsByAlbum(String albumName)`.
2. **UI:**
   - Buat `lib/ui/screens/artist_detail_screen.dart`.
   - Update `HomeFilter` enum di `lib/ui/screens/home_screen.dart`.

### Checklist Verifikasi
- [ ] Seluruh 328 lagu terkelompok rapi per artis dan per album secara instan (tanpa migrasi Hive).
- [ ] Tombol Play/Shuffle di `ArtistDetailScreen` hanya memutar lagu artis tersebut (`contextTitle: artistName`).
- [ ] Menu `"Go to Artist"` dari `PlayerScreen` langsung membuka `ArtistDetailScreen` yang sesuai.

---

## 4. Spotify Swipe Gestures (Swipe-to-Queue & Artwork Skip)

### Konsep
Interaksi sentuhan di Spotify mobile sangat cepat karena mengandalkan gestur geser tanpa harus membuka menu bertingkat:
1. Menggeser baris lagu ke kanan langsung memasukkannya ke antrean (*Queue*).
2. Menggeser gambar cover album besar ke kiri/kanan di layar *Now Playing* langsung mengganti lagu *Next / Previous*.

### Spesifikasi UI & Design System
- **Swipe-to-Queue pada `SongTile` (`lib/ui/widgets/song_tile.dart`):**
  - Bungkus `SongTile` dengan `Dismissible` (`direction: DismissDirection.startToEnd`) dengan `confirmDismiss` selalu mengembalikan `false` (baris lagu memantul kembali ke posisi semula, **tidak** terhapus).
  - Background di balik geseran: warna `DynamicsTheme.spotifyGreen` (`#1ED760`) dengan icon `Icons.queue_music_rounded` berwarna hitam (`#121212`) + label `"Add to queue"`.
  - Picu `HapticFeedback.mediumImpact()` saat melewati ambang batas geser (`onUpdate` / `confirmDismiss`), tambahkan lagu ke `PlayerProvider.addToQueue(song)`, dan tampilkan toast/snackbar singkat `"Added to queue"`.
- **Swipe Album Art pada `PlayerScreen` (`lib/ui/screens/player_screen.dart`):**
  - Ganti tampilan statis `AlbumArtImage` tunggal dengan `PageView.builder` sinkron ke `player.queue`, atau `GestureDetector` horizontal swipe dengan animasi slide/spring yang mulus.
  - Pastikan jika pengguna memakai `PageView`, perubahan index dari `AudioPlayerService.currentIndexStream` tetap tersinkron satu arah dengan `_pageController.animateToPage(...)` tanpa memicu loop event `onPageChanged` ganda.

### Rancangan Teknis
1. **`lib/ui/widgets/song_tile.dart`:**
   - Tambah callback opsional `VoidCallback? onAddToQueue` (atau langsung akses `context.read<PlayerProvider>().addToQueue(song)` jika tidak di-override, tetap aman di widget test jika `PlayerProvider` tidak ada di tree menggunakan `context.read<PlayerProvider?>()`).
   - Nonaktifkan swipe pada `QueueScreen` agar tidak bentrok dengan fitur *drag-to-reorder* yang sudah ada.
2. **`lib/ui/screens/player_screen.dart`:**
   - Sinkronisasi `PageController` + guard boolean `_isProgrammaticPageChange` agar tidak memanggil `player.seekToIndex()` berulang kali saat lagu berganti otomatis.

### Checklist Verifikasi
- [ ] Geser kanan pada lagu di Home / Search / Playlist memasukkan lagu ke antrean prioritas dengan haptic feedback.
- [ ] Geser kanan di `QueueScreen` tidak merusak `ReorderableListView`.
- [ ] Geser cover di `PlayerScreen` mengganti lagu Next/Prev dengan mulus, dan auto-next lagu juga menggeser cover secara sinkron.

---

## 5. Audio Equalizer (EQ) & Playback Speed Control

### Konsep
Pengguna earphone, TWS, atau speaker eksternal sering ingin menyesuaikan profil bass/treble (misal preset *Bass Boost* atau *Rock*) maupun kecepatan putar (`0.8x`–`1.5x`). Karena `just_audio` di Android sudah menyediakan pipeline `AndroidEqualizer` dan `AndroidLoudnessEnhancer`, fitur ini bisa dibangun native 100% offline.

### Spesifikasi UI & Design System
- **Akses UI:** Tombol icon equalizer (`Icons.tune_rounded` / `Icons.graphic_eq_rounded`) di menu `PlayerScreen` dan menu pengaturan di `ProfileScreen`.
- **Bottom Sheet / Screen `EqualizerSheet`:**
  - Toggle switch utama **Enable Equalizer** (aksen `DynamicsTheme.spotifyGreen`).
  - Pill selector **Preset**: `Flat`, `Bass Boost`, `Pop`, `Rock`, `Acoustic`, `Vocal`, `Custom`.
  - 5 Slider vertikal bergaya dark console (`#1ED760` active track, `#4D4D4D` inactive track) untuk rentang frekuensi (60Hz, 230Hz, 910Hz, 3.6kHz, 14kHz) dengan angka dB di atas/bawah.
  - Bagian **Playback Speed** dengan chip pilihan: `0.75x`, `1.0x (Normal)`, `1.25x`, `1.5x`, `2.0x`.

### Rancangan Teknis
1. **`lib/core/constants.dart` & `lib/services/storage_service.dart`:**
   - Tambah keys di `settingsBox`: `keyEqEnabled`, `keyEqPreset`, `keyEqBands`, `keyPlaybackSpeed`.
   - Persist pengaturan EQ & speed agar otomatis aktif kembali saat aplikasi dibuka ulang.
2. **`lib/services/audio_player_service.dart`:**
   - Pada platform Android (`!kIsWeb && Platform.isAndroid`), inisialisasi:
     ```dart
     final _equalizer = AndroidEqualizer();
     final _loudnessEnhancer = AndroidLoudnessEnhancer();
     late final AudioPlayer _player = AudioPlayer(
       audioPipeline: AudioPipeline(
         androidAudioEffects: [_equalizer, _loudnessEnhancer],
       ),
     );
     ```
   - Pada platform non-Android (Windows/iOS/test), fallback ke `AudioPlayer()` standar dan ekspos `bool get isEqualizerSupported => !kIsWeb && Platform.isAndroid;`.
   - Expose method `setSpeed(double speed)`, `getEqualizerParameters()`, `setBandGain(int bandIndex, double gain)`, dan `setEqualizerEnabled(bool enabled)`.
3. **`lib/providers/player_provider.dart`:**
   - Expose state `double playbackSpeed`, `bool eqEnabled`, `String eqPreset`, `List<double> eqBandGains`.

### Checklist Verifikasi
- [ ] Equalizer mengubah karakter audio secara nyata di Android saat preset atau slider digeser.
- [ ] Pengaturan terakhir tersimpan di `settingsBox` dan aktif otomatis di sesi berikutnya.
- [ ] Playback speed (`1.0x`, `1.25x`, dll.) berjalan tanpa mengubah pitch secara aneh.
- [ ] Tidak crash di test environment / Windows desktop berkat guard `Platform.isAndroid`.

---

## 6. Crossfade & Seamless Transition Engine

### Konsep
Di Spotify, fitur **Crossfade** membuat akhir lagu perlahan mengecil (*fade out*) bersamaan dengan masuknya lagu berikutnya yang perlahan membesar (*fade in*) selama 2–10 detik sehingga suasana mendengarkan musik tidak pernah putus.

### Catatan Arsitektur Penting (`just_audio` + `just_audio_background`)
Saat ini `AudioPlayerService` menggunakan 1 instance `AudioPlayer` dengan `setAudioSources(...)` yang terhubung langsung ke notifikasi `just_audio_background`. Untuk crossfade sejati (dua track berbunyi bersamaan selama $N$ detik), **tidak bisa hanya mengandalkan 1 `AudioPlayer`**.

### Desain Arsitektur (Dual-Deck Player + Safe Background Fallback)
1. **Pengaturan User (`lib/core/constants.dart` & `lib/services/storage_service.dart`):**
   - Key `keyCrossfadeSeconds` (`int`: `0` = Off, atau `2, 4, 6, 8, 10` detik).
   - UI slider di `ProfileScreen` bagian *Playback Settings* (`Off` sampai `10s`).
2. **Strategi Engine di `lib/services/audio_player_service.dart`:**
   - **Saat `crossfadeSeconds == 0`:** Tetap gunakan single `AudioPlayer` + `setAudioSources(...)` (gapless bawaan `just_audio`, hemat memori & 100% sinkron dengan lock-screen notification).
   - **Saat `crossfadeSeconds > 0`:**
     - Gunakan **Dual Deck (`_deckA` & `_deckB`)** di `AudioPlayerService`, dengan stream listener posisi pada deck aktif.
     - Ketika `remainingDuration <= crossfadeDuration` (dan bukan mode `LoopMode.one` / akhir antrean tanpa repeat):
       1. Siapkan lagu berikutnya di deck cadangan dan mulai putar dari posisi `0` dengan volume `0.0`.
       2. Jalankan `Timer.periodic(Duration(milliseconds: 50))` untuk melandas volume deck lama (`1.0 -> 0.0`) dan menaikkan volume deck baru (`0.0 -> 1.0`) menggunakan kurva *equal-power* ($\cos/\sin$) agar volume gabungan tidak drop di tengah transisi.
       3. Setelah durasi crossfade selesai, `stop()` deck lama, tukar referensi deck aktif, dan update notifikasi media aktif ke lagu baru.
   - **Pertimbangan Android Lock-Screen (`just_audio_background`):**
     - `just_audio_background` hanya mengizinkan inisialisasi pada satu service notification. Karena itu, **hanya deck utama / aktif** atau mekanisme `AudioHandler` kustom (migrasi dari `just_audio_background` ke custom `BaseAudioHandler` milik `audio_service`) yang dipakai saat mengaktifkan Dual-Deck penuh agar notifikasi lock-screen tidak berkedip atau ganda.
     - Oleh karena itu, pengembangan ini paling tepat dijadikan **tahap lanjut (Stage akhir)** setelah fitur 1–5 stabil.

### Checklist Verifikasi
- [ ] Crossfade Off tetap memakai gapless playback standar tanpa overhead baterai.
- [ ] Crossfade `4s` / `6s` memadukan akhir & awal dua lagu secara halus tanpa *clipping* atau jeda hening.
- [ ] Kontrol Play/Pause, Next, dan Notifikasi Android tetap merespons ke deck yang sedang aktif.

---

## 7. Shareable "Dynamics Wrapped" Card & Local Backup (Export/Import)

### Konsep
Dua hal yang sangat disukai pengguna Spotify:
1. **Kartu Statistik Visual (*Wrapped Card*):** Bisa membagikan ringkasan selera musik mereka ke media sosial / teman.
2. **Keamanan Data Playlist & Statistik:** Di aplikasi offline, kalau ganti HP atau uninstall aplikasi, playlist yang sudah dibuat susah payah bisa hilang jika tidak ada fitur backup lokal.

### Spesifikasi UI & Design System
- **A. Shareable Wrapped Card (`WrappedShareDialog` di `ProfileScreen`):**
  - Tombol `"SHARE WRAPPED"` (`PillButton`) di halaman Profil.
  - Preview kartu vertikal bergaya editorial Spotify Wrapped (rasio `9:16` / `4:5`) berisi:
    - Avatar & Display Name pengguna.
    - Total Waktu Dengar (misal `42 hrs 18 mins`) & Total Lagu (`328 tracks`).
    - **Top Artist** (dihitung dari akumulasi `playCount` lagu di `LibraryProvider`) & **Top 3 Most Played Songs** beserta thumbnail cover-nya.
    - Branding minimal logo **Dynamics** di bagian bawah.
  - Tombol aksi: `"Share Image"` (render widget ke PNG via `RepaintBoundary.toImage(pixelRatio: 3.0)` lalu kirim ke share sheet OS).
- **B. Local Backup & Restore (`BackupService` di `ProfileScreen`):**
  - **Export Backup (`.json`):** Menyimpan daftar semua custom playlist (nama, cover path/base64 opsional, urutan lagu dicocokkan lewat `title + artist` agar tetap cocok meski path file di HP baru berbeda!), daftar `isFavorite`, dan `playCount` / `totalListeningSeconds` ke file `dynamics_backup_YYYYMMDD.json` menggunakan `FilePicker.saveFile()` / share sheet.
  - **Import / Restore Backup (`.json`):** Membaca file backup dan mencocokkan lagu berdasarkan `id` atau fallback pasangan `(artist, title)` yang terimport di HP baru, memulihkan seluruh playlist, status Liked Songs, dan riwayat top tracks!

### Rancangan Teknis
1. **Dependencies (`pubspec.yaml`):**
   - Tambah `share_plus` (untuk membagikan file PNG Wrapped & file backup `.json` lewat Android Share Sheet).
2. **`lib/services/backup_service.dart`:**
   - Format JSON v1 terstruktur: `{ "version": 1, "exportedAt": "...", "profile": {...}, "playlists": [...], "songStats": [{ "title": "...", "artist": "...", "playCount": 12, "isFavorite": true }] }`.
   - Matching pintar saat restore: cocokkan lagu berdasarkan `id` dulu, lalu fallback lowercase normalized `artist + title` agar backup tetap bisa direstore di HP baru walaupun folder musik berbeda path!
3. **`lib/ui/widgets/wrapped_share_card.dart` & `lib/ui/screens/profile_screen.dart`:**
   - Tambah `GlobalKey` pada `RepaintBoundary` di dialog preview kartu, konversi ke `ui.Image` -> `ByteData(format: ui.ImageByteFormat.png)`, tulis ke temp file, lalu bagikan via `SharePlus`.

### Checklist Verifikasi
- [ ] Render PNG kartu Wrapped tajam (`pixelRatio: 3.0`) dan bebas overflow meski nama lagu/artis panjang.
- [ ] Export JSON berhasil menyimpan semua playlist + Liked Songs + `playCount`.
- [ ] Restore JSON di database kosong (setelah import folder lagu yang sama) memulihkan playlist dan status favorit secara akurat.

---

## Rekomendasi Urutan Eksekusi (Sprint Plan)

Agar paling cepat terasa peningkatannya tanpa risiko regresi besar:

1. **Sprint 1 — Visual & Navigasi Cepat (Quick Wins, Zero Dependency Baru):**
   - **#1 Adaptive Album Art Background**
   - **#2 Sleep Timer & Fade-Out**
   - **#3 Artists & Albums Hub + Go to Artist**
   - **#4 Spotify Swipe Gestures (Swipe-to-Queue & Artwork Skip)**
2. **Sprint 2 — Audio Power User:**
   - **#5 Audio Equalizer (EQ) & Playback Speed Control**
3. **Sprint 3 — Social & Portability:**
   - **#7 Shareable "Dynamics Wrapped" Card & Local Backup**
4. **Sprint 4 — Advanced Audio Architecture:**
   - **#6 Crossfade Dual-Deck Engine** *(memerlukan refactor `just_audio_background` -> custom `audio_service` handler)*

---

## Standar Pengujian Wajib Tiap Fitur

Sesuai ketentuan di [AGENTS.md](AGENTS.md), setiap implementasi fitur di atas harus ditutup dengan:
1. Unit / widget test baru di folder `test/` (Hive storage test, provider state test, widget interaction test).
2. `flutter analyze` menghasilkan **0 errors dan 0 warnings**.
3. `flutter test` seluruh suite lolos 100%.
4. Build verifikasi `flutter build apk --release` berhasil menghasilkan `.apk` siap install.
