class_name AppearanceWindow
extends MenuPage
## Mirage's Appearance window (L): a preview of the four-layer look, Head / Body / Back tabs listing only
## what this character has unlocked (wiki Outfits; shared/outfits.gd), the client's 72-colour palette for
## head and body, then Apply (green once something changed) and Reset. The server checks the choice again
## (Sim set_appearance) and answers with the new look in the sheet.

const TABS: Array[String] = ["head", "body", "back"]
const TAB_NAMES := {"head": "Head", "body": "Body", "back": "Back"}
const THUMB := 70.0
const PREVIEW := 108.0
const SWATCH := 16.0
const SWATCH_COLUMNS := 12
const THUMB_COLUMNS := 4
## Front-facing idle frame; the client shows back items from behind (frame 0, facing north).
const FRONT_FRAME := 3
const BACK_FRAME := 0
const APPLY_READY := Color(0.3, 1.0, 0.3)

var _state: PlayerState
var _tab := "head"
var _draft: Dictionary = {}
var _tab_buttons: Dictionary[String, Button] = {}
var _preview := CenterContainer.new()
var _grid := GridContainer.new()
var _colours_body: VBoxContainer
var _apply: Button


func _init(state: PlayerState) -> void:
	super("appearance", "Appearance", "L", "appearance", 340.0)
	_state = state
	_preview.custom_minimum_size = Vector2(0, PREVIEW)
	content.add_child(_preview)
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	for tab in TABS:
		var b := MenuPage.button(TAB_NAMES[tab], _select_tab.bind(tab))
		b.custom_minimum_size.x = THUMB
		b.toggle_mode = true
		tabs.add_child(b)
		_tab_buttons[tab] = b
	content.add_child(tabs)
	_grid.columns = THUMB_COLUMNS
	_grid.add_theme_constant_override("h_separation", 4)
	_grid.add_theme_constant_override("v_separation", 4)
	MenuPage.scroll_box(content, Vector2(0, THUMB * 2.6)).add_child(MenuPage.centred(_grid))
	_colours_body = add_section("Colours")
	var actions := add_strip(MirageSkin.BAND_TEAL)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	_apply = MenuPage.button("Apply", _send)
	actions.add_child(_apply)
	actions.add_child(MenuPage.button("Reset", _reset))
	state.changed.connect(func(part: StringName) -> void:
		if part == &"sheet" and (_draft.is_empty() or not _dirty()):
			_reset())


func open() -> void:
	_draft.clear()
	_reset()
	super()


func refresh() -> void:
	if _draft.is_empty():
		_reset()
		return
	for tab in TABS:
		_tab_buttons[tab].set_pressed_no_signal(tab == _tab)
	_fill_preview()
	_fill_grid()
	_fill_colours()
	_apply.disabled = not _dirty()
	_apply.modulate = APPLY_READY if _dirty() else Color.WHITE


func _select_tab(tab: String) -> void:
	_tab = tab
	refresh()


func _reset() -> void:
	_draft = (_state.sheet.get("look", {}) as Dictionary).duplicate()
	if not _draft.is_empty():
		refresh()


func _send() -> void:
	if _dirty():
		Net.send_action(&"set_appearance", [_draft.duplicate()])


func _dirty() -> bool:
	return _draft != _state.sheet.get("look", {})


func _fill_preview() -> void:
	for child in _preview.get_children():
		child.queue_free()
	_preview.add_child(layered(_draft, FRONT_FRAME, PREVIEW - 8.0))


func _fill_grid() -> void:
	for child in _grid.get_children():
		child.queue_free()
	var options := Outfits.options(_tab, str(_state.sheet.get("class", "")), str(_state.sheet.get("gender", "male")),
			int(_state.sheet.get("level", 1)), _skill_levels())
	if _tab == "back":
		options.push_front({"sprite": Outfits.NONE, "name": "None"})
	for entry: Dictionary in options:
		var look := _draft.duplicate()
		look[_tab] = int(entry.sprite)
		var tile := Button.new()
		tile.custom_minimum_size = Vector2.ONE * THUMB
		tile.focus_mode = Control.FOCUS_NONE
		tile.tooltip_text = str(entry.get("name", ""))
		var style := _tile_style(int(entry.sprite) == int(_draft.get(_tab, Outfits.NONE)))
		for state_name in ["normal", "hover", "pressed"]:
			tile.add_theme_stylebox_override(state_name, style)
		var centre := CenterContainer.new()
		centre.set_anchors_preset(Control.PRESET_FULL_RECT)
		centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var picture := layered(look, BACK_FRAME if _tab == "back" else FRONT_FRAME, THUMB - 10.0)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		centre.add_child(picture)
		tile.add_child(centre)
		tile.pressed.connect(func() -> void:
			Audio.play("click")
			_draft[_tab] = int(entry.sprite)
			refresh())
		_grid.add_child(tile)


## Paint only exists for the head and body (the client hides the palette on the Back tab).
func _fill_colours() -> void:
	set_section_visible(_colours_body, _tab != "back")
	for child in _colours_body.get_children():
		child.queue_free()
	if _tab == "back":
		return
	var key := _tab + "_colour"
	var swatches := GridContainer.new()
	swatches.columns = SWATCH_COLUMNS
	swatches.add_theme_constant_override("h_separation", 2)
	swatches.add_theme_constant_override("v_separation", 2)
	for hex: String in Outfits.colours():
		var swatch := Button.new()
		swatch.custom_minimum_size = Vector2.ONE * SWATCH
		swatch.focus_mode = Control.FOCUS_NONE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(hex)
		style.set_border_width_all(2 if hex == str(_draft.get(key, "")) else 0)
		style.border_color = MirageSkin.YELLOW
		for state_name in ["normal", "hover", "pressed"]:
			swatch.add_theme_stylebox_override(state_name, style)
		swatch.pressed.connect(func() -> void:
			_draft[key] = hex
			refresh())
		swatches.add_child(swatch)
	_colours_body.add_child(MenuPage.centred(swatches))


## Dark thumbnail; the outfit being worn gets the client's yellow outline.
static func _tile_style(current: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.35)
	style.set_border_width_all(2 if current else 1)
	style.border_color = MirageSkin.YELLOW if current else Color(1, 1, 1, 0.15)
	return style


func _skill_levels() -> Dictionary:
	var levels := {}
	for skill: String in _state.sheet.get("skills", {}):
		levels[skill] = int(_state.sheet.skills[skill].get("level", 0))
	return levels


## The four sheets of `look` stacked like the client draws them, scaled to fit `px`.
static func layered(look: Dictionary, frame: int, px: float) -> Control:
	var stack := Control.new()
	stack.custom_minimum_size = Vector2.ONE * px
	stack.size = stack.custom_minimum_size
	var order := ["body", "skin", "head", "back"] if frame == BACK_FRAME else ["back", "body", "skin", "head"]
	for part: String in order:
		var path := Outfits.sprite_path(int(look.get(part, Outfits.NONE)))
		if path.is_empty() or not ResourceLoader.exists(path):
			continue
		var atlas := AtlasTexture.new()
		atlas.atlas = load(path)
		atlas.region = MirageSprite.region(frame)
		var rect := TextureRect.new()
		rect.texture = atlas
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if part == "body" or part == "head":
			rect.modulate = Color(str(look.get(part + "_colour", Outfits.WHITE)))
		stack.add_child(rect)
	return stack
