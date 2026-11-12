class_name TradeWindow
extends MenuPage
## Mirage's Trade window: "Trading with <name>", "Your offer" beside "Their offer" (ten slots each),
## then Cancel and Accept Trade. Items are offered by clicking them in the backpack and taken back by
## clicking them here; coins go in by the buttons under your side. Any change clears both acceptances
## (server), and the window follows the trade: closing it cancels, the trade ending closes it.

const COLUMNS := 5
## Coin steps of the money buttons, in copper.
const COIN_STEPS: Dictionary[String, int] = {"+10c": 10, "+1s": Constants.COPPER_PER_SILVER,
		"+1g": Constants.COPPER_PER_SILVER * Constants.SILVER_PER_GOLD}

var _state: PlayerState
var _partner := MenuPage.label("", MirageSkin.YELLOW)
var _sides: Dictionary[String, Dictionary] = {}
var _accept: Button


func _init(state: PlayerState) -> void:
	super("trade", "Trade", "", "trade")
	_state = state
	_partner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_partner)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	content.add_child(columns)
	columns.add_child(_side("mine", "Your offer"))
	columns.add_child(_side("theirs", "Their offer"))
	var footer := add_strip(MirageSkin.TITLE_BG)
	footer.add_child(MenuPage.button("Cancel", close))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	_accept = MenuPage.button("Accept Trade", func() -> void: Net.send_action(&"trade_confirm"))
	footer.add_child(_accept)
	closed.connect(func() -> void:
		if not _state.trade.is_empty():
			Net.send_action(&"trade_cancel"))
	state.changed.connect(func(part: StringName) -> void:
		if part == &"trade":
			refresh())


func refresh() -> void:
	var trade := _state.trade
	if trade.is_empty():
		close()
		return
	_partner.text = "Trading with %s" % trade.partner
	_fill("mine", trade.mine, int(trade.my_money), bool(trade.my_ok))
	_fill("theirs", trade.theirs, int(trade.their_money), bool(trade.their_ok))
	_accept.disabled = bool(trade.my_ok)
	_accept.text = "Waiting..." if trade.my_ok else "Accept Trade"
	_accept.add_theme_color_override("font_color", MirageSkin.GREEN)
	if not visible:
		open()


func _side(key: String, title: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var status := MenuPage.label("", MirageSkin.GREEN)
	var head := HBoxContainer.new()
	var heading := MenuPage.label(title, MirageSkin.CYAN)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(heading)
	head.add_child(status)
	box.add_child(head)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	var slots: Array[ItemSlot] = []
	for i in Constants.TRADE_MAX_ITEMS:
		var slot := ItemSlot.new("trade", -1)
		slot.focus_mode = Control.FOCUS_NONE
		if key == "mine":
			slot.activated.connect(func(s: ItemSlot) -> void:
				if s.payload is Dictionary:
					Net.send_action(&"trade_offer", [int(s.index)]))
		grid.add_child(slot)
		slots.append(slot)
	box.add_child(grid)
	var money := MenuPage.label("", MirageSkin.GOLD)
	box.add_child(money)
	if key == "mine":
		var coins := HBoxContainer.new()
		coins.add_theme_constant_override("separation", 6)
		for text: String in COIN_STEPS:
			coins.add_child(MenuPage.button(text, _add_money.bind(COIN_STEPS[text])))
		coins.add_child(MenuPage.button("Clear", func() -> void: Net.send_action(&"trade_money", [0])))
		box.add_child(coins)
	_sides[key] = {"slots": slots, "money": money, "status": status}
	return box


func _fill(key: String, offers: Array, money: int, accepted: bool) -> void:
	var side := _sides[key]
	var slots: Array[ItemSlot] = side.slots
	for i in slots.size():
		if i < offers.size():
			slots[i].index = int(offers[i].index)
			slots[i].show_item(offers[i].item)
		else:
			slots[i].index = -1
			slots[i].show_item(null)
	(side.money as Label).text = Rules.money_text(money)
	(side.status as Label).text = "Accepted" if accepted else ""


## The server caps the offer at what the player owns.
func _add_money(amount: int) -> void:
	Net.send_action(&"trade_money", [int(_state.trade.get("my_money", 0)) + amount])
