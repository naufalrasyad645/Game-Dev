class_name DualPeer
extends MultiplayerPeerExtension
## Server peer that serves desktop clients over ENet/DTLS and browser clients over WebSocket at once.
## SceneMultiplayer sees one peer; each remote id is routed to the transport it connected on.

const BUFFER_SIZE := 1 << 20

var enet := ENetMultiplayerPeer.new()
var ws := WebSocketMultiplayerPeer.new()

var _owner: Dictionary[int, MultiplayerPeer] = {}
var _queue: Array[Dictionary] = []
var _target := 0
var _channel := 0
var _mode := TRANSFER_MODE_RELIABLE
var _refuse := false


func setup(enet_port: int, ws_port: int, max_clients: int) -> Error:
	var err := enet.create_server(enet_port, max_clients)
	if err != OK:
		return err
	ws.inbound_buffer_size = BUFFER_SIZE
	ws.outbound_buffer_size = BUFFER_SIZE
	# TLS diakhiri reverse proxy (Caddy), jadi WebSocket hanya dengar localhost
	err = ws.create_server(ws_port, "127.0.0.1")
	if err != OK:
		enet.close()
		return err
	_watch(enet)
	_watch(ws)
	return OK


## True while the remote end can still receive; ENet may reset a peer before its disconnect signal fires.
func is_live(id: int) -> bool:
	var inner: MultiplayerPeer = _owner.get(id)
	if inner == enet:
		var p := enet.get_peer(id)
		return p != null and p.get_state() == ENetPacketPeer.STATE_CONNECTED
	if inner == ws:
		var p := ws.get_peer(id)
		return p != null and p.get_ready_state() == WebSocketPeer.STATE_OPEN
	return false


func _watch(inner: MultiplayerPeer) -> void:
	inner.peer_connected.connect(_on_inner_connected.bind(inner))
	inner.peer_disconnected.connect(_on_inner_disconnected.bind(inner))


func _on_inner_connected(id: int, inner: MultiplayerPeer) -> void:
	# id dibuat acak per transport; tabrakan sangat jarang, tolak yang kedua
	if _owner.has(id):
		inner.disconnect_peer(id, true)
		return
	_owner[id] = inner
	peer_connected.emit(id)


func _on_inner_disconnected(id: int, inner: MultiplayerPeer) -> void:
	if _owner.get(id) != inner:
		return
	_owner.erase(id)
	peer_disconnected.emit(id)


func _poll() -> void:
	for inner: MultiplayerPeer in [enet, ws]:
		inner.poll()
		while inner.get_available_packet_count() > 0:
			var from := inner.get_packet_peer()
			var channel := inner.get_packet_channel()
			var mode := inner.get_packet_mode()
			var data := inner.get_packet()
			if _owner.get(from) == inner:
				_queue.append({"peer": from, "channel": channel, "mode": mode, "data": data})


func _get_available_packet_count() -> int:
	return _queue.size()


func _get_packet_script() -> PackedByteArray:
	return _queue.pop_front().data if not _queue.is_empty() else PackedByteArray()


func _get_packet_peer() -> int:
	return _queue[0].peer if not _queue.is_empty() else 0


func _get_packet_channel() -> int:
	return _queue[0].channel if not _queue.is_empty() else 0


func _get_packet_mode() -> TransferMode:
	return _queue[0].mode if not _queue.is_empty() else TRANSFER_MODE_RELIABLE


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _target > 0:
		var inner: MultiplayerPeer = _owner.get(_target)
		return _put(inner, _target, buffer) if inner != null else ERR_UNAVAILABLE
	# 0 = semua, negatif = semua kecuali satu: kirim lewat kedua transport
	var err := _put(enet, _target, buffer)
	var ws_err := _put(ws, _target, buffer)
	return err if err != OK else ws_err


func _put(inner: MultiplayerPeer, target: int, buffer: PackedByteArray) -> Error:
	inner.set_target_peer(target)
	inner.transfer_channel = _channel
	inner.transfer_mode = _mode
	return inner.put_packet(buffer)


func _set_target_peer(peer: int) -> void:
	_target = peer


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _set_transfer_mode(mode: TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> TransferMode:
	return _mode


func _get_unique_id() -> int:
	return 1


func _is_server() -> bool:
	return true


func _is_server_relay_supported() -> bool:
	return true


func _get_connection_status() -> ConnectionStatus:
	return enet.get_connection_status()


func _get_max_packet_size() -> int:
	return BUFFER_SIZE


func _set_refuse_new_connections(enable: bool) -> void:
	_refuse = enable
	enet.refuse_new_connections = enable
	ws.refuse_new_connections = enable


func _is_refusing_new_connections() -> bool:
	return _refuse


func _disconnect_peer(peer: int, force: bool) -> void:
	var inner: MultiplayerPeer = _owner.get(peer)
	if inner != null:
		inner.disconnect_peer(peer, force)


func _close() -> void:
	enet.close()
	ws.close()
	_owner.clear()
	_queue.clear()
