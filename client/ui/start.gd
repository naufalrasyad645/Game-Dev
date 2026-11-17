extends Node2D
## Menu awal ala Mirage Realms di atas latar air terjun: Login / Sign Up -> Hero Selection ->
## Vocation Selection -> nama dan gender. Semua keputusan akun dibuat authority lewat Net.request_account.

const GAME_SCENE := "res://client/main.tscn"
const SERVER_SCENE := "res://net/server.tscn"
const MENU_FRAMES: Array[Texture2D] = [
	preload("res://assets/mirage/menu/layer-2-2.png"),
	preload("res://assets/mirage/menu/layer-2-3.png"),
	preload("res://assets/mirage/menu/layer-2-4.png"),
	preload("res://assets/mirage/menu/layer-2-5.png"),
	preload("res://assets/mirage/menu/layer-2-6.png"),
]
const WATERFALL_FRAME_TIME := 0.14
## The team's game server (AWS EC2 Jakarta, systemd mirage-server).
const DEFAULT_ADDRESS := "108.136.201.88"
const ICON_PATH := "res://assets/mirage/icons/%s.png"
## [vocation, ikon senjata, deskripsi]; vocation kosong = belum tersedia (abu-abu, seperti di Mirage).
const VOCATIONS: Array[Array] = [
	["knight", "sword-6", "Melee combat and heavy armour"],
	["mage", "staff-17", "Offensive spells and light armour"],
	["ranger", "bow-2", "Ranged combat and medium armour"],
	["shaman", "rod-1", "Support spells and light armour"],
	["", "club-12", ""],
	["", "rod-6", ""],
]
const TEXT_SIZE := 22
const TITLE_SIZE := 24
const BUTTON_SIZE := Vector2(180, 60)
const SLOT_SIZE := Vector2(200, 230)
const TILE_SIZE := 112.0
const BAR_FILL := Color(0.16, 0.16, 0.16, 0.86)
const PANEL_FILL := Color(0.24, 0.25, 0.25, 0.94)
const TILE_FILL := Color8(66, 66, 66)
const PICK_FILL := Color8(12, 58, 12)
const PICK_EDGE := Color8(60, 220, 60)
const SLOT_EDGE := Color8(0, 175, 175)
const GREY_BUTTON := Color8(128, 128, 128)
const GREEN_BUTTON := Color8(36, 140, 36)
const ERROR_COLOR := Color(1, 0.45, 0.4)

enum Screen { LOGIN, SIGNUP, HEROES, VOCATION, CREATE }

@onready var _landscape: TextureRect = %Landscape
@onready var _root: Control = %Screens

var _frame_time := 0.0
var _frame_index := 0
var _screen := Screen.LOGIN
var _online := true
var _busy := false
var _heroes: Array = []
var _slot := 0
var _vocation := "knight"
var _gender := "male"
var _status: Label
var _email: LineEdit
var _password: LineEdit
var _confirm: LineEdit
var _hero_name: LineEdit


func _ready() -> void:
	_landscape.texture = MENU_FRAMES[0]
	# Server VM: `-- --server` menjalankan server dedicated tanpa hero sendiri.
	if OS.get_cmdline_user_args().has("--server"):
		get_tree().change_scene_to_file.call_deferred(SERVER_SCENE)
		return
	Net.account_replied.connect(_on_reply)
	Net.disconnected.connect(_on_dropped)
	_show(Screen.LOGIN)


func _process(delta: float) -> void:
	_frame_time += delta
	if _frame_time >= WATERFALL_FRAME_TIME:
		_frame_time -= WATERFALL_FRAME_TIME
		_frame_index = (_frame_index + 1) % MENU_FRAMES.size()
		_landscape.texture = MENU_FRAMES[_frame_index]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
		match _screen:
			Screen.LOGIN, Screen.SIGNUP:
				_submit_account()
			Screen.HEROES:
				_enter()
			Screen.VOCATION:
				_show(Screen.CREATE)
			Screen.CREATE:
				_create()


# --- screens ---

func _show(screen: Screen) -> void:
	_screen = screen
	for child in _root.get_children():
		child.queue_free()
	match screen:
		Screen.LOGIN:
			_layout("Login", _account_body(false), "Sign Up", _show.bind(Screen.SIGNUP), "Login", _submit_account)
		Screen.SIGNUP:
			_layout("Sign Up", _account_body(true), "Back", _show.bind(Screen.LOGIN), "Create", _submit_account)
		Screen.HEROES:
			_layout("Hero Selection", _heroes_body(), "Logout", _logout, "Enter Realm", _enter)
		Screen.VOCATION:
			_layout("Vocation Selection", _vocation_body(), "Cancel", _show.bind(Screen.HEROES), "Next", _show.bind(Screen.CREATE))
		Screen.CREATE:
			_layout("Hero Creation", _create_body(), "Cancel", _show.bind(Screen.VOCATION), "Create", _create)


## Kerangka layar Mirage: bar judul kuning, panel di tengah, bar bawah dengan tombol abu dan hijau.
func _layout(title: String, body: Control, left: String, left_action: Callable, right: String, right_action: Callable) -> void:
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	_root.add_child(column)
	var bar := PanelContainer.new()
	bar.custom_minimum_size.y = 52
	bar.add_theme_stylebox_override("panel", _flat(BAR_FILL, Color.TRANSPARENT, 0))
	bar.add_child(_text(title, MirageSkin.YELLOW, TITLE_SIZE, HORIZONTAL_ALIGNMENT_CENTER))
	column.add_child(bar)
	var middle := CenterContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(middle)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	middle.add_child(stack)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat(PANEL_FILL, Color8(28, 28, 28), 2, 14))
	panel.add_child(body)
	stack.add_child(panel)
	_status = _text("", ERROR_COLOR, TEXT_SIZE - 2, HORIZONTAL_ALIGNMENT_CENTER)
	_status.add_theme_color_override("font_outline_color", Color.BLACK)
	_status.add_theme_constant_override("outline_size", 4)
	stack.add_child(_status)
	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", _flat(BAR_FILL, Color.TRANSPARENT, 0, 12))
	var row := HBoxContainer.new()
	footer.add_child(row)
	row.add_child(_button(left, GREY_BUTTON, left_action))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	row.add_child(_button(right, GREEN_BUTTON, right_action))
	column.add_child(footer)


func _account_body(sign_up: bool) -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 380
	box.add_theme_constant_override("separation", 6)
	box.add_child(_text("Email", MirageSkin.WHITE, TEXT_SIZE))
	_email = _field("you@example.com", false)
	_email.text = Session.recalled_email()
	box.add_child(_email)
	box.add_child(_text("Password", MirageSkin.WHITE, TEXT_SIZE))
	_password = _field("", true)
	box.add_child(_password)
	_confirm = null
	if sign_up:
		box.add_child(_text("Confirm password", MirageSkin.WHITE, TEXT_SIZE))
		_confirm = _field("", true)
		box.add_child(_confirm)
	var mode := CheckBox.new()
	mode.text = "Play offline (this computer only)"
	mode.button_pressed = not _online
	mode.focus_mode = Control.FOCUS_NONE
	mode.add_theme_font_override("font", MirageSkin.font())
	mode.add_theme_font_size_override("font_size", TEXT_SIZE - 2)
	mode.toggled.connect(func(on: bool) -> void: _online = not on)
	box.add_child(mode)
	(_email if _email.text.is_empty() else _password).grab_focus.call_deferred()
	return box


func _heroes_body() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for slot in AccountStore.SLOTS:
		var hero: Dictionary = _heroes[slot] if slot < _heroes.size() else {}
		var card := PanelContainer.new()
		card.custom_minimum_size = SLOT_SIZE
		var picked := slot == _slot and not hero.is_empty()
		card.add_theme_stylebox_override("panel", _flat(Color8(48, 48, 48), SLOT_EDGE if picked else Color8(30, 30, 30), 3 if picked else 2, 8))
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.gui_input.connect(_on_slot_input.bind(slot))
		var box := VBoxContainer.new()
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(box)
		if hero.is_empty():
			box.add_child(_text("Create Character", MirageSkin.WHITE, TEXT_SIZE, HORIZONTAL_ALIGNMENT_CENTER))
		else:
			var color: Color = Overlay.CLASS_COLORS.get(str(hero.class), MirageSkin.YELLOW)
			# nama panjang (anggota tim) turun ke baris kedua, lebar kartu tetap sama
			var title := _text(str(hero.name), color, TEXT_SIZE - 2, HORIZONTAL_ALIGNMENT_CENTER)
			title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			title.custom_minimum_size.x = SLOT_SIZE.x - 20.0
			box.add_child(title)
			var preview := CenterContainer.new()
			preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
			preview.add_child(AppearanceWindow.layered(hero.look, AppearanceWindow.FRONT_FRAME, 104.0))
			box.add_child(preview)
			box.add_child(_text("Level %d" % int(hero.level), MirageSkin.WHITE, TEXT_SIZE - 2, HORIZONTAL_ALIGNMENT_CENTER))
		for child in box.get_children():
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(card)
	return row


func _vocation_body() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var entry := _vocation_entry(_vocation)
	var klass := Db.klass(_vocation)
	box.add_child(_text(str(klass.get("name", "")), Overlay.CLASS_COLORS.get(_vocation, MirageSkin.GREEN), TEXT_SIZE, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(_text(str(entry[2]), MirageSkin.WHITE, TEXT_SIZE, HORIZONTAL_ALIGNMENT_CENTER))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for vocation: Array in VOCATIONS:
		var id := str(vocation[0])
		var tile := PanelContainer.new()
		tile.custom_minimum_size = Vector2.ONE * TILE_SIZE
		var picked := id == _vocation
		tile.add_theme_stylebox_override("panel", _flat(PICK_FILL if picked else TILE_FILL, PICK_EDGE if picked else Color8(40, 40, 40), 3 if picked else 1, 8))
		var icon := TextureRect.new()
		icon.texture = load(ICON_PATH % vocation[1])
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(icon)
		if id.is_empty():
			icon.modulate = Color(0.45, 0.45, 0.45, 0.6)
		else:
			tile.mouse_filter = Control.MOUSE_FILTER_STOP
			tile.gui_input.connect(_on_vocation_input.bind(id))
		grid.add_child(tile)
	box.add_child(grid)
	return box


func _create_body() -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 380
	box.add_theme_constant_override("separation", 8)
	var klass := Db.klass(_vocation)
	box.add_child(_text(str(klass.get("name", "")), Overlay.CLASS_COLORS.get(_vocation, MirageSkin.GREEN), TEXT_SIZE, HORIZONTAL_ALIGNMENT_CENTER))
	var preview := CenterContainer.new()
	preview.add_child(AppearanceWindow.layered(Outfits.default_look(_vocation, _gender), AppearanceWindow.FRONT_FRAME, 120.0))
	box.add_child(preview)
	var genders := HBoxContainer.new()
	genders.alignment = BoxContainer.ALIGNMENT_CENTER
	genders.add_theme_constant_override("separation", 10)
	for gender: String in AccountStore.GENDERS:
		var picked := gender == _gender
		var b := _button(gender.capitalize(), GREEN_BUTTON if picked else GREY_BUTTON, func() -> void:
			_gender = gender
			var typed := _hero_name.text
			_show(Screen.CREATE)
			_hero_name.text = typed)
		b.custom_minimum_size = Vector2(130, 44)
		genders.add_child(b)
	box.add_child(genders)
	box.add_child(_text("Name", MirageSkin.WHITE, TEXT_SIZE))
	_hero_name = _field("%d-%d letters" % [AccountStore.NAME_MIN, AccountStore.NAME_MAX], false)
	_hero_name.max_length = AccountStore.NAME_MAX
	box.add_child(_hero_name)
	_hero_name.grab_focus.call_deferred()
	return box


# --- actions ---

func _submit_account() -> void:
	if _busy:
		return
	var email := _email.text.strip_edges()
	var password := _password.text
	if email.is_empty() or password.is_empty():
		_status.text = "Enter your email and password."
		return
	var kind := &"login"
	if _screen == Screen.SIGNUP:
		if _confirm != null and _confirm.text != password:
			_status.text = "Passwords do not match."
			return
		kind = &"signup"
	Net.leave()
	if _online:
		var err := Net.join(DEFAULT_ADDRESS)
		if err != OK:
			_status.text = "Network error: %s" % error_string(err)
			Net.leave()
			return
		_status.text = "Connecting..."
	_busy = true
	Net.request_account(kind, [email, password])


func _on_slot_input(event: InputEvent, slot: int) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var hero: Dictionary = _heroes[slot] if slot < _heroes.size() else {}
	_slot = slot
	if hero.is_empty():
		_vocation = "knight"
		_gender = "male"
		_show(Screen.VOCATION)
	elif event.double_click:
		_enter()
	else:
		_show(Screen.HEROES)


func _on_vocation_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_vocation = id
		_show(Screen.VOCATION)


func _create() -> void:
	if _busy:
		return
	var error := AccountStore.check_name(_hero_name.text.strip_edges())
	if not error.is_empty():
		_status.text = error
		return
	_busy = true
	Net.request_account(&"create", [_slot, _hero_name.text.strip_edges(), _vocation, _gender])


func _enter() -> void:
	if _busy:
		return
	if _slot >= _heroes.size() or (_heroes[_slot] as Dictionary).is_empty():
		_status.text = "Pick a hero, or click an empty slot to create one."
		return
	_busy = true
	Net.request_account(&"enter", [_slot])


func _logout() -> void:
	Net.request_account(&"logout")
	Net.leave()
	_heroes.clear()
	_show(Screen.LOGIN)


func _on_reply(kind: StringName, reply: Dictionary) -> void:
	_busy = false
	if not reply.ok:
		if not (reply.heroes as Array).is_empty():
			_heroes = reply.heroes
		if _status != null:
			_status.text = str(reply.message)
		return
	match kind:
		&"login", &"signup":
			Session.remember_email(AccountStore.normalize(_email.text))
			_heroes = reply.heroes
			_slot = _first_hero()
			_show(Screen.HEROES)
		&"create":
			_heroes = reply.heroes
			_show(Screen.HEROES)
		&"enter":
			Session.hero = reply.hero
			get_tree().change_scene_to_file(GAME_SCENE)


func _on_dropped(reason: String) -> void:
	_busy = false
	_heroes.clear()
	if _screen != Screen.LOGIN and _screen != Screen.SIGNUP:
		_show(Screen.LOGIN)
	_status.text = reason


func _first_hero() -> int:
	for slot in _heroes.size():
		if not (_heroes[slot] as Dictionary).is_empty():
			return slot
	return 0


# --- widgets ---

func _vocation_entry(id: String) -> Array:
	for entry: Array in VOCATIONS:
		if entry[0] == id:
			return entry
	return VOCATIONS[0]


func _text(text: String, color: Color, font_size: int, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", MirageSkin.font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _field(placeholder: String, secret: bool) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	field.secret = secret
	field.custom_minimum_size.y = 40
	field.add_theme_font_override("font", MirageSkin.font())
	field.add_theme_font_size_override("font_size", TEXT_SIZE)
	field.add_theme_stylebox_override("normal", _flat(Color8(30, 30, 30), Color8(90, 90, 90), 1, 8))
	field.add_theme_stylebox_override("focus", _flat(Color8(30, 30, 30), MirageSkin.YELLOW, 1, 8))
	return field


func _button(text: String, fill: Color, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = BUTTON_SIZE
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", MirageSkin.font())
	b.add_theme_font_size_override("font_size", TEXT_SIZE)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _flat(fill, fill.lightened(0.25), 2, 8))
	b.add_theme_stylebox_override("hover", _flat(fill.lightened(0.12), fill.lightened(0.35), 2, 8))
	b.add_theme_stylebox_override("pressed", _flat(fill.darkened(0.15), fill.lightened(0.25), 2, 8))
	b.pressed.connect(func() -> void:
		Audio.play("click")
		action.call())
	return b


func _flat(fill: Color, edge: Color, width: int, pad: float = 0.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_corner_radius_all(4)
	box.set_content_margin_all(pad)
	return box
