extends Node2D
## Start screen over a live view of the town: pick which team member you are (spec §5).

const GAME_SCENE := "res://client/main.tscn"
const CARD_WIDTH := 150.0
const MENU_FRAMES: Array[Texture2D] = [
	preload("res://assets/mirage/menu/layer-2-2.png"),
	preload("res://assets/mirage/menu/layer-2-3.png"),
	preload("res://assets/mirage/menu/layer-2-4.png"),
	preload("res://assets/mirage/menu/layer-2-5.png"),
	preload("res://assets/mirage/menu/layer-2-6.png"),
]
const WATERFALL_FRAME_TIME := 0.14
## The team's game server (Positron VM, systemd mirage-server).
const DEFAULT_ADDRESS := "40.81.215.35"

enum Mode { OFFLINE, HOST, JOIN }

@onready var _cards: HBoxContainer = %Cards
@onready var _mode: OptionButton = %Mode
@onready var _address: LineEdit = %Address
@onready var _status: Label = %Status
@onready var _landscape: TextureRect = %Landscape

var _frame_time := 0.0
var _frame_index := 0


func _ready() -> void:
	_landscape.texture = MENU_FRAMES[0]
	# Server box: `-- --server [member index]` hosts headless as that member (default: the last one).
	var args := OS.get_cmdline_user_args()
	var flag := args.find("--server")
	if flag >= 0:
		Session.selected = int(args[flag + 1]) if args.size() > flag + 1 else Session.members.size() - 1
		if Net.host() == OK:
			get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
		else:
			push_error("Could not host on port %d" % Constants.PORT)
			get_tree().quit(1)
		return
	# R-13: a remembered pick skips this screen once per launch; delete user://session.json to see it.
	if not Session.boot_checked:
		Session.boot_checked = true
		if Session.recall_choice():
			# A returning player goes straight onto the team server; an unreachable one drops back here.
			if Net.join(DEFAULT_ADDRESS) != OK:
				Net.leave()
			get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
			return
	# Players join the team server; hosting is the server's job (`--server`), Offline stays for solo play.
	_mode.add_item("Online", Mode.JOIN)
	_mode.add_item("Offline", Mode.OFFLINE)
	_address.text = DEFAULT_ADDRESS
	_address.visible = true
	_mode.item_selected.connect(func(index: int) -> void: _address.visible = _mode.get_item_id(index) == Mode.JOIN)
	for i in Session.members.size():
		_cards.add_child(_build_card(i))
	var first := _cards.get_child(0).find_child("PlayButton", true, false) as Button
	if first:
		first.grab_focus()


func _process(delta: float) -> void:
	_frame_time += delta
	if _frame_time >= WATERFALL_FRAME_TIME:
		_frame_time -= WATERFALL_FRAME_TIME
		_frame_index = (_frame_index + 1) % MENU_FRAMES.size()
		_landscape.texture = MENU_FRAMES[_frame_index]


func _build_card(index: int) -> Control:
	var data := Session.members[index]
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(CARD_WIDTH, 0)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)

	var face := TextureRect.new()
	face.custom_minimum_size = Vector2.ONE * Constants.FACE_SIZE * Constants.CARD_FACE_SCALE
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if ResourceLoader.exists(data.face):
		face.texture = load(data.face) as Texture2D
	else:
		push_warning("Portrait is missing for %s: %s" % [data.get("name", "member"), data.get("face", "")])
	box.add_child(face)

	box.add_child(_label(data.name, Color(1, 0.86, 0.45)))
	box.add_child(_label("NIM %s" % data.nim))
	box.add_child(_label(data.role, Color(0.7, 0.85, 1)))

	var play := Button.new()
	play.name = "PlayButton"
	play.text = "Play"
	play.pressed.connect(_choose.bind(index))
	box.add_child(play)
	return panel


func _label(text: String, color: Color = Color(0.96, 0.92, 0.82)) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	return label


func _choose(index: int) -> void:
	Session.selected = index
	var err := OK
	match _mode.get_selected_id():
		Mode.HOST:
			err = Net.host()
		Mode.JOIN:
			var address := _address.text.strip_edges()
			err = Net.join(address if not address.is_empty() else DEFAULT_ADDRESS)
	if err != OK:
		_status.text = "Network error: %s" % error_string(err)
		Net.leave()
		return
	Session.remember_choice()
	get_tree().change_scene_to_file(GAME_SCENE)
