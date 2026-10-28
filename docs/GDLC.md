# Game Development Life Cycle (GDLC) — Mirage Realms: Team Intro

Tahapan mengikuti GDLC dari video mata kuliah: **Initiation → Pre-production → Production → Testing (Alpha) → Beta → Release**. Setiap tahap dicatat dengan *output* dan bukti yang ditampilkan di video.

| Tahap | Tanggal | Output | Bukti di video |
|---|---|---|---|
| Initiation | 24–26 Okt 2026 | Konsep, pembentukan tim, pembagian peran | Screenshot GMeet, grup WA |
| Pre-production | 26 Okt | GDD, desain level, papan Trello, repo GitHub | `docs/GDD.md`, Trello, GitHub |
| Production | 26–27 Okt | Game: peta, gerak, anggota, kartu, UI, multiplayer | Godot editor, commit & PR |
| Testing (Alpha) | 27 Okt | Laporan uji, bug tercatat & diperbaiki | `docs/test-report.md`, kartu Trello *Bug* |
| Beta | 27 Okt | Uji oleh anggota tim & teman, multiplayer LAN | Rekaman 2 instance |
| Release | 28 Okt | Build final, video 15–20 menit di GDrive | Link GDrive, form pengumpulan |

## 1. Initiation

- **Ide:** micro game perkenalan tim bergaya MMORPG 2D *Mirage Realms*, karena tampilan pixel 16 px dan sistem gerak per-tile cocok untuk skala mikro.
- **Brief dosen:** maks. 3 orang (programmer, artist, project+level); setiap anggota diperkenalkan dengan nama, NIM, dan foto wajah pixel; pengembangan wajib kolaboratif (GitHub + Trello); video 15–20 menit; deadline Rabu 28 Oktober 2026.
- **Keputusan awal:** Godot 4.7.1, satu project, aset asli Mirage Realms dengan izin pemilik.

## 2. Pre-production

- **GDD** ([GDD.md](GDD.md)) mengikuti template Unity: konsep, mekanik, UI, art, teknis, scope.
- **Desain level** ([level-design.md](level-design.md)): peta 60×60, zona, alur pemain, daftar tile.
- **Scope dikunci:** yang di luar scope (combat, inventori, quest, dll.) dimasukkan ke kolom *Backlog* Trello agar keputusan terlihat.
- **Riset aset:** atlas tile Mirage dibangun ulang dari 1.990 tile hasil ekstraksi (16 px, margin 1, jarak 2). Format `.map` Mirage diurai sebagian (header 14 byte: versi `int64`, lebar & tinggi `u16` = 1000, lalu sel 16 byte), tetapi pemetaan ID tile ke atlas tidak cocok dalam batas waktu 2 jam → peta dicat manual.
- **Workflow:** repo GitHub dengan branch per fitur dan PR ke `main`; Trello dengan kolom Backlog, To Do, In Progress, Review, Testing, Done ([workflow.md](workflow.md)).

## 3. Production

Urutan pengerjaan (setiap baris = satu branch + PR):

1. `feature/core-grid` — `Grid` (batas peta, walkability, aturan langkah), `Occupancy` (1 entitas per tile), data anggota JSON.
2. `feature/world-map` — atlas & TileSet dengan custom data `walkable`, peta 60×60, marker spawn.
3. `feature/player-members-card` — pemain per-tile, anggota, kartu kedekatan, HUD, layar awal.
4. `feature/multiplayer` — ENet opsional, server otoritatif, interest management, save JSON.
5. `docs/submission` — dokumen GDD, GDLC, desain level, laporan uji, workflow.

Prinsip: **single-player selesai dulu**, multiplayer ditambahkan tanpa mengubah jalur offline.

## 4. Testing (Alpha)

Pengujian fungsional dan visual dengan alat screenshot otomatis (`tools/capture.tscn`) dan dua instance untuk multiplayer. Hasil dan bug di [test-report.md](test-report.md). Bug dicatat sebagai kartu Trello berlabel *Bug*, diperbaiki di branch `fix/...`, lalu di-merge.

## 5. Beta

- Anggota tim memainkan build dan mengisi data asli (nama, NIM, foto).
- Uji multiplayer LAN di dua komputer berbeda (Host + Join).
- Masukan dicatat di Trello; perbaikan kecil langsung di branch `fix/...`.

## 6. Release

- Build final di `main`, tag `v1.0`.
- Video demo 15–20 menit dari perspektif tiap anggota (Godot, GitHub, Trello) + demo game, diunggah ke Google Drive (akses *Viewer*), link dikirim lewat form.
- Screenshot GMeet sebagai bukti kerja kelompok.
