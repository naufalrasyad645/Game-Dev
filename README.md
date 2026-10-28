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

## Mengganti data anggota

1. Edit `shared/data/members.json` (nama, NIM, peran).
2. Buat foto wajah pixel: `python tools/pixelate_face.py foto.jpg assets/faces/m2.png`
3. Jalankan ulang game; tidak ada kode yang perlu diubah.

## Kredit

Seni (tile & karakter) © Liam Stewart / HarveyDogs Ltd — *Mirage Realms* (miragerealms.co.uk), dipakai untuk tugas kuliah dengan izin pemilik. Font Kenney Mini Square (CC0, kenney.nl). Lihat `docs/GDD.md` bagian *Provenance aset*.
