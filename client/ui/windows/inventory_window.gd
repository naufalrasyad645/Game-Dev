class_name InventoryWindow
extends MenuPage
## Inventory / I (Mirage v0.9): the currency strip (gold, silver, copper) with carried / max cap on the
## right, then the 30 backpack slots. Click does what the context calls for: sell while a shop is open,
## deposit at the bank, offer in a trade, otherwise use or equip. Shift drops the item. Drag a slot onto
## another to move or merge it (Shift while dropping moves only part of it), or onto a hotkey to bind it.
## Selling, depositing, offering and dropping a stack ask how many first (Stack Selector).

const COLUMNS := 8
const GOLD_TEXT := Color8(240, 200, 40)
const SILVER_TEXT := Color8(200, 200, 200)
const COPPER_TEXT := Color8(232, 120, 60)

var _state: PlayerState
var _stack: StackWindow
var _slots: Array[ItemSlot] = []
var _coins: Array[Label] = []
var _cap := MenuPage.label("")
var _hint := MenuPage.label("", MirageSkin.LIGHT_GRAY)


func _init(state: PlayerState, stack: StackWindow) -> void:
	super("inventory", "Inventory", "I")
	_state = state
	_stack = stack
	var strip := add_strip(MirageSkin.CURRENCY_STRIP)
	_box.move_child(strip.get_parent(), 1)
	for coin: Array in [["gold", GOLD_TEXT], ["silver", SILVER_TEXT], ["copper", COPPER_TEXT]]:
		strip.add_child(MirageSkin.icon(MirageSkin.texture(coin[0]), 16))
		var amount := MenuPage.label("0", coin[1])
		strip.add_child(amount)
		_coins.append(amount)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.add_child(spacer)
	strip.add_child(_cap)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	content.add_child(grid)
	for i in Constants.INV_SLOTS:
		var slot := ItemSlot.new("inventory", i)
		slot.activated.connect(_on_activated)
		slot.alternate.connect(_on_drop)
		slot.dropped_on.connect(_on_dropped)
		grid.add_child(slot)
		_slots.append(slot)
	content.add_child(_hint)
	state.changed.connect(func(part: StringName) -> void:
		if part in [&"inventory", &"sheet", &"trade"]:
			refresh())


func refresh() -> void:
	for i in _slots.size():
		_slots[i].show_item(_state.inventory[i] if i < _state.inventory.size() else null)
	var copper := _state.money()
	var per_gold := Constants.COPPER_PER_SILVER * Constants.SILVER_PER_GOLD
	_coins[0].text = str(copper / per_gold)
	_coins[1].text = str((copper / Constants.COPPER_PER_SILVER) % Constants.SILVER_PER_GOLD)
	_coins[2].text = str(copper % Constants.COPPER_PER_SILVER)
	var derived: Dictionary = _state.sheet.get("derived", {})
	_cap.text = "%s / %d cap" % [str(_state.sheet.get("carried", 0)), int(derived.get("cap", 0))]
	match _state.service:
		"shop":
			_hint.text = "Click to sell (30%). Shift drops."
		"bank":
			_hint.text = "Click to deposit. Shift drops."
		_:
			_hint.text = "Click: offer" if not _state.trade.is_empty() else "Click: use / equip. Shift: drop."


func _on_activated(slot: ItemSlot) -> void:
	if not slot.payload is Dictionary:
		return
	var index := int(slot.index)
	var item: Dictionary = slot.payload
	if not _state.trade.is_empty():
		if _offered(index):
			Net.send_action(&"trade_offer", [index])
		else:
			_stack.ask_stack("Trade", "Select amount to trade", "OK", item,
					func(n: int) -> void: Net.send_action(&"trade_offer", [index, n]))
	elif _state.service == "shop":
		_stack.ask_stack("Sell", "Select amount to sell", "Sell", item,
				func(n: int) -> void: Net.send_action(&"sell", [index, n]),
				func(n: int) -> String: return "Pays %s" % Rules.money_text(
						Rules.shop_buy_price(Items.price(item.id), n, Items.bundle(item.id))))
	elif _state.service == "bank":
		_stack.ask_stack("Deposit", "Confirm Deposit", "Deposit", item,
				func(n: int) -> void: Net.send_action(&"deposit", [index, n]))
	elif Items.is_equipment(slot.payload.id):
		Net.send_action(&"equip", [slot.index])
	else:
		Net.send_action(&"use_item", [slot.index])


func _on_drop(slot: ItemSlot) -> void:
	if not slot.payload is Dictionary:
		return
	var index := int(slot.index)
	_stack.ask_stack("Drop", "Drop how many?", "Drop", slot.payload,
			func(n: int) -> void: Net.send_action(&"drop", [index, n]))


## Whether a backpack slot is already in the trade (clicking it again takes it back).
func _offered(index: int) -> bool:
	return (_state.trade.get("mine", []) as Array).any(func(o: Dictionary) -> bool: return int(o.index) == index)


func _on_dropped(slot: ItemSlot, data: Dictionary) -> void:
	var from: Variant = data.index
	var to := int(slot.index)
	match str(data.source):
		"inventory":
			if Input.is_key_pressed(KEY_SHIFT) and data.payload is Dictionary:
				_stack.ask_stack("Split", "Move how many?", "Move", data.payload,
						func(n: int) -> void: Net.send_action(&"move_item", [int(from), to, n]))
			else:
				Net.send_action(&"move_item", [int(from), to])
		"equipment":
			Net.send_action(&"unequip", [str(from)])
		"bank":
			if data.payload is Dictionary:
				_stack.ask_stack("Withdraw", "Confirm Withdrawal", "Withdraw", data.payload,
						func(n: int) -> void: Net.send_action(&"withdraw", [int(from), n]))
