# Aset UI Mirage Realms — peta pemakaian

Semua aset berasal dari klien Mirage Realms (© Liam Stewart / HarveyDogs Ltd), dipakai dengan izin tertulis untuk tugas kuliah ini saja. Sumber aset permainan: `mirage-realms/download/Mirage.jar` dan hasil ekstraksinya `mirage-realms/download/mirage-assets/jar-deob/graphics/_split/graphics`. Latar layar awal memakai lapisan menu asli dari `mirage-realms/download/mirage-assets/jar-deob/ui/menu/_split/menu` (animasi air terjun, tebing, dan foreground). Disalin ke `assets/mirage/` hanya untuk aset yang dipakai. Foto pixel anggota disediakan oleh tim. Acuan visual: `docs/reference/mirage-ui/` (tangkapan layar v0.5 dan v0.9).

| Bagian | Aset | Folder | Catatan |
|---|---|---|---|
| Huruf UI | `defaultfont.fnt` + `defaultfont.png` (Droid Sans 18) | `assets/mirage/ui` | Metrik `.fnt` dari `ui/` di jar |
| Huruf nama di atas karakter | `mapfont.fnt` + `mapfont.png` (Verdana Bold 11) | `assets/mirage/ui` | Nama pemain hijau, bar HP di bawahnya |
| Slot item / jendela lama | `square-button`, `square-button-selection` (9-patch 6,6,4,4) | `assets/mirage/ui` | Hotkey v0.9 memakai bingkai StyleBoxFlat yang disampel dari tangkapan layar |
| Panel, tooltip, tombol | `translucent-pane`, `tooltip-pane`, `default-round(-down)`, `default-scroll`, `textfield` | `assets/mirage/ui` | Split 9-patch dari `graphics.atlas` (lihat `client/ui/mirage_skin.gd`) |
| Ikon judul jendela | `backpack` (Inventory), `equipment`, `skills` (Stats), `blank-rune` (Spellbook), `scroll` (Quests), `shop`, `gold` (Bank), `loot` | `assets/mirage/ui` | Warna bingkai v0.9: Equipment hijau, Stats salmon, Inventory biru baja (disampel) |
| Tombol tutup | `close` | `assets/mirage/ui` | Di kotak gelap, kanan bilah judul |
| Mata uang | `gold`, `silver`, `copper` | `assets/mirage/ui` | Baris mata uang di Inventory |
| Kantong loot | `lootbag-normal`, `lootbag-looted` | `assets/mirage/ui` | `lootbag-equipment` tidak ada di atlas hasil ekstraksi, jadi kantong berisi gear memakai `lootbag-normal` |
| Status di bawah potret | `safe`, `combat`, `pvp`, `pvp-combat` | `assets/mirage/ui` | `safe` di zona aman, `pvp` (malaikat maut) di zona PvP, `pvp-combat` (pedang bersilang) saat PvP lock |
| Skull PvP di samping nama | `red-skull-icon`, `black-skull-icon` | `assets/mirage/ui` | Outlaw merah, Exile hitam; skull putih dan kuning diwarnai ulang dari ikon merah |
| Dunia | `assets/mirage/world/tiles.png` + `layer0-4.bin` | `assets/mirage/world` | Dibuat `tools/import_mirage_world.py` dari cache peta klien (lihat `docs/wiki-vs-game.md`) |
| Tab Stats | `heart`, `melee`, `defence`, `magic` | `assets/mirage/icons` | General, Weapon, Armour, Skills |
| Slot kosong peralatan | `helmet-slot`, `armour-slot`, `gloves-slot`, `boots-slot`, `necklace-slot`, `ring-slot`, `charm-slot`, `staff-slot`, `shield-slot` | `assets/mirage/icons` | Ditampilkan pudar (30%) |
| Ikon item dan spell | `food-*`, `potion-*`, `sword-*`, `spell-*` … | `assets/mirage/icons` | Dirujuk oleh `shared/data/*.json` |
| Sprite karakter, monster, NPC, paperdoll | `sprite-*` | `assets/mirage/sprites` | Strip 11/15/19 frame |
| Potret HUD | `assets/faces/mN.png` | `assets/faces` | Wajah anggota tim (bukan aset Mirage) |

## Cara memperbarui

```
python -I tools/sync_assets.py "<vault>/mirage-realms/download/mirage-assets/jar-deob/graphics/_split/graphics" "<vault>/mirage-realms/download/Mirage.jar" --prune
```

Lalu jalankan `--import` Godot dua kali (pertama mendaftarkan kelas, kedua mengimpor gambar baru).

## Sistem loot (mengikuti klien Mirage)

- Sumber: string `bundle.properties` ("Loot", "Take Selected", "These items are too heavy!", "everyone gets a loot roll") dan kelas klien `LootDropCommand` (id, petak, waktu kedaluwarsa, tipe `NORMAL` / `EQUIPMENT` / `LOOTED`).
- Setiap pemain yang ikut membunuh mendapat lemparan sendiri; anggota party selalu mendapat lemparan. Koin langsung masuk dompet.
- Item masuk kantong pribadi di petak monster, hanya terlihat oleh pemiliknya, hilang setelah 120 detik (`Constants.LOOT_BAG_S`).
- Jendela Loot: deretan item yang bisa dipilih (semua terpilih di awal), bar kapasitas hijau, tombol Close dan Take Selected. Pengambilan ditolak seluruhnya bila terlalu berat atau tas penuh.
- Kantong yang kosong berganti sprite `lootbag-looted` lalu hilang setelah 10 detik (`Constants.LOOTED_BAG_S`).
