class_name DialogueWindow
extends PanelContainer
## NPC conversation (design spec §9) on a Mirage tooltip pane above the hotkeys: the NPC's name, one
## page at a time with Next, then the choices on the last page. Choices go back as their index; the
## server re-checks them against what it offered.

signal closed

const WIDTH := 520.0
const BOTTOM_GAP := 72.0

var npc := 0
var _pages: Array = []
var _choices: Array = []
var _page := 0
var _box := VBoxContainer.new()


func _init() -> void:
	name = "Dialogue"
	custom_minimum_size.x = WIDTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", MirageSkin.pane("tooltip-pane", 12.0))
	_box.add_theme_constant_override("separation", 6)
	add_child(_box)
	hide()


func show_dialogue(npc_entity: int, npc_name: String, pages: Array, choices: Array) -> void:
	npc = npc_entity
	_pages = pages if not pages.is_empty() else ["..."]
	_choices = choices
	_page = 0
	_build(npc_name)
	if not visible:
		Audio.play("window")
	show()
	_place()


## Bottom centre, above the hotkeys, whatever height the page needs.
func _place() -> void:
	reset_size()
	var view := get_viewport_rect().size
	position = Vector2(roundf((view.x - size.x) * 0.5), roundf(view.y - size.y - BOTTOM_GAP))


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func _build(npc_name: String) -> void:
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var top := HBoxContainer.new()
	var title := MirageSkin.label(npc_name, MirageSkin.YELLOW)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(MenuPage.button("x", close))
	_box.add_child(top)
	var text := MirageSkin.label(str(_pages[_page]))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = WIDTH - 24.0
	_box.add_child(text)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 6)
	_box.add_child(buttons)
	if _page < _pages.size() - 1:
		buttons.add_child(MenuPage.button("Next", func() -> void:
			_page += 1
			_build(npc_name)
			_place()))
	else:
		for i in _choices.size():
			buttons.add_child(MenuPage.button(str(_choices[i]), Net.send_action.bind(&"choose", [i])))
		if buttons.get_combined_minimum_size().x > WIDTH - 24.0:
			_stack(buttons)


# pilihan panjang (query SQL) ditumpuk ke bawah supaya panel tidak melebar
func _stack(row: HBoxContainer) -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	for button: Button in row.get_children():
		row.remove_child(button)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size.x = WIDTH - 24.0
		column.add_child(button)
	_box.remove_child(row)
	row.queue_free()
	_box.add_child(column)
