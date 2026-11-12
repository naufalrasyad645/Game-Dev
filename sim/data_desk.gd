class_name DataDesk
extends RefCounted
## Data Realm: materi Basis Data sebagai ruangan yang dimainkan (shared/data/data_realm.json).
## - Ruang Node: fragmentasi horizontal, latency antar node, replikasi, versi, failover.
## - Perpustakaan Indeks: full table scan vs indeks B-tree, dihitung dari baris yang dibaca.
## - Altar Two-Phase Commit: PREPARE, vote tiap node, COMMIT atau ROLLBACK, bisa co-op.
## Semua keputusan di sini (server). Klien hanya menggambar dari event db_state, db_txn dan db_packets.

const MAP_ID := "data_realm"
## Entity id objek ruangan; NPC biasa mulai -500, anggota tim -100.
const ID_BASE := -300
const ALTARS := 3
## Pemain dianggap berdiri di altar kalau sejauh ini darinya.
const ALTAR_TILES := 1
const READ_INDEX_ROWS := 1
const VOTE_NONE := ""
const VOTE_YES := "yes"
const VOTE_NO := "no"

var _sim
var _def: Dictionary
## key objek -> entity id
var _ids: Dictionary[String, int] = {}
## player id -> keadaan materi milik pemain itu
var _players: Dictionary[int, Dictionary] = {}
var _claimed_members: Dictionary[String, bool] = {}
## Transaksi 2PC bersama semua pemain di Data Realm.
var _txn := {}
var _gate_close_at := -1
var _reward_unlocked := false
var _origin := Vector2i.ZERO


func _init(sim: Node) -> void:
	_sim = sim
	_def = Db.data_realm()
	_origin = Db.cell(_def.get("origin"))
	_reset_txn()


static func cell_of(def: Dictionary, rel: Variant) -> Vector2i:
	return Db.cell(def.get("origin")) + Db.cell(rel)


func cell(rel: Variant) -> Vector2i:
	return _origin + Db.cell(rel)


func spawn_cell() -> Vector2i:
	return cell(_def.get("spawn"))


## Masuk Data Realm di titik spawn; dipakai portal Emberton dan /dbdemo.
func enter(e: SimEntity) -> void:
	_sim.teleport(e, spawn_cell(), Vector2i.UP)
	_sim.system(e.id, "Data Realm: baca papan di samping kamu, lalu pilih ruangan.")


func spawn_all() -> void:
	var next_id := ID_BASE
	for obj: Dictionary in _def.get("objects", []):
		var e := SimEntity.new()
		e.id = next_id
		next_id -= 1
		e.kind = SimEntity.Kind.NPC
		e.npc_id = "db:" + str(obj.key)
		e.npc_type = str(obj.type)
		e.display_name = str(obj.name)
		e.sprite = str(obj.get("sprite", ""))
		e.cell = Grid.find_free_cell(cell(obj.cell))
		e.home = e.cell
		e.facing = Vector2i.DOWN
		e.recompute()
		e.hp = e.max_hp()
		_sim.add_entity(e)
		_ids[str(obj.key)] = e.id


func object(key: String) -> Dictionary:
	for obj: Dictionary in _def.get("objects", []):
		if obj.key == key:
			return obj
	return {}


func entity(key: String) -> SimEntity:
	return _sim.entities.get(_ids.get(key, 0))


func _key_of(npc: SimEntity) -> String:
	return npc.npc_id.trim_prefix("db:")


func state(e: SimEntity) -> Dictionary:
	if not _players.has(e.id):
		_players[e.id] = _fresh_state()
	return _players[e.id]


func _fresh_state() -> Dictionary:
	var nodes := {}
	for region: String in _def.get("regions", {}):
		nodes[region] = {"up": true, "version": 0}
	return {
		"mode": "",
		"rows": 0,
		"read": [],
		"found": false,
		"explain": {"scan": -1, "index": -1},
		"carrying": "",
		"placement": {},
		"replication": false,
		"nodes": nodes,
		"latency": {},
		"failed": [],
		"claimed": false,
	}


func on_leave(e: SimEntity) -> void:
	_players.erase(e.id)


func in_realm(e: SimEntity) -> bool:
	return Grid.map_id_at(e.cell) == MAP_ID


func update() -> void:
	if _gate_close_at >= 0 and _sim.tick >= _gate_close_at:
		_close_gate()
	match str(_txn.phase):
		"prepare":
			_update_prepare()
		"committed", "aborted":
			if _sim.tick >= int(_txn.until):
				_reset_txn()
				_send_txn()


# --- dialog ---

## Dipanggil NpcDesk.talk untuk objek bertipe db_*.
func talk(e: SimEntity, npc: SimEntity) -> void:
	_sim.npcs.show_node(e, npc, _node_for(e, npc))
	_send_state(e)


## Pilihan dialog "db:<aksi>|<arg>"; mengembalikan dialog lanjutan atau {} untuk menutup.
func choose(e: SimEntity, npc: SimEntity, action: String) -> Dictionary:
	var verb := action.get_slice("|", 0)
	var arg := action.get_slice("|", 1) if action.contains("|") else ""
	var key := _key_of(npc)
	match verb:
		"read":
			return _node_for(e, npc)
		"take":
			_take_fragment(e, arg)
		"store":
			_store_fragment(e, key)
		"replicate":
			_replicate(e)
		"update":
			_update_version(e, str(object(key).region))
		"restore":
			_restore_node(e, str(object(key).region))
		"run_queries":
			_run_queries(e)
		"fail_node":
			_fail_node(e, "wolverton")
		"reset_arch":
			_reset_arch(e)
		"start_scan":
			_start_query(e, "scan")
		"start_index":
			_start_query(e, "index")
		"scan":
			_scan_shelf(e, int(object(key).scan))
		"index":
			_read_index(e, key)
		"leaf":
			_read_leaf(e, key)
		"txn_start":
			_start_txn(e, false)
		"txn_start_fail":
			_start_txn(e, true)
		"vote":
			_player_vote(e, int(object(key).altar), arg)
		"claim":
			_claim_reward(e)
		"enter":
			_sim.emit_event(&"dialogue_close", [], Sim.Scope.OWNER, e.id)
			enter(e)
			return {}
		"exit":
			_sim.emit_event(&"dialogue_close", [], Sim.Scope.OWNER, e.id)
			_sim.teleport(e, Db.cell(_def.get("exit")), Vector2i.DOWN)
			return {}
	_send_state(e)
	return {}


func _node_for(e: SimEntity, npc: SimEntity) -> Dictionary:
	var key := _key_of(npc)
	var obj := object(key)
	var st := state(e)
	match npc.npc_type:
		"db_portal":
			if not in_realm(e):
				return {"pages": ["Portal ke Data Realm: tempat materi Basis Data dimainkan."], "choices": [_c("Masuk ke Data Realm", "db:enter"), _c("Nanti saja", "close")]}
			return {"pages": ["Kembali ke Emberton?"], "choices": [_c("Kembali ke Emberton", "db:exit"), _c("Tetap di sini", "close")]}
		"db_sign":
			return {"pages": obj.get("text", ["..."]), "choices": [_c("Tutup", "close")]}
		"db_archive":
			return _archive_node(st)
		"db_node":
			return _node_node(st, str(obj.region))
		"db_operator":
			match str(obj.get("room", "")):
				"arch":
					return _operator_arch_node(st)
				"query":
					return _librarian_node(st)
				_:
					return {"pages": ["Saya menjaga altar ini. Kalau tidak ada pemain di samping altar, saya yang menjawab PREPARE dari koordinator."], "choices": [_c("Tutup", "close")]}
		"db_shelf":
			if st.mode != "scan":
				return {"pages": [_hint_start()], "choices": [_c("Tutup", "close")]}
			return {"pages": ["%s\nBaca semua baris di rak ini?" % npc.display_name], "choices": [_c("Baca 30 baris", "db:scan"), _c("Lewati", "close")]}
		"db_index":
			if st.mode != "index":
				return {"pages": [_hint_start()], "choices": [_c("Tutup", "close")]}
			return {"pages": ["Halaman indeks: %s\nBaca halaman ini (1 baris)?" % npc.display_name], "choices": [_c("Baca indeks", "db:index"), _c("Tutup", "close")]}
		"db_leaf":
			if st.mode != "index":
				return {"pages": [_hint_start()], "choices": [_c("Tutup", "close")]}
			return {"pages": ["Daun indeks %s.\nBaca halaman ini (1 baris)?" % npc.display_name], "choices": [_c("Baca daun", "db:leaf"), _c("Tutup", "close")]}
		"db_coordinator":
			return _coordinator_node()
		"db_altar":
			return _altar_node(e, int(obj.altar))
		"db_reward":
			if bool(_claimed_members.get(e.member_id, false)):
				return {"pages": ["Peti ini sudah kamu buka."], "choices": [_c("Tutup", "close")]}
			return {"pages": ["Hadiah transaksi yang ter-COMMIT."], "choices": [_c("Ambil hadiah", "db:claim"), _c("Tutup", "close")]}
		"db_gate":
			return {"pages": ["Gerbang ini hanya terbuka kalau transaksi di altar berhasil COMMIT."], "choices": [_c("Tutup", "close")]}
	return {"pages": ["..."]}


static func _c(text: String, action: String) -> Dictionary:
	return {"text": text, "do": action}


func _hint_start() -> String:
	return "Bicara dengan Pustakawan Indeks dulu untuk memulai pencarian."


# --- Ruang Node: fragmentasi, latency, replikasi, failover ---

func _region_label(region: String) -> String:
	return str(_def.regions.get(region, {}).get("label", region))


func _archive_node(st: Dictionary) -> Dictionary:
	if str(st.carrying) != "":
		return {"pages": ["Kamu sedang membawa Fragmen %s. Simpan dulu di salah satu node." % _region_label(st.carrying)], "choices": [_c("Tutup", "close")]}
	var choices: Array = []
	for region: String in _def.regions:
		if not st.placement.has(region):
			choices.append(_c("Ambil Fragmen %s" % _region_label(region), "db:take|" + region))
	if choices.is_empty():
		return {"pages": ["Semua fragmen sudah tersimpan di node. Minta Operator Jaringan menjalankan query."], "choices": [_c("Kosongkan semua node (ulang)", "db:reset_arch"), _c("Tutup", "close")]}
	choices.append(_c("Tutup", "close"))
	return {"pages": ["Arsip Pusat menyimpan tabel monster yang dipecah per wilayah (fragmentasi horizontal).", "Ambil satu fragmen, lalu bawa ke node yang kamu pilih."], "choices": choices}


func _node_node(st: Dictionary, region: String) -> Dictionary:
	var node: Dictionary = st.nodes[region]
	var label := _region_label(region)
	if not bool(node.up):
		return {"pages": ["Node %s DOWN. Query ke node ini gagal kecuali datanya punya replika." % label], "choices": [_c("Nyalakan kembali node", "db:restore"), _c("Tutup", "close")]}
	var choices: Array = []
	if str(st.carrying) != "":
		choices.append(_c("Simpan Fragmen %s di sini" % _region_label(st.carrying), "db:store"))
	if st.placement.size() == _def.regions.size():
		if not bool(st.replication):
			choices.append(_c("Aktifkan replikasi ke semua node", "db:replicate"))
		else:
			choices.append(_c("Update data di node ini (versi +1)", "db:update"))
	choices.append(_c("Tutup", "close"))
	var stored: Array = []
	for frag: String in st.placement:
		if st.placement[frag] == region:
			stored.append(_region_label(frag))
	var text := "Node %s, versi data v%d.\nFragmen tersimpan: %s." % [label, int(node.version), ", ".join(stored) if not stored.is_empty() else "belum ada"]
	return {"pages": [text], "choices": choices}


func _operator_arch_node(st: Dictionary) -> Dictionary:
	var choices: Array = []
	var ready: bool = st.placement.size() == _def.regions.size()
	if ready:
		choices.append(_c("Jalankan query dari 3 kota", "db:run_queries"))
		choices.append(_c("Uji failover: matikan Node Wolverton", "db:fail_node"))
	choices.append(_c("Ulang ruangan", "db:reset_arch"))
	choices.append(_c("Tutup", "close"))
	var pages := ["Pemain dari tiap kota membaca data wilayahnya sendiri. Latency = jarak dari node kota itu ke node yang menyimpan fragmennya."]
	if not ready:
		pages.append("Simpan dulu ketiga fragmen dari Arsip Pusat ke node mana pun, lalu kembali ke saya.")
	return {"pages": pages, "choices": choices}


func _take_fragment(e: SimEntity, region: String) -> void:
	var st := state(e)
	if not _def.regions.has(region) or st.placement.has(region) or str(st.carrying) != "":
		return
	st.carrying = region
	_sim.system(e.id, "Kamu membawa Fragmen %s. Simpan di node yang paling dekat dengan pemakainya." % _region_label(region))


func _store_fragment(e: SimEntity, key: String) -> void:
	var st := state(e)
	var region := str(object(key).get("region", ""))
	if str(st.carrying) == "" or region == "" or not bool(st.nodes[region].up):
		return
	var frag := str(st.carrying)
	st.placement[frag] = region
	st.carrying = ""
	st.nodes[region].version = maxi(int(st.nodes[region].version), 1)
	_packets(e, [[cell(object("archive").cell), cell(object(key).cell), frag, true]])
	_sim.system(e.id, "Fragmen %s disimpan di Node %s." % [_region_label(frag), _region_label(region)])


## Tiap kota membaca fragmennya sendiri: dari node kotanya ke node penyimpan (atau replika terdekat yang hidup).
func _run_queries(e: SimEntity) -> void:
	var st := state(e)
	if st.placement.size() != _def.regions.size():
		return
	st.mode = "arch"
	st.latency = {}
	st.failed = []
	var packets: Array = []
	var total := 0
	for region: String in _def.regions:
		var from := _node_cell(region)
		var holder := _serving_node(st, region)
		if holder == "":
			st.failed.append(region)
			packets.append([from, _node_cell(str(st.placement[region])), region, false])
			continue
		var distance := Grid.chebyshev(from, _node_cell(holder))
		st.latency[region] = distance
		total += distance
		packets.append([from, _node_cell(holder), region, true])
	_packets(e, packets)
	if not st.failed.is_empty():
		_sim.system(e.id, "Query dari %s GAGAL: node penyimpannya mati dan tidak ada replika." % ", ".join(st.failed.map(_region_label)))
	elif total == 0:
		_sim.system(e.id, "Total latency 0 tile: setiap kota membaca dari node lokalnya. Fragmentasi yang tepat!")
	else:
		_sim.system(e.id, "Total latency %d tile. Simpan tiap fragmen di node kota pemakainya supaya latency 0." % total)


## Node yang melayani query wilayah `region`: penyimpan aslinya, atau replika hidup terdekat.
func _serving_node(st: Dictionary, region: String) -> String:
	var holder := str(st.placement.get(region, ""))
	if holder != "" and bool(st.nodes[holder].up):
		return holder
	if not bool(st.replication):
		return ""
	var from := _node_cell(region)
	var best := ""
	var best_distance := 1 << 30
	for node: String in st.nodes:
		if bool(st.nodes[node].up) and Grid.chebyshev(from, _node_cell(node)) < best_distance:
			best = node
			best_distance = Grid.chebyshev(from, _node_cell(node))
	return best


func _node_cell(region: String) -> Vector2i:
	return cell(object("node_" + region).cell)


func _replicate(e: SimEntity) -> void:
	var st := state(e)
	if st.placement.size() != _def.regions.size() or bool(st.replication):
		return
	st.replication = true
	var newest := 1
	for node: String in st.nodes:
		newest = maxi(newest, int(st.nodes[node].version))
	var packets: Array = []
	for frag: String in st.placement:
		var source: String = st.placement[frag]
		for node: String in st.nodes:
			if node != source and bool(st.nodes[node].up):
				packets.append([_node_cell(source), _node_cell(node), frag, true])
	for node: String in st.nodes:
		if bool(st.nodes[node].up):
			st.nodes[node].version = newest
	_packets(e, packets)
	_sim.system(e.id, "Replikasi aktif: setiap node sekarang menyimpan salinan semua fragmen (v%d)." % newest)


## Update di satu node lalu disalin ke node lain yang hidup; node yang mati tertinggal versinya (stale).
func _update_version(e: SimEntity, region: String) -> void:
	var st := state(e)
	if not bool(st.replication) or not bool(st.nodes[region].up):
		return
	var version := int(st.nodes[region].version) + 1
	st.nodes[region].version = version
	var packets: Array = []
	var stale: Array = []
	for node: String in st.nodes:
		if node == region:
			continue
		if bool(st.nodes[node].up):
			st.nodes[node].version = version
			packets.append([_node_cell(region), _node_cell(node), region, true])
		else:
			stale.append(_region_label(node))
	_packets(e, packets)
	if stale.is_empty():
		_sim.system(e.id, "Data diubah di Node %s (v%d) dan langsung disalin ke semua replika: konsisten." % [_region_label(region), version])
	else:
		_sim.system(e.id, "v%d disalin ke node yang hidup. Node %s mati, versinya tertinggal (stale)." % [version, ", ".join(stale)])


func _fail_node(e: SimEntity, region: String) -> void:
	var st := state(e)
	if st.placement.size() != _def.regions.size():
		return
	st.nodes[region].up = false
	_sim.system(e.id, "Node %s DOWN! Menjalankan ulang query..." % _region_label(region))
	_run_queries(e)
	if bool(st.replication) and st.failed.is_empty():
		_sim.system(e.id, "Failover berhasil: query %s dialihkan ke replika yang masih hidup." % _region_label(region))


func _restore_node(e: SimEntity, region: String) -> void:
	var st := state(e)
	if bool(st.nodes[region].up):
		return
	st.nodes[region].up = true
	var newest := 0
	var source := ""
	for node: String in st.nodes:
		if int(st.nodes[node].version) > newest:
			newest = int(st.nodes[node].version)
			source = node
	if bool(st.replication) and int(st.nodes[region].version) < newest:
		st.nodes[region].version = newest
		_packets(e, [[_node_cell(source), _node_cell(region), region, true]])
		_sim.system(e.id, "Node %s hidup lagi dan mengejar ketertinggalan dari replika (v%d)." % [_region_label(region), newest])
	else:
		_sim.system(e.id, "Node %s hidup lagi." % _region_label(region))


func _reset_arch(e: SimEntity) -> void:
	var st := state(e)
	var fresh := _fresh_state()
	for k: String in ["carrying", "placement", "replication", "nodes", "latency", "failed"]:
		st[k] = fresh[k]
	if st.mode == "arch":
		st.mode = ""


# --- Perpustakaan Indeks: full scan vs B-tree ---

func _librarian_node(st: Dictionary) -> Dictionary:
	var pages := ["Cari: SELECT * FROM items WHERE name = '%s';" % _def.target_item]
	var explain: Dictionary = st.explain
	if int(explain.scan) >= 0 or int(explain.index) >= 0:
		pages.append("EXPLAIN terakhir:\nSeq Scan: %s baris\nIndex Scan: %s baris" % [_rows_text(int(explain.scan)), _rows_text(int(explain.index))])
	return {"pages": pages, "choices": [
		_c("Mulai Full Table Scan (lorong rak)", "db:start_scan"),
		_c("Mulai Index Scan (B-tree)", "db:start_index"),
		_c("Tutup", "close")]}


static func _rows_text(rows: int) -> String:
	return "-" if rows < 0 else str(rows)


func _start_query(e: SimEntity, mode: String) -> void:
	var st := state(e)
	st.mode = mode
	st.rows = 0
	st.read = []
	st.found = false
	if mode == "scan":
		_sim.system(e.id, "Full Table Scan: tanpa indeks, baca rak satu per satu sampai %s ketemu." % _def.target_item)
	else:
		_sim.system(e.id, "Index Scan: baca papan Root, ikuti cabang yang memuat huruf %s." % str(_def.target_item).left(1))


func _scan_shelf(e: SimEntity, shelf: int) -> void:
	var st := state(e)
	var key := "scan_%d" % shelf
	if st.mode != "scan" or bool(st.found) or st.read.has(key):
		return
	st.read.append(key)
	st.rows = int(st.rows) + int(_def.scan_rows)
	if shelf == int(_def.scan_target):
		st.found = true
		st.explain.scan = st.rows
		_sim.system(e.id, "%s ketemu di %s setelah membaca %d baris (Seq Scan)." % [_def.target_item, entity(key).display_name, st.rows])
	else:
		_sim.system(e.id, "%s: tidak ada %s. Total %d baris dibaca." % [entity(key).display_name, _def.target_item, st.rows])


func _read_index(e: SimEntity, key: String) -> void:
	var st := state(e)
	if st.mode != "index" or bool(st.found):
		return
	var obj := object(key)
	var letter := str(_def.target_item).left(1)
	if int(obj.level) == 0:
		if not st.read.is_empty():
			_sim.system(e.id, "Mulai dari Root hanya sekali. Ikuti jalur indeks yang ditunjuk.")
			return
		st.read.append(key)
		st.rows = int(st.rows) + READ_INDEX_ROWS
		_sim.system(e.id, "Root: '%s' ada di rentang A-H, jadi ambil cabang kiri." % letter)
		return
	if not st.read.has("idx_root"):
		_sim.system(e.id, "Indeks B-tree harus dibaca dari Root sebelum memilih cabang.")
		return
	if int(obj.branch) != int(_def.target_branch):
		_sim.system(e.id, "Cabang ini tidak mencakup '%s'. Ikuti cabang A-H dari Root." % letter)
		return
	if st.read.has(key):
		_sim.system(e.id, "Cabang ini sudah dibaca. Lanjutkan ke daun G-H.")
		return
	st.read.append(key)
	st.rows = int(st.rows) + READ_INDEX_ROWS
	if int(obj.branch) == int(_def.target_branch):
		_sim.system(e.id, "Cabang %s: '%s' ada di G-H, jadi ambil jalur kanan." % [entity(key).display_name, letter])


func _read_leaf(e: SimEntity, key: String) -> void:
	var st := state(e)
	if st.mode != "index" or bool(st.found):
		return
	var obj := object(key)
	var branch_key := "idx_%d" % int(_def.target_branch)
	if not st.read.has(branch_key):
		_sim.system(e.id, "Baca Root dan cabang yang benar dulu sebelum membuka daun.")
		return
	if int(obj.branch) != int(_def.target_branch):
		_sim.system(e.id, "Daun ini berada di cabang yang salah. Ikuti jalur dari Root.")
		return
	if st.read.has(key):
		return
	st.read.append(key)
	st.rows = int(st.rows) + READ_INDEX_ROWS
	if (obj["keys"] as Array).has(_def.target_item):
		st.found = true
		st.explain.index = st.rows
		_sim.system(e.id, "%s ketemu di daun %s setelah membaca %d baris (Index Scan)." % [_def.target_item, obj.name, st.rows])
		if int(st.explain.scan) > 0:
			_sim.system(e.id, "EXPLAIN: Seq Scan %d baris vs Index Scan %d baris, %dx lebih hemat." % [st.explain.scan, st.rows, int(st.explain.scan) / maxi(int(st.rows), 1)])
	else:
		_sim.system(e.id, "Daun %s berisi %s. Bukan di sini, baris terbuang." % [obj.name, ", ".join(obj["keys"])])


# --- Altar Two-Phase Commit ---

func _reset_txn() -> void:
	_txn = {"phase": "idle", "votes": [VOTE_NONE, VOTE_NONE, VOTE_NONE], "humans": [false, false, false], "deadline": 0, "until": 0, "fail_altar": -1, "auto_at": [0, 0, 0]}


func txn() -> Dictionary:
	return _txn


func _coordinator_node() -> Dictionary:
	match str(_txn.phase):
		"prepare":
			return {"pages": ["PREPARE sudah dikirim. Menunggu jawaban 3 altar..."], "choices": [_c("Tutup", "close")]}
		"committed":
			return {"pages": ["COMMIT! Gerbang ke Peti Hadiah terbuka."], "choices": [_c("Tutup", "close")]}
		"aborted":
			return {"pages": ["ROLLBACK. Tunggu sebentar lalu coba lagi."], "choices": [_c("Tutup", "close")]}
	return {"pages": ["Transaksi: pindahkan Peti Hadiah ke ketiga node sekaligus.", "Saya kirim PREPARE ke 3 altar. Semua harus menjawab YES sebelum %d detik." % int(_def.txn_timeout_s)], "choices": [
		_c("Mulai transaksi", "db:txn_start"),
		_c("Mulai transaksi (simulasi Node 2 gagal)", "db:txn_start_fail"),
		_c("Tutup", "close")]}


func _altar_node(e: SimEntity, altar: int) -> Dictionary:
	if str(_txn.phase) != "prepare":
		return {"pages": ["Altar Node %d menunggu PREPARE dari Kristal Koordinator." % (altar + 1)], "choices": [_c("Tutup", "close")]}
	if str(_txn.votes[altar]) != VOTE_NONE:
		return {"pages": ["Altar Node %d sudah menjawab %s." % [altar + 1, str(_txn.votes[altar]).to_upper()]], "choices": [_c("Tutup", "close")]}
	return {"pages": ["PREPARE dari koordinator: apakah Node %d siap menyimpan transaksi ini?" % (altar + 1)], "choices": [
		_c("YES, siap commit", "db:vote|" + VOTE_YES), _c("NO, batalkan", "db:vote|" + VOTE_NO)]}


func _start_txn(e: SimEntity, fail: bool) -> void:
	if str(_txn.phase) != "idle":
		return
	_reset_txn()
	_txn.phase = "prepare"
	_txn.deadline = _sim.tick + Constants.ticks(float(_def.txn_timeout_s))
	_txn.fail_altar = 1 if fail else -1
	var step := Constants.ticks(float(_def.operator_vote_s))
	for i in ALTARS:
		_txn.auto_at[i] = _sim.tick + step + i * Constants.ticks(0.7)
	var coord := cell(object("coordinator").cell)
	var packets: Array = []
	for i in ALTARS:
		packets.append([coord, cell(object("altar_%d" % i).cell), "prepare", true])
	_packets_all(packets)
	_announce("%s memulai transaksi: PREPARE dikirim ke 3 altar." % e.display_name)
	_send_txn()


## Altar tanpa pemain di sampingnya dijawab operatornya; altar dengan pemain menunggu pemain itu.
func _update_prepare() -> void:
	var changed := false
	for i in ALTARS:
		var human := _player_at_altar(i) != null
		if bool(_txn.humans[i]) != human:
			_txn.humans[i] = human
			changed = true
		if str(_txn.votes[i]) == VOTE_NONE and not human and _sim.tick >= int(_txn.auto_at[i]):
			_cast_vote(i, VOTE_NO if i == int(_txn.fail_altar) else VOTE_YES, "Operator %d" % (i + 1))
			changed = true
	if str(_txn.phase) == "prepare" and _sim.tick >= int(_txn.deadline):
		_finish(false, "waktu habis")
		return
	if changed:
		_send_txn()
	elif str(_txn.phase) == "prepare" and _sim.tick % 10 == 0:
		_send_txn()


func _player_at_altar(altar: int) -> SimEntity:
	var at := entity("altar_%d" % altar)
	if at == null:
		return null
	for id: int in _sim.players_on_map(MAP_ID):
		var p: SimEntity = _sim.entities.get(id)
		if p != null and p.is_alive() and Grid.chebyshev(p.cell, at.cell) <= ALTAR_TILES:
			return p
	return null


func _player_vote(e: SimEntity, altar: int, vote: String) -> void:
	if str(_txn.phase) != "prepare" or altar < 0 or altar >= ALTARS or str(_txn.votes[altar]) != VOTE_NONE:
		return
	if vote != VOTE_YES and vote != VOTE_NO:
		return
	if Grid.chebyshev(e.cell, entity("altar_%d" % altar).cell) > ALTAR_TILES:
		return
	_cast_vote(altar, vote, e.display_name)
	_send_txn()


func _cast_vote(altar: int, vote: String, who: String) -> void:
	_txn.votes[altar] = vote
	_packets_all([[cell(object("altar_%d" % altar).cell), cell(object("coordinator").cell), "yes" if vote == VOTE_YES else "no", vote == VOTE_YES]])
	_announce("Altar Node %d: %s (%s)." % [altar + 1, vote.to_upper(), who])
	if vote == VOTE_NO:
		_finish(false, "Node %d menjawab NO" % (altar + 1))
	elif (_txn.votes as Array).all(func(v: String) -> bool: return v == VOTE_YES):
		_finish(true, "")


func _finish(committed: bool, reason: String) -> void:
	_txn.phase = "committed" if committed else "aborted"
	_txn.until = _sim.tick + Constants.ticks(4.0)
	var coord := cell(object("coordinator").cell)
	var packets: Array = []
	for i in ALTARS:
		packets.append([coord, cell(object("altar_%d" % i).cell), "commit" if committed else "rollback", committed])
	_packets_all(packets)
	if committed:
		_reward_unlocked = true
		_announce("COMMIT: semua node setuju, transaksi tersimpan di 3 node. Gerbang terbuka %d detik." % int(_def.gate_open_s))
		_open_gate()
	else:
		_announce("ROLLBACK (%s): tidak ada node yang menyimpan perubahan." % reason)
	_send_txn()


func _open_gate() -> void:
	var gate := entity("gate")
	if gate != null:
		_sim.remove_entity(gate.id)
	_gate_close_at = _sim.tick + Constants.ticks(float(_def.gate_open_s))


func _close_gate() -> void:
	var gate_cell := cell(object("gate").cell)
	if not Occupancy.is_free(gate_cell):
		_gate_close_at = _sim.tick + Constants.ticks(1.0)
		return
	_gate_close_at = -1
	var obj := object("gate")
	var e := SimEntity.new()
	e.id = _ids.gate
	e.kind = SimEntity.Kind.NPC
	e.npc_id = "db:gate"
	e.npc_type = str(obj.type)
	e.display_name = str(obj.name)
	e.cell = gate_cell
	e.home = gate_cell
	e.recompute()
	e.hp = e.max_hp()
	_sim.add_entity(e)


func gate_open() -> bool:
	return entity("gate") == null


func _claim_reward(e: SimEntity) -> void:
	var st := state(e)
	if bool(_claimed_members.get(e.member_id, false)) or not _reward_unlocked:
		_sim.system(e.id, "Peti hanya dapat dibuka setelah transaksi COMMIT.")
		return
	st.claimed = true
	_claimed_members[e.member_id] = true
	e.money += int(_def.reward_money)
	_sim.send_sheet(e)
	_sim.system(e.id, "Hadiah transaksi: +%s." % Rules.money_text(int(_def.reward_money)))


func _announce(text: String) -> void:
	for id: int in _sim.players_on_map(MAP_ID):
		_sim.system(id, text)


# --- event ke klien ---

## Keadaan materi milik pemain (Query Monitor + tampilan objek di dunia).
func _send_state(e: SimEntity) -> void:
	_sim.emit_event(&"db_state", [state(e).duplicate(true)], Sim.Scope.OWNER, e.id)


func send_on_enter(e: SimEntity) -> void:
	if in_realm(e):
		_send_state(e)
		_sim.emit_event(&"db_txn", [_txn_view()], Sim.Scope.OWNER, e.id)


func _txn_view() -> Dictionary:
	var left := maxi(0, int(_txn.deadline) - _sim.tick) if str(_txn.phase) == "prepare" else 0
	return {"phase": _txn.phase, "votes": (_txn.votes as Array).duplicate(), "humans": (_txn.humans as Array).duplicate(), "left_s": left * Constants.TICK, "gate_open": gate_open()}


func _send_txn() -> void:
	var players: Array = _sim.players_on_map(MAP_ID)
	if not players.is_empty():
		_sim.emit_event(&"db_txn", [_txn_view()], Sim.Scope.LIST, 0, players)


## Paket data yang beranimasi di dunia: [dari, ke, warna/jenis, berhasil].
func _packets(e: SimEntity, packets: Array) -> void:
	_sim.emit_event(&"db_packets", [packets], Sim.Scope.OWNER, e.id)


func _packets_all(packets: Array) -> void:
	var players: Array = _sim.players_on_map(MAP_ID)
	if not players.is_empty():
		_sim.emit_event(&"db_packets", [packets], Sim.Scope.LIST, 0, players)
