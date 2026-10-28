class_name SettingsWindow
extends MenuPage
## Mirage's Settings window (Esc when nothing else is open; Logout at the bottom): Video, Nameplates, Chat,
## HUD Text and User Interface, each with the client's description and options (client/settings.gd).
## Changes apply and save at once.

signal logout

const VIEW := Vector2(380, 430)
const LABEL_WIDTH := 190.0

var _controls: Dictionary[String, Control] = {}


func _init() -> void:
	super("settings", "Settings", "Esc", "settings", VIEW.x + 24.0)
	var list := MenuPage.scroll_box(content, VIEW)
	for section in Settings.SECTIONS:
		var band := PanelContainer.new()
		band.add_theme_stylebox_override("panel", MirageSkin.band(MirageSkin.BAND_TEAL))
		band.add_child(MirageSkin.label(section, MirageSkin.CYAN))
		list.add_child(band)
		var about := MirageSkin.label(Settings.DESCRIPTIONS[section], MirageSkin.LIGHT_GRAY)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.custom_minimum_size.x = VIEW.x - 16.0
		list.add_child(about)
		for key: String in Settings.OPTIONS:
			if Settings.OPTIONS[key][0] == section:
				list.add_child(_row(key))
	var actions := add_strip(MirageSkin.BAND_TEAL)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_child(MenuPage.button("Logout", func() -> void:
		close()
		logout.emit()))


func open() -> void:
	refresh()
	super()


func refresh() -> void:
	for key: String in _controls:
		var control := _controls[key]
		if control is CheckBox:
			(control as CheckBox).set_pressed_no_signal(Settings.flag(key))
		else:
			(control as OptionButton).select(Settings.choice(key))


func _row(key: String) -> HBoxContainer:
	var option: Array = Settings.OPTIONS[key]
	var row := HBoxContainer.new()
	var name_label := MirageSkin.label(option[1], MirageSkin.LABEL_YELLOW)
	name_label.custom_minimum_size.x = LABEL_WIDTH
	row.add_child(name_label)
	if option[2] == null:
		var box := CheckBox.new()
		box.focus_mode = Control.FOCUS_NONE
		box.toggled.connect(func(on: bool) -> void:
			Audio.play("click")
			Settings.set_value(key, on))
		_controls[key] = box
		row.add_child(box)
	else:
		var pick := OptionButton.new()
		pick.focus_mode = Control.FOCUS_NONE
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for choice: String in option[2]:
			pick.add_item(choice)
		pick.item_selected.connect(func(index: int) -> void:
			Audio.play("click")
			Settings.set_value(key, index))
		_controls[key] = pick
		row.add_child(pick)
	return row
