class_name LootWindow
extends MenuPage
## Loot (Mirage client's loot window): the bag's items in one row of toggles, a cap bar (grey track, green
## fill) showing what you carry plus the selection against your cap, then Close on the left and Take
## Selected on the right, green while something is picked. Every item starts selected.

const BAR_SIZE := Vector2(220, 10)
const OVER_CAP := Color(1, 0.3, 0.3)

var bag := 0
var _items: Array = []
var _picked: Array[bool] = []
var _slots: Array[ItemSlot] = []
var _carried := 0.0
var _cap_max := 1
var _row := HBoxContainer.new()
var _bar := ProgressBar.new()
var _fill := StyleBoxFlat.new()
var _cap := MenuPage.label("", MirageSkin.LIGHT_GRAY)
var _take: Button


func _init() -> void:
	super("loot", "Loot", "", "loot")
	_row.add_theme_constant_override("separation", 10)
	content.add_child(MenuPage.centred(_row))
	_bar.show_percentage = false
	_bar.custom_minimum_size = BAR_SIZE
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()
	track.bg_color = MirageSkin.GRAY
	_bar.add_theme_stylebox_override("background", track)
	_fill.bg_color = MirageSkin.GREEN
	_bar.add_theme_stylebox_override("fill", _fill)
	content.add_child(_bar)
	_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_cap)
	var footer := add_strip(MirageSkin.TITLE_BG)
	footer.add_child(MenuPage.button("Close", close))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	_take = MenuPage.button("Take Selected", _take_selected)
	footer.add_child(_take)


## `items` as ItemDesk.open_bag sends them; `carried` and `cap` are the player's weight and capacity.
func show_loot(bag_uid: int, items: Array, carried: float, cap: int) -> void:
	bag = bag_uid
	_items = items
	_carried = carried
	_cap_max = maxi(cap, 1)
	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	_slots.clear()
	_picked.clear()
	for i in items.size():
		var slot := ItemSlot.new("loot", i)
		slot.show_item(items[i])
		slot.focus_mode = Control.FOCUS_NONE
		slot.activated.connect(func(s: ItemSlot) -> void:
			_picked[int(s.index)] = not _picked[int(s.index)]
			_refresh_picks())
		_row.add_child(slot)
		_slots.append(slot)
		_picked.append(true)
	_refresh_picks()
	open()


func _refresh_picks() -> void:
	var weight := _carried
	var any := false
	for i in _slots.size():
		_slots[i].set_selected(_picked[i])
		if _picked[i]:
			weight += Items.weight(_items[i])
			any = true
	_bar.max_value = _cap_max
	_bar.value = minf(weight, _cap_max)
	_fill.bg_color = MirageSkin.GREEN if weight <= _cap_max else OVER_CAP
	_cap.text = "%s / %d cap" % [str(snappedf(weight, 0.1)), _cap_max]
	_take.disabled = not any
	_take.add_theme_color_override("font_color", MirageSkin.GREEN if any else MirageSkin.WHITE)


func _take_selected() -> void:
	var picks: Array = []
	for i in _picked.size():
		if _picked[i]:
			picks.append(i)
	if not picks.is_empty():
		Net.send_action(&"take_loot", [bag, picks])
