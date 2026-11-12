extends Node2D
## World-space teaching overlays for Data Realm. State arrives from the authoritative simulation.

const TILE := Constants.TILE_SIZE
const DEF_PATH := "res://shared/data/data_realm.json"
const REGION_COLORS := {
	"emberton": Color("61b7ff"),
	"carlislian": Color("76e58a"),
	"wolverton": Color("ff786b"),
}
const READ_COLOR := Color("ffd56b")
const OK_COLOR := Color("65e58a")
const FAIL_COLOR := Color("ff5d63")
const WAIT_COLOR := Color("ffd56b")

var _def: Dictionary = {}
var _objects: Dictionary[String, Dictionary] = {}
var _state: Dictionary = {}
var _txn: Dictionary = {}
var _packets: Array[Dictionary] = []
var _font: Font
var _player_cell := Vector2i.ZERO


func _ready() -> void:
	_font = ThemeDB.fallback_font
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DEF_PATH))
	if parsed is Dictionary:
		_def = parsed
		for obj: Dictionary in _def.get("objects", []):
			_objects[str(obj.key)] = obj
	z_index = 20
	visible = false


func set_player_state(value: Dictionary) -> void:
	_state = value.duplicate(true)
	queue_redraw()


func set_transaction(value: Dictionary) -> void:
	_txn = value.duplicate(true)
	queue_redraw()


func set_player_cell(cell: Vector2i) -> void:
	if cell == _player_cell:
		return
	_player_cell = cell
	if str(_state.get("carrying", "")).is_empty():
		return
	queue_redraw()


func show_packets(values: Array) -> void:
	for packet: Array in values:
		if packet.size() < 4 or not packet[0] is Vector2i or not packet[1] is Vector2i:
			continue
		_packets.append({
			"from": packet[0], "to": packet[1], "key": str(packet[2]),
			"ok": bool(packet[3]), "elapsed": 0.0,
		})
	queue_redraw()


func _process(delta: float) -> void:
	if _packets.is_empty():
		return
	for packet: Dictionary in _packets:
		packet.elapsed = float(packet.elapsed) + delta
	_packets = _packets.filter(func(packet: Dictionary) -> bool: return float(packet.elapsed) < 1.0)
	queue_redraw()


func _draw() -> void:
	if _def.is_empty():
		return
	_draw_interactables()
	_draw_index_tree()
	_draw_node("emberton", "node_emberton")
	_draw_node("carlislian", "node_carlislian")
	_draw_node("wolverton", "node_wolverton")
	_draw_query_reads()
	_draw_transaction()
	_draw_packets()
	_draw_carried_fragment()


func _draw_interactables() -> void:
	for key: String in _objects:
		var obj: Dictionary = _objects[key]
		var center := _world_cell(_object_cell(key))
		match str(obj.type):
			"db_archive", "db_reward":
				_draw_chest(center, Color("d5a64e"))
			"db_node":
				var region := str(obj.region)
				_draw_server_rack(center, REGION_COLORS[region])
			"db_altar":
				_draw_altar(center, Color("8e83ed"))
			"db_coordinator":
				_draw_crystal(center, WAIT_COLOR)
			"db_gate":
				if not bool(_txn.get("gate_open", false)):
					_draw_gate(center)
			"db_shelf":
				_draw_shelf(center)
			"db_index":
				_draw_tablet(center, Color("57c9db"))
			"db_leaf":
				_draw_tablet(center, Color("dfbf73"))


func _draw_index_tree() -> void:
	var root := _world_cell(_object_cell("idx_root"))
	for branch in 3:
		var branch_cell := _world_cell(_object_cell("idx_%d" % branch))
		draw_line(root, branch_cell, Color(0.42, 0.78, 0.86, 0.72), 2.0, true)
		for leaf in 3:
			var leaf_cell := _world_cell(_object_cell("leaf_%d_%d" % [branch, leaf]))
			draw_line(branch_cell, leaf_cell, Color(0.58, 0.72, 0.68, 0.62), 2.0, true)


func _draw_node(region: String, object_key: String) -> void:
	var node: Dictionary = _state.get("nodes", {}).get(region, {"up": true, "version": 0})
	var up := bool(node.get("up", true))
	var base := _world_cell(_object_cell(object_key))
	var color: Color = REGION_COLORS[region] if up else FAIL_COLOR
	_draw_badge(base + Vector2(0, -30), "%s  %s  v%d" % [region.capitalize(), "UP" if up else "DOWN", int(node.get("version", 0))], color, 11)
	_draw_led(base + Vector2(0, -14), color)
	var placement: Dictionary = _state.get("placement", {})
	var stored: Array[String] = []
	for fragment: String in placement:
		if str(placement[fragment]) == region:
			stored.append(fragment.left(1).to_upper())
	if not stored.is_empty():
		_draw_badge(base + Vector2(0, 12), "DATA " + ",".join(stored), Color("f1e6c8"), 9)


func _draw_query_reads() -> void:
	for key: String in _state.get("read", []):
		if not _objects.has(key):
			continue
		var cell: Vector2 = _world_cell(_object_cell(key))
		_draw_led(cell, READ_COLOR)
	var explain: Dictionary = _state.get("explain", {})
	if bool(_state.get("found", false)):
		var mode := "SEQ SCAN" if str(_state.get("mode", "")) == "scan" else "INDEX SCAN"
		var rows := int(explain.get("scan", -1)) if mode == "SEQ SCAN" else int(explain.get("index", -1))
		var pos := _world_cell(_object_cell("librarian")) + Vector2(0, -52)
		_draw_badge(pos, "%s COMPLETE  %d ROWS" % [mode, rows], READ_COLOR, 11)


func _draw_transaction() -> void:
	var phase := str(_txn.get("phase", "idle"))
	var votes: Array = _txn.get("votes", ["", "", ""])
	for i in 3:
		var key := "altar_%d" % i
		var status := str(votes[i]) if i < votes.size() else ""
		var color := WAIT_COLOR if phase == "prepare" and status.is_empty() else (OK_COLOR if status == "yes" or phase == "committed" else (FAIL_COLOR if status == "no" or phase == "aborted" else Color("78828a")))
		var center: Vector2 = _world_cell(_object_cell(key)) + Vector2(TILE * 0.5, -TILE * 0.2)
		_draw_led(center, color, 9.0)
		_draw_badge(center + Vector2(0, -55), "NODE %d  %s" % [i + 1, status.to_upper() if not status.is_empty() else phase.to_upper()], color, 9)
	var coord_text := phase.to_upper()
	if phase == "committed":
		coord_text = "COMMIT - GATE OPEN"
	elif phase == "aborted":
		coord_text = "ROLLBACK"
	if phase != "idle":
		_draw_badge(_world_cell(_object_cell("coordinator")) + Vector2(0, -34), coord_text, OK_COLOR if phase == "committed" else (FAIL_COLOR if phase == "aborted" else WAIT_COLOR), 12)


func _draw_packets() -> void:
	for packet: Dictionary in _packets:
		var start := Vector2(packet.from) * TILE + Vector2(TILE * 0.5, TILE * 0.5)
		var finish := Vector2(packet.to) * TILE + Vector2(TILE * 0.5, TILE * 0.5)
		var t := clampf(float(packet.elapsed), 0.0, 1.0)
		var color: Color = REGION_COLORS.get(str(packet.key), Color("72f5df"))
		if not bool(packet.ok):
			color = FAIL_COLOR
		draw_line(start, finish, color.darkened(0.2), 3.0, true)
		draw_circle(start.lerp(finish, t), 6.0, color)
		draw_circle(start.lerp(finish, t), 2.0, Color.WHITE)


func _draw_carried_fragment() -> void:
	var region := str(_state.get("carrying", ""))
	if region.is_empty():
		return
	var center := Vector2(_player_cell) * TILE + Vector2(TILE * 0.5, -TILE * 0.7)
	var color: Color = REGION_COLORS.get(region, Color.WHITE)
	_draw_crystal(center, color)
	_draw_badge(center + Vector2(0, -18), "FRAGMENT: %s" % region.to_upper(), color, 10)


func _draw_server_rack(center: Vector2, color: Color) -> void:
	var rect := Rect2(center + Vector2(-13, -11), Vector2(26, 22))
	draw_rect(rect, Color("202b32"), true)
	draw_rect(rect, color, false, 2.0)
	for y in [-6.0, 1.0, 8.0]:
		draw_rect(Rect2(center + Vector2(-9, y - 2), Vector2(18, 4)), color.darkened(0.45), true)
		draw_circle(center + Vector2(6, y), 1.4, color)


func _draw_altar(center: Vector2, color: Color) -> void:
	draw_circle(center + Vector2(0, 5), 15, Color(0.08, 0.09, 0.13, 0.9))
	draw_arc(center + Vector2(0, 5), 14, 0.0, TAU, 24, color, 2.0, true)
	draw_rect(Rect2(center + Vector2(-8, -4), Vector2(16, 13)), Color("514a79"), true)
	draw_rect(Rect2(center + Vector2(-8, -4), Vector2(16, 13)), color, false, 1.5)
	_draw_crystal(center + Vector2(0, -8), color)


func _draw_crystal(center: Vector2, color: Color) -> void:
	var points := PackedVector2Array([
		center + Vector2(0, -11), center + Vector2(7, -1),
		center + Vector2(0, 7), center + Vector2(-7, -1),
	])
	draw_colored_polygon(points, color)
	draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), Color.WHITE, 1.0, true)


func _draw_chest(center: Vector2, color: Color) -> void:
	var body := Rect2(center + Vector2(-11, -5), Vector2(22, 13))
	draw_rect(body, color.darkened(0.35), true)
	draw_rect(body, color, false, 2.0)
	draw_rect(Rect2(center + Vector2(-11, -7), Vector2(22, 4)), color, true)
	draw_rect(Rect2(center + Vector2(-2, -2), Vector2(4, 7)), Color("fff0ae"), true)


func _draw_gate(center: Vector2) -> void:
	for x in [-8.0, -2.0, 4.0, 10.0]:
		draw_line(center + Vector2(x, -14), center + Vector2(x, 14), Color("e1bc65"), 3.0, true)
	draw_line(center + Vector2(-11, -9), center + Vector2(13, -9), Color("ffe09a"), 2.0, true)
	draw_line(center + Vector2(-11, 8), center + Vector2(13, 8), Color("ffe09a"), 2.0, true)


func _draw_shelf(center: Vector2) -> void:
	var rect := Rect2(center + Vector2(-13, -8), Vector2(26, 16))
	draw_rect(rect, Color("59412d"), true)
	draw_rect(rect, Color("d0a66d"), false, 2.0)
	for x in [-7.0, 0.0, 7.0]:
		draw_rect(Rect2(center + Vector2(x - 2, -5), Vector2(4, 10)), Color("a87743"), true)


func _draw_tablet(center: Vector2, color: Color) -> void:
	var rect := Rect2(center + Vector2(-12, -8), Vector2(24, 16))
	draw_rect(rect, Color("26343a"), true)
	draw_rect(rect, color, false, 2.0)
	for y in [-3.0, 2.0]:
		draw_line(center + Vector2(-7, y), center + Vector2(7, y), color, 1.5, true)


func _draw_led(center: Vector2, color: Color, radius: float = 6.0) -> void:
	draw_circle(center, radius + 2.0, Color(0.03, 0.04, 0.04, 0.85))
	draw_circle(center, radius, color)
	draw_circle(center + Vector2(-radius * 0.3, -radius * 0.3), radius * 0.3, Color(1, 1, 1, 0.8))


func _draw_badge(center: Vector2, text: String, color: Color, font_size: int) -> void:
	var world_font_size := maxi(5, roundi(font_size * 0.55))
	var text_size := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, world_font_size)
	var rect := Rect2(center.x - text_size.x * 0.5 - 2, center.y - world_font_size - 2, text_size.x + 4, world_font_size + 4)
	draw_rect(rect, Color(0.025, 0.035, 0.04, 0.94), true)
	draw_rect(rect, color.darkened(0.3), false, 0.75)
	draw_string(_font, Vector2(center.x - text_size.x * 0.5, center.y - 3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, world_font_size, color)


func _object_cell(key: String) -> Vector2i:
	return Db.cell(_objects.get(key, {}).get("cell", [0, 0]))


func _world_cell(relative: Vector2i) -> Vector2:
	return Vector2(Db.cell(_def.get("origin")) + relative) * TILE + Vector2(TILE * 0.5, TILE * 0.5)
