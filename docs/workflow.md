# Workflow Kolaborasi — GitHub + Trello

## 1. GitHub

**Repo:** privat (aset Mirage Realms tidak untuk distribusi publik). Tambahkan dosen/asisten sebagai *collaborator* jika perlu dinilai.

**Aturan branch:**

| Branch | Isi | Siapa |
|---|---|---|
| `main` | Selalu bisa dijalankan; hanya lewat Pull Request | — |
| `feature/<nama>` | Fitur baru | Programmer |
| `art/<nama>` | Foto wajah, tile, sprite, UI | Artist |
| `level/<nama>` | Pengecatan peta, marker | Project + Level |
| `docs/<nama>` | Dokumen | Project + Level |
| `fix/<nama>` | Perbaikan bug dari kartu Trello *Bug* | Siapa saja |

**Alur per tugas:** ambil kartu Trello → buat branch → commit kecil dengan pesan jelas (`feat:`, `fix:`, `art:`, `docs:`) → push → buka PR, tautkan kartu Trello → minta **review dari anggota lain** → merge ke `main` → pindahkan kartu ke *Done*.

**Hindari konflik:** jangan mengedit `.tscn` yang sama bersamaan. `client/world.tscn` hanya diedit oleh Project + Level; `client/ui/*.tscn` oleh Artist; script oleh Programmer.

**Perintah dasar:**

```bash
git checkout main && git pull
git checkout -b art/foto-wajah
# ... kerjakan ...
git add assets/faces shared/data/members.json
git commit -m "art: foto wajah pixel anggota 2 dan 3"
git push -u origin art/foto-wajah
gh pr create --fill
```

## 2. Trello

**Kolom:** Backlog (di luar scope) · To Do · In Progress · Review · Testing · Done
**Label:** Programmer (biru) · Artist (merah) · Project+Level (hijau) · Bug (oranye) · Docs (ungu)

### Kartu awal

| Kartu | Label | Kolom saat ini |
|---|---|---|
| Setup project Godot 4.7.1 + repo GitHub | Programmer | Done |
| Grid & aturan langkah (`Grid.resolve_step`) | Programmer | Done |
| Occupancy 1 entitas per tile | Programmer | Done |
| Atlas tile Mirage + TileSet `walkable` | Artist | Done |
| Peta 60×60 Mirage Town | Project+Level | Done |
| Pemain gerak per-tile + animasi 4 arah | Programmer | Done |
| Anggota di alun-alun + kartu kedekatan | Programmer | Done |
| Layar awal pilih anggota | Artist | Done |
| HUD + chat sistem | Artist | Done |
| Multiplayer ENet + interest management | Programmer | Done |
| Foto wajah pixel anggota 2 & 3 | Artist | To Do |
| Isi nama & NIM anggota di `members.json` | Project+Level | To Do |
| Percantik peta di editor (dekorasi Decor layer) | Project+Level | To Do |
| Uji multiplayer di dua komputer | Project+Level | To Do |
| GDD, GDLC, desain level, laporan uji | Docs | Review |
| Rekam video per anggota | Project+Level | To Do |
| Bug B01–B07 (lihat laporan uji) | Bug | Done |
| Combat, XP, level, skill | — | Backlog |
| Inventori, equipment, toko | — | Backlog |
| Quest & dialog bercabang | — | Backlog |
| Banyak peta / import `.map` Mirage | — | Backlog |
| Paperdoll equipment, animasi lanjutan, audio | — | Backlog |

## 3. Rencana video (15–20 menit)

| Menit | Perspektif | Isi |
|---|---|---|
| 0–2 | Semua | Intro tim, peran, screenshot GMeet, konsep game |
| 2–7 | Programmer | Trello (ambil kartu) → branch → Godot: `grid.gd`, `player.gd`, multiplayer → commit → PR |
| 7–11 | Artist | Trello → `tools/pixelate_face.py` untuk foto → TileSet & UI di Godot → PR → review |
| 11–15 | Project + Level | Trello (atur kolom, backlog) → cat peta di `world.tscn` → dokumen GDD/GDLC → merge PR |
| 15–17 | Semua | Testing: daftar bug & perbaikannya, uji multiplayer 2 instance |
| 17–20 | Semua | Demo game lengkap: pilih anggota, jalan, bertemu semua anggota |
