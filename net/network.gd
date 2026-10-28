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

enum Mode { OFFLINE, HOST, CLIENT }

const HOST_ID := 1
## Actions a client may send; anything else is dropped before Sim sees it.
const CLIENT_ACTIONS: Array[StringName] = [
	&"turn", &"set_appearance", &"respawn", &"emote_state", &"attack", &"stop_attack", &"target", &"sit", &"chat", &"cast", &"pickup", &"use_item", &"equip", &"unequip", &"drop",
	&"split", &"move_item", &"hotbar_set", &"hotbar_use", &"talk", &"choose", &"buy", &"sell", &"deposit", &"withdraw",
	&"close_npc", &"party_invite", &"trade_request", &"guild_invite", &"accept", &"party_leave", &"trade_offer",
	&"trade_money", &"trade_confirm", &"trade_cancel", &"open_bag", &"take_loot",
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
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(Constants.PORT, Constants.MAX_CLIENTS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	_reset(Mode.HOST)
	return OK


func join(address: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, Constants.PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_on_connected, CONNECT_ONE_SHOT)
	multiplayer.connection_failed.connect(
			_drop.bind("Could not reach %s:%d" % [address, Constants.PORT]), CONNECT_ONE_SHOT)
	multiplayer.server_disconnected.connect(_drop.bind("Host closed the game"), CONNECT_ONE_SHOT)
	_reset(Mode.CLIENT)
	return OK


## Called by the game scene once its map is loaded. The authority joins its own player at once; a client
## says hello only when both the connection and the map are ready, so no spawn can arrive too early.
func enter_world() -> void:
	_world_ready = true
	if is_authority():
		_server_join(HOST_ID, Session.selected)
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_hello.rpc_id(HOST_ID, Session.selected)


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
			var entries: Array = []
			for id: int in _visible[viewer]:
				var e: SimEntity = Sim.entities.get(id)
				if e != null:
					entries.append([id, e.cell, e.facing])
			_snapshot.rpc_id(viewer, entries)


# --- client -> server ---

@rpc("any_peer", "call_remote", "reliable")
func _hello(member_index: int) -> void:
	if mode == Mode.HOST:
		_server_join(multiplayer.get_remote_sender_id(), member_index)


@rpc("any_peer", "call_remote", "reliable")
func _intents(batch: Array) -> void:
	if mode != Mode.HOST:
		return
	var peer := multiplayer.get_remote_sender_id()
	for intent: Variant in batch:
		if intent is Array and intent.size() == 3 and intent[1] is Vector2i:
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


@rpc("authority", "call_remote", "reliable")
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

func _server_join(peer: int, member_index: int) -> void:
	if _peers.has(peer):
		return
	member_index = clampi(member_index, 0, Session.members.size() - 1)
	# R-12: the player takes the member's tile; the static member leaves the world.
	Occupancy.release(Members.entity_id(member_index))
	var fallback := member_cells[member_index] if member_index < member_cells.size() else spawn_cell
	_peers[peer] = {"member": member_index, "queue": [], "last_seq": 0}
	_visible[peer] = {}
	Sim.join_player(peer, member_index, fallback)
	_broadcast_roster()
	_announce("%s joined the realm." % Session.members[member_index].name)


func _queue_intent(peer: int, seq: int, dir: Vector2i, run: bool) -> void:
	var p: Dictionary = _peers.get(peer, {})
	if p.is_empty() or seq <= int(p.last_seq) or not Grid.is_valid_dir(dir):
		return
	p.last_seq = seq
	var queue: Array = p.queue
	if queue.size() < Constants.INTENT_QUEUE:
		queue.append([seq, dir, run])
	elif peer != HOST_ID:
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
	if peer != HOST_ID and Sim.entities.has(peer):
		_ack.rpc_id(peer, int(intent[0]), Occupancy.cell_of(peer), Sim.entities[peer].facing)


func _broadcast_roster() -> void:
	var taken: Array = []
	for peer in _peers:
		if not taken.has(_peers[peer].member):
			taken.append(_peers[peer].member)
	Sim.emit_event(&"roster", [taken, _peers.size()], Sim.Scope.ALL, 0)


func _announce(text: String) -> void:
	Sim.emit_event(&"system", [text], Sim.Scope.ALL, 0)


func _on_peer_disconnected(peer: int) -> void:
	if not _peers.has(peer):
		return
	var member_name: String = Session.members[_peers[peer].member].name
	_peers.erase(peer)
	_visible.erase(peer)
	Sim.leave_player(peer)
	_broadcast_roster()
	_announce("%s left the realm." % member_name)


# --- routing Sim events (authority side) ---

func _on_sim_event(name: StringName, args: Array, scope: int, subject: int, recipients: Array) -> void:
	match mode:
		Mode.OFFLINE:
			if scope == Sim.Scope.LIST and not recipients.has(HOST_ID):
				return
			if scope == Sim.Scope.OWNER and subject != HOST_ID:
				return
			event_received.emit(name, args)
		Mode.HOST:
			_route(name, args, scope, subject, recipients)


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
					_ev.rpc_id(viewer, name, args)
			_bucket_remove(subject, _entity_bucket.get(subject, Vector2i.ZERO))
			return
		&"moved", &"teleported":
			for viewer in _peers:
				if _visible[viewer].has(subject) and (viewer != subject or name == &"teleported"):
					_ev.rpc_id(viewer, name, args)
			_on_entity_moved(subject, args[2] if name == &"moved" else args[1])
			return
	match scope:
		Sim.Scope.VISIBLE:
			for viewer in _peers:
				if _visible[viewer].has(subject):
					_ev.rpc_id(viewer, name, args)
		Sim.Scope.OWNER:
			if _peers.has(subject):
				_ev.rpc_id(subject, name, args)
		Sim.Scope.ALL:
			for viewer in _peers:
				_ev.rpc_id(viewer, name, args)
		Sim.Scope.LIST:
			for viewer: int in recipients:
				if _peers.has(viewer):
					_ev.rpc_id(viewer, name, args)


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
				_ev.rpc_id(viewer, &"despawned", [id])
		for id: int in wanted:
			if not seen.has(id) and Sim.entities.has(id):
				seen[id] = true
				_ev.rpc_id(viewer, &"spawned", [id, Sim.info(Sim.entities[id])])


# --- helpers ---

func _force_own_cell(cell: Vector2i) -> void:
	var other := Occupancy.occupant(cell)
	if other != 0 and other != my_id():
		Occupancy.release(other)
	Occupancy.place(my_id(), cell)


func _on_connected() -> void:
	if _world_ready:
		_hello.rpc_id(HOST_ID, Session.selected)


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


func _exit_tree() -> void:
	if is_authority():
		Sim.stop()
