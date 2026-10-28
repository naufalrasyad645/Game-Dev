# Laporan Pengujian — Mirage Realms: Team Intro

Lingkungan: Windows 11, Godot 4.7.1 (GL Compatibility), viewport 640×360 (jendela 1280×720).

**Alat uji:**
- `godot --headless --path . res://tests/test_rules.tscn` — 65 cek otomatis terhadap aturan R-xx di `mechanics.md` (exit code 0 = lulus).
- `tools/capture.tscn` — screenshot otomatis, simulasi langkah/E/chat, mode host/join untuk uji multiplayer dengan beberapa instance, mencetak posisi akhir dan tabel okupansi.

## 1. Uji otomatis (aturan R-xx)

Hasil terakhir: **65/65 PASS, exit code 0** (26 Oktober 2026).

| Kelompok | Cek | Hasil |
|---|---|---|
| R-03 durasi | 10 durasi semuanya kelipatan tick 0,05 s | PASS |
| §1, R-22 | Viewport 640×360, 20 tile lebar, pixel snap aktif | PASS |
| R-04, R-07, R-10, R-11 | Luar peta / air / tile terisi ditolak; urutan cek tetap; walkability dari custom data | PASS |
| R-01, R-02 | Sel logis pindah di awal langkah, posisi piksel masih interpolasi | PASS |
| R-05, R-06, R-09 | Langkah ditolak tetap menoleh; antrean maks 2 dan dikosongkan; arah dari input terakhir | PASS |
| R-14 – R-16, R-19 | Chebyshev, histeresis 2/3, seri → id terkecil, pin tutup sendiri di atas 4 | PASS |
| T-13 | Spam E saat cooldown tidak mengubah state | PASS |
| R-20 | Kartu memuat wajah, nama, NIM, peran | PASS |
| §10, R-27 | Save menyimpan semua field; tile luar peta/terblokir diperbaiki ke spawn | PASS |
| R-30 | Perhitungan bucket AOI | PASS |
| R-13 | Pilihan anggota tersimpan di `user://session.json` | PASS |
| R-12, R-21, R-23, R-24 | Anggota yang dimainkan hilang dari alun-alun; batas kamera; HUD di CanvasLayer; chat menahan gerak | PASS |

## 2. Kasus tepi (spec §14)

| ID | Kasus | Diharapkan | Hasil | Status |
|---|---|---|---|---|
| T-01 | Jalan ke 4 sudut peta | Tertahan | Cek otomatis luar-peta + sudut dikelilingi semak pembatas 2 tile | Lulus |
| T-02 | Menabrak pohon dari 4 sisi | Tertahan, tetap menoleh | Aturan diuji otomatis (R-04/R-05); 4 sisi fisik dicek manual saat rekaman | Pending |
| T-03 | Menabrak anggota dari 4 sisi | Tertahan, kartu tetap muncul | Tertahan dari kiri & kartu muncul (screenshot); 3 sisi lain manual | Pending |
| T-04 | Tahan dua tombol bergantian | Antrean, tanpa langkah ganda | Logika antrean diuji otomatis; tombol fisik manual | Pending |
| T-05 | Tahan tombol ke dinding | Menoleh, tanpa getar, antrean tidak tumbuh | Ulang permintaan dibatasi 1 tick, antrean dikosongkan (otomatis) | Lulus |
| T-06 | Tepat 2 tile | Kartu muncul | Otomatis + screenshot `card_near.png` | Lulus |
| T-07 | Tepat 3 tile | Kartu tidak muncul (dari jauh) | Otomatis — lihat interpretasi 2 di `mechanics.md` | Lulus |
| T-08 | Bolak-balik di batas 2/3 | Tidak berkedip | Histeresis diuji otomatis | Lulus |
| T-09 | Dua anggota dalam jangkauan | Terdekat saja, seri → id | Otomatis | Lulus |
| T-10 | Pin lalu menjauh | Tutup sendiri | Tetap di jarak 4, tutup di 5 — interpretasi 3 | Lulus |
| T-11 | Pin lalu berjalan | Gerak tetap jalan | Dari (31,26) ke (31,23) dengan panel terbuka (screenshot `pinned_walk.png`) | Lulus |
| T-12 | Mengetik chat sambil tahan W | Mengetik, tidak bergerak | Otomatis (R-24) | Lulus |
| T-13 | Spam E | State tidak rusak | Otomatis | Lulus |
| T-14 | Dua klien masuk tile yang sama | Satu menang, satu ditolak | 6 kali uji 2 instance: selalu tepat satu di (30,26); yang kalah ditolak server/prediksi (log `SRV … REFUSED`) | Lulus |
| T-15 | Putus lalu masuk lagi | Posisi dipulihkan dari save | Klien keluar di (30,26) → `save_m2.json` berisi (30,26) → klien baru muncul di (30,26) | Lulus |
| T-16 | Hapus file save | Layar awal muncul, game tetap jalan | Tanpa `session.json` layar awal tampil; tanpa `save_*.json` pemain muncul di tile anggotanya | Lulus |

## 3. Bug yang ditemukan & diperbaiki

| ID | Bug | Penyebab | Perbaikan | Status |
|---|---|---|---|---|
| B01 | Font buram | Antialiasing font aktif | Import font tanpa antialiasing/hinting/subpixel | Fixed |
| B02 | Rumput belang | Beberapa "variasi rumput" ternyata tile transisi | Hanya rumput polos (1,53) | Fixed |
| B03 | Nama menutupi sprite tetangga | Label di-y-sort bersama aktor | Name tag dipindah ke overlay layar | Fixed |
| B04 | Kotak abu-abu di atlas | Latar abu-abu untuk tile hilang | Atlas dibangun ulang transparan | Fixed |
| B06 | Klien bisa melewatkan pesan spawn | `hello` terkirim sebelum peta siap | `Net.enter_world()` | Fixed |
| B07 | Handler disconnect ganda | `connect` di setiap `host()` | Cek `is_connected` | Fixed |
| B08 | **Jalan bolak-balik / sprite kebalik** | Animasi samping memakai frame 7→8→9→6 (kiri dan kanan bergantian) lalu di-`flip_h` lagi saat hadap kanan | Frame diverifikasi dengan perbandingan piksel (8 = cermin 6, 9 = cermin 7): kiri 6/7, kanan 8/9, tanpa flip | Fixed |
| B09 | **Semak terbalik / tidak nyambung** | Semak adalah gundukan 2×1 transparan yang dipasang sebagai tile utuh acak di layer tanah | Pasangan kiri/kanan dicocokkan dari piksel tepi; dipasang utuh di layer Decor di atas rumput | Fixed |
| B10 | Obor berlatar bolong | Obor = 3 frame api transparan, dipasang di layer tanah | Dipindah ke Decor di atas batu + dianimasikan 3 frame | Fixed |
| B11 | Nama dua karakter berdempetan menyatu | Tag bersentuhan tepat tanpa jarak | Jarak minimum 4 px, tag digeser ke samping | Fixed |
| B12 | Kartu kecil menutupi pemain saat panel pin terbuka | Kartu dan panel tampil bersamaan | Kartu disembunyikan selama PINNED | Fixed |
| B13 | "NIM NIM belum diisi" | Placeholder sudah memuat kata NIM | Data placeholder diganti "belum diisi" | Fixed |
| B14 | `render_map` macet | Masih memakai `Grid.TILE_SIZE` setelah konstanta pindah ke `Constants` | Memakai `Constants.map_pixels()` | Fixed |

## 4. Validasi server

| Cek | Implementasi |
|---|---|
| Arah valid | `abs(x)+abs(y) == 1` |
| Posisi asal | Sel asal harus sama dengan catatan server |
| Tile tujuan | Urutan tetap: dalam peta → walkable → kosong |
| Urutan intent | `seq` harus naik; duplikat dibuang |
| Kecepatan | Langkah berikutnya baru diterima setelah 5 tick (jalan) / 3 tick (lari), toleransi 1 tick |
| Antrean | Maks 2 intent per pemain di server; kelebihan dijawab penolakan |

## 5. Catatan

- Data anggota 2 dan 3 masih placeholder (nama, NIM, foto, detail).
- Uji multiplayer memakai beberapa instance di satu komputer; uji dua komputer di tahap Beta.
