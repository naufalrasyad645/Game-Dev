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
var selected: int = 0
## The start screen may auto-skip only once per launch; coming back to it later always shows it.
var boot_checked := false


func _ready() -> void:
	for action in BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key: Key in BINDINGS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)


func selected_member() -> Dictionary:
	return members[selected]


func member_index(member_id: String) -> int:
	for i in members.size():
		if members[i].id == member_id:
			return i
	return -1


## R-13: remember the pick so a restart skips the start screen during testing.
func remember_choice() -> void:
	var file := FileAccess.open(CHOICE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"member_id": selected_member().id}))


func recall_choice() -> bool:
	if not FileAccess.file_exists(CHOICE_PATH):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHOICE_PATH))
	if not parsed is Dictionary:
		return false
	var index := member_index(str(parsed.get("member_id", "")))
	if index < 0:
		return false
	selected = index
	return true
