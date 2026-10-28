# Game Design Document — Mirage Realms: Team Intro

Struktur mengikuti *Game Design Document Template* (Unity). Versi 1.1 — 26 Oktober 2026.
Aturan mekanik yang mengikat build ada di [mechanics.md](mechanics.md) (spec v1.0 + status implementasi); jika berbeda, `mechanics.md` yang berlaku.

## 1. Project Overview

| | |
|---|---|
| **Judul** | Mirage Realms: Team Intro |
| **Genre** | Micro game perkenalan tim, gaya top-down MMORPG 2D |
| **Platform** | PC (Windows), Godot 4.7.1, renderer GL Compatibility |
| **Target** | Dosen & mahasiswa mata kuliah; pemain kasual |
| **Durasi main** | 2–5 menit |
| **Referensi utama** | *Mirage Realms* (HarveyDogs Ltd) — estetika, gerak per-tile, nama di atas karakter, chat |

### 1.1 Konsep

Pemain memilih salah satu anggota tim dan masuk ke kota kecil bergaya *Mirage Realms* sebagai anggota itu. Dua anggota lain berdiri di alun-alun. Saat pemain berada dalam 2 tile dari seorang anggota, kartu muncul di atas kepalanya berisi foto wajah pixel, nama, NIM, dan peran. Tombol E membuka panel besar dengan detail pribadi. Bisa dimainkan sendiri atau bersama (LAN).

### 1.2 Tujuan desain

1. Memenuhi brief: setiap anggota diperkenalkan dengan **nama, NIM, dan foto wajah pixel**.
2. Terasa seperti *Mirage Realms*: grid 16 px, gerak per-tile, sprite asli, nama di atas karakter, chat.
3. Skala mikro yang selesai dalam ±2,5 hari, dengan arsitektur MMO nyata (server otoritatif, prediksi klien, *interest management*).

## 2. Gameplay

### 2.1 Core loop

Pilih anggota → berjalan di kota → dekati anggota lain → baca kartu → (E) buka panel → lanjut ke anggota berikutnya → (opsional) chat dengan pemain lain.

### 2.2 Mekanik

| Mekanik | Aturan | Fidelity |
|---|---|---|
| Gerak per-tile | 1 tile per langkah, 4 arah; jalan 0,25 s, lari (Shift) 0,15 s; antrean input 2 arah | `MATCH` (durasi `APPROX`) |
| Tabrakan | Urutan tetap: batas peta → `walkable` dari custom data tile → okupansi; satu entitas per tile | `MATCH` |
| Menoleh | Langkah yang ditolak tetap memutar arah hadap | `MATCH` |
| Identitas | Pemain mengambil tile & sprite anggota yang dipilih; sosok statis anggota itu hilang dari alun-alun; pilihan diingat | `NEW` |
| Kartu kedekatan | IDLE → NEAR (≤ 2 tile, Chebyshev) → PINNED (E) → COOLDOWN 0,2 s; keluar NEAR saat > 3 tile; satu kartu, terdekat menang, seri → id terkecil; pergantian kartu *cross-fade* | `NEW` |
| Panel pin | Tengah bawah, wajah 4x, nama, NIM, peran, satu baris detail; tutup sendiri di atas 4 tile; gerak tetap jalan | `NEW` |
| Chat | Enter buka/kirim, Esc batal; gelembung 4 s di atas kepala; log 5 baris; online: diteruskan ke pemain dalam 24 tile | `APPROX` |
| Kamera | Mengikuti pemain, smoothing 8, deadzone 48×32 px, dibatasi tepi peta | `APPROX` |
| Save | `user://save_<member>.json` (tile, arah, waktu main) ditulis server/solo setiap 60 s dan saat keluar; tile rusak diperbaiki ke spawn | `APPROX` |
| Multiplayer | Host = server otoritatif 20 Hz; klien kirim intent `(seq, dir, run)`, memprediksi langkahnya, dikoreksi server | `APPROX` |

### 2.3 Kontrol

| Input | Aksi |
|---|---|
| WASD / panah | Berjalan |
| Shift (tahan) | Lari |
| E | Pin / tutup panel anggota |
| Enter | Buka chat / kirim |
| Esc | Batal chat → tutup panel → kembali ke layar awal |
| Mouse | Memilih mode dan anggota di layar awal |

## 3. Setting & Karakter

**Setting:** *Mirage Town* — padang rumput berbatas semak, jalan tanah bersilang, alun-alun batu dengan karpet merah dan empat obor menyala, kolam di barat laut, pondok bata di timur laut.

| Anggota | Peran (brief) | Sprite Mirage |
|---|---|---|
| Vijaypal Singh Brara (240533607845) | Programmer | Pendekar pedang (`sprite-14`) |
| Anggota 2 *(menunggu data)* | Artist | Pemanah (`sprite-27`) |
| Anggota 3 *(menunggu data)* | Project + Level | Penyihir ungu (`sprite-69`) |

Data diisi lewat `shared/data/members.json` (nama, NIM, peran, detail) dan `tools/pixelate_face.py` (foto 32×32 px); kode tidak bergantung pada data itu.

## 4. Level

Satu peta 60×60 tile (16 px). Detail di [level-design.md](level-design.md).

## 5. Antarmuka (UI)

Viewport 640×360, kamera zoom 2 (terlihat 20 × 11,25 tile), *stretch mode* `viewport`, *aspect* `keep`. Teks, name tag, kartu, dan gelembung digambar di lapisan layar 1x agar font pixel tetap tajam.

| Elemen | Posisi | Isi |
|---|---|---|
| Identitas | Kiri atas | `You are <nama> (<NIM>)` |
| Koneksi | Kanan atas | `SOLO` / `HOST` / `CLIENT <id>` + jumlah pemain |
| Petunjuk kontrol | Kiri bawah | Memudar setelah 10 s |
| Log chat + input | Kiri bawah | 5 baris terakhir |
| Kartu anggota | Di atas kepala anggota | Wajah 2x (64 px), nama, NIM, peran |
| Panel pin | Tengah bawah | Wajah 4x (128 px), nama, NIM, peran, detail |

![Layar awal](screenshots/start.png)

![Kartu muncul di 2 tile](screenshots/card_near.png)

![Panel pin](screenshots/pinned.png)

![Chat](screenshots/chat.png)

## 6. Art & Audio

- **Tile:** atlas Mirage Realms 16×16 px; 1.989 tile di TileSet. Objek transparan (semak 2×1, obor 3 frame) di layer `Decor` di atas tile penuh.
- **Karakter:** strip 11 frame 18×18 px, urutan diverifikasi dengan perbandingan piksel — 0 diam atas, 1–2 langkah atas, 3 diam bawah, 4–5 langkah bawah, 6–7 kiri, 8–9 kanan (8/9 = cermin 6/7), 10 rebah. Tanpa `flip_h`. Animasi digerakkan langkah, bukan timer.
- **Audio:** tidak ada (di luar scope, spec §15).

## 7. Teknis

| Keputusan | Alasan |
|---|---|
| Godot 4.7.1, `TileMapLayer` | Engine mata kuliah; `TileMap` diganti sejak 4.3 |
| Semua angka di `shared/constants.gd` | Spec §11; tidak ada angka di tempat lain |
| Aturan langkah di `Grid.check_step/resolve_step` tanpa render | Dipakai solo, host, dan prediksi klien |
| Logika kartu di kelas murni `Proximity` | Bisa diuji tanpa scene |
| Walkability dari custom data TileSet | Peta bisa dicat ulang tanpa menyentuh kode |
| ENet + `@rpc`, bukan protokol Mirage | Protokol asli (Java NIO biner) tidak diperlukan |
| Interest management: bucket `floor(tile/24)`, pelanggan 3×3 bucket | Klien hanya menerima spawn/despawn di sekitarnya |
| Prediksi klien + koreksi server | Gerak terasa instan; server selalu menang |

## 8. Scope & sistem MMO (R-34)

| Sistem | Status |
|---|---|
| Gerak per-tile, tabrakan, satu entitas per tile | **Di slice** |
| Kartu & panel anggota (`NEW`) | **Di slice** |
| Chat lokal (gelembung + log, AOI) | **Di slice** |
| Multiplayer LAN, prediksi, interest management, save server | **Di slice** |
| Combat (real-time, cooldown, melee/ranged/spell) | Hanya di kertas |
| Health / mana (regen di luar combat) | Hanya di kertas |
| XP / level (kurva di JSON) | Hanya di kertas |
| Stat (STR/DEF/MAG/SPD) | Hanya di kertas |
| Skill (hotbar ±8, cooldown, mana) | Hanya di kertas |
| Inventori (grid tetap, stack) | Hanya di kertas |
| Equipment + paperdoll | Hanya di kertas |
| Toko NPC, mata uang | Hanya di kertas |
| Quest & dialog multi-halaman | Hanya di kertas |
| Mob + tabel spawn + respawn | Hanya di kertas |
| Kematian & respawn | Hanya di kertas |
| Trade dua pihak | Hanya di kertas |
| Party (XP & loot bersama) | Hanya di kertas |
| Guild | Hanya di kertas |
| Banyak peta + warp tile | Hanya di kertas (format `.map` Mirage sudah diurai sebagian: header 14 byte, 1000×1000 sel × 16 byte) |
| Kanal chat (lokal/global/whisper/party) | Hanya di kertas (hanya lokal yang dibuat) |

## 9. Tim & Peran

| Peran (brief) | Tanggung jawab | Anggota |
|---|---|---|
| Programmer | Grid, gerak, kartu, multiplayer, tes otomatis | Vijaypal Singh Brara |
| Artist | Foto wajah pixel, pemilihan tile & sprite, tampilan UI | Anggota 2 |
| Project + Level | Trello, jadwal, desain & pengecatan peta, dokumen | Anggota 3 |

## 10. Provenance aset

| Aset | Sumber | Lisensi / izin |
|---|---|---|
| Tile & sprite karakter | *Mirage Realms* © Liam Stewart / HarveyDogs Ltd | Dipakai untuk tugas kuliah dengan izin tertulis pemilik (simpan email di `docs/permission-liam.*`). **Bukan CC0**; tidak untuk distribusi publik. |
| Referensi logika | Mirage Source v3.0.3 (github.com/carlislefox/Mirage-Source-v3.0.3), dipublikasikan pemilik "for reference only" | Referensi desain |
| Font | Kenney Mini Square (kenney.nl) | CC0 |
| Kode | Ditulis untuk proyek ini | — |
