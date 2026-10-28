class_name StatsWindow
extends MenuPage
## Stats / Z (Mirage v0.9): a tab strip, then teal bands headed by the item or topic, with rows of a
## yellow label and a cyan value, and indented white sub-rows ("+ Melee") under them. Tabs: general,
## weapon (main and off hand), armour and resistances, skills.

const WIDTH := 300.0
const TABS: Array[Array] = [["general", "heart"], ["weapon", "melee"], ["armour", "defence"], ["skills", "magic"]]
const TAB_IDLE := Color8(110, 58, 54)
const TAB_ACTIVE := Color8(170, 92, 84)

var _state: PlayerState
var _tab := "weapon"
var _tab_buttons: Dictionary[String, Button] = {}


func _init(state: PlayerState) -> void:
	super("stats", "Stats", "Z", "stats", WIDTH)
	_state = state
	var strip := add_strip(MirageSkin.TAB_STRIP)
	_box.move_child(strip.get_parent(), 1)
	strip.add_theme_constant_override("separation", 4)
	for tab: Array in TABS:
		var button := Button.new()
		button.icon = load(Items.ICON_PATH % tab[1])
		button.expand_icon = true
		button.custom_minimum_size = Vector2(30, 28)
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = str(tab[0]).capitalize()
		button.pressed.connect(func() -> void:
			Audio.play("click")
			_tab = tab[0]
			refresh())
		strip.add_child(button)
		_tab_buttons[tab[0]] = button
	(content.get_parent() as MarginContainer).add_theme_constant_override("margin_left", 0)
	(content.get_parent() as MarginContainer).add_theme_constant_override("margin_right", 0)
	(content.get_parent() as MarginContainer).add_theme_constant_override("margin_top", 0)
	content.add_theme_constant_override("separation", 0)
	state.changed.connect(func(part: StringName) -> void:
		if part in [&"sheet", &"equipment"] and visible:
			refresh())


func refresh() -> void:
	for id: String in _tab_buttons:
		var tab_style := StyleBoxFlat.new()
		tab_style.bg_color = TAB_ACTIVE if id == _tab else TAB_IDLE
		tab_style.set_corner_radius_all(3)
		tab_style.set_content_margin_all(5)
		for state in ["normal", "hover", "pressed"]:
			_tab_buttons[id].add_theme_stylebox_override(state, tab_style)
	clear_content()
	var s := _state.sheet
	if s.is_empty():
		return
	match _tab:
		"general":
			_general(s)
		"weapon":
			_weapon(s)
		"armour":
			_armour(s)
		_:
			_skills(s)


func _general(s: Dictionary) -> void:
	var d: Dictionary = s.get("derived", {})
	_band(str(s.name), MirageSkin.texture("level"))
	_row("Level", str(s.level))
	_sub("Experience", "%d / %d" % [int(s.xp), int(s.xp_next)])
	_row("Health", str(d.get("max_hp", 0)))
	_sub("+ Stamina", str(s.stamina), true)
	_sub("Regen", "%d / %ds" % [int(d.get("hp_regen", 0)), int(Constants.REGEN_INTERVAL_S)])
	_row("Mana", str(d.get("max_mp", 0)))
	_sub("+ Spirit", str(s.spirit), true)
	_sub("Regen", "%d / %ds" % [int(d.get("mp_regen", 0)), int(Constants.REGEN_INTERVAL_S)])
	_row("Nourishment", str(s.nourishment))
	_row("Capacity", "%s / %d" % [str(s.carried), int(d.get("cap", 0))])
	_row("Money", Rules.money_text(int(s.money)))


func _weapon(s: Dictionary) -> void:
	var d: Dictionary = s.get("derived", {})
	var weapon: Variant = _state.equipment.get("main_hand")
	var skill := {"melee": "melee", "ranged": "distance", "magic": "magic"}.get(str(s.get("attack_type", "melee")), "melee") as String
	var skill_entry: Dictionary = (s.get("skills", {}) as Dictionary).get(skill, {})
	var speed := float(d.get("attack_cd", Constants.ATTACK_CD_TICKS)) * Constants.TICK
	if weapon is Dictionary:
		_band(Items.display_name(weapon), load(Items.icon_path(str(weapon.id))))
	else:
		_band("Fists", null)
	var attack := float(d.get("attack", 0))
	_row("Attack Power", str(roundi(attack)))
	_sub("Attack", str(int(Items.template(str(weapon.id)).get("attack", 0))) if weapon is Dictionary else "0")
	_sub("+ %s" % skill.capitalize(), str(int(skill_entry.get("level", 0))), true)
	_row("DPS", str(roundi(attack / maxf(speed, Constants.TICK))))
	_sub("Attack Speed", "%.2fs" % speed)
	_sub("Range", "%d tiles" % int(d.get("range", 1)))
	_row("Auto Attack", "%s %s" % [str(s.get("element", "physical")).capitalize(), str(s.get("attack_type", "melee")).capitalize()])
	_sub("x Crit", "%d%%" % roundi(float(d.get("crit", 0)) * 100.0), true)
	var off: Variant = _state.equipment.get("off_hand")
	_band("Left Hand", MirageSkin.texture("equipment"), false)
	if off is Dictionary:
		_row(Items.display_name(off), "")
		_sub("Block", "%d%%" % roundi(float(d.get("block", 0)) * 100.0))
	else:
		var none := MirageSkin.label("Nothing equipped", MirageSkin.LIGHT_GRAY, HORIZONTAL_ALIGNMENT_CENTER)
		content.add_child(_padded(none))


func _armour(s: Dictionary) -> void:
	var d: Dictionary = s.get("derived", {})
	var gear: Dictionary = s.get("gear", {})
	_band("Defence", load(Items.ICON_PATH % "defence"))
	_row("Armour", str(int(gear.get("armour", 0))))
	_sub("+ Defence", str(int(((s.get("skills", {}) as Dictionary).get("defence", {}) as Dictionary).get("level", 0))), true)
	_row("Block", "%d%%" % roundi(float(d.get("block", 0)) * 100.0))
	_row("Accuracy", "%d%%" % roundi(float(d.get("accuracy", 0)) * 100.0))
	var resist: Dictionary = d.get("resist", {})
	if resist.is_empty():
		return
	_band("Resistances", load(Items.ICON_PATH % "magic"))
	for element: String in resist:
		_row(element.capitalize(), "%d%%" % roundi(float(resist[element]) * 100.0))


func _skills(s: Dictionary) -> void:
	_band("Skills", load(Items.ICON_PATH % "magic"))
	var skills: Dictionary = s.get("skills", {})
	for skill_name in Constants.SKILLS:
		var entry: Dictionary = skills.get(skill_name, {})
		var bonus := int(entry.get("bonus", 0))
		_row(skill_name.capitalize(), str(int(entry.get("level", 0))) + (" + %d" % bonus if bonus > 0 else ""))
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 6)
		bar.max_value = maxi(int(entry.get("next", 1)), 1)
		bar.value = int(entry.get("exp", 0))
		bar.tooltip_text = "%d / %d" % [int(entry.get("exp", 0)), int(entry.get("next", 0))]
		content.add_child(_padded(bar))


func _band(title: String, tex: Texture2D, teal: bool = true) -> void:
	var band := PanelContainer.new()
	band.add_theme_stylebox_override("panel", MirageSkin.band(MirageSkin.BAND_TEAL if teal else MirageSkin.TITLE_BG))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	if tex != null:
		row.add_child(MirageSkin.icon(tex, 16))
	row.add_child(MirageSkin.label(title, MirageSkin.CYAN if teal else MirageSkin.WHITE))
	band.add_child(row)
	content.add_child(band)


## A yellow label and a cyan value.
func _row(title: String, value: String) -> void:
	content.add_child(_padded(_pair(title, value, MirageSkin.LABEL_YELLOW, MirageSkin.CYAN, 8)))


## An indented white sub-row; `bonus` paints its leading sign green and the value cyan.
func _sub(title: String, value: String, bonus: bool = false) -> void:
	content.add_child(_padded(_pair(title, value, MirageSkin.WHITE, MirageSkin.CYAN if bonus else MirageSkin.WHITE, 18, bonus)))


func _pair(title: String, value: String, title_color: Color, value_color: Color, indent: int, bonus: bool = false) -> HBoxContainer:
	var row := HBoxContainer.new()
	var gap := Control.new()
	gap.custom_minimum_size.x = indent
	row.add_child(gap)
	if bonus and title.length() > 2:
		row.add_child(MirageSkin.label(title.substr(0, 1), MirageSkin.PLUS_GREEN))
		title = title.substr(1)
	var name_label := MirageSkin.label(title, title_color)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	row.add_child(MirageSkin.label(value, value_color))
	return row


static func _padded(control: Control) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_child(control)
	return margin
