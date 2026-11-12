# Mirage Realms: Team Intro

Micro game perkenalan tim (Godot 4.7.1) bergaya MMORPG 2D *Mirage Realms*. Pemain memilih anggota tim, berjalan di kota Mirage per-tile, dan mendekati anggota lain untuk melihat kartu berisi **foto wajah pixel, nama, NIM, dan peran**.

## Menjalankan

1. Buka Godot 4.7.1 → **Import** → pilih `project.godot` di folder ini.
2. Tekan **F5**. Layar awal muncul; pilih mode (*Offline*, *Host*, *Join*) lalu klik **Play** pada kartu anggota.
3. Kontrol: panah / WASD untuk berjalan, **Esc** kembali ke layar awal.

### Multiplayer (opsional)

- Satu komputer pilih **Host** → Play. Port UDP `24680`.
- Komputer lain pilih **Join**, isi IP host (default `127.0.0.1` untuk tes di satu komputer) → Play.
- Uji di satu komputer: jalankan dua instance (Godot: *Debug → Customize Run Instances*, atau buka game dua kali).

## Struktur

| Folder | Isi |
|---|---|
| `client/` | Scene game (`main.tscn`), peta (`world.tscn`), pemain, anggota, UI |
| `shared/` | Aturan tanpa render: `grid.gd` (aturan langkah), `occupancy.gd` (1 entitas per tile), data anggota |
| `net/` | Multiplayer ENet opsional (server otoritatif) |
| `assets/` | Atlas tile & sprite Mirage Realms, font, foto wajah |
| `tools/` | Generator peta, alat screenshot, `pixelate_face.py` |
| `docs/` | GDD, GDLC, desain level, laporan uji, workflow GitHub + Trello |

## Melihat map dan UI di editor Godot

Buka scene berikut dari panel **FileSystem** (klik dua kali), lalu pakai tab **2D**:

| Scene | Yang terlihat |
|---|---|
| `maps/world_atlas.tscn` | Seluruh dunia: 72 scene map di posisinya, dikelompokkan per lantai dan diberi nama |
| `maps/<nama_map>.tscn` | Satu map dengan 5 `TileMapLayer` (Layer0-4) yang bisa dipilih dan diedit |
| `client/ui/scenes/ui_gallery.tscn` | Semua UI berjajar: 5 layar awal, HUD, hotkey, 14 window dan panel |
| `client/ui/scenes/game_screen.tscn` | Satu frame permainan: tilemap Emberton, aktor, HUD, hotkey, tiga window |
| `client/ui/scenes/<nama>.tscn` | Satu layar atau window dengan pohon node lengkap |

Scene di `client/ui/scenes/` adalah potret: game membangun UI-nya dari kode (`client/ui/*.gd`), dan `tools/bake_ui_scenes.tscn` menyalin hasilnya jadi scene tanpa script. Mengubah potret tidak mengubah game; jalankan ulang alatnya setelah kode UI berubah. `maps/world_atlas.tscn` dibuat `tools/bake_world_atlas.tscn` dari `maps/index.json`.

## Mengganti data anggota

1. Edit `shared/data/members.json` (nama, NIM, peran).
2. Buat foto wajah pixel: `python tools/pixelate_face.py foto.jpg assets/faces/m2.png`
3. Jalankan ulang game; tidak ada kode yang perlu diubah.

## Kredit

Seni (tile & karakter) © Liam Stewart / HarveyDogs Ltd — *Mirage Realms* (miragerealms.co.uk), dipakai untuk tugas kuliah dengan izin pemilik. Font Kenney Mini Square (CC0, kenney.nl). Lihat `docs/GDD.md` bagian *Provenance aset*.
