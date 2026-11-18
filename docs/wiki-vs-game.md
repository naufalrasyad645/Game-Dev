# Mirage Realms wiki vs. game — apa yang sudah sama, apa yang belum

Acuan: wiki resmi Mirage Realms (`https://www.miragerealms.co.uk/wiki`, MediaWiki, 527 artikel), disalin utuh pada 2026-10-26 ke `docs/reference/wiki/wiki-dump.json` (590 halaman beserta kategori) dan `docs/reference/wiki/images/` (457 gambar dari halaman wilayah, monster, NPC, ferry, enchanter dan Game Manual). Dunia permainan diambil langsung dari cache peta klien (`mirage-realms/download/mirage-cache/live/*.map`). Semua materi © Liam Stewart / HarveyDogs Ltd, dipakai dengan izin tertulis untuk tugas kuliah ini saja.

## Ringkasan

| Bagian | Status | Sumber | Di mana |
|---|---|---|---|
| Peta dunia | **Identik** (potongan): tile asli 5 lapis, zona, cahaya, tangga | Cache `.map` klien | `shared/data/world.json`, `assets/mirage/world/` |
| Wilayah | **Seluruh dunia**: 65 map di 7 lantai (0, B1–B5, The Mirage) = semua wilayah wiki kecuali Nexus dan Isle of Serenity (khusus GM). Baru sejak 2026-11-12: Trollbane (+B1), Farthing Wood, Mossy Shelf, Kilrathi Wilds, Bastion of Lost Souls, Hidden Grove, Orcish Lands, Lorule Fortress, King's End (+B1, B2), Braconis, Isle of Conquest, Skittering Tunnel, Cuddle Corner, Creeping Caverns, Outlaw Hideout (B1, B2), Giant's Deep, Forgotten Temple, Halls of Sorrow (B2, B3), Caverns of Spite (B2, B3), Burning Cauldron, Pit of Suffering, Gates of Asterion, The Colosseum, Khazad's Pass, The Abyss (B5) | Kategori *The Realm* | `shared/data/maps.json` |
| Monster | **58 dari 58** (HP, XP, skill, speed, elemen, resist, loot) | Kategori *Monsters* | `shared/data/mobs.json` |
| Item | 361 dari 382 halaman item (yang belum: scroll premium/toko dan senjata unik event) | Kategori item | `shared/data/items.json` |
| Kelas, stat, spell | Sama dengan wiki (Vocations, Stats, Spells) | Game Manual | `shared/data/classes.json`, `skills.json`, `shared/rules.gd` |
| Toko | Semua toko Emberton (6) dan Gilead (5), stok dan harga wiki | Kategori *Shopkeepers* | `shared/data/npcs.json` |
| Ferry | Semua 12 ferry wiki dengan rute, level dan tarif wiki: Kel, Lisa, Captain Owo, Captain Uwu, Dazzie, Fisherman Bork, Fisherman Zugg, Blind Cyclops (5 Giant Toe), Deaf Cyclops, Angry Wizard, Bored Wizard, Karon (5 Chaos Fragments) | Kategori *Ferrys* | `shared/data/npcs.json`, `sim/npc_desk.gd` |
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
| Enchanting | Keenam enchanter wiki: Hog (Ice), Hedge (Fire, Mossy Shelf), Parker (Nature, Cuddle Corner), Shell (Energy, Pit of Suffering), Harvey (Physical), Squidge (Mana); gear level 30–100, material per slot dari wiki, biaya = syarat/2 seperti klien | Kategori *Enchanters*, kode klien | `sim/npc_desk.gd`, `shared/items.gd` |
| Party | Pane Party klien (P): *Start a party!*, daftar Invites (Join/Decline), *My Party* dengan Experience Bonus, anggota (leader di atas; Promote/Kick), Leave dengan konfirmasi, *Invite...*, Invited Heroes (Revoke); maksimal 6; XP dibagi rata + 5% per anggota lain yang ikut memukul (maks. 25%); semua anggota dapat loot roll; teks pesan dari bundle i18n klien | Kode klien (pane Party), i18n `# Party` | `sim/social_desk.gd`, `client/ui/windows/party_window.gd` |
| Character Details | Klik pemain yang sedang ditarget: Trade, Whisper, lalu Invite to Party / Revoke Invite / Join Party / Kick from Party sesuai keadaan; emote *party inviter/invitee* hanya terlihat oleh yang bersangkutan | Kode klien (menu Character Details) | `client/ui/windows/target_window.gd`, `PlayerState.party_relation` |
| Trade | Jendela Trade: *Trading with*, *Your offer* / *Their offer* (maks. 10 item per sisi), koin, Accept Trade / Waiting...; permintaan trade muncul sebagai jendela Accept/Decline | i18n `# Trade` | `client/ui/windows/trade_window.gd`, `request_window.gd`, `sim/social_desk.gd` |

## Peta dunia

- `tools/import_mirage_world.py` membaca format `.map` (header 14 byte; 1000×1000 sel × 16 byte: 5 tile, tipe zona, kecepatan, cahaya) dan tileset `world/tiles.tsx` + `packed.atlas` dari jar (XOR 0x89). Hasilnya: lembar tile 64 kolom dengan 82 animasi, data `TileMapLayer` per lapis, dan 4 byte per sel (zona, kecepatan, cahaya, tangga) untuk `shared/grid.gd`.
- Satu potongan per lantai, mengelilingi semua isi lantai itu (`world.json`): lantai 0 x 231–749, B1 x 177–826, B2 x 149–810, B3 x 232–857, B4 x 256–562, B5 x 344–457, ditambah ketiga Realm di The Mirage (lantai −100). Lantai f diletakkan di x + 1000·(−f), jadi tangga menghubungkan sel yang sama satu lantai di atas/bawah. The Mirage memakai `"slot": 9` (x + 9000) karena sel `TileMapLayer` hanya int16. Tile laut/batu yang lebih dari 48 petak dari daratan, dinding atau tangga tidak ikut digambar (tidak pernah terlihat), jadi `layer0.bin` hanya 2,3× lebih besar walau luas potongan 2,9×.
- Letak wilayah dicari dengan mencocokkan gambar wiki (`Tartarus.png`, `Lorule.png`, `Spite-b2.png`, ...; 2 px/petak atau 1 px/petak) ke peta 1 px/petak per lantai (`cv2.matchTemplate`, garis merah wiki diabaikan; skor 0,72–0,98); batas `maps.json` = kotak garis merah itu, lalu diperluas sampai setiap petak yang bisa diinjak punya pemilik. Pulau (Braconis, King's End, daratan Orc) dicek dengan konektivitas daratan.
- Tangga yang di lantai tujuannya menghadap dinding (Ghostlands B2 → B3) menurunkan pemain ke sisi sebaliknya (`Grid._add_stairs`).
- Portal Mirage ada di server, bukan di data peta. Yang dipasang sebagai `warps`: portal barat Underworld B3 ↔ Kolasi dan Hidden Grove ↔ Creeping Caverns (tiang portal ada di tile kedua sisi), terowongan rel Lowland Mines, pad portal tiap Realm → dermaga Karon. Posisi perkiraan (tile-nya tidak ada di peta): Jericho ↔ Outlaw Hideout B1, ruang tangga Outlaw Hideout B2 ↔ koridornya (ruang itu tertutup batu di data peta), Isle of Conquest ↔ The Colosseum.
- Aturan klien yang ditiru: lapis 3 jadi 70% saat pemain berdiri di bawahnya; atap (lapis 4) hilang bila ada atap dalam 1 petak di sekitar pemain (`client/world.gd`).
- Zona: BLOCKED (air) tidak bisa dilewati tapi bisa ditembak lewatinya; LINE_OF_SIGHT_BLOCKED (dinding) juga menghalangi tembakan; SAFE/TOWN = zona aman; PVP/ARENA = boleh PvP.
- Posisi NPC dibaca dari tangkapan layar peta dunia di wiki (`*-location.png`, skala 5 px/petak, dicocokkan dengan FFT).
- Spawn monster disebar otomatis (`tools/place_spawns.py`), mengikuti daftar "Monsters in this zone" tiap wilayah: jenis monster di ke-49 wilayah berburu sama persis dengan wiki, dan ke-58 monster wiki punya tempat tinggal. Titik dan jumlah spawn adalah data server (tidak ada di wiki maupun klien), jadi diturunkan: tiap monster punya titik spawn sendiri seperti di Mirage, tersebar merata di tanah yang bisa dicapai pemain (1 monster per 40–130 petak, total 3.414), menjauh 4 petak dari tangga, warp dan zona aman. Tiap wilayah dibagi jadi teritori 20 petak yang didominasi satu jenis; boss (Troll Warlord) berdiri sendiri di titik terdalam. Tiap map punya aliran acak sendiri, jadi mengubah satu wilayah tidak menggeser wilayah lain.
- Monster hanya "berpikir" kalau ada pemain di bucket AOI sekitarnya (`sim/mob_brain.gd`); sisanya tidur, tetapi mayat dan respawn tetap berjalan. Mengejar memakai A* (`shared/pathing.gd`) kalau garis lurus terhalang.

## Yang berbeda atau belum ada

| Hal | Keterangan |
|---|---|
| Batas nama wilayah | Data peta tidak menyimpan nama zona; batas `maps.json` berupa kotak dari garis merah tangkapan layar wiki (perkiraan, ±beberapa petak; wilayah yang bentuknya berkelok seperti Mossy Shelf, Bastion dan The Colosseum dipecah jadi dua kotak) |
| Wilayah lain | Nexus dan Isle of Serenity (hanya untuk GM) tidak diimpor. Tangga Ghostlands B3 → B4, Halls of Sorrow B2 → B1 dan Forgotten Temple → B3 menuju batu padat di data klien, jadi dibiarkan mati |
| Jalan ke Realm | Caverns of Spite dan Halls of Sorrow sudah diimpor, tetapi portal labirinnya (Spite B2 → Realm of Fury, Sorrow B3 → Realm of Wrath, portal Abyss B4 → Realm of Loss) ada di server dan letaknya tidak diketahui. Pengganti tetap: Karon juga berlayar gratis ke Fury (level 110) dan Wrath (level 120). Ruangan Realm disambung portal server; pemain mendarat di area terbesar dan keluar lewat sel di depan portal tengah |
| Cahaya lava | Klien memberi cahaya pada setiap petak lava; di sini satu cahaya lebih lebar per blok 4×4 petak lava, dan hanya untuk area tempat pemain berada (31.872 petak lava membuat game turun ke 7 fps) |
| Waktu muat | Peta 2,3× lebih besar: memulai game ±4 detik lebih lama dari sebelumnya |
| Kecepatan tanah | Nilai kecepatan per sel ikut diimpor (`Grid.speed_at`) tetapi belum dipakai, supaya prediksi gerak klien tetap cocok dengan server |
| Spell monster | Semua spell wiki dijalankan per keluarga bentuk (beam, whirlwind, ring, big/cross/cone/targeted explosion, volley, scatter shot, axe, Incutio/Nex, Refectio/Divinus) dengan elemen spell masing-masing; ukuran bentuk mengikuti spell pemain. Besar heal diri (20% di bawah 50% HP) dan volley 3 panah adalah asumsi, karena angkanya di server. Tipe serangan otomatis (melee/distance/magic) diambil dari wiki (`"attack"`), bukan nilai tertinggi |
| Peluang drop | Wiki tidak mencantumkan; memakai aturan `docs/mechanics.md` (equipment 0,5%, material 5%, makanan 10%, potion 2%, perhiasan 0,1%; sengaja pelit) |
| Enchanter | Persentase resist enchant armour adalah data server; dipakai 5% per bagian (asumsi). Wiki menaruh Shell di Pit of Suffering (halaman Giant's Deep menyebut tangga menuju ke sana) |
| NPC lain | Posisi NPC = tanda silang putih di tangkapan layar lokasi wiki. Tangkapan layar Bored Wizard dan Dazzie tidak punya tanda yang cocok: Bored Wizard berdiri di samping sel aman Khazad's Pass, Dazzie di dermaga Isle of Conquest. Posisi Harvey perkiraan. Penjaga kuil Tartarus adalah tambahan kami |
| Lama combat | Lama status combat PvE disimpan di server; dipakai 10 detik setelah pukulan terakhir (asumsi) |
| The Colosseum | Zona arena dan portalnya ada, tetapi tim Merah/Biru/penonton belum dibuat dan PvP di arena masih memberi skull dan penalti mati |
| Pintu dan ruang tertutup | Kamar-kamar di Outlaw Hideout B2 dan Halls of Sorrow tertutup dinding di data peta (pintunya objek server); kamar itu tidak bisa dimasuki dan tidak diisi monster |
| Lewat pemain di town | Mirage membolehkan pemain saling tembus di zona town dan mendorong pemain setelah 2 detik; di sini satu petak tetap satu entitas |
| Mabuk, lelah, kebal monster | Ikon dan teks klien ada, tetapi aturannya (intoksikasi, *exhausted*, imunitas saat spawn) di server dan belum dibuat |
| Settings | Belum: tooltip saat Shift, ukuran teks stack, daftar pemain di chat, tata letak hotkey angka. Kualitas cahaya di bawah *Low* mematikan lampu (klien menurunkan resolusi lightmap); zoom −1 memakai 3.5× karena kanvas tetap 1280×720 |
| Paperdoll peralatan | Dihapus: klien Mirage tidak pernah menggambar peralatan di karakter, hanya penampilan |
| Proyektil | Panah 20 petak/s (klien 25), supaya tetap satu petak per tick server |
| Cahaya sihir | Klien memberi cahaya pada proyektil/hit sihir; di sini hanya obor, lilin, tangga dan lava |
| Party | Asumsi (aturannya di server Mirage): jarak berbagi XP 20 petak di map yang sama; maksimal 5 undangan terbuka per party; anggota party tidak bisa saling melukai; pemain yang keluar game langsung keluar dari party (Mirage menahan anggota offline dengan indikator koneksi). Posisi anggota di World Map belum ada |
| Trade | Mirage: pilih item → Confirm Trade → Accept Trade, dengan cek kapasitas kedua pihak di awal. Di sini satu tahap: klik item di backpack untuk menawarkan, lalu kedua pihak Accept; ruang tas dan isi slot dicek saat tukar (slot yang berubah setelah ditawarkan membatalkan trade). Koin ditawarkan lewat tombol karena uang di sini angka, bukan item |
| Stack Selector | Seperti Mirage: jual, beli, deposit, withdraw, trade dan drop untuk stack lebih dari satu membuka pemilih jumlah (slider, −/+, angka). Bedanya: drop di sini menaruh item di tanah (Mirage menghancurkannya), dan Shift saat menyeret stack ke slot lain memindahkan sebagian (split). Server menolak jumlah di bawah 1 dan membatasinya pada isi stack |
| Friends dan Ignore | Panel Friends (O) dan tombol Add Friend / Ignore di Character Details. Daftar disimpan per hero (bersama save karakter), bukan per akun. Hero harus sedang online untuk ditambahkan (Mirage bisa mencari hero offline). Batas 50 per daftar (asumsi). Chat, whisper dan undangan party/trade/guild dari hero yang di-ignore dibuang server |
| Belum ada dari klien resmi | High Scores; channel chat *Looking For Party* dan tab chat; World Map dengan Floor Up/Down (`MapWindow` lama tidak dipakai sejak impor seluruh dunia); Criminal Record dan label OUTLAW/EXILE di Character Details; hapus hero, pemulihan akun, verifikasi email, riwayat perangkat; karakter tetap online bila logout saat combat; alat moderator (slap, punish); pilihan bahasa. Sengaja tidak dibuat: Realm Store dan Supporter Benefits (fitur berbayar) |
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

Lalu jalankan `--import` Godot dua kali dan ketiga tes (`res://tests/test_rules.tscn`, `res://tests/test_systems.tscn`, `res://tests/test_soak.tscn`).
