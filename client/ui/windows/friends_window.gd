class_name FriendsWindow
extends MenuPage
## Mirage's Friends pane: every friend with a green dot and their level while online (grey when not),
## Whisper and Remove, then "Add New Friend" by name; below it the Ignore list with Unignore. Names are
## checked by the server (the hero must be online to be added). Wording is the client's (# Friends).

## Whisper needs a message typed: the game scene opens the chat line holding this text.
signal chat_wanted(text: String)

const WIDTH := 320.0
const DOT := 8.0
const NO_FRIENDS := "You have no friends, lol :("
const NO_IGNORED := "Nobody is ignored."

var _state: PlayerState
var _list := VBoxContainer.new()
var _name := LineEdit.new()
var _ignored: VBoxContainer


func _init(state: PlayerState) -> void:
	super("friends", "Friends", "O", "party", WIDTH)
	_state = state
	_list.add_theme_constant_override("separation", 4)
	content.add_child(_list)
	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 6)
	_name.placeholder_text = "Hero name"
	_name.max_length = AccountStore.NAME_MAX
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_submitted.connect(func(_text: String) -> void: _send_name(&"friend_add"))
	add_row.add_child(_name)
	add_row.add_child(MenuPage.button("Add Friend", _send_name.bind(&"friend_add")))
	add_row.add_child(MenuPage.button("Ignore", _send_name.bind(&"ignore_add")))
	content.add_child(MenuPage.label("Add New Friend", MirageSkin.CYAN))
	content.add_child(add_row)
	_ignored = add_section("Ignored")
	state.changed.connect(func(part: StringName) -> void:
		if part == &"friends":
			refresh())


func refresh() -> void:
	for box: VBoxContainer in [_list, _ignored]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	if _state.friends.is_empty():
		_list.add_child(MenuPage.label(NO_FRIENDS, MirageSkin.LIGHT_GRAY))
	for friend: Dictionary in _state.friends:
		_list.add_child(_friend_row(friend))
	if _state.ignored.is_empty():
		_ignored.add_child(MenuPage.label(NO_IGNORED, MirageSkin.LIGHT_GRAY))
	for hero_name: String in _state.ignored:
		var row := HBoxContainer.new()
		var label := MenuPage.label(hero_name)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		row.add_child(MenuPage.button("Unignore", func() -> void: Net.send_action(&"ignore_remove", [hero_name])))
		_ignored.add_child(row)
	if visible:
		reset_size.call_deferred()


func _friend_row(friend: Dictionary) -> HBoxContainer:
	var hero_name := str(friend.name)
	var online := bool(friend.online)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var dot := ColorRect.new()
	dot.color = MirageSkin.GREEN if online else MirageSkin.LIGHT_GRAY.darkened(0.4)
	dot.custom_minimum_size = Vector2.ONE * DOT
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(dot)
	var text := "%s  Lv %d" % [hero_name, int(friend.level)] if online else hero_name
	var label := MenuPage.label(text, MirageSkin.WHITE if online else MirageSkin.LIGHT_GRAY)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	# Only online heroes get Whisper (the theme's disabled look is a red alert).
	if online:
		row.add_child(MenuPage.button("Whisper", func() -> void: chat_wanted.emit("/w %s " % hero_name)))
	row.add_child(MenuPage.button("Remove", func() -> void: Net.send_action(&"friend_remove", [hero_name])))
	return row


func _send_name(action: StringName) -> void:
	var hero_name := _name.text.strip_edges()
	if hero_name.is_empty():
		return
	Net.send_action(action, [hero_name])
	_name.clear()
	_name.release_focus()
