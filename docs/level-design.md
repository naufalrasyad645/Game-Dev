# Desain Level — Mirage Town

## 1. Ringkasan

| | |
|---|---|
| Ukuran | 60×60 tile, 16 px per tile (960×960 px) |
| Kamera | Mengikuti pemain, zoom 2 → terlihat 20 × 11,25 tile; dibatasi tepi peta |
| Layer | `Ground` = tile penuh (rumput, jalan, batu, air, dinding); `Decor` = objek transparan di atasnya (semak, obor) |
| Marker | `Spawn`, `Member1`, `Member2`, `Member3` (node `Markers`, bisa digeser di editor) |
| Sumber | Dicat awal oleh `tools/build_world.gd`, lalu disempurnakan manual di editor |

![Peta penuh](screenshots/map_full.png)

## 2. Zona

| Zona | Posisi (tile) | Fungsi |
|---|---|---|
| Batas semak | Cincin 2 tile, semak 2×1 utuh | Menahan pemain di dalam peta, framing visual |
| Jalan silang | Baris 29–30 dan kolom 29–30 | Mengarahkan pemain dari tepi ke alun-alun |
| Alun-alun | 23–36 × 23–36, karpet merah 28–31 | Titik fokus; anggota berdiri di sini |
| Obor | 4 sudut alun-alun (Decor, animasi 3 frame) | Penanda alun-alun, penghalang |
| Kolam | Elips pusat (14, 14), radius 6×4 | Landmark barat laut, penghalang |
| Pondok | 42–50 × 8–14, pintu di sisi selatan | Landmark timur laut, ruang eksplorasi |
| Padang | 16 gerombol semak, 180 bunga, 14 batu (seed 2026) | Variasi visual & penghalang kecil |

## 3. Alur pemain

1. Pemain muncul di tile anggota yang dipilih (R-12) — atau posisi save terakhir.
2. Dua anggota lain berdiri di alun-alun: Member1 (26, 26), Member2 (33, 26), Member3 (30, 34).
3. Masuk radius 2 tile → kartu muncul; E → panel detail.
4. Opsional: eksplorasi kolam, pondok, padang; chat dengan pemain lain.

Jarak antar-anggota 7–8 tile (±2 detik jalan), cukup untuk merasakan gerak per-tile dan histeresis kartu tanpa membosankan.

## 4. Palet tile

Koordinat atlas `(kolom, baris)` pada `assets/mirage/tiles.png`.

| Tile | Atlas | Layer | Walkable |
|---|---|---|---|
| Rumput | (1, 53) | Ground | Ya |
| Bunga | (4, 46), (4, 54), (5, 55), (0, 49) | Ground | Ya |
| Jalan tanah | (4, 32) | Ground | Ya |
| Batu alun-alun | (6, 32) | Ground | Ya |
| Karpet merah | (2, 29) | Ground | Ya |
| Lantai kayu | (9, 42) | Ground | Ya |
| Air | (4, 28) | Ground | Tidak |
| Batu | (3, 37) | Ground | Tidak |
| Dinding bata | (3, 48) | Ground | Tidak |
| Semak 2×1 (kiri + kanan) | (1,38)+(2,39), (17,55)+(0,37), (16,48)+(17,49), (14,46)+(15,47) | Decor | Tidak |
| Obor (3 frame) | (4, 31) → (5, 32) → (6, 33) | Decor | Tidak |

Pasangan semak dicocokkan dari piksel tepinya; tiap potongan transparan sebagian dan harus dipasang **utuh** (kiri lalu kanan) di atas rumput. Semua 1.989 tile lain tersedia di TileSet dengan `walkable = true`.

## 5. Aturan teknis level

- Walkability dibaca dari custom data `walkable`, bukan collision → tidak ada physics body (R-11).
- Sel diblokir jika **salah satu** layer berisi tile dengan `walkable = false`.
- Tile transparan (semak, obor, objek lain) selalu di `Decor` di atas tile penuh; di `Ground` latarnya akan bolong.
- Satu entitas per tile: anggota dan pemain saling menghalangi.
- Marker yang jatuh di tile penghalang otomatis digeser ke tile kosong terdekat (`Grid.find_free_cell`).

## 6. Cara mengedit

1. Buka `client/world.tscn`.
2. Pilih layer `Ground` atau `Decor` → cat dengan tile dari panel TileSet.
3. Geser marker di node `Markers` untuk memindahkan spawn atau posisi anggota.
4. Obor baru di `Decor` otomatis ikut beranimasi.
5. **Jangan** jalankan ulang `tools/build_world.gd` setelah mengecat manual — generator menimpa peta.
