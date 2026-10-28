extends Node
## Mirage Realms client settings (desktop preferences "m_data"): every option the Settings window offers,
## with the client's choices and desktop defaults, saved to user://settings.cfg. Anything that reads a
## setting listens to `changed` and re-reads; the world, overlay and HUD apply them.

signal changed(key: String)

const PATH := "user://settings.cfg"
const SECTION := "mirage"

## Option -> [section, label, choices (labels) or null for a checkbox, desktop default (index or bool)].
## Order is the client's: Video, Nameplates, Chat, HUD Text, User Interface.
const OPTIONS := {
	"camera_zoom": ["Video", "Camera Zoom", ["Default", "-1", "-2", "-3", "-4"], 0],
	"lighting": ["Video", "Lighting",
		["Highest Quality", "High Quality", "Medium Quality", "Low Quality", "Very Low Quality",
		"Nokia 3310 Quality", "Toaster Quality", "Give Up :("], 0],
	"fullscreen": ["Video", "Fullscreen", null, false],
	"show_names": ["Nameplates", "Show names for", ["Everyone", "Current Target", "Monsters and Target"], 0],
	"show_health_bars": ["Nameplates", "Show health bars for", ["Everyone", "Current Target", "Injured Creatures"], 0],
	"health_bar_size": ["Nameplates", "Health bar size", ["Biggerer", "Bigger", "Big", "Standard", "Small", "Tiny"], 3],
	"player_name": ["Nameplates", "Show my name", null, false],
	"player_hp_bar": ["Nameplates", "Show my HP bar", null, false],
	"show_player_levels_chat": ["Chat", "Show player levels", null, false],
	"world_font_scale": ["HUD Text", "Font scale", ["1", "2", "3", "4"], 0],
	"local_message": ["HUD Text", "Show local messages", ["Off", "Class coloured names", "Neutral names", "All yellow"], 1],
	"damage_text": ["HUD Text", "Show damage for", ["Everyone", "Only You"], 0],
	"eating_and_drinking": ["HUD Text", "Show noises for", ["Everyone", "Only You"], 0],
	"hotkey_layout": ["User Interface", "Spell hotkeys layout", ["Q, E, R", "F1, F2, F3"], 0],
	"show_hp_and_mana_labels": ["User Interface", "Show vitals labels", null, true],
	"ui_scale": ["User Interface", "UI scale", ["100%", "125%", "150%", "175%", "200%"], 0],
}
const DESCRIPTIONS := {
	"Video": "The camera can be zoomed out to show more of the game world - this has a performance impact, especially on older devices. In addition, the lighting quality can be reduced to increase performance on old devices.",
	"Nameplates": "This is the name and health bar that appear over the heads of players and creatures in the game world.",
	"Chat": "These settings will affect the behaviour of the chatrooms.",
	"HUD Text": "This is text that appears in the game world, like names, sounds, experience points or damage numbers. On very old devices, showing only your own damage can improve performance.",
	"User Interface": "These settings will affect the appearance of the UI, but should not impact performance.",
}
const SECTIONS: Array[String] = ["Video", "Nameplates", "Chat", "HUD Text", "User Interface"]

## Client enums behind the choices (index -> value).
## Camera zoom: the client's pixel scale per step is x4, x4, x3, x2, x1; -1 adds view at x4 by resizing,
## which a fixed 1280x720 canvas cannot, so it sits between (3.5).
const CAMERA_SCALES: Array[float] = [4.0, 3.5, 3.0, 2.0, 1.0]
## Lighting below "Low" drops the lights (the client renders the lightmap at 1/8 and less there).
const LIGHTS_OFF_FROM := 4
## Health bar [width, height] per size.
const BAR_SIZES: Array[Vector2] = [Vector2(100, 8), Vector2(64, 8), Vector2(48, 6), Vector2(32, 6), Vector2(20, 4), Vector2(12, 4)]
const UI_SCALES: Array[float] = [1.0, 1.25, 1.5, 1.75, 2.0]

enum Who { EVERYONE, TARGET, OTHERS }
enum Local { OFF, CLASS, NEUTRAL, YELLOW }

var _values: Dictionary = {}


func _ready() -> void:
	var file := ConfigFile.new()
	var loaded := file.load(PATH) == OK
	for key: String in OPTIONS:
		var fallback: Variant = OPTIONS[key][3]
		var value: Variant = file.get_value(SECTION, key, fallback) if loaded else fallback
		_values[key] = _valid(key, value)
	_apply_window()


func get_value(key: String) -> Variant:
	return _values.get(key, OPTIONS[key][3])


func choice(key: String) -> int:
	return int(get_value(key))


func flag(key: String) -> bool:
	return bool(get_value(key))


func set_value(key: String, value: Variant) -> void:
	value = _valid(key, value)
	if _values.get(key) == value:
		return
	_values[key] = value
	var file := ConfigFile.new()
	for k: String in _values:
		file.set_value(SECTION, k, _values[k])
	file.save(PATH)
	if key == "fullscreen":
		_apply_window()
	changed.emit(key)


func camera_scale() -> float:
	return CAMERA_SCALES[choice("camera_zoom")]


func lights_on() -> bool:
	return choice("lighting") < LIGHTS_OFF_FROM


func bar_size() -> Vector2:
	return BAR_SIZES[choice("health_bar_size")]


func font_scale() -> float:
	return float(choice("world_font_scale") + 1)


func ui_scale() -> float:
	return UI_SCALES[choice("ui_scale")]


## A saved value of the wrong type or out of range falls back to the default.
func _valid(key: String, value: Variant) -> Variant:
	var option: Array = OPTIONS[key]
	if option[2] == null:
		return value if value is bool else option[3]
	if (value is int or value is float) and int(value) >= 0 and int(value) < (option[2] as Array).size():
		return int(value)
	return option[3]


func _apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var full := flag("fullscreen")
	var mode := DisplayServer.window_get_mode()
	if full and mode != DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif not full and mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
