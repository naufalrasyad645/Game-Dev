class_name Hotbar
extends HBoxContainer
## The Mirage v0.9 hotkey bar along the bottom: items on 1-4 (left panel) and 5-8 (right panel) around
## the spell panel with Q E R F and Ctrl+Q/E/R/F. Item keys hold usable items and gear (an equipped piece
## shows a green E); spell keys hold spells. Drop a spell or a backpack item on a key to bind it, drag
## between keys to move, Shift+click clears. The Spellbook shows an undocked copy of the spell keys.

## Hotbar slot -> key label; slots 0-7 are items, 8-15 spells (Constants.HOTBAR_ITEM_SLOTS).
const ITEM_KEYS: Array[String] = ["1", "2", "3", "4", "5", "6", "7", "8"]
## Spell slot labels per Settings "hotkey_layout" (Q, E, R or F1, F2, F3); Ctrl gives the second row.
const SPELL_KEY_LABELS: Array = [["Q", "E", "R", "F"], ["F1", "F2", "F3", "F4"]]
const ITEM_SIZE := 44
const SPELL_SIZE := 52
const BOTTOM_MARGIN := 4.0
const ITEM_PANEL := Color(0.08, 0.08, 0.08, 0.72)
const SPELL_PANEL := Color(0.2, 0.14, 0.01, 0.72)

## Replaces "use" on click when set (the spellbook binds the selected spell instead).
var pick := Callable()
var _state: PlayerState
var _docked := true
var _slots: Dictionary[int, ItemSlot] = {}


func _init(state: PlayerState, docked: bool = true) -> void:
	_state = state
	_docked = docked
	name = "Hotbar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 0)
	if docked:
		_group(range(0, 4), ITEM_SIZE, ITEM_PANEL)
	_group(range(Constants.HOTBAR_ITEM_SLOTS, Constants.HOTBAR_SLOTS), SPELL_SIZE, SPELL_PANEL)
	if docked:
		_group(range(4, Constants.HOTBAR_ITEM_SLOTS), ITEM_SIZE, ITEM_PANEL)
	state.changed.connect(func(part: StringName) -> void:
		if part in [&"skills", &"inventory", &"equipment"]:
			refresh())
	Settings.changed.connect(func(key: String) -> void:
		if key == "hotkey_layout":
			for i: int in _slots:
				_slots[i].set_key(key_label(i)))


static func key_label(slot: int) -> String:
	if slot < Constants.HOTBAR_ITEM_SLOTS:
		return ITEM_KEYS[slot]
	var labels: Array = SPELL_KEY_LABELS[Settings.choice("hotkey_layout")]
	var spell := slot - Constants.HOTBAR_ITEM_SLOTS
	return ("^" if spell >= labels.size() else "") + str(labels[spell % labels.size()])


func _ready() -> void:
	if _docked:
		set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
		position.y -= BOTTOM_MARGIN
	refresh()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	for i: int in _slots:
		_slots[i].set_cooldown(_state.cooldown_fraction(_entry(i)))


func use(slot: int) -> void:
	if slot >= 0 and slot < Constants.HOTBAR_SLOTS and not _entry(slot).is_empty():
		Net.send_action(&"hotbar_use", [slot])


func refresh() -> void:
	for i: int in _slots:
		var slot := _slots[i]
		var entry := _entry(i)
		slot.set_badge("", MirageSkin.WHITE)
		if entry.begins_with(SpellDesk.ITEM_PREFIX):
			var item_id := entry.trim_prefix(SpellDesk.ITEM_PREFIX)
			var instance := Items.make(item_id)
			instance.count = _state.item_count(item_id)
			var worn := _is_worn(item_id)
			slot.show_item(instance)
			slot.modulate = Color.WHITE if int(instance.count) > 0 or worn else Color(0.45, 0.45, 0.45)
			if worn:
				slot.set_badge("E", MirageSkin.GREEN)
		elif not entry.is_empty():
			slot.show_skill(entry, _state.skills.has(entry))
		else:
			slot.show_item(null)
		slot.payload = entry if not entry.is_empty() else null


func _group(slots: Array, px: int, panel_color: Color) -> void:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = panel_color
	style.border_color = Color.BLACK
	style.set_border_width_all(1)
	style.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_vertical = Control.SIZE_SHRINK_END
	add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	for i: int in slots:
		var slot := ItemSlot.new("hotbar", i, px)
		slot.focus_mode = Control.FOCUS_NONE
		slot.set_frame(MirageSkin.hotkey_frame(), MirageSkin.hotkey_frame(true))
		slot.set_key(key_label(i))
		slot.activated.connect(func(s: ItemSlot) -> void:
			if pick.is_valid():
				pick.call(int(s.index))
			else:
				use(int(s.index)))
		slot.alternate.connect(func(s: ItemSlot) -> void: _bind(int(s.index), ""))
		slot.dropped_on.connect(_on_dropped)
		row.add_child(slot)
		_slots[i] = slot


func _is_worn(item_id: String) -> bool:
	for worn: Variant in _state.equipment.values():
		if worn is Dictionary and worn.id == item_id:
			return true
	return false


func _entry(slot: int) -> String:
	return str(_state.hotbar[slot]) if slot < _state.hotbar.size() else ""


func _bind(slot: int, entry: String) -> void:
	Net.send_action(&"hotbar_set", [slot, entry])


## Items only bind to item keys and spells to spell keys; the server re-checks both.
func _on_dropped(slot: ItemSlot, data: Dictionary) -> void:
	var target := int(slot.index)
	var item_key := target < Constants.HOTBAR_ITEM_SLOTS
	match str(data.source):
		"skill":
			if not item_key:
				_bind(target, str(data.index))
		"inventory", "equipment":
			if item_key and data.payload is Dictionary:
				_bind(target, SpellDesk.ITEM_PREFIX + str(data.payload.id))
		"hotbar":
			var from := int(data.index)
			if from != target and (from < Constants.HOTBAR_ITEM_SLOTS) == item_key:
				var moved := _entry(from)
				_bind(from, _entry(target))
				_bind(target, moved)
