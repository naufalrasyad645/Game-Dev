# Mirage Realms wiki vs. game — apa yang sudah sama, apa yang belum

Acuan: wiki resmi Mirage Realms (`https://www.miragerealms.co.uk/wiki`, MediaWiki, 527 artikel), disalin utuh pada 2026-10-26 ke `docs/reference/wiki/wiki-dump.json` (590 halaman beserta kategori) dan `docs/reference/wiki/images/` (457 gambar dari halaman wilayah, monster, NPC, ferry, enchanter dan Game Manual). Dunia permainan diambil langsung dari cache peta klien (`mirage-realms/download/mirage-cache/live/*.map`). Semua materi © Liam Stewart / HarveyDogs Ltd, dipakai dengan izin tertulis untuk tugas kuliah ini saja.

## Ringkasan

| Bagian | Status | Sumber | Di mana |
|---|---|---|---|
| Peta dunia | **Identik** (potongan): tile asli 5 lapis, zona, cahaya, tangga | Cache `.map` klien | `shared/data/world.json`, `assets/mirage/world/` |
| Wilayah | 30 wilayah: Journey's Dawn, Emberton, Emberton Sewers (B1), Carlislian Fields (+B1), Castle Wolverton (+B1, B2), Jericho, Widow's Plateau (+B1), Cyclopian Lands (+B1), Mordred's Lair, The Underworld (B2, B3), Gilead, Lowlands, Lowland Mines (B1), Ghostlands (+B1, B2, B3), Tartarus, Stifling Outskirts, Kolasi, The Abyss (B4), Realm of Fury, Realm of Wrath, Realm of Loss | Kategori *The Realm* | `shared/data/maps.json` |
| Monster | **58 dari 58** (HP, XP, skill, speed, elemen, resist, loot) | Kategori *Monsters* | `shared/data/mobs.json` |
| Item | 361 dari 382 halaman item (yang belum: scroll premium/toko dan senjata unik event) | Kategori item | `shared/data/items.json` |
| Kelas, stat, spell | Sama dengan wiki (Vocations, Stats, Spells) | Game Manual | `shared/data/classes.json`, `skills.json`, `shared/rules.gd` |
| Toko | Semua toko Emberton (6) dan Gilead (5), stok dan harga wiki | Kategori *Shopkeepers* | `shared/data/npcs.json` |
| Ferry | Kel (Emberton), Lisa (Gilead), Captain Owo (Jericho), Karon (The Abyss B4, ke Realm of Loss: level 130, 5 Chaos Fragments); tarif wiki | Kategori *Ferrys* | `shared/data/npcs.json`, `sim/npc_desk.gd` |
| PvP | Skull kuning/putih/merah/hitam, PvP lock, penalti mati | Game Manual *PvP* | `sim/pvp_desk.gd` |
| Mata uang | Copper/silver/gold, 100:1 | *Currency* | `shared/rules.gd` |
| Spell | **87 dari 87** spell klien (level, mana, cooldown, mantra); wiki salah di 3 tempat, 15 spell tidak ada di wiki | Enum spell klien | `tools/build_spells.py`, `shared/data/skills.json` |
| Penampilan | 4 lapis seperti klien (back, body+warna, skin, head+warna); 57 head, 5 body, 51 back, 72 warna; jendela Appearance (L) | Enum appearance klien, *Outfits* | `shared/data/outfits.json`, `shared/outfits.gd`, `client/ui/windows/appearance_window.gd` |
| Karakter per vocation | Knight/Ranger/Mage/Shaman dari body + skin + kepala default klien (warna kelas), bukan sprite NPC | Enum appearance klien | `Outfits.default_look` |
| Emote status | 17 emote klien di samping nama: mengetik, inventory, NPC, bank, skull, party | Enum emote klien | `Sim.EMOTES`, `client/ui/overlay.gd` |
| Efek tempur | Splash darah/slime/air, slash/bash/claw, hit panah & sihir per elemen, proyektil berputar, genangan 120 s, poof | Enum efek klien, wiki *bleeds* | `shared/data/fx.json`, `client/effects.gd` |
| Mati & kuil | "You are dead." + Respawn, bangun di kuil rumah (Journey's Dawn); penjaga kuil "Yes Please / No Thanks" | UI klien | `client/ui/death_panel.gd`, `sim/npc_desk.gd` |
| Rasa bermain | Kecepatan jalan per level, tanpa lari, animasi per progres langkah, kamera terkunci, teks damage/level-up | Kode klien | `shared/constants.gd`, `client/mirage_sprite.gd` |
| Siang/malam | Jam realm dari server (1 hari = 2 jam nyata), kurva cahaya klien (malam 8%, bawah tanah 6%), obor/lilin/tangga/lava dan cahaya pemain 320 px | Sistem cahaya klien | `client/lighting.gd`, `sim/sim.gd` |
| Ikon status | Zona (town, safe, arena, PvP), combat, PvP lock, lapar, *stacked*, dengan teks klien | `StatusIcons` + i18n klien | `client/ui/mirage_hud.gd` |
| Teks di atas kepala | Mantra spell (coral) dan bunyi makan (*Chomp*, *OmNom*, ..., orange) 3 detik; pesan lokal dengan nama berwarna kelas | Perintah *Verbalise* klien | `client/ui/overlay.gd` |
| Settings (Esc) | Semua opsi desktop klien: Video, Nameplates, Chat, HUD Text, User Interface, dengan nilai bawaan klien; Logout | Preferences `m_data` klien | `client/settings.gd`, `client/ui/windows/settings_window.gd` |
| Enchanting | Hog (Ice, Cyclopian Lands): gear level 30–100, material per slot dari wiki, biaya = syarat/2 seperti klien | Wiki *Hog*, kode klien | `sim/npc_desk.gd`, `shared/items.gd` |

## Peta dunia

- `tools/import_mirage_world.py` membaca format `.map` (header 14 byte; 1000×1000 sel × 16 byte: 5 tile, tipe zona, kecepatan, cahaya) dan tileset `world/tiles.tsx` + `packed.atlas` dari jar (XOR 0x89). Hasilnya: lembar tile 64 kolom dengan 82 animasi, data `TileMapLayer` per lapis, dan 4 byte per sel (zona, kecepatan, cahaya, tangga) untuk `shared/grid.gd`.
- Potongan (koordinat klien): benua awal x 380–625, y 495–790 (lantai 0, −1, −2); Gilead + Lowlands + Ghostlands x 480–724, y 245–439 (lantai 0); Lowland Mines + Ghostlands B1 (−1), Ghostlands B2 (−2); The Underworld B3 + Stifling Outskirts + Tartarus + Kolasi x 274–529, y 402–667 dan Ghostlands B3 (−3); The Abyss B4 x 350–547, y 349–543 (−4); ketiga Realm di The Mirage (lantai −100). Lantai f diletakkan di x + 1000·(−f), jadi tangga menghubungkan sel yang sama satu lantai di atas/bawah. The Mirage memakai `"slot": 9` (x + 9000) karena sel `TileMapLayer` hanya int16.
- Letak wilayah baru dicari dengan mencocokkan gambar wiki (`Tartarus.png`, `Kolasi.png`, `Fury-realm.png`, ...) ke peta 1 px/petak per lantai (FFT, garis merah wiki diabaikan); batas `maps.json` = kotak garis merah itu.
- Tangga yang di lantai tujuannya menghadap dinding (Ghostlands B2 → B3) menurunkan pemain ke sisi sebaliknya (`Grid._add_stairs`).
- Portal Mirage ada di server, bukan di data peta. Yang dipasang sebagai `warps`: portal barat Underworld B3 ↔ Kolasi (tiang portal di kedua sisi sungai lava), terowongan rel Lowland Mines (kedua ujung rel), dan pad portal tiap Realm → dermaga Karon.
- Aturan klien yang ditiru: lapis 3 jadi 70% saat pemain berdiri di bawahnya; atap (lapis 4) hilang bila ada atap dalam 1 petak di sekitar pemain (`client/world.gd`).
- Zona: BLOCKED (air) tidak bisa dilewati tapi bisa ditembak lewatinya; LINE_OF_SIGHT_BLOCKED (dinding) juga menghalangi tembakan; SAFE/TOWN = zona aman; PVP/ARENA = boleh PvP.
- Posisi NPC dibaca dari tangkapan layar peta dunia di wiki (`*-location.png`, skala 5 px/petak, dicocokkan dengan FFT).
- Spawn monster disebar otomatis (`tools/place_spawns.py`) di tanah terbuka yang bisa dicapai, mengikuti daftar "Monsters in this zone" tiap wilayah. Wiki tidak mencatat titik spawn, jadi titiknya perkiraan.

## Yang berbeda atau belum ada

| Hal | Keterangan |
|---|---|
| Batas nama wilayah | Data peta tidak menyimpan nama zona; batas `maps.json` ditarik dari tangkapan layar wiki (perkiraan, ±beberapa petak) |
| Wilayah lain | 21 wilayah wiki lain (Farthing Wood, Kilrathi Wilds, Caverns of Spite, Halls of Sorrow, Gates of Asterion, dll.) tidak diimpor; rute ferry ke sana ditutup |
| Jalan ke Realm | Di Mirage, Realm of Fury dan Realm of Wrath dicapai lewat labirin portal Caverns of Spite (B2) dan Halls of Sorrow (B3), yang belum diimpor. Pengganti: Karon juga berlayar gratis ke Fury (level 110) dan Wrath (level 120). Ruangan Realm disambung portal server; pemain mendarat di area terbesar dan keluar lewat sel di depan portal tengah |
| Cahaya lava | Klien memberi cahaya pada setiap petak lava; di sini satu cahaya lebih lebar per blok 4×4 petak lava, dan hanya untuk area tempat pemain berada (31.872 petak lava membuat game turun ke 7 fps) |
| Waktu muat | Peta 2,3× lebih besar: memulai game ±4 detik lebih lama dari sebelumnya |
| Kecepatan tanah | Nilai kecepatan per sel ikut diimpor (`Grid.speed_at`) tetapi belum dipakai, supaya prediksi gerak klien tetap cocok dengan server |
| Spell monster | Semua spell wiki dijalankan per keluarga bentuk (beam, whirlwind, ring, big/cross/cone/targeted explosion, volley, scatter shot, axe, Incutio/Nex, Refectio/Divinus) dengan elemen spell masing-masing; ukuran bentuk mengikuti spell pemain. Besar heal diri (20% di bawah 50% HP) dan volley 3 panah adalah asumsi, karena angkanya di server. Tipe serangan otomatis (melee/distance/magic) diambil dari wiki (`"attack"`), bukan nilai tertinggi |
| Peluang drop | Wiki tidak mencantumkan; memakai aturan `docs/mechanics.md` (equipment 0,5%, material 5%, makanan 10%, potion 2%, perhiasan 0,1%; sengaja pelit) |
| Enchanter | Hanya Hog yang tinggal di wilayah yang diimpor; 5 lainnya (Harvey, Hedge, Parker, Shell, Squidge) di wilayah lain. Persentase resist enchant armour adalah data server; dipakai 5% per bagian (asumsi) |
| NPC lain | Blind Cyclops (ke Braconis) dan Angry Wizard (ke Khazad's Pass) belum dipasang: tujuan ferry mereka tidak diimpor. Shopkeeper Tartarus (Christo, Phil, Kenji, Shane, Thadeus), Hector (Ghostlands B3) dan enchanter Kolasi (Harvey, Squidge) sudah dipasang dengan stok/material wiki; posisi Harvey perkiraan (tangkapan layar lokasinya tidak cocok dengan peta). Penjaga kuil Tartarus adalah tambahan kami. Enchanter Hedge, Parker, Shell masih di wilayah yang belum diimpor |
| Lama combat | Lama status combat PvE disimpan di server; dipakai 10 detik setelah pukulan terakhir (asumsi) |
| Lewat pemain di town | Mirage membolehkan pemain saling tembus di zona town dan mendorong pemain setelah 2 detik; di sini satu petak tetap satu entitas |
| Mabuk, lelah, kebal monster | Ikon dan teks klien ada, tetapi aturannya (intoksikasi, *exhausted*, imunitas saat spawn) di server dan belum dibuat |
| Settings | Belum: tooltip saat Shift, ukuran teks stack, daftar pemain di chat, tata letak hotkey angka. Kualitas cahaya di bawah *Low* mematikan lampu (klien menurunkan resolusi lightmap); zoom −1 memakai 3.5× karena kanvas tetap 1280×720 |
| Paperdoll peralatan | Dihapus: klien Mirage tidak pernah menggambar peralatan di karakter, hanya penampilan |
| Proyektil | Panah 20 petak/s (klien 25), supaya tetap satu petak per tick server |
| Cahaya sihir | Klien memberi cahaya pada proyektil/hit sihir; di sini hanya obor, lilin, tangga dan lava |
| Party | Maksimal 6 anggota, sesuai catatan rilis resmi; pembagian XP dan loot perlu dicocokkan per versi |
| Bank, quest, crier, piglet | Tambahan kami (wiki tidak punya bank atau quest) |
| Tim | Kartu anggota tim (wajah, nama, NIM, peran) adalah tuntutan tugas, bukan fitur Mirage |

## Cara memperbarui

```
python -I tools/import_mirage_world.py "<vault>/mirage-realms/download/mirage-cache/live" "<vault>/mirage-realms/sdcard/mirage-res/resources/assets/world"
python -I tools/build_mobs.py
python -I tools/place_spawns.py
python -I tools/build_spells.py
python -I tools/build_outfits.py "<vault>/mirage-realms/sdcard/mirage-jar/sources/uk/co/harveydogs/mirage"
python -I tools/sync_assets.py "<vault>/mirage-realms/download/mirage-assets/jar-deob/graphics/_split/graphics" "<vault>/mirage-realms/download/Mirage.jar"
```

Lalu jalankan `--import` Godot dua kali dan kedua tes (`res://tests/test_rules.tscn`, `res://tests/test_systems.tscn`).
