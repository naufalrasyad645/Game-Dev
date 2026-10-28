class_name SkillsWindow
extends MenuPage
## Spells & Hotkeys (Mirage): the ten hotkeys on top, then the spellbook of the player's vocation by
## unlock level, one card per spell. Select a card, then click a spell key or press Q E R F (Ctrl for the
## second four) to bind it; cards can also be dragged onto a spell key. Typing the incantation in chat
## casts the spell too.

const ICON_PANE_PAD := 10.0
const BOOK_SIZE := Vector2(460, 380)
const LOCKED_TINT := Color(0.6, 0.6, 0.6)

var selected := ""
var _state: PlayerState
var _hotkeys: Hotbar
var _book: VBoxContainer
var _cards: Dictionary[String, PanelContainer] = {}


func _init(state: PlayerState) -> void:
	super("skills", "Spellbook", "K")
	_state = state
	_hotkeys = Hotbar.new(state, false)
	_hotkeys.pick = func(slot: int) -> void:
		if not selected.is_empty():
			bind_selected(slot)
	content.add_child(MenuPage.centred(_hotkeys))
	_book = MenuPage.scroll_box(add_section("Spells"), BOOK_SIZE)
	state.changed.connect(func(part: StringName) -> void:
		if part in [&"skills", &"sheet"]:
			refresh())


func refresh() -> void:
	for child in _book.get_children():
		_book.remove_child(child)
		child.queue_free()
	_cards.clear()
	var spells: Array = Db.skills().keys().filter(func(id: String) -> bool:
		return (Db.skill(id).get("classes", []) as Array).has(_state.class_id()))
	spells.sort_custom(func(a: String, b: String) -> bool: return int(Db.skill(a).level) < int(Db.skill(b).level))
	for spell_id: String in spells:
		var card := _card(spell_id)
		_book.add_child(card)
		_cards[spell_id] = card
	if spells.is_empty():
		_book.add_child(MenuPage.label("Your vocation knows no spells.", MirageSkin.LIGHT_GRAY))
	_highlight()


## Binds the selected spell to spell hotkey `slot` (Q E R F, Ctrl+Q/E/R/F).
func bind_selected(slot: int) -> void:
	if slot >= Constants.HOTBAR_ITEM_SLOTS and _state.skills.has(selected):
		Net.send_action(&"hotbar_set", [slot, selected])


func _card(spell_id: String) -> PanelContainer:
	var spell := Db.skill(spell_id)
	var known := _state.skills.has(spell_id)
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var choose := func() -> void:
		selected = spell_id if known else ""
		Audio.play("click")
		_highlight()
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			choose.call())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", ICON_PANE_PAD)
	card.add_child(row)
	var slot := ItemSlot.new("skill", spell_id)
	slot.show_skill(spell_id, known)
	slot.focus_mode = Control.FOCUS_NONE
	slot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	slot.activated.connect(func(_s: ItemSlot) -> void: choose.call())
	if not known:
		slot.payload = null
	row.add_child(slot)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)
	var top := HBoxContainer.new()
	var title := MenuPage.label(str(spell.name), MirageSkin.YELLOW)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(MenuPage.label("lvl %d" % int(spell.level), MirageSkin.GOLD))
	text.add_child(top)
	var costs := HBoxContainer.new()
	costs.add_theme_constant_override("separation", 10)
	costs.add_child(MenuPage.label("%d mana" % int(spell.mana), MirageSkin.SKY))
	costs.add_child(MenuPage.label("%.1f seconds" % (int(spell.get("cooldown_ticks", 0)) * Constants.TICK), MirageSkin.LIGHT_GRAY))
	var exp: Dictionary = spell.get("skill_exp", {})
	for skill_name: String in exp:
		costs.add_child(MenuPage.label("+%d %s Exp" % [int(exp[skill_name]), skill_name.capitalize()], MirageSkin.ORANGE))
	text.add_child(costs)
	var words := MenuPage.label(describe(spell) + "  \"%s\"" % spell.incantation)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(words)
	if not known:
		card.modulate = LOCKED_TINT
	for node: Node in [row, top, costs]:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	return card


func _highlight() -> void:
	for spell_id: String in _cards:
		var card := _cards[spell_id]
		if spell_id == selected:
			card.add_theme_stylebox_override("panel", MirageSkin.highlight(8.0))
		else:
			card.remove_theme_stylebox_override("panel")


## One-line effect text in the Mirage client's wording, from the spell's data.
static func describe(spell: Dictionary) -> String:
	var percent := roundi(float(spell.get("power", 0)) * 100.0)
	var text := ""
	match "%s:%s" % [spell.get("effect", ""), spell.get("shape", "")]:
		"damage:single":
			text = "Hit your target for %d%% damage." % percent
		"damage:adjacent":
			text = "Swing your weapon around you, dealing %d%% damage to every enemy next to you." % percent
		"damage:volley":
			text = "Fire a volley at your target and those beside it, dealing %d%% damage." % percent
		"damage:scatter":
			text = "Scatter shots around your target, dealing %d%% damage." % percent
		"damage:explosion":
			text = "Unleash a targeted explosion dealing %d%% weapon damage." % percent
		"heal:single":
			text = "Heal your target."
		"heal:party":
			text = "Heal every party member near you."
		"distract:single":
			text = "Distract your target so it loses interest in you."
		"taunt:single":
			text = "Hit your target for %d%% damage, forcing it to focus on you." % percent
		_:
			var conjure: Dictionary = spell.get("conjure", {})
			if not conjure.is_empty():
				text = "Conjure %d %s." % [int(conjure.get("count", 1)), Items.display_name(Items.make(str(conjure.item)))]
				if conjure.get("blank_rune", false):
					text += " Consumes 1 blank rune."
	if spell.has("execute"):
		text += " Only usable on targets with less than %d%% health." % roundi(float(spell.execute) * 100.0)
	if int(spell.get("arrows", 0)) > 0:
		text += " Uses %d arrow." % int(spell.arrows)
	return text
