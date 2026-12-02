# Dynamics — Kalcer Wrapped & Social Clout Blueprint (`v1.2.0`)

Dokumen ini adalah cetak biru pengembangan **Dynamics Wrapped & Social Validation Engine** agar hasil *share* Dynamics ke Instagram Story, WhatsApp Status, maupun X/Twitter memiliki **nilai gengsi (*social flex*), identitas selera musik (*"kalcer / underrated"*), dan validasi antar-teman yang nyata** — melampaui kartu statistik standar Spotify maupun kartu statis [wrapped_share_card.dart](../lib/ui/widgets/wrapped_share_card.dart) saat ini.

Seluruh rancangan tetap mematuhi prinsip di [AGENTS.md](AGENTS.md) dan [DESIGN.md](DESIGN.md): **Offline-First**, **Zero Ads**, **Non-Blocking IO**, serta memanfaatkan stack **Cloudflare Worker + D1** yang sudah aktif secara gratis.

---

## Ringkasan 4 Pengembangan Utama

| No | Pengembangan | Nilai Jual / Gengsi Sosial | Sifat Data | Estimasi File Terdampak |
|---:|---|---|---|---|
| 1 | **Multi-Template Poster "Flex-Worthy" (9:16)** | Format visual viral (*Struk Kasir*, *Festival Lineup*, *Editorial Vinyl Cover*) siap IG Story / WA Status | 100% Lokal (PNG 3x) | `lib/ui/widgets/wrapped_templates/*`, `wrapped_share_card.dart` |
| 2 | **"Kalcer Meter" & Music Persona Engine** | Skor *anti-mainstream / deep-cut*, *Listening Clock* ("Jam Rawan Overthinking"), dan *copywriting* witty | 100% Lokal (Hive) | `lib/models/user_profile.dart`, `lib/services/storage_service.dart`, `lib/providers/profile_provider.dart`, `lib/services/wrapped_analytics_service.dart` (baru) |
| 3 | **"Circle Ranking" Real-Time via Cloudflare D1** | Validasi nyata lintas user Dynamics: *"👑 #1 Pendengar Dewa 19 di Server Dynamics"* / *"Top 5% Circle"* | Hybrid (D1 Sync + Offline Fallback) | `cloudflare-worker/schema.sql`, `cloudflare-worker/src/index.ts`, `lib/services/cloud_sync_service.dart` |
| 4 | **Interactive Story Wrapped Mode (5 Slide)** | Pengalaman tap/swipe full-screen ala Spotify Wrapped di dalam aplikasi + tombol *Share* di tiap slide | Lokal + D1 Summary | `lib/ui/screens/wrapped_story_screen.dart` (baru), `lib/ui/screens/profile_screen.dart` |

---

## Kondisi Saat Ini (Baseline)

Berdasarkan kode saat ini:
- [user_profile.dart](../lib/models/user_profile.dart) baru menyimpan `displayName`, `bio`, `avatarPath`, dan `totalListeningSeconds`.
- `Song` baru mencatat `playCount` total tanpa mengetahui **jam berapa lagu diputar**, **lagu mana yang di-skip vs ditamatkan**, dan **seberapa unik selera user dibanding pendengar lain di server D1**.
- [wrapped_share_card.dart](../lib/ui/widgets/wrapped_share_card.dart) baru menghasilkan **1 template kartu statis** (`LISTENING TIME`, `TOTAL SONGS`, `TOP ARTIST`, `TOP 3 TRACKS`).

---

## 1. Multi-Template Poster "Flex-Worthy" (Format 9:16 Story)

### Konsep
Saat pengguna menekan tombol **Share Wrapped** di Profile Screen atau di akhir *Wrapped Story*, muncul pemilih template (*carousel / horizontal selector*) dengan ukuran poster proporsional IG Story & WA Status (**rasio 9:16**, di-render via `RepaintBoundary` pada `pixelRatio: 3.0` dan dibagikan lewat `share_plus`).

### 3 Pilihan Template Poster
1. **Template A — "Struk Kasir / Receiptify" (`DYNAMICS RECORDS`)**
   - **Visual:** Kertas struk termal (*warm off-white* `#F5F2EA` dengan teks hitam *monospaced* bergaya printer kasir, garis putus-putus `----------------`, serta *footer* barcode). **Catatan:** Ini adalah *export image card* khusus share (bukan UI layar utama), sehingga UI aplikasi tetap gelap `#121212` sesuai [DESIGN.md](DESIGN.md).
   - **Isi:**
     - Header: `DYNAMICS RECORDS — CABANG KUPANG / SIDOARJO` (atau nama profil user).
     - Daftar **Top 5–8 Tracks** sebagai item belanja, `QTY` = jumlah play, `PRICE` = durasi lagu (`04:16`).
     - Footer: `SUBTOTAL KALCER`, `TOTAL JAM TERBUANG`, dan pesan bawah: `THANK YOU FOR NOT LISTENING TO ADS`.
2. **Template B — "Festival Lineup Poster" (`DYNAMICS FEST`)**
   - **Visual:** Poster konser vertikal penuh gaya tipografi bertumpuk (*bold condensed uppercase* putih + aksen `#1ED760` + backdrop gradien gelap dari cover Top #1).
   - **Struktur Lineup (Otomatis dari Data Play User):**
     - **HEADLINER (Font Paling Besar):** Top 1–2 Artist (misal: *DEWA 19 • BIRU BARU*).
     - **MAIN STAGE:** Top 3–6 Artist (misal: *THE JANSEN • HINDIA • TULUS • BANDA NEIRA*).
     - **UNDERGROUND / LATE NIGHT STAGE:** Top 7–12 Artist atau artis ber-play jarang (*deep cuts*).
     - Footer: `LIVE EXCLUSIVELY IN [NAMA USER]'S HEADPHONES`.
3. **Template C — "Editorial Vinyl / Album Aura"**
   - **Visual:** Cover album Top Track #1 berukuran besar dengan bingkai piringan hitam (*vinyl disc peek*) dan latar gradien dinamis yang diekstrak langsung oleh `AlbumColorExtractor` ([color_extractor.dart](../lib/core/color_extractor.dart)).
   - **Isi:** Judul lagu + artis #1, badge **Kalcer Score**, *Peak Hour* (misal `"2 AM Listener"`), dan ringkasan `Top 3` di bagian bawah.

---

## 2. "Kalcer Meter" & Music Persona Engine (100% Lokal)

### Konsep
Menambahkan metrik psikologi mendengarkan musik secara lokal di Hive agar Wrapped tidak sekadar menampilkan angka mentah, tetapi mampu membaca **"karakter & tingkat kekalceran"** selera pengguna.

### Data Baru yang Dilacak di Lokal (`UserProfile` / `StorageService`)
Tambahkan field opsional (*backward-compatible* di `fromMap`) pada [user_profile.dart](../lib/models/user_profile.dart) dan `PlayerProvider`:
- `hourlyPlayBuckets` (`Map<int, int>` — kunci `0..23`): Setiap kali sebuah lagu lolos syarat `minListeningSecondsForPlayCount` (30 detik di [constants.dart](../lib/core/constants.dart)), increment jam lokal saat itu (`DateTime.now().hour`).
- `dailyTopTrackStreak` / `consecutiveSameTrackPlays` (`int`) & `peakObsessionSongId` (`String?`): Melacak rekor lagu yang paling sering di-repeat beruntun/dalam satu hari.
- `completedTrackCount` vs `earlySkipCount` (`int`): Menghitung **Loyalty / No-Skip Rate**.
- `recentPlayDays` (`List<String>` format `YYYY-MM-DD`): Menghitung **Listening Streak** (misal *"14 Hari Berturut-turut Pakai Dynamics"*).

### Rumus "Kalcer Score" & Penentuan Persona (`WrappedAnalyticsService`)
Semua dihitung murni di sisi klien (tetap jalan 100% saat *Airplane Mode*):

1. **Artist Diversity Score (0–35 poin):**
   - Rasio `jumlahArtisUnikYangDiputar / totalPlayCount` dan sebaran artis di `Top 10`.
   - Makin merata & banyak eksplorasi artis non-tunggal → skor makin tinggi.
2. **Deep Cut & Underrated Index (0–40 poin):**
   - Jika online/tersinkron D1: lagu yang *circle play*-nya rendah di server tetapi sering diputar oleh user mendapat bobot *Rare/Deep Cut* lebih tinggi.
   - Jika offline murni: perbandingan rasio lagu yang *playCount*-nya tinggi terhadap total artis di library lokal + persentase track di luar top-3 terpopuler library.
3. **No-Skip Loyalty & Night-Owl Factor (0–25 poin):**
   - Persentase lagu yang diputar sampai melewati 75% durasi (`Loyalty Rate`) + variasi sesi malam/eksplorasi.

### Contoh Output Label & Copywriting Dinamis
- **Skor `80–100`:** `KALCER PURIST` — *"Seleramu terlalu spesifik untuk dimengerti algoritma mainstream."*
- **Skor `60–79`:** `INDIE CONNOISSEUR` — *"Setengah playlist kamu isinya band yang bikin orang nanya: 'ini siapa?'"*
- **Skor `35–59`:** `BALANCED EXPLORER` — *"Tahu lagu viral, tapi masih nyimpen track andalan buat jam 1 pagi."*
- **Listening Clock Badges (berdasar `hourlyPlayBuckets`):**
  - `00:00 – 04:59` dominan → **`2 AM OVERTHINKER`** (*"X% lagumu diputar lewat tengah malam."*)
  - `05:00 – 10:59` dominan → **`MORNING COMMUTER`**
  - `18:00 – 23:59` dominan → **`NIGHT DRIVE SPECIALIST`**
- **Obsession Card:**
  - *"Kamu memutar **[Judul Lagu]** sebanyak **[N] kali**. Lagi fase apa nih?"*

---

## 3. "Circle Ranking" Real-Time via Cloudflare D1 (Validasi Sosial Nyata)

### Konsep
Spotify punya kalimat sakti: **"You're in the top 0.1% of listeners worldwide."**
Karena Dynamics dipakai dalam satu ekosistem/circle (Rey, Nabil, Dea, dkk.) yang sudah terhubung ke satu **Cloudflare Worker + D1**, kita bisa menghadirkan fitur serupa secara **nyata dan live** tanpa biaya server tambahan.

### Skema Tambahan di `cloudflare-worker/schema.sql`
Tabel existing `tracks` di [schema.sql](file:///c:/Users/Rey%20Cannavaro/dynamics/cloudflare-worker/schema.sql) tetap utuh; tambahkan dua tabel baru:

```sql
-- Mencatat agregat play per profil user pada tiap lagu/artis di circle Dynamics
CREATE TABLE IF NOT EXISTS circle_listener_stats (
  listener_id TEXT NOT NULL,      -- UUID lokal per install atau slug nama profil
  display_name TEXT NOT NULL,     -- Nama profil saat ini (misal: "Rey", "Nabil", "Dea")
  track_id TEXT NOT NULL,
  artist_name TEXT NOT NULL,
  play_count INTEGER NOT NULL DEFAULT 0,
  total_seconds INTEGER NOT NULL DEFAULT 0,
  last_played_at INTEGER NOT NULL,
  PRIMARY KEY (listener_id, track_id)
);

CREATE INDEX IF NOT EXISTS idx_circle_artist ON circle_listener_stats(artist_name, play_count DESC);
CREATE INDEX IF NOT EXISTS idx_circle_track ON circle_listener_stats(track_id, play_count DESC);
```

### Endpoint Cloudflare Worker Baru
1. **`POST /api/stats/play`**
   - Dipanggil *fire-and-forget* oleh client saat sebuah lagu melewati 30 detik pemutaran (gagal/offline diabaikan tanpa error UI; boleh di-batch di queue lokal agar hemat request).
   - Payload JSON: `{ listenerId, displayName, trackId, artistName, playedSeconds }`.
   - Worker melakukan `INSERT ... ON CONFLICT DO UPDATE SET play_count = play_count + 1, total_seconds = total_seconds + ...`.
2. **`GET /api/stats/wrapped-circle?listenerId=...`**
   - Mengembalikan ringkasan validasi sosial untuk pengguna tersebut:
     - **Top Artist Rank di Circle:** misal `rank: 1`, `totalListenersForArtist: 6`, `percentileLabel: "#1 Listener in Dynamics"`, `artist: "Dewa 19"`.
     - **Rarest Obsession Track:** lagu yang punya `play_count` tinggi di user ini, namun total pendengarnya paling sedikit di D1 (contoh: *"Cuma kamu yang muter Biru Baru - Kalah Lagi minggu ini"*).
     - **Circle Shared Taste / Twin:** (opsional) kecocokan selera dengan teman lain (`"Selera musikmu 78% mirip dengan Nabil"`).

### Privacy & Offline-First Guardrail
- Berikan toggle **"Share Anonymous Stats to Circle Leaderboard"** di `ProfileScreen` (default `ON` untuk cloud tracks, bisa dimatikan kapan saja).
- Lagu lokal pribadi yang tidak ada di R2/D1 **tidak perlu** mengirim judul ke server (atau hanya mengirim jika memang lagu dari katalog D1), menjaga privasi file lokal user.
- Saat offline, `WrappedStoryScreen` dan semua poster tetap 100% jalan menggunakan data Hive lokal; bagian *Circle Badge* otomatis menyembunyikan diri atau menampilkan cache D1 terakhir.

---

## 4. Interactive Story Wrapped Mode (5-Slide Animasi ala IG Story)

### Konsep
Mengubah pengalaman membuka Wrapped dari sekadar scroll kartu statis menjadi pengalaman **5-slide full-screen interaktif (`WrappedStoryScreen`)** yang dipicu lewat tombol **"Play Your Wrapped"** di `ProfileScreen`.

### Alur 5 Slide
- Navigasi ala Instagram Story: bar progres segmentasi di paling atas (`5 bar`), tap sisi kanan untuk lanjut, tap sisi kiri untuk mundur, atau tekan-tahan untuk pause animasi.
- **Slide 1 — Intro & Sound Aura:**
  - Animasi gradien hidup dari 3 warna album teratas (`AlbumColorExtractor`) + total menit mendengarkan + streak hari aktif.
- **Slide 2 — Your Top Artist & Circle Crown:**
  - Foto/cover Top Artist besar + total play + (jika tersedia dari D1) mahkota validasi: **`#1 LISTENER IN DYNAMICS CIRCLE`**.
- **Slide 3 — Listening Clock & Late Night Habits:**
  - Grafik mini 24-jam (*bar chart* achromatic dengan highlight `#1ED760` pada jam puncak) + badge waktu (`2 AM OVERTHINKER` / `NIGHT DRIVE`).
- **Slide 4 — The Kalcer Verdict & Obsession:**
  - Angka besar **Kalcer Score (contoh: `84%`)**, tipe persona, dan lagu paling sering di-repeat beruntun beserta kalimat satir/witty.
- **Slide 5 — Final Flex Poster Selector:**
  - Langsung memilih di antara 3 template poster (*Struk Kasir*, *Festival Lineup*, *Editorial Vinyl*) + tombol **Save to Gallery / Share to Story**.
- **Catatan UX Penting:** Setiap slide (Slide 1 sampai Slide 5) dilengkapi tombol kecil **"Share Slide Ini"** di kanan bawah agar user bisa share momen spesifik (misalnya cuma mau pamer *Kalcer Score* atau *#1 Listener Dewa 19* ke WA Status).

---

## Rencana Eksekusi Bertahap (Roadmap ke `v1.2.0`)

### Fase 1 — Analytics Lokal & Multi-Template Poster (Target Cepat `v1.2.0-beta`)
1. Perbarui `UserProfile` & `StorageService` untuk mencatat `hourlyPlayBuckets`, `consecutiveSameTrackPlays`, `completedTrackCount`, `earlySkipCount`, dan `recentPlayDays`.
2. Buat `WrappedAnalyticsService` untuk menghitung *Kalcer Score*, *Persona*, *Listening Clock*, dan *Festival Lineup tiers*.
3. Implementasikan 3 template poster baru (*Receiptify*, *Festival Lineup*, *Editorial Vinyl*) dengan ekspor PNG 9:16 berkualitas tinggi.
4. Uji unit untuk perhitungan skor, backward-compatibility Hive lama (`fromMap`), dan widget test rendering ke-3 template.

### Fase 2 — Interactive Story Wrapped (`v1.2.0`)
1. Bangun `WrappedStoryScreen` (5 slide interaktif + progress bar atas + tombol *Share Slide*).
2. Hubungkan tombol **"Play Your Wrapped"** dan **"Choose Poster Style"** di [profile_screen.dart](../lib/ui/screens/profile_screen.dart).

### Fase 3 — Circle Ranking & Leaderboard via Cloudflare D1 (`v1.2.1`)
1. Terapkan migrasi [schema.sql](../cloudflare-worker/schema.sql) (`circle_listener_stats`) ke Cloudflare D1.
2. Deploy endpoint `/api/stats/play` & `/api/stats/wrapped-circle` di `cloudflare-worker`.
3. Integrasikan sync asinkron di `CloudSyncService` & `PlayerProvider` beserta toggle privasi di `ProfileScreen`.
4. Rilis simultan **Android APK**, **Windows Desktop ZIP**, dan **iOS IPA** lewat GitHub Actions + tag `v1.2.0` / `v1.2.1`.

---

## Kriteria Verifikasi Sebelum Rilis
- [ ] `flutter analyze --no-pub` → **0 issues**.
- [ ] Backward compatibility teruji: data profil versi `v1.1.1` yang belum memiliki field `hourlyPlayBuckets` tetap termuat tanpa crash.
- [ ] Offline resilience teruji: `WrappedStoryScreen` dan ekspor ke-3 poster berjalan mulus saat perangkat tidak terhubung internet.
- [ ] Export PNG 9:16 terbaca tajam (tidak terpotong/overflow di ukuran layar HP kecil maupun desktop).
