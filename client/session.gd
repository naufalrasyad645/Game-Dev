extends Node
## Client-side choices and input bindings (autoload "Session").

const CHOICE_PATH := "user://session.json"
## WASD and arrows move (Ctrl + direction turns in place; Mirage has no running), Space attacks, Tab cycles targets, X sits; G (or right-click) talks, loots or pins a card,
## Enter chats, Escape backs out (mechanics spec §3, design spec §14.3).
const BINDINGS: Dictionary[StringName, Array] = {
	&"move_up": [KEY_W, KEY_UP],
	&"move_down": [KEY_S, KEY_DOWN],
	&"move_left": [KEY_A, KEY_LEFT],
	&"move_right": [KEY_D, KEY_RIGHT],
	&"run": [KEY_SHIFT],
	&"interact": [KEY_G],
	&"chat": [KEY_ENTER, KEY_KP_ENTER],
	&"back": [KEY_ESCAPE],
	&"attack": [KEY_SPACE],
	&"target_next": [KEY_TAB],
	&"sit": [KEY_X],
}

var members: Array[Dictionary] = Members.load_all()
## Hero yang dipilih di Hero Selection: {id, name, class, gender, member}; member = indeks tim atau -1.
var hero: Dictionary = {}
## Server dedicated tidak punya hero sendiri.
var dedicated := false


func _ready() -> void:
	for action in BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key: Key in BINDINGS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)


func member_index(member_id: String) -> int:
	return Members.index_of(member_id)


## R-13: email login terakhir diingat, seperti kolom email Mirage.
func remember_email(email: String) -> void:
	var file := FileAccess.open(CHOICE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"email": email}))


func recalled_email() -> String:
	if not FileAccess.file_exists(CHOICE_PATH):
		return ""
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHOICE_PATH))
	return str(parsed.get("email", "")) if parsed is Dictionary else ""
