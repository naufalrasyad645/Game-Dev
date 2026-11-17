extends Node
## Stub "Net" untuk satu bot beban: nama dan konfigurasi @rpc sama persis dengan net/network.gd agar server
## mengenalinya, tapi tanpa autoload Sim/Occupancy, jadi banyak bot bisa jalan di satu proses.

## Harus sama dengan Net.MOVE_CHANNEL.
const MOVE_CHANNEL := 1

signal account_replied(kind: StringName, reply: Dictionary)

## seq -> waktu kirim (ms), untuk RTT intent -> _ack.
var sent_at: Dictionary[int, int] = {}
var rtts: Array[int] = []
var snapshot_gaps: Array[int] = []
var events := 0
var snapshots := 0
## Langkah yang ditolak server (sel tidak berubah).
var refused := 0
var cell := Vector2i.ZERO
var in_world := false
var _last_snapshot := 0


# --- client -> server (badan kosong; hanya dipanggil lewat rpc_id) ---

@rpc("any_peer", "call_remote", "reliable")
func _hello() -> void:
	pass


@rpc("any_peer", "call_remote", "reliable")
func _account(_kind: StringName, _args: Array) -> void:
	pass


@rpc("any_peer", "call_remote", "reliable", MOVE_CHANNEL)
func _intents(_batch: Array) -> void:
	pass


@rpc("any_peer", "call_remote", "reliable")
func _act(_kind: StringName, _args: Array) -> void:
	pass


# --- server -> client ---

@rpc("authority", "call_remote", "reliable")
func _account_reply(kind: StringName, reply: Dictionary) -> void:
	account_replied.emit(kind, reply)


@rpc("authority", "call_local", "reliable")
func _ev(_name: StringName, _args: Array) -> void:
	events += 1


@rpc("authority", "call_local", "unreliable_ordered")
func _snapshot(entries: Array) -> void:
	var now := Time.get_ticks_msec()
	if _last_snapshot > 0:
		snapshot_gaps.append(now - _last_snapshot)
	_last_snapshot = now
	snapshots += 1
	var me := multiplayer.get_unique_id()
	for entry: Array in entries:
		if entry[0] == me:
			cell = entry[1]
			in_world = true


@rpc("authority", "call_remote", "reliable", MOVE_CHANNEL)
func _ack(seq: int, at: Vector2i, _facing: Vector2i) -> void:
	if sent_at.has(seq):
		rtts.append(Time.get_ticks_msec() - sent_at[seq])
		sent_at.erase(seq)
	if at != cell:
		cell = at
	else:
		refused += 1
	in_world = true
