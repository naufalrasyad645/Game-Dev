class_name Hud
extends Control
## Persistent HUD (design spec §14.1) on a CanvasLayer, so the camera never moves it (R-23).
## Bottom-left: chat log above the MP, HP and XP bars. Top-centre: target frame. Top-left: buffs and party.

signal chat_submitted(text: String)
signal chat_closed

const SYSTEM_COLOR := Color(1, 0.86, 0.45)
const HP_COLOR := Color(0.85, 0.2, 0.2)
const MP_COLOR := Color(0.25, 0.45, 0.95)
const XP_COLOR := Color(0.95, 0.8, 0.3)
const BAR_BACK := Color(0.05, 0.04, 0.04, 0.9)
const BAR_BORDER := Color(0.62, 0.5, 0.27)
const BANNER_FONT_SIZE := 16
const BANNER_HEIGHT := 0.22
const BANNER_TIME := 2.0

@onready var panel: PinnedPanel = %PinnedPanel
@onready var _identity: Label = %Identity
@onready var _level_line: Label = %LevelLine
@onready var _net_state: Label = %NetState
@onready var _players: Label = %Players
@onready var _hint: Label = %Hint
@onready var _log: VBoxContainer = %ChatLog
@onready var _input: LineEdit = %ChatInput
@onready var _hp_bar: ProgressBar = %HpBar
@onready var _mp_bar: ProgressBar = %MpBar
@onready var _xp_bar: ProgressBar = %XpBar
@onready var _target_frame: PanelContainer = %TargetFrame
@onready var _target_name: Label = %TargetName
@onready var _target_hp: ProgressBar = %TargetHp

var _bar_labels: Dictionary[ProgressBar, Label] = {}


func _ready() -> void:
	_input.hide()
	_input.max_length = Constants.CHAT_MAX_CHARS
	_input.text_submitted.connect(_on_submitted)
	_input.gui_input.connect(_on_input_gui)
	_style_bar(_hp_bar, HP_COLOR, true)
	_style_bar(_mp_bar, MP_COLOR, true)
	_style_bar(_xp_bar, XP_COLOR, false)
	_style_bar(_target_hp, HP_COLOR, true)
	var fade := create_tween()
	fade.tween_interval(Constants.HINT_FADE_TIME)
	fade.tween_property(_hint, "modulate:a", 0.0, Constants.HINT_FADE_OUT)


func set_identity(data: Dictionary) -> void:
	var member := int(data.get("member", -1))
	var nim := str(Session.members[member].get("nim", "")) if member >= 0 else ""
	_identity.text = "You are %s (%s)" % [data.name, nim] if not nim.is_empty() else "You are %s" % data.name


func set_connection(state: String, player_count: int) -> void:
	_net_state.text = state
	_players.text = "Players: %d" % player_count


## Owner's character sheet (Sim.sheet): level line, XP bar and both resource bars.
func set_sheet(sheet: Dictionary) -> void:
	var klass := Db.klass(str(sheet.get("class", "")))
	_level_line.text = "Lv %d %s   %s   Food %d" % [int(sheet.level), klass.get("name", ""),
			Rules.money_text(int(sheet.get("money", 0))), int(sheet.get("nourishment", 0))]
	_set_bar(_xp_bar, int(sheet.xp), int(sheet.xp_next), "")
	var derived: Dictionary = sheet.get("derived", {})
	set_vitals(int(sheet.hp), int(derived.get("max_hp", 1)), int(sheet.mp), int(derived.get("max_mp", 0)))


func set_vitals(hp: int, max_hp: int, mp: int, max_mp: int) -> void:
	_set_bar(_hp_bar, hp, max_hp, "HP %d/%d" % [hp, max_hp])
	_set_bar(_mp_bar, mp, max_mp, "MP %d/%d" % [mp, max_mp])


## Top-centre target frame; `actor` null hides it. Name colour follows the level colour (§10).
func set_target(actor: Actor, name_color: Color) -> void:
	_target_frame.visible = actor != null
	if actor == null:
		return
	_target_name.text = "%s  Lv %d" % [actor.display_name, actor.level]
	_target_name.add_theme_color_override("font_color", name_color)
	_set_bar(_target_hp, actor.hp, actor.max_hp, "%d/%d" % [actor.hp, actor.max_hp])


## Map name across the upper third of the screen when the player changes map (§2.5).
func show_banner(text: String) -> void:
	var banner := Label.new()
	var settings: LabelSettings = preload("res://client/ui/name_tag.tres").duplicate()
	settings.font_size = BANNER_FONT_SIZE
	settings.font_color = SYSTEM_COLOR
	banner.label_settings = settings
	banner.text = text
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	banner.position.y = size.y * BANNER_HEIGHT
	add_child(banner)
	banner.position.x = (size.x - banner.size.x) * 0.5
	var fade := banner.create_tween()
	fade.tween_interval(BANNER_TIME)
	fade.tween_property(banner, "modulate:a", 0.0, Constants.HINT_FADE_OUT)
	fade.tween_callback(banner.queue_free)


func post(text: String, color: Color = SYSTEM_COLOR) -> void:
	var line := Label.new()
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.label_settings = preload("res://client/ui/name_tag.tres").duplicate()
	line.label_settings.font_color = color
	_log.add_child(line)
	while _log.get_child_count() > Constants.CHAT_LOG_LINES:
		var oldest := _log.get_child(0)
		_log.remove_child(oldest)
		oldest.queue_free()


func is_chat_open() -> bool:
	return _input.visible


func open_chat() -> void:
	_input.text = ""
	_input.show()
	_input.grab_focus()


func close_chat() -> void:
	_input.release_focus()
	_input.hide()
	chat_closed.emit()


func _on_submitted(text: String) -> void:
	var clean := text.strip_edges()
	close_chat()
	if not clean.is_empty():
		chat_submitted.emit(clean)


func _on_input_gui(event: InputEvent) -> void:
	if event.is_action_pressed(&"back"):
		accept_event()
		close_chat()


func _style_bar(bar: ProgressBar, fill_color: Color, with_label: bool) -> void:
	var back := StyleBoxFlat.new()
	back.bg_color = BAR_BACK
	back.set_border_width_all(1)
	back.border_color = BAR_BORDER
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_border_width_all(1)
	fill.border_color = Color(0, 0, 0, 0)
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", fill)
	if not with_label:
		return
	var label := Label.new()
	label.label_settings = preload("res://client/ui/name_tag.tres")
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(label)
	_bar_labels[bar] = label


func _set_bar(bar: ProgressBar, value: int, maximum: int, text: String) -> void:
	bar.max_value = maxi(maximum, 1)
	bar.value = clampi(value, 0, maxi(maximum, 1))
	if _bar_labels.has(bar):
		_bar_labels[bar].text = text
