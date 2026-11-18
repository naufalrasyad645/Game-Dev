class_name MirageHud
extends Control
## The Mirage v0.9 HUD at full resolution (docs/reference/mirage-ui/18-*.png): the portrait with the level
## in its corner, the health bar (green, turning yellow then red as it empties) and the cyan mana bar,
## status icons under the portrait, a live minimap top-right, chat bottom-left above the hotkeys, the
## thin yellow experience bar along the bottom edge and the fps counter. Same calls as the old pixel Hud.

signal chat_submitted(text: String)
signal chat_closed

const PINNED_SCENE := preload("res://client/ui/pinned_panel.tscn")
const SYSTEM_COLOR := Color(1, 0.86, 0.45)
## Mirage StatusIcons, in the client's order: icon file and description (i18n bundle).
const STATUS_ICONS := {
	"town": ["town", "You are in town and may pass through other players"],
	"safe": ["safe", "You are in a safe zone and cannot be harmed. Your regeneration is disabled."],
	"arena": ["arena", "You are in an arena! Aaaah!"],
	"pvp": ["pvp", "You are in a PVP zone!"],
	"combat": ["combat", "You are in combat!"],
	"pvp_lock": ["pvp-combat", "You are in combat!"],
	"hungry": ["food", "You are hungry :("],
	"stacked": ["stacked", "You are stacked. Your health and Mana regeneration is disabled"],
}
const ZONES: Array[String] = ["town", "safe", "arena", "pvp"]
const PORTRAIT := 80
const HP_SIZE := Vector2(300, 22)
const MP_SIZE := Vector2(276, 22)
const MANA_COLOR := Color8(0, 194, 242)
const TRACK := Color8(40, 40, 36, 220)
const LEVEL_COLOR := Color8(255, 170, 40)
const LEVEL_BOX := Color8(70, 40, 10)
const FRAME := Color8(62, 55, 54)
## The viewport area of Mirage's top-right minimap; the frame adds 12 px around it.
const MINIMAP_SIZE := Vector2(148, 116)
const MINIMAP_ZOOM := 0.5
const XP_BAR_H := 4.0
const CHAT_WIDTH := 460.0
const CHAT_LINES := 8
const CHAT_BOTTOM := 82.0
const BANNER_Y := 0.22
const BANNER_TIME := 2.0
const HINT_TIME := 8.0

## The pinned teammate card (pixel art, drawn at the pixel grid's scale).
var panel: PinnedPanel
var _face := TextureRect.new()
var _level := Label.new()
var _level_box := PanelContainer.new()
var _hp := ProgressBar.new()
var _hp_fill := StyleBoxFlat.new()
var _hp_text := Label.new()
var _mp := ProgressBar.new()
var _mp_text := Label.new()
var _status := HBoxContainer.new()
var _icons: Dictionary[String, TextureRect] = {}
var _xp := ProgressBar.new()
var _log := VBoxContainer.new()
var _input := LineEdit.new()
var _net := Label.new()
var _fps := Label.new()
var _hint := Label.new()
var _minimap_camera := Camera2D.new()
var _follow: Node2D
var _db_monitor: PanelContainer
var _db_monitor_text: Label
var _db_state: Dictionary = {}
var _db_txn: Dictionary = {}


func _init() -> void:
	name = "MirageHud"
	theme = MirageSkin.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_portrait()
	_build_bars()
	_build_chat()
	_build_corner_labels()
	_xp.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_xp.offset_top = -XP_BAR_H
	_xp.show_percentage = false
	_xp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp.add_theme_stylebox_override("background", _flat(Color(0, 0, 0, 0.6)))
	_xp.add_theme_stylebox_override("fill", _flat(MirageSkin.YELLOW))
	add_child(_xp)


func _ready() -> void:
	_build_minimap()
	_build_db_monitor()
	# Settings "Show vitals labels": the numbers on the health and mana bars.
	var vitals_labels := func(key: String) -> void:
		if key == "show_hp_and_mana_labels":
			_hp_text.visible = Settings.flag(key)
			_mp_text.visible = Settings.flag(key)
	Settings.changed.connect(vitals_labels)
	vitals_labels.call("show_hp_and_mana_labels")
	panel = PINNED_SCENE.instantiate()
	var pixel := Control.new()
	pixel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pixel.scale = Vector2.ONE * Constants.PIXEL_SCALE
	pixel.size = get_viewport_rect().size / Constants.PIXEL_SCALE
	add_child(pixel)
	pixel.add_child(panel)
	var fade := create_tween()
	fade.tween_interval(HINT_TIME)
	fade.tween_property(_hint, "modulate:a", 0.0, Constants.HINT_FADE_OUT)


func _process(_delta: float) -> void:
	if _follow != null and is_instance_valid(_follow):
		_minimap_camera.global_position = _follow.global_position
	_fps.text = "%d fps   %d ms" % [Engine.get_frames_per_second(), roundi(get_process_delta_time() * 1000.0)]


# --- the calls main.gd makes (same as the pixel Hud) ---

func set_identity(data: Dictionary) -> void:
	if ResourceLoader.exists(str(data.get("face", ""))):
		_face.texture = load(str(data.face))


func set_connection(state: String, player_count: int) -> void:
	_net.text = "%s   Players: %d" % [state, player_count]
	_net.visible = state != "SOLO"


func set_db_visible(shown: bool) -> void:
	if is_instance_valid(_db_monitor):
		_db_monitor.visible = shown


func set_db_state(value: Dictionary) -> void:
	_db_state = value.duplicate(true)
	_refresh_db_monitor()


func set_db_txn(value: Dictionary) -> void:
	_db_txn = value.duplicate(true)
	_refresh_db_monitor()


func _build_db_monitor() -> void:
	_db_monitor = PanelContainer.new()
	_db_monitor.name = "QueryMonitor"
	_db_monitor.position = Vector2(12.0, 132.0)
	_db_monitor.custom_minimum_size = Vector2(260.0, 170.0)
	_db_monitor.add_theme_stylebox_override("panel", _db_panel_style())
	_db_monitor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 4)
	_db_monitor.add_child(stack)
	var title := Label.new()
	title.text = "QUERY MONITOR"
	title.add_theme_color_override("font_color", Color("83e6d1"))
	title.add_theme_font_size_override("font_size", 17)
	stack.add_child(title)
	_db_monitor_text = Label.new()
	_db_monitor_text.add_theme_color_override("font_color", Color("f2f1dc"))
	_db_monitor_text.add_theme_font_size_override("font_size", 14)
	_db_monitor_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_db_monitor_text.custom_minimum_size = Vector2(238, 126)
	stack.add_child(_db_monitor_text)
	add_child(_db_monitor)
	_db_monitor.hide()
	_refresh_db_monitor()


func _db_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.08, 0.095, 0.94)
	style.border_color = Color("3d9386")
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	return style


func _refresh_db_monitor() -> void:
	if not is_instance_valid(_db_monitor_text):
		return
	var mode := str(_db_state.get("mode", "")).to_upper()
	if mode.is_empty():
		mode = "PILIH AKTIVITAS"
	var lines: Array[String] = ["Mode: %s" % mode, "Rows read: %d" % int(_db_state.get("rows", 0))]
	var explain: Dictionary = _db_state.get("explain", {})
	if int(explain.get("scan", -1)) >= 0 or int(explain.get("index", -1)) >= 0:
		lines.append("Seq Scan: %s | Index: %s" % [
			"-" if int(explain.get("scan", -1)) < 0 else str(explain.scan),
			"-" if int(explain.get("index", -1)) < 0 else str(explain.index),
		])
	var placement: Dictionary = _db_state.get("placement", {})
	if not placement.is_empty():
		lines.append("Fragments: %d/3 | Replication: %s" % [placement.size(), "ON" if _db_state.get("replication", false) else "OFF"])
		var nodes: Dictionary = _db_state.get("nodes", {})
		for key in ["emberton", "carlislian", "wolverton"]:
			if nodes.has(key):
				var node: Dictionary = nodes[key]
				lines.append("%s: %s v%d" % [key.capitalize(), "UP" if node.get("up", false) else "DOWN", int(node.get("version", 0))])
	if not _db_txn.is_empty() and str(_db_txn.get("phase", "idle")) != "idle":
		var votes: Array = _db_txn.get("votes", [])
		var marks: Array[String] = []
		for vote: Variant in votes:
			marks.append("WAIT" if str(vote).is_empty() else str(vote).to_upper())
		lines.append("2PC: %s%s" % [str(_db_txn.get("phase", "idle")).to_upper(), " (%.0fs)" % float(_db_txn.get("left_s", 0.0)) if _db_txn.get("phase") == "prepare" else ""])
		if not marks.is_empty():
			lines.append("Votes: " + " / ".join(marks))
	_db_monitor_text.text = "\n".join(lines)


func set_sheet(sheet: Dictionary) -> void:
	_level.text = str(int(sheet.level))
	_level_box.reset_size()
	_level_box.position = Vector2(PORTRAIT - _level_box.size.x - 3, 3)
	_xp.max_value = maxi(int(sheet.xp_next), 1)
	_xp.value = int(sheet.xp)
	var derived: Dictionary = sheet.get("derived", {})
	set_vitals(int(sheet.hp), int(derived.get("max_hp", 1)), int(sheet.mp), int(derived.get("max_mp", 0)))


func set_vitals(hp: int, max_hp: int, mp: int, max_mp: int) -> void:
	var ratio := clampf(float(hp) / maxf(max_hp, 1), 0.0, 1.0)
	_hp.max_value = maxi(max_hp, 1)
	_hp.value = clampi(hp, 0, maxi(max_hp, 1))
	# Mirage's bar runs green to yellow to red as health drops (168,255,0 sampled at 60%).
	_hp_fill.bg_color = Color.from_hsv(ratio / 3.0, 1.0, 1.0)
	_hp_text.text = "%d / %d" % [hp, max_hp]
	_mp.max_value = maxi(max_mp, 1)
	_mp.value = clampi(mp, 0, maxi(max_mp, 1))
	_mp_text.text = "%d / %d" % [mp, max_mp]


## v0.9 marks the target in the world (red square, health under its name), not in a HUD frame.
func set_target(_actor: Actor, _name_color: Color) -> void:
	pass


## The zone icon under the portrait: one of ZONES or "" (open land).
func set_zone(zone: String) -> void:
	for key: String in ZONES:
		_icons[key].visible = key == zone


## Shows or hides one of Mirage's status icons (STATUS_ICONS keys).
func set_status(key: String, shown: bool) -> void:
	_icons[key].visible = shown


## The minimap follows this node (the local player).
func follow(target: Node2D) -> void:
	_follow = target


func show_banner(text: String) -> void:
	var banner := _outlined(text, MirageSkin.YELLOW)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	add_child(banner)
	banner.position = Vector2(roundf((size.x - banner.size.x) * 0.5), roundf(size.y * BANNER_Y))
	var fade := banner.create_tween()
	fade.tween_interval(BANNER_TIME)
	fade.tween_property(banner, "modulate:a", 0.0, Constants.HINT_FADE_OUT)
	fade.tween_callback(banner.queue_free)


func post(text: String, color: Color = SYSTEM_COLOR) -> void:
	var line := _outlined(text, color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = CHAT_WIDTH
	_log.add_child(line)
	while _log.get_child_count() > CHAT_LINES:
		var oldest := _log.get_child(0)
		_log.remove_child(oldest)
		oldest.queue_free()


func is_chat_open() -> bool:
	return _input.visible


## `text` is typed in already ("/w Name ", "/invite "), the caret after it.
func open_chat(text: String = "") -> void:
	_input.text = text
	_input.show()
	_input.grab_focus()
	_input.caret_column = text.length()


func close_chat() -> void:
	_input.release_focus()
	_input.hide()
	chat_closed.emit()


# --- building ---

func _build_portrait() -> void:
	var frame := Panel.new()
	frame.position = Vector2(4, 4)
	frame.size = Vector2.ONE * PORTRAIT
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := _flat(Color8(20, 20, 20))
	style.border_color = FRAME
	style.set_border_width_all(3)
	style.shadow_color = Color.BLACK
	style.shadow_size = 1
	frame.add_theme_stylebox_override("panel", style)
	add_child(frame)
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_face.offset_left = 3
	_face.offset_top = 3
	_face.offset_right = -3
	_face.offset_bottom = -3
	frame.add_child(_face)
	var box := _level_box
	var box_style := _flat(LEVEL_BOX)
	box_style.border_color = Color.BLACK
	box_style.set_border_width_all(1)
	box_style.content_margin_left = 3
	box_style.content_margin_right = 3
	box.add_theme_stylebox_override("panel", box_style)
	box.position = Vector2(PORTRAIT - 30, 3)
	frame.add_child(box)
	_level.add_theme_color_override("font_color", LEVEL_COLOR)
	_level.add_theme_color_override("font_shadow_color", Color.BLACK)
	box.add_child(_level)
	_status.position = Vector2(4 + PORTRAIT, 2 + HP_SIZE.y + 2 + MP_SIZE.y + 5)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_status)
	for key: String in STATUS_ICONS:
		var icon := TextureRect.new()
		icon.texture = MirageSkin.texture(STATUS_ICONS[key][0])
		icon.tooltip_text = STATUS_ICONS[key][1]
		_icons[key] = icon
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.hide()
		_status.add_child(icon)


func _build_bars() -> void:
	var left := 4.0 + PORTRAIT
	_hp_fill.bg_color = Color(0, 1, 0)
	_bar(_hp, _hp_text, Vector2(left, 2), HP_SIZE, _hp_fill)
	var mp_fill := _flat(MANA_COLOR)
	_bar(_mp, _mp_text, Vector2(left, 2 + HP_SIZE.y + 2), MP_SIZE, mp_fill)


func _bar(bar: ProgressBar, text: Label, at: Vector2, bar_size: Vector2, fill: StyleBoxFlat) -> void:
	bar.position = at
	bar.size = bar_size
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track := _flat(TRACK)
	track.border_color = Color.BLACK
	track.set_border_width_all(1)
	fill.border_color = Color.BLACK
	fill.set_border_width_all(1)
	bar.add_theme_stylebox_override("background", track)
	bar.add_theme_stylebox_override("fill", fill)
	add_child(bar)
	text.add_theme_color_override("font_shadow_color", Color.BLACK)
	text.add_theme_constant_override("shadow_outline_size", 2)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.add_child(text)


func _build_chat() -> void:
	_log.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_log.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_log.position = Vector2(8, 0)
	_log.offset_bottom = -CHAT_BOTTOM - 34.0
	_log.alignment = BoxContainer.ALIGNMENT_END
	_log.add_theme_constant_override("separation", 0)
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_log)
	_input.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_input.position = Vector2(8, 0)
	_input.offset_top = -CHAT_BOTTOM - 30.0
	_input.offset_bottom = -CHAT_BOTTOM
	_input.offset_right = 8.0 + CHAT_WIDTH
	_input.max_length = Constants.CHAT_MAX_CHARS
	_input.placeholder_text = "Say something (Enter to send, Esc to cancel)"
	_input.hide()
	_input.text_submitted.connect(func(text: String) -> void:
		var clean := text.strip_edges()
		close_chat()
		if not clean.is_empty():
			chat_submitted.emit(clean))
	_input.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed(&"back"):
			accept_event()
			close_chat())
	add_child(_input)


func _build_corner_labels() -> void:
	_fps.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_fps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_fps.offset_right = -8
	_fps.offset_bottom = -CHAT_BOTTOM
	_fps.add_theme_color_override("font_color", MirageSkin.WHITE)
	_fps.add_theme_color_override("font_shadow_color", Color.BLACK)
	add_child(_fps)
	_hint.text = "WASD move  Ctrl+WASD turn  Space attack  Tab target  G talk, loot  1-8 items  QERF spells  ICZKJLPO windows  Esc settings  Enter chat"
	_hint.position = Vector2(4.0 + PORTRAIT + 8.0, 62)
	_hint.add_theme_color_override("font_color", MirageSkin.LIGHT_GRAY)
	_hint.add_theme_color_override("font_shadow_color", Color.BLACK)
	add_child(_hint)


func _build_minimap() -> void:
	var frame := PanelContainer.new()
	var style := _flat(Color8(20, 20, 20))
	style.border_color = FRAME
	style.set_border_width_all(3)
	style.shadow_color = Color.BLACK
	style.shadow_size = 1
	style.set_content_margin_all(3)
	frame.add_theme_stylebox_override("panel", style)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.position = Vector2(size.x - MINIMAP_SIZE.x - 12, 4)
	add_child(frame)
	var container := SubViewportContainer.new()
	container.custom_minimum_size = MINIMAP_SIZE
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(container)
	var view := SubViewport.new()
	view.world_2d = get_viewport().world_2d
	view.size = Vector2i(MINIMAP_SIZE)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(view)
	_minimap_camera.zoom = Vector2.ONE * MINIMAP_ZOOM
	view.add_child(_minimap_camera)
	_minimap_camera.make_current()
	var marker := ColorRect.new()
	marker.color = MirageSkin.WHITE
	marker.size = Vector2(4, 4)
	marker.position = MINIMAP_SIZE * 0.5 - Vector2(2, 2)
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.add_child(marker)
	_net.position = Vector2(frame.position.x, frame.position.y + MINIMAP_SIZE.y + 12)
	_net.add_theme_color_override("font_color", MirageSkin.LIGHT_GRAY)
	_net.add_theme_color_override("font_shadow_color", Color.BLACK)
	_net.hide()
	add_child(_net)


func _outlined(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_outline_size", 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _flat(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	return box
