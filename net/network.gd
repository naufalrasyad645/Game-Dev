extends Node
## Transport between the simulation and the game scene (autoload "Net"), mechanics spec §12.
## The authority (solo game or host) runs Sim; Net hands Sim's events to every player allowed to see them.
## OFFLINE: events loop straight back to the local scene. HOST: events go out over ENet, filtered by area
## of interest. CLIENT: events arrive from the host; the client only predicts its own steps.
## Clients send intents (seq, dir, run) batched at the tick rate and actions (attack, chat...), never
## positions or results. The server validates both with the same Grid/Occupancy code (R-31) and wins (R-32).

signal event_received(name: StringName, args: Array)
signal snapshot_received(entries: Array)
signal own_corrected(cell: Vector2i, facing: Vector2i)
signal disconnected(reason: String)
## Jawaban login / sign up / create / enter / logout: {ok, message, heroes, hero}.
signal account_replied(kind: StringName, reply: Dictionary)
signal connected_to_host

enum Mode { OFFLINE, HOST, CLIENT }

const HOST_ID := 1
## Langkah (intent/ack) punya channel ENet sendiri: event yang hilang dan dikirim ulang tidak menahan gerak.
const MOVE_CHANNEL := 1
## DTLS: klien hanya percaya sertifikat ini, kunci privatnya hanya ada di mesin server.
const CERT_PATH := "res://net/server.crt"
const KEY_PATH := "user://server.key"
const CERT_NAME := "mirage-server"
## Salah password sebanyak ini memutus akses login koneksi itu.
const MAX_LOGIN_FAILS := 5
const ACCOUNT_KINDS: Array[StringName] = [&"signup", &"login", &"create", &"enter", &"logout"]
## Actions a client may send; anything else is dropped before Sim sees it.
const CLIENT_ACTIONS: Array[StringName] = [
	&"turn", &"set_appearance", &"respawn", &"emote_state", &"attack", &"stop_attack", &"target", &"sit", &"chat", &"cast", &"pickup", &"use_item", &"equip", &"unequip", &"drop",
	&"split", &"move_item", &"hotbar_set", &"hotbar_use", &"talk", &"choose", &"buy", &"sell", &"deposit", &"withdraw",
	&"close_npc", &"party_invite", &"trade_request", &"guild_invite", &"accept", &"party_leave", &"trade_offer",
	&"party_start", &"party_join", &"party_decline", &"party_revoke", &"party_promote", &"party_kick",
	&"trade_money", &"trade_confirm", &"trade_cancel", &"open_bag", &"take_loot",
	&"friend_add", &"friend_remove", &"ignore_add", &"ignore_remove",
]

var mode := Mode.OFFLINE
## Prints every server step decision and client ack; set by tools/capture for multiplayer tests.
var debug := false
## Set by the game scene before enter_world(): the map spawn point and each member's tile.
var spawn_cell := Vector2i.ZERO
## Set from the server's pvp_lock event, so step prediction matches PvpDesk.blocks_step.
var pvp_locked := false
var member_cells: Array[Vector2i] = []

var _tick_accum := 0.0
var _client_tick := 0
var _world_ready := false
var _seq := 0
# Client: predictions not yet acknowledged (R-28), intents waiting for the next tick, entity kinds seen.
var _pending: Array[Dictionary] = []
var _outbox: Array = []
var _kinds: Dictionary[int, String] = {}
# Server state, keyed by peer id. Game state lives in Sim; this is only the connection's.
var _peers: Dictionary[int, Dictionary] = {}
var _buckets: Dictionary[Vector2i, Dictionary] = {}
var _entity_bucket: Dictionary[int, Vector2i] = {}
var _visible: Dictionary[int, Dictionary] = {}
# Authority: akun per koneksi (email, salah login, hero yang dipilih).
var _accounts: AccountStore
var _sessions: Dictionary[int, Dictionary] = {}
# Client: permintaan akun yang menunggu koneksi tersambung.
var _queued: Array = []


func _ready() -> void:
	Sim.event.connect(_on_sim_event)


func is_online() -> bool:
	return mode != Mode.OFFLINE


func is_authority() -> bool:
	return mode != Mode.CLIENT


func my_id() -> int:
	return multiplayer.get_unique_id() if is_online() else HOST_ID


func state_label() -> String:
	match mode:
		Mode.HOST:
			return "HOST"
		Mode.CLIENT:
			return "CLIENT %d" % my_id()
	return "SOLO"


func host() -> Error:
	var peer := DualPeer.new()
	var err := peer.setup(Constants.PORT, Constants.WS_PORT, Constants.MAX_CLIENTS)
	if err != OK:
		return err
	if FileAccess.file_exists(KEY_PATH):
		var key := CryptoKey.new()
		var cert := X509Certificate.new()
		if key.load(KEY_PATH) != OK or cert.load(CERT_PATH) != OK:
			return ERR_FILE_CORRUPT
		err = peer.enet.host.dtls_server_setup(TLSOptions.server(key, cert))
		if err != OK:
			return err
	else:
		push_warning("No %s: hosting without DTLS, clients will not connect" % KEY_PATH)
	# Client hanya bicara ke server: relay hanya menyiarkan join/leave ke semua (N^2) dan
	# mengirim ke peer yang sudah putus saat banyak yang lepas bersamaan.
	(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.multiplayer_peer = peer
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	_reset(Mode.HOST)
	return OK


func join(address: String) -> Error:
	# browser tidak bisa UDP: lewat WebSocket + TLS proxy server
	if OS.has_feature("web") or "--ws" in OS.get_cmdline_user_args():
		return _join_ws(address)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, Constants.PORT)
	if err != OK:
		return err
	# password lewat internet: wajib DTLS ke sertifikat server tim
	var cert := X509Certificate.new()
	err = cert.load(CERT_PATH)
	if err == OK:
		err = peer.host.dtls_client_setup(CERT_NAME, TLSOptions.client(cert))
	if err != OK:
		peer.close()
		return err
	_start_client(peer, "%s:%d" % [address, Constants.PORT])
	return OK


## Desktop testing: `-- --ws` with an address joins ws://<address>:WS_PORT (no proxy, plain WebSocket).
func _join_ws(address: String) -> Error:
	var url := Constants.WS_URL
	if not OS.has_feature("web") and not address.is_empty():
		url = "ws://%s:%d" % [address, Constants.WS_PORT]
	var peer := WebSocketMultiplayerPeer.new()
	peer.inbound_buffer_size = DualPeer.BUFFER_SIZE
	peer.outbound_buffer_size = DualPeer.BUFFER_SIZE
	var err := peer.create_client(url)
	if err != OK:
		peer.close()
		return err
	_start_client(peer, url)
	return OK


func _start_client(peer: MultiplayerPeer, where: String) -> void:
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_on_connected, CONNECT_ONE_SHOT)
	multiplayer.connection_failed.connect(_drop.bind("Could not reach %s" % where), CONNECT_ONE_SHOT)
	multiplayer.server_disconnected.connect(_drop.bind("Host closed the game"), CONNECT_ONE_SHOT)
	_reset(Mode.CLIENT)


## Called by the game scene once its map is loaded. The authority joins its own player at once; a client
## says hello only when both the connection and the map are ready, so no spawn can arrive too early.
func enter_world() -> void:
	_world_ready = true
	if is_authority():
		if not Session.hero.is_empty():
			_server_join(HOST_ID, Session.hero)
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_hello.rpc_id(HOST_ID)


## Leaves the world: the authority saves everyone (Sim.stop) before the connection closes.
func leave() -> void:
	if is_authority():
		Sim.stop()
	if is_online():
		multiplayer.multiplayer_peer = null
	_reset(Mode.OFFLINE)


# --- local player entry points ---

## Solo and host: the local player's step goes through the server path at once. Returns its cell after.
func local_step(dir: Vector2i, run: bool) -> Vector2i:
	if not _peers.has(HOST_ID):
		return Occupancy.cell_of(HOST_ID)
	if not Sim.can_step(HOST_ID):
		Sim.try_step(HOST_ID, dir, run)
		return Occupancy.cell_of(HOST_ID)
	_seq += 1
	_queue_intent(HOST_ID, _seq, dir, run)
	_process_peer(HOST_ID)
	return Occupancy.cell_of(HOST_ID)


## R-28: the client steps at once and keeps the prediction, keyed by seq, until the server answers.
func predict_step(from: Vector2i, dir: Vector2i, run: bool) -> Vector2i:
	_seq += 1
	_outbox.append([_seq, dir, run])
	# The server refuses a PvP-locked player's step into a safe zone (PvpDesk); predict the same refusal.
	var refused := pvp_locked and Grid.is_safe_cell(from + dir) and not Grid.is_safe_cell(from)
	var to := from if refused else Grid.resolve_step(my_id(), from, dir)
	_pending.append({"seq": _seq, "dir": dir, "to": to})
	return to


func send_action(kind: StringName, args: Array = []) -> void:
	if is_authority():
		Sim.action(HOST_ID, kind, args)
	else:
		_act.rpc_id(HOST_ID, kind, args)


func send_chat(text: String) -> void:
	send_action(&"chat", [text])


# --- tick ---

func _process(delta: float) -> void:
	if mode != Mode.CLIENT:
		return
	_tick_accum += delta
	while _tick_accum >= Constants.TICK:
		_tick_accum -= Constants.TICK
		_client_tick += 1
		if not _outbox.is_empty():
			_intents.rpc_id(HOST_ID, _outbox)
			_outbox = []


## Driven by Sim.advance() on the authority: movement intents first, then 10 Hz snapshots.
func server_tick() -> void:
	if not is_authority():
		return
	for peer in _peers.keys():
		_process_peer(peer)
	if mode == Mode.HOST and Sim.tick % Constants.ticks(1.0 / Constants.SNAPSHOT_HZ) == 0:
		for viewer in _peers:
			if not _is_live(viewer):
				continue
			var entries: Array = []
			for id: int in _visible[viewer]:
				var e: SimEntity = Sim.entities.get(id)
				if e != null:
					entries.append([id, e.cell, e.facing])
			# Paket unreliable di atas MTU dipecah ENet dan lebih sering hilang: kirim per potongan.
			for start in range(0, maxi(entries.size(), 1), Constants.SNAPSHOT_CHUNK):
				_snapshot.rpc_id(viewer, entries.slice(start, start + Constants.SNAPSHOT_CHUNK))


## Menu akun: online ke server, offline ke AccountStore di PC ini. Jawaban lewat account_replied.
func request_account(kind: StringName, args: Array = []) -> void:
	if mode == Mode.CLIENT:
		if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			_account.rpc_id(HOST_ID, kind, args)
		else:
			_queued.append([kind, args])
		return
	var reply := _handle_account(HOST_ID, kind, args)
	_reply_local.call_deferred(kind, reply)


func _reply_local(kind: StringName, reply: Dictionary) -> void:
	account_replied.emit(kind, reply)


# --- client -> server ---

## Masuk dunia dengan hero yang sudah dipilih lewat "enter"; tanpa itu diabaikan.
@rpc("any_peer", "call_remote", "reliable")
func _hello() -> void:
	if mode == Mode.HOST:
		var peer := multiplayer.get_remote_sender_id()
		_server_join(peer, _sessions.get(peer, {}).get("hero", {}))


@rpc("any_peer", "call_remote", "reliable")
func _account(kind: StringName, args: Array) -> void:
	if mode != Mode.HOST:
		return
	var peer := multiplayer.get_remote_sender_id()
	_account_reply.rpc_id(peer, kind, _handle_account(peer, kind, args))


@rpc("authority", "call_remote", "reliable")
func _account_reply(kind: StringName, reply: Dictionary) -> void:
	account_replied.emit(kind, reply)


@rpc("any_peer", "call_remote", "reliable", MOVE_CHANNEL)
func _intents(batch: Array) -> void:
	if mode != Mode.HOST:
		return
	var peer := multiplayer.get_remote_sender_id()
	for intent: Variant in batch:
		if intent is Array and intent.size() == 3 and intent[0] is int and intent[1] is Vector2i:
			_queue_intent(peer, int(intent[0]), intent[1], bool(intent[2]))


@rpc("any_peer", "call_remote", "reliable")
func _act(kind: StringName, args: Array) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if mode == Mode.HOST and _peers.has(peer) and CLIENT_ACTIONS.has(kind):
		Sim.action(peer, kind, args)


# --- server -> clients (call_local so the host's own view goes through the same handler) ---

@rpc("authority", "call_local", "reliable")
func _ev(name: StringName, args: Array) -> void:
	if mode == Mode.CLIENT:
		_track(name, args)
	event_received.emit(name, args)


@rpc("authority", "call_local", "unreliable_ordered")
func _snapshot(entries: Array) -> void:
	if mode == Mode.CLIENT:
		for entry: Array in entries:
			if entry[0] != my_id() and _kinds.get(entry[0], "") != "":
				Occupancy.place(entry[0], entry[1])
	snapshot_received.emit(entries)
	if mode != Mode.CLIENT or not _pending.is_empty():
		return
	for entry: Array in entries:
		if entry[0] == my_id() and entry[1] != Occupancy.cell_of(my_id()):
			_force_own_cell(entry[1])
			own_corrected.emit(entry[1], entry[2])


@rpc("authority", "call_remote", "reliable", MOVE_CHANNEL)
func _ack(seq: int, cell: Vector2i, facing: Vector2i) -> void:
	var predicted := Occupancy.NO_CELL
	while not _pending.is_empty() and int(_pending[0].seq) <= seq:
		var done: Dictionary = _pending.pop_front()
		if done.seq == seq:
			predicted = done.to
	if debug:
		print("ACK seq %d server %s predicted %s" % [seq, cell, predicted])
	if predicted == cell:
		return
	# R-29/R-32: the server disagrees — snap to its tile, then replay what it has not seen yet.
	_force_own_cell(cell)
	var replayed := cell
	for p in _pending:
		p.to = Grid.resolve_step(my_id(), replayed, p.dir)
		replayed = p.to
	own_corrected.emit(replayed, facing)


## Client mirror of the server's occupancy, so predictions collide with monsters and players too.
func _track(name: StringName, args: Array) -> void:
	match name:
		&"spawned":
			var info: Dictionary = args[1]
			_kinds[args[0]] = str(info.kind)
			if not (info.kind == "mob" and info.life == "dead") and args[0] != my_id():
				Occupancy.place(args[0], info.cell)
			elif args[0] == my_id():
				_force_own_cell(info.cell)
		&"moved":
			if args[0] != my_id():
				Occupancy.place(args[0], args[2])
		&"teleported":
			if args[0] == my_id():
				_pending.clear()
				_force_own_cell(args[1])
			else:
				Occupancy.place(args[0], args[1])
		&"life":
			if args[1] == "dead" and _kinds.get(args[0], "") == "mob":
				Occupancy.release(args[0])
		&"despawned":
			Occupancy.release(args[0])
			_kinds.erase(args[0])


# --- server logic ---

func _server_join(peer: int, hero: Dictionary) -> void:
	if _peers.has(peer) or hero.is_empty():
		return
	# Two connections may both have passed "enter" for one hero before either came in: the first one wins.
	for other in _peers:
		if _peers[other].hero_id == str(hero.id):
			return
	var member := int(hero.get("member", -1))
	# R-12: a team hero takes the member's tile; the static member leaves the world.
	if member >= 0:
		Occupancy.release(Members.entity_id(member))
	var fallback := member_cells[member] if member >= 0 and member < member_cells.size() else spawn_cell
	_peers[peer] = {"member": member, "hero_id": str(hero.id), "name": str(hero.name), "queue": [], "last_seq": 0}
	_visible[peer] = {}
	Sim.join_player(peer, hero, fallback)
	_broadcast_roster()
	_announce("%s joined the realm." % hero.name)


## Semua permintaan akun dicek di sini; client hanya mengirim email/password atau indeks slot.
func _handle_account(peer: int, kind: StringName, args: Array) -> Dictionary:
	if not ACCOUNT_KINDS.has(kind):
		return _account_fail("Unknown request.")
	if _accounts == null:
		_accounts = AccountStore.new()
	var session: Dictionary = _sessions.get(peer, {})
	var email := str(session.get("email", ""))
	match kind:
		&"signup", &"login":
			if args.size() != 2 or not args[0] is String or not args[1] is String:
				return _account_fail("Bad request.")
			if int(session.get("fails", 0)) >= MAX_LOGIN_FAILS:
				return _account_fail("Too many attempts. Restart the game to try again.")
			var error := _accounts.sign_up(args[0], args[1]) if kind == &"signup" else _accounts.log_in(args[0], args[1])
			if not error.is_empty():
				session.fails = int(session.get("fails", 0)) + 1
				_sessions[peer] = session
				return _account_fail(error)
			email = AccountStore.normalize(args[0])
			_sessions[peer] = {"email": email, "fails": 0}
		&"create":
			if email.is_empty():
				return _account_fail("Log in first.")
			if args.size() != 4 or not args[0] is int or not args[1] is String or not args[2] is String or not args[3] is String:
				return _account_fail("Bad request.")
			var error := _accounts.create_hero(email, args[0], args[1], args[2], args[3])
			if not error.is_empty():
				return _account_fail(error, _accounts.heroes(email))
		&"enter":
			if email.is_empty() or args.size() != 1 or not args[0] is int:
				return _account_fail("Log in first.")
			var hero := _accounts.hero_of(email, args[0])
			if hero.is_empty():
				return _account_fail("Pick a hero first.", _accounts.heroes(email))
			for other in _peers:
				if _peers[other].hero_id == hero.id:
					return _account_fail("%s is already in the realm." % hero.name, _accounts.heroes(email))
			session.hero = hero
			_sessions[peer] = session
			return {"ok": true, "message": "", "heroes": _accounts.heroes(email), "hero": hero}
		&"logout":
			_sessions.erase(peer)
			return {"ok": true, "message": "", "heroes": [], "hero": {}}
	return {"ok": true, "message": "", "heroes": _accounts.heroes(email), "hero": {}}


func _account_fail(message: String, heroes: Array = []) -> Dictionary:
	return {"ok": false, "message": message, "heroes": heroes, "hero": {}}


func _queue_intent(peer: int, seq: int, dir: Vector2i, run: bool) -> void:
	var p: Dictionary = _peers.get(peer, {})
	if p.is_empty() or seq <= int(p.last_seq) or not Grid.is_valid_dir(dir):
		return
	p.last_seq = seq
	var queue: Array = p.queue
	if queue.size() < Constants.INTENT_QUEUE:
		queue.append([seq, dir, run])
	elif peer != HOST_ID and _is_live(peer):
		# Overflow is a refusal: the client's prediction for this seq gets corrected.
		_ack.rpc_id(peer, seq, Occupancy.cell_of(peer), Sim.entities[peer].facing)


func _process_peer(peer: int) -> void:
	var queue: Array = _peers[peer].queue
	if queue.is_empty() or not Sim.can_step(peer):
		return
	var intent: Array = queue.pop_front()
	var from := Occupancy.cell_of(peer)
	var to := Sim.try_step(peer, intent[1], intent[2])
	if debug:
		print("SRV t%d peer %d seq %d %s -> %s %s" % [Sim.tick, peer, intent[0], from, to, "ok" if to != from else "REFUSED"])
	if to == from:
		queue.clear()
	if peer != HOST_ID and Sim.entities.has(peer) and _is_live(peer):
		_ack.rpc_id(peer, int(intent[0]), Occupancy.cell_of(peer), Sim.entities[peer].facing)


func _broadcast_roster() -> void:
	var taken: Array = []
	for peer in _peers:
		if _peers[peer].member >= 0 and not taken.has(_peers[peer].member):
			taken.append(_peers[peer].member)
	Sim.emit_event(&"roster", [taken, _peers.size()], Sim.Scope.ALL, 0)


func _announce(text: String) -> void:
	Sim.emit_event(&"system", [text], Sim.Scope.ALL, 0)


func _on_peer_disconnected(peer: int) -> void:
	_sessions.erase(peer)
	if not _peers.has(peer):
		return
	var member_name := str(_peers[peer].name)
	_peers.erase(peer)
	_visible.erase(peer)
	Sim.leave_player(peer)
	_broadcast_roster()
	_announce("%s left the realm." % member_name)


# --- routing Sim events (authority side) ---

## The solo game is routed like a hosted one, so its scene only ever holds what is near the player
## instead of every monster in the world.
func _on_sim_event(name: StringName, args: Array, scope: int, subject: int, recipients: Array) -> void:
	if mode != Mode.CLIENT:
		_route(name, args, scope, subject, recipients)


## One event to one viewer: over the wire when hosting, straight to the scene for the solo player.
func _send(viewer: int, name: StringName, args: Array) -> void:
	if mode == Mode.OFFLINE:
		event_received.emit(name, args)
	elif _is_live(viewer):
		_ev.rpc_id(viewer, name, args)


## Saat beberapa client putus dalam satu poll, ENet sudah me-reset peer lain sebelum sinyal mereka
## sampai; kirim ke peer itu hanya menghasilkan error "max channels: 0".
func _is_live(peer: int) -> bool:
	var dual := multiplayer.multiplayer_peer as DualPeer
	return peer == HOST_ID or dual == null or dual.is_live(peer)


func _route(name: StringName, args: Array, scope: int, subject: int, recipients: Array) -> void:
	match name:
		&"spawned":
			var bucket := bucket_of((args[1] as Dictionary).cell)
			_bucket_add(subject, bucket)
			_refresh_views_around([bucket])
			return
		&"despawned":
			for viewer in _peers:
				if _visible[viewer].erase(subject):
					_send(viewer, name, args)
			_bucket_remove(subject, _entity_bucket.get(subject, Vector2i.ZERO))
			return
		&"moved", &"teleported":
			for viewer in _peers:
				if _visible[viewer].has(subject) and (viewer != subject or name == &"teleported"):
					_send(viewer, name, args)
			_on_entity_moved(subject, args[2] if name == &"moved" else args[1])
			return
	match scope:
		Sim.Scope.VISIBLE:
			for viewer in _peers:
				if _visible[viewer].has(subject):
					_send(viewer, name, args)
		Sim.Scope.OWNER:
			if _peers.has(subject):
				_send(subject, name, args)
		Sim.Scope.ALL:
			for viewer in _peers:
				_send(viewer, name, args)
		Sim.Scope.LIST:
			for viewer: int in recipients:
				if _peers.has(viewer):
					_send(viewer, name, args)


# --- interest management (R-30): buckets of AOI_TILES, subscribers are the 3x3 buckets around ---

static func bucket_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / Constants.AOI_TILES), floori(float(cell.y) / Constants.AOI_TILES))


func _bucket_add(id: int, bucket: Vector2i) -> void:
	if not _buckets.has(bucket):
		_buckets[bucket] = {}
	_buckets[bucket][id] = true
	_entity_bucket[id] = bucket


func _bucket_remove(id: int, bucket: Vector2i) -> void:
	_entity_bucket.erase(id)
	if _buckets.has(bucket):
		_buckets[bucket].erase(id)
		if _buckets[bucket].is_empty():
			_buckets.erase(bucket)


func _ids_near(bucket: Vector2i) -> Array[int]:
	var ids: Array[int] = []
	for y in range(-1, 2):
		for x in range(-1, 2):
			ids.append_array(_buckets.get(bucket + Vector2i(x, y), {}).keys())
	return ids


func _on_entity_moved(id: int, to: Vector2i) -> void:
	var old_bucket: Vector2i = _entity_bucket.get(id, bucket_of(to))
	var new_bucket := bucket_of(to)
	if old_bucket == new_bucket:
		return
	_bucket_remove(id, old_bucket)
	_bucket_add(id, new_bucket)
	_refresh_views_around([old_bucket, new_bucket])


## Recomputes what every peer near these buckets can see, sending only spawn/despawn diffs.
func _refresh_views_around(buckets: Array[Vector2i]) -> void:
	var viewers := {}
	for bucket in buckets:
		for id in _ids_near(bucket):
			if _peers.has(id):
				viewers[id] = true
	for viewer: int in viewers:
		var wanted := {}
		for id in _ids_near(_entity_bucket.get(viewer, Vector2i.ZERO)):
			wanted[id] = true
		var seen: Dictionary = _visible[viewer]
		for id: int in seen.keys():
			if not wanted.has(id):
				seen.erase(id)
				_send(viewer, &"despawned", [id])
		for id: int in wanted:
			if not seen.has(id) and Sim.entities.has(id):
				seen[id] = true
				_send(viewer, &"spawned", [id, Sim.info(Sim.entities[id])])


# --- helpers ---

func _force_own_cell(cell: Vector2i) -> void:
	var other := Occupancy.occupant(cell)
	if other != 0 and other != my_id():
		Occupancy.release(other)
	Occupancy.place(my_id(), cell)


func _on_connected() -> void:
	connected_to_host.emit()
	for queued: Array in _queued:
		_account.rpc_id(HOST_ID, queued[0], queued[1])
	_queued.clear()
	if _world_ready:
		_hello.rpc_id(HOST_ID)


func _drop(reason: String) -> void:
	leave()
	disconnected.emit(reason)


func _reset(new_mode: Mode) -> void:
	mode = new_mode
	_client_tick = 0
	_tick_accum = 0.0
	_seq = 0
	_world_ready = false
	_pending.clear()
	_outbox = []
	_kinds.clear()
	_peers.clear()
	_buckets.clear()
	_entity_bucket.clear()
	_visible.clear()
	_sessions.clear()
	_queued.clear()


func _exit_tree() -> void:
	if is_authority():
		Sim.stop()
