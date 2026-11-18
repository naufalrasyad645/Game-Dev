class_name TargetWindow
extends MenuPage
## Mirage's Target window (click your current target again): the creature's name and picture, then
## "Resistances": every element it does not take normally, its icon and the percentage, green where it
## takes extra damage and red where it resists (client CzFlqirRObv). For another player it is the client's
## Character Details instead: Trade, Whisper, the party action that fits (Invite to Party, Revoke
## Invite, Join Party or Kick from Party), then Add Friend and Ignore (or their undo).

## Whisper needs a message typed: the game scene opens the chat line holding this text.
signal chat_wanted(text: String)

## Client element order and icons (element-0 .. element-7).
const ELEMENTS: Array[String] = ["physical", "fire", "energy", "nature", "ice", "death", "holy", "mana"]
const PICTURE := 100.0
const WEAK := Color.GREEN
const STRONG := Color.RED

var _state: PlayerState
var _actor: Actor
var _name := MenuPage.label("")
var _picture := Control.new()
var _level := MenuPage.label("", MirageSkin.LIGHT_GRAY)
var _rows := GridContainer.new()
var _actions := VBoxContainer.new()


func _init(state: PlayerState) -> void:
	super("target", "Target", "", "target", 220.0)
	_state = state
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_name)
	_picture.custom_minimum_size = Vector2.ONE * PICTURE
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	content.add_child(MenuPage.centred(_picture))
	_level.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_level)
	_rows.columns = 3
	_rows.add_theme_constant_override("h_separation", 8)
	content.add_child(MenuPage.centred(_rows))
	content.add_child(_actions)
	var actions := add_strip(MirageSkin.BAND_TEAL)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_child(MenuPage.button("Close", close))
	state.changed.connect(func(part: StringName) -> void:
		if visible and part in [&"party", &"party_invites", &"friends"]:
			_fill_actions())


func show_actor(actor: Actor) -> void:
	_actor = actor
	_name.text = actor.display_name
	_level.text = "Level %d   %d / %d HP" % [actor.level, actor.hp, actor.max_hp]
	_draw_picture(actor)
	for child in _rows.get_children():
		child.queue_free()
	var any := false
	for i in ELEMENTS.size():
		var value := float(actor.resist.get(ELEMENTS[i], 0.0))
		if is_zero_approx(value):
			continue
		if not any:
			var heading := MenuPage.label("Resistances", MirageSkin.YELLOW)
			_rows.add_child(heading)
			_rows.add_child(Control.new())
			_rows.add_child(Control.new())
			any = true
		_rows.add_child(MirageSkin.icon(MirageSkin.texture("element-%d" % i), 16))
		_rows.add_child(MenuPage.label(ELEMENTS[i].capitalize()))
		_rows.add_child(MenuPage.label("%s%%" % str(snappedf(value * 100.0, 0.1)), STRONG if value > 0.0 else WEAK))
	set_title("Character Details" if actor.kind == "player" else "Target")
	_fill_actions()
	open()


## The creature facing the viewer, from every sheet it is drawn with: one for a monster, body, skin and
## head (each in its tint) for a player.
func _draw_picture(actor: Actor) -> void:
	for child in _picture.get_children():
		_picture.remove_child(child)
		child.queue_free()
	for layer: Array in actor.body_layers():
		var sheet: Texture2D = layer[0]
		if sheet == null:
			continue
		var cut := AtlasTexture.new()
		cut.atlas = sheet
		cut.region = MirageSprite.region(MirageSprite.idle_frame(Vector2i.DOWN, MirageSprite.frame_count(sheet)),
				MirageSprite.frame_size(sheet))
		var rect := TextureRect.new()
		rect.texture = cut
		rect.modulate = layer[1]
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_picture.add_child(rect)
		rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _fill_actions() -> void:
	for child in _actions.get_children():
		_actions.remove_child(child)
		child.queue_free()
	if not is_instance_valid(_actor) or _actor.kind != "player":
		return
	var id := _actor.entity_id
	var hero_name := _actor.display_name
	_actions.add_child(MenuPage.button("Trade", func() -> void: Net.send_action(&"trade_request", [id])))
	_actions.add_child(MenuPage.button("Whisper", func() -> void: chat_wanted.emit("/w %s " % hero_name)))
	var leading := _state.is_party_leader()
	if leading and _state.party_ids(&"members").has(id):
		_actions.add_child(MenuPage.button("Kick from Party", func() -> void: Net.send_action(&"party_kick", [id])))
	elif leading and _state.party_ids(&"invited").has(id):
		_actions.add_child(MenuPage.button("Revoke Invite", func() -> void: Net.send_action(&"party_revoke", [id])))
	elif not _state.in_party() and _state.invite_from(id) != 0:
		var party_id := _state.invite_from(id)
		_actions.add_child(MenuPage.button("Join Party", func() -> void: Net.send_action(&"party_join", [party_id])))
	elif leading or not _state.in_party():
		_actions.add_child(MenuPage.button("Invite to Party", func() -> void: Net.send_action(&"party_invite", [id])))
	if _state.is_friend(hero_name):
		_actions.add_child(MenuPage.button("Remove Friend", func() -> void: Net.send_action(&"friend_remove", [hero_name])))
	else:
		_actions.add_child(MenuPage.button("Add Friend", func() -> void: Net.send_action(&"friend_add", [hero_name])))
	if _state.is_ignored(hero_name):
		_actions.add_child(MenuPage.button("Unignore", func() -> void: Net.send_action(&"ignore_remove", [hero_name])))
	else:
		_actions.add_child(MenuPage.button("Ignore", func() -> void: Net.send_action(&"ignore_add", [hero_name])))
	if visible:
		reset_size.call_deferred()
