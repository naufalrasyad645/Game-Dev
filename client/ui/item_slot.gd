class_name ItemSlot
extends Button
## One Mirage square-button slot showing an item or spell icon: backpack, equipment, bank, shop, hotkeys.
## Focusable, so the whole UI works from the keyboard (§14.3): Enter fires `activated`, Shift+Enter or
## Shift+click fires `alternate`. Mouse users can drag one slot onto another.

signal activated(slot: ItemSlot)
signal alternate(slot: ItemSlot)
signal dropped_on(slot: ItemSlot, data: Dictionary)

const SIZE := 48
const ICON_SIZE := 32
const SHADOW := Color(0, 0, 0, 0.9)

## Where this slot lives (inventory, equipment, bank, shop, hotbar, skill...) and its index or key.
var source := ""
var index: Variant = 0
## The instance (Items) or spell id shown, for drag data and tooltips.
var payload: Variant = null
var icon_rect := TextureRect.new()
var _count := Label.new()
var _key := Label.new()
var _shade := ColorRect.new()


func _init(slot_source: String = "", slot_index: Variant = 0, px: int = SIZE) -> void:
	source = slot_source
	index = slot_index
	custom_minimum_size = Vector2.ONE * px
	focus_mode = Control.FOCUS_ALL
	var frame := MirageSkin.pane("square-button", 0.0)
	var selected := MirageSkin.pane("square-button-selection", 0.0)
	for state in ["normal", "pressed", "disabled"]:
		add_theme_stylebox_override(state, frame)
	add_theme_stylebox_override("hover", selected)
	add_theme_stylebox_override("focus", selected)
	# Icons come at several sizes; scale each into the slot, centred however the slot is stretched.
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var inset := (px - ICON_SIZE) * 0.5 if px == SIZE else 6.0
	icon_rect.offset_left = inset
	icon_rect.offset_top = inset
	icon_rect.offset_right = -inset
	icon_rect.offset_bottom = -inset
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon_rect)
	_shade.color = Color(0, 0, 0, 0.6)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.size = Vector2(px, 0)
	add_child(_shade)
	var settings := LabelSettings.new()
	settings.font = MirageSkin.font()
	settings.font_size = MirageSkin.FONT_SIZE
	settings.shadow_color = SHADOW
	settings.shadow_offset = Vector2(1, 1)
	for label in [_count, _key]:
		label.label_settings = settings
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
	_count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_count.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.offset_right = -4
	_count.offset_bottom = 0
	_key.position = Vector2(4, 0)
	pressed.connect(func() -> void:
		if Input.is_key_pressed(KEY_SHIFT):
			alternate.emit(self)
		else:
			activated.emit(self))


## Shows an item instance (or clears the slot with null).
func show_item(instance: Variant) -> void:
	payload = instance
	if instance is Dictionary:
		icon_rect.texture = load(Items.icon_path(instance.id))
		var count := int(instance.get("count", 1))
		_count.text = str(count) if count > 1 else ""
		tooltip_text = "\n".join(Items.describe(instance))
		var tpl := Items.template(instance.id)
		modulate = Color(1, 0.55, 0.55) if int(tpl.get("durability", 0)) > 0 and int(instance.get("dur", 1)) <= 0 else Color.WHITE
	else:
		icon_rect.texture = null
		_count.text = ""
		tooltip_text = ""
		modulate = Color.WHITE


func show_skill(skill_id: String, learned: bool = true) -> void:
	payload = skill_id
	var skill := Db.skill(skill_id)
	icon_rect.texture = load(Items.ICON_PATH % skill.icon) if not skill.is_empty() else null
	_count.text = ""
	modulate = Color.WHITE if learned else Color(0.45, 0.45, 0.45)
	tooltip_text = "" if skill.is_empty() else "%s\n\"%s\"\nLevel %d   %d mana   %.1f seconds" % [skill.name,
			skill.incantation, int(skill.level), int(skill.mana), int(skill.cooldown_ticks) * Constants.TICK]


func show_icon(texture: Texture2D, tip: String) -> void:
	payload = null
	icon_rect.texture = texture
	_count.text = ""
	tooltip_text = tip


## Replaces the square-button frame (the v0.9 hotkeys use their own).
func set_frame(normal: StyleBox, hover: StyleBox) -> void:
	for state in ["normal", "pressed", "disabled"]:
		add_theme_stylebox_override(state, normal)
	add_theme_stylebox_override("hover", hover)
	add_theme_stylebox_override("focus", hover)


## Text in the count corner instead of the count (the green E on worn gear).
func set_badge(text: String, color: Color) -> void:
	if text.is_empty():
		_count.remove_theme_color_override("font_color")
		return
	_count.text = text
	_count.add_theme_color_override("font_color", color)


## Toggle look (loot picks): the selection frame stays on while selected.
func set_selected(on: bool) -> void:
	var style := MirageSkin.pane("square-button-selection" if on else "square-button", 0.0)
	for state in ["normal", "pressed"]:
		add_theme_stylebox_override(state, style)
	icon_rect.modulate = Color.WHITE if on else Color(1, 1, 1, 0.5)


func set_key(text: String) -> void:
	_key.text = text


## Cooldown shade covering `fraction` (0..1) of the slot from the top.
func set_cooldown(fraction: float) -> void:
	_shade.size = Vector2(size.x, roundf(size.y * clampf(fraction, 0.0, 1.0)))


## Item tooltips in the v0.9 layout (docs/reference/mirage-ui/21-23): the name in its quality colour,
## the kind in cyan beside the icon, Level in yellow, stats in white, durability in orange as Mirage
## shows break chance, rolled bonuses green and weight / worth grey.
func _make_custom_tooltip(for_text: String) -> Object:
	if not payload is Dictionary or for_text.is_empty():
		return null
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var lines := Items.describe(payload)
	for i in lines.size():
		var line := lines[i]
		if i == 1:
			var kind := HBoxContainer.new()
			kind.add_child(MirageSkin.icon(icon_rect.texture, 16))
			kind.add_child(MirageSkin.label(line, MirageSkin.CYAN))
			box.add_child(kind)
			continue
		box.add_child(MirageSkin.label(line, _tooltip_color(i, line)))
	return box


func _tooltip_color(index: int, line: String) -> Color:
	if index == 0:
		return Items.name_color(payload)
	if line.begins_with("Level"):
		return MirageSkin.YELLOW
	if line.begins_with("Durability"):
		return Color8(240, 110, 70)
	if line.begins_with("+"):
		return MirageSkin.PLUS_GREEN
	if line == "Soulbound":
		return MirageSkin.SALMON
	if line.begins_with("Weight") or line.ends_with("required"):
		return MirageSkin.LIGHT_GRAY
	return MirageSkin.WHITE


func _get_drag_data(_at_position: Vector2) -> Variant:
	if payload == null:
		return null
	var preview := TextureRect.new()
	preview.texture = icon_rect.texture
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.size = Vector2.ONE * ICON_SIZE
	set_drag_preview(preview)
	return {"source": source, "index": index, "payload": payload}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("source")


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	dropped_on.emit(self, data)
