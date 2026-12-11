extends SceneTree
## Uji beban jaringan: N bot headless, masing-masing koneksi DTLS sendiri, signup -> create -> enter -> jalan.
## Run: godot --headless --path . --script res://tests/load/load_bot.gd -- <address> <bots> <ramp_per_s> <seconds> [seed] [port] [mix]
## mix: bot ganjil lewat WebSocket ws://<address>:WS_PORT (seperti klien browser).
## Hanya ke server bench (data user:// terpisah): setiap bot membuat akun baru.

const BotNet := preload("res://tests/load/bot_net.gd")
const CERT_PATH := "res://net/server.crt"
const CERT_NAME := "mirage-server"
const PASSWORD := "loadbot-pass"
const CLASSES: Array[String] = ["knight", "ranger", "mage", "shaman"]
const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
## Sama dengan Sim.UI_EMOTES; disalin agar skrip ini tidak bergantung pada autoload.
const EMOTES: Array[String] = ["", "chatting", "inventory", "game_menu"]
const CHAT: Array[String] = ["hi", "anyone selling potions", "party?", "lol", "brb"]
## Satu langkah per STEP_TIME seperti pemain yang menahan tombol, kadang berhenti.
const STEP_MS := int(Constants.STEP_TIME * 1000.0) + 20
const ACT_CHANCE := 0.05
const IDLE_CHANCE := 0.15

enum Stage { CONNECTING, SIGNUP, CREATE, ENTER, WORLD, DEAD }

var _address := "127.0.0.1"
var _port := Constants.PORT
var _count := 1
var _ramp := 2.0
var _seconds := 30.0
var _rng := RandomNumberGenerator.new()
var _run := ""
var _bots: Array[Dictionary] = []
var _elapsed := 0.0
var _next_spawn := 0.0
var _next_report := 1.0
var _disconnects := 0
var _login_ms: Array[int] = []
var _all_rtts: Array[int] = []
var _all_gaps: Array[int] = []
var _peak_in_world := 0
var _started := false
var _mix := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		_address = args[0]
	if args.size() >= 2:
		_count = maxi(1, int(args[1]))
	if args.size() >= 3:
		_ramp = maxf(0.1, float(args[2]))
	if args.size() >= 4:
		_seconds = maxf(1.0, float(args[3]))
	if args.size() >= 5:
		_rng.seed = int(args[4])
	else:
		_rng.randomize()
	if args.size() >= 6:
		_port = int(args[5])
	_mix = args.size() >= 7 and args[6] == "mix"
	# Akun bot harus baru tiap run, jadi id run dari jam, bukan dari seed.
	_run = _letters(int(Time.get_unix_time_from_system()) % (26 * 26 * 26), 3)
	print("LOAD: run %s -> %s:%d, %d bots, ramp %.1f/s, %.0fs" % [_run, _address, _port, _count, _ramp, _seconds])
	print("LOAD: t,conn,world,acks,rtt_p50,rtt_p95,rtt_p99,gap_p95,refused,events,kb_in,kb_out,loss_max_pct,enet_rtt_max")


func _process(delta: float) -> bool:
	_elapsed += delta
	while _bots.size() < _count and _elapsed >= _next_spawn:
		_spawn(_bots.size())
		_next_spawn += 1.0 / _ramp
	var now := Time.get_ticks_msec()
	for bot in _bots:
		_tick_bot(bot, now)
	if _elapsed >= _next_report:
		_next_report += 1.0
		_report()
	if _elapsed >= _seconds:
		_finish()
		return true
	return false


func _spawn(i: int) -> void:
	var holder := Node.new()
	holder.name = "B%d" % i
	root.add_child(holder)
	var stub: Node = BotNet.new()
	stub.name = "Net"
	holder.add_child(stub)
	var mp := SceneMultiplayer.new()
	set_multiplayer(mp, holder.get_path())
	var bot := {"i": i, "holder": holder, "net": stub, "mp": mp, "stage": Stage.CONNECTING, "seq": 0,
		"next_step": 0, "asked_at": 0, "peer": null, "kb_in": 0.0, "kb_out": 0.0}
	_bots.append(bot)
	var ws_url := _address if _address.begins_with("ws") else "ws://%s:%d" % [_address, Constants.WS_PORT]
	if (_mix and i % 2 == 1) or _address.begins_with("ws"):
		var ws := WebSocketMultiplayerPeer.new()
		ws.inbound_buffer_size = DualPeer.BUFFER_SIZE
		ws.outbound_buffer_size = DualPeer.BUFFER_SIZE
		if ws.create_client(ws_url) != OK:
			print("LOAD: bot %d ws setup failed" % i)
			bot.stage = Stage.DEAD
			_disconnects += 1
			return
		_attach(bot, mp, ws, stub)
		return
	var peer := ENetMultiplayerPeer.new()
	var cert := X509Certificate.new()
	var err := peer.create_client(_address, _port)
	if err == OK:
		err = cert.load(CERT_PATH)
	if err == OK:
		err = peer.host.dtls_client_setup(CERT_NAME, TLSOptions.client(cert))
	if err != OK:
		print("LOAD: bot %d setup failed: %s" % [i, error_string(err)])
		bot.stage = Stage.DEAD
		_disconnects += 1
		return
	bot.peer = peer
	_attach(bot, mp, peer, stub)


func _attach(bot: Dictionary, mp: SceneMultiplayer, peer: MultiplayerPeer, stub: Node) -> void:
	mp.multiplayer_peer = peer
	mp.connected_to_server.connect(_on_connected.bind(bot), CONNECT_ONE_SHOT)
	mp.connection_failed.connect(_on_lost.bind("connection failed", bot), CONNECT_ONE_SHOT)
	mp.server_disconnected.connect(_on_lost.bind("server disconnected", bot), CONNECT_ONE_SHOT)
	stub.account_replied.connect(_on_reply.bind(bot))


func _on_connected(bot: Dictionary) -> void:
	bot.stage = Stage.SIGNUP
	bot.asked_at = Time.get_ticks_msec()
	var email := "loadbot_%s_%d@bench.local" % [_run.to_lower(), bot.i]
	bot.net._account.rpc_id(1, &"signup", [email, PASSWORD])


func _on_reply(kind: StringName, reply: Dictionary, bot: Dictionary) -> void:
	if not reply.get("ok", false):
		print("LOAD: bot %d %s refused: %s" % [bot.i, kind, reply.get("message", "")])
		_kill(bot)
		return
	match bot.stage:
		Stage.SIGNUP:
			_login_ms.append(Time.get_ticks_msec() - int(bot.asked_at))
			bot.stage = Stage.CREATE
			var hero_name := "Lb %s %s" % [_run, _letters(bot.i, 4)]
			var gender := "male" if bot.i % 2 == 0 else "female"
			bot.net._account.rpc_id(1, &"create", [0, hero_name, CLASSES[bot.i % CLASSES.size()], gender])
		Stage.CREATE:
			bot.stage = Stage.ENTER
			bot.net._account.rpc_id(1, &"enter", [0])
		Stage.ENTER:
			bot.stage = Stage.WORLD
			bot.next_step = Time.get_ticks_msec() + 500
			bot.net._hello.rpc_id(1)


func _tick_bot(bot: Dictionary, now: int) -> void:
	if bot.stage != Stage.WORLD or now < int(bot.next_step):
		return
	var net: Node = bot.net
	bot.next_step = now + STEP_MS + _rng.randi_range(0, 60)
	if _rng.randf() < IDLE_CHANCE:
		bot.next_step = now + _rng.randi_range(500, 2500)
		return
	if _rng.randf() < ACT_CHANCE:
		_random_action(net)
		return
	bot.seq += 1
	net.sent_at[bot.seq] = now
	net._intents.rpc_id(1, [[int(bot.seq), DIRS[_rng.randi_range(0, 3)], false]])


func _random_action(net: Node) -> void:
	match _rng.randi_range(0, 3):
		0:
			var dir := DIRS[_rng.randi_range(0, 3)]
			net._act.rpc_id(1, &"turn", [dir.x, dir.y])
		1:
			net._act.rpc_id(1, &"chat", [CHAT[_rng.randi_range(0, CHAT.size() - 1)]])
		2:
			net._act.rpc_id(1, &"sit", [])
		3:
			net._act.rpc_id(1, &"emote_state", [EMOTES[_rng.randi_range(0, EMOTES.size() - 1)]])


func _on_lost(reason: String, bot: Dictionary) -> void:
	if bot.stage == Stage.DEAD:
		return
	print("LOAD: bot %d lost: %s" % [bot.i, reason])
	_disconnects += 1
	bot.stage = Stage.DEAD


func _kill(bot: Dictionary) -> void:
	bot.stage = Stage.DEAD
	if bot.peer != null:
		bot.peer.close()


func _report() -> void:
	var conn := 0
	var world := 0
	var rtts: Array[int] = []
	var gaps: Array[int] = []
	var refused := 0
	var events := 0
	var kb_in := 0.0
	var kb_out := 0.0
	var loss_max := 0.0
	var enet_rtt_max := 0
	for bot in _bots:
		if bot.stage == Stage.DEAD:
			continue
		var net: Node = bot.net
		if bot.stage != Stage.CONNECTING:
			conn += 1
		if bot.stage == Stage.WORLD and net.in_world:
			world += 1
		rtts.append_array(net.rtts)
		gaps.append_array(net.snapshot_gaps)
		refused += net.refused
		events += net.events
		net.rtts.clear()
		net.snapshot_gaps.clear()
		net.refused = 0
		net.events = 0
		if bot.peer != null:
			var host: ENetConnection = bot.peer.host
			kb_in += host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA) / 1024.0
			kb_out += host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA) / 1024.0
			var server: ENetPacketPeer = bot.peer.get_peer(1)
			if server != null:
				# ENet menyimpan packet loss dalam skala PACKET_LOSS_SCALE (65536 = 100%).
				loss_max = maxf(loss_max, server.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS) * 100.0 / ENetPacketPeer.PACKET_LOSS_SCALE)
				enet_rtt_max = maxi(enet_rtt_max, int(server.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)))
	_all_rtts.append_array(rtts)
	_all_gaps.append_array(gaps)
	_peak_in_world = maxi(_peak_in_world, world)
	print("LOAD: %d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%.1f,%.1f,%.1f,%d" % [roundi(_elapsed), conn, world, rtts.size(),
		_pct(rtts, 0.5), _pct(rtts, 0.95), _pct(rtts, 0.99), _pct(gaps, 0.95), refused, events, kb_in, kb_out, loss_max, enet_rtt_max])


func _finish() -> void:
	var login_avg := 0
	for ms in _login_ms:
		login_avg += ms
	if not _login_ms.is_empty():
		login_avg /= _login_ms.size()
	print("SUMMARY: bots %d peak_world %d disconnects %d acks %d rtt_p50 %d rtt_p95 %d rtt_p99 %d gap_p95 %d gap_max %d signup_avg %d signup_max %d" % [
		_count, _peak_in_world, _disconnects, _all_rtts.size(), _pct(_all_rtts, 0.5), _pct(_all_rtts, 0.95),
		_pct(_all_rtts, 0.99), _pct(_all_gaps, 0.95), _pct(_all_gaps, 1.0), login_avg, _pct(_login_ms, 1.0)])
	for bot in _bots:
		_kill(bot)
	quit(0)


static func _pct(values: Array[int], p: float) -> int:
	if values.is_empty():
		return -1
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(p * sorted.size()) - 1, 0, sorted.size() - 1)]


## 0 -> "Aaaa"; nama hero hanya boleh huruf.
static func _letters(n: int, width: int) -> String:
	var out := ""
	for k in width:
		out = String.chr(97 + n % 26) + out
		n /= 26
	return out.capitalize()
