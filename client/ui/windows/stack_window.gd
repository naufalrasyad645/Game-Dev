class_name StackWindow
extends MenuPage
## Mirage's Stack Selector: picks how many of a stack to sell, buy, deposit, withdraw, drop, offer or split.
## The item with a line about the chosen amount (weight, or the price), then [-] slider [+] with the
## amount typed beside it, then Cancel and the action. It opens at the whole stack, so Enter takes all.
## The server checks and caps every amount again; this only picks one.

const SLIDER_WIDTH := 200.0

var _slot := ItemSlot.new("stack", 0)
var _heading := MenuPage.label("", MirageSkin.YELLOW)
var _name := MenuPage.label("")
var _info := MenuPage.label("", MirageSkin.LIGHT_GRAY)
var _slider := HSlider.new()
var _spin := SpinBox.new()
var _ok: Button
var _item: Dictionary = {}
var _on_ok := Callable()
var _describe := Callable()


func _init() -> void:
	super("stack", "Stack", "", "inventory", 300.0)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_heading)
	var item_row := HBoxContainer.new()
	item_row.add_theme_constant_override("separation", 10)
	_slot.focus_mode = Control.FOCUS_NONE
	item_row.add_child(_slot)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_child(_name)
	text.add_child(_info)
	item_row.add_child(text)
	content.add_child(item_row)
	var picker := HBoxContainer.new()
	picker.add_theme_constant_override("separation", 6)
	picker.add_child(MenuPage.button("-", func() -> void: _slider.value -= 1))
	_slider.min_value = 1
	_slider.step = 1
	_slider.custom_minimum_size.x = SLIDER_WIDTH
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.focus_mode = Control.FOCUS_NONE
	picker.add_child(_slider)
	picker.add_child(MenuPage.button("+", func() -> void: _slider.value += 1))
	_spin.share(_slider)
	_spin.select_all_on_focus = true
	_spin.get_line_edit().text_submitted.connect(func(_text: String) -> void:
		_spin.apply()
		_confirm())
	picker.add_child(_spin)
	content.add_child(picker)
	_slider.value_changed.connect(func(_value: float) -> void: _show_info())
	var footer := add_strip(MirageSkin.TITLE_BG)
	footer.add_child(MenuPage.button("Cancel", close))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	_ok = MenuPage.button("", _confirm)
	_ok.add_theme_color_override("font_color", MirageSkin.GREEN)
	footer.add_child(_ok)


## Asks for an amount from 1 to `most` of `item`; `on_ok` gets it. `describe(amount)` writes the line under
## the name; without one it shows the weight, as Mirage does.
func ask(title: String, heading: String, verb: String, item: Dictionary, most: int, on_ok: Callable,
		describe: Callable = Callable()) -> void:
	_item = item
	_on_ok = on_ok
	_describe = describe
	set_title(title)
	_heading.text = heading
	_ok.text = verb
	_slot.show_item(item)
	_name.text = Items.display_name(item)
	_name.add_theme_color_override("font_color", Items.name_color(item))
	_slider.max_value = maxi(most, 1)
	_slider.value = _slider.max_value
	_show_info()
	open()
	_spin.get_line_edit().grab_focus()


## ask() over a whole stack; a single item needs no question, so `on_ok` gets 1 straight away.
func ask_stack(title: String, heading: String, verb: String, item: Dictionary, on_ok: Callable,
		describe: Callable = Callable()) -> void:
	var count := int(item.get("count", 1))
	if count <= 1:
		on_ok.call(1)
	else:
		ask(title, heading, verb, item, count, on_ok, describe)


func amount() -> int:
	return int(_slider.value)


func _show_info() -> void:
	if _describe.is_valid():
		_info.text = str(_describe.call(amount()))
		return
	var part := _item.duplicate()
	part.count = amount()
	_info.text = "%s cap" % str(snappedf(Items.weight(part), 0.1))


func _confirm() -> void:
	if not visible or not _on_ok.is_valid():
		return
	var chosen := amount()
	var on_ok := _on_ok
	_on_ok = Callable()
	close()
	on_ok.call(chosen)
