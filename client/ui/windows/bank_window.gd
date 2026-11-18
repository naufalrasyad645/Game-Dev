class_name BankWindow
extends MenuPage
## Bank vault, 120 slots (design spec §8), open only while talking to the banker. Click a slot to
## withdraw it; click a backpack item on the page beside it, or drag it here, to deposit. Stacks ask how
## many first (Stack Selector).

const COLUMNS := 10
const VIEW_SIZE := Vector2(512, 360)

var npc := 0
var _state: PlayerState
var _stack: StackWindow
var _slots: Array[ItemSlot] = []


func _init(state: PlayerState, stack: StackWindow) -> void:
	super("bank", "Bank", "", "bank")
	_state = state
	_stack = stack
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	MenuPage.scroll_box(content, VIEW_SIZE).add_child(grid)
	for i in Constants.BANK_SLOTS:
		var slot := ItemSlot.new("bank", i)
		slot.activated.connect(func(s: ItemSlot) -> void:
			if s.payload is Dictionary:
				var index := int(s.index)
				_stack.ask_stack("Withdraw", "Confirm Withdrawal", "Withdraw", s.payload,
						func(n: int) -> void: Net.send_action(&"withdraw", [index, n])))
		slot.dropped_on.connect(func(_s: ItemSlot, data: Dictionary) -> void:
			if data.source == "inventory" and data.payload is Dictionary:
				var index := int(data.index)
				_stack.ask_stack("Deposit", "Confirm Deposit", "Deposit", data.payload,
						func(n: int) -> void: Net.send_action(&"deposit", [index, n])))
		grid.add_child(slot)
		_slots.append(slot)
	content.add_child(MenuPage.label("Click to withdraw. Backpack clicks deposit.", MirageSkin.LIGHT_GRAY))
	state.changed.connect(func(part: StringName) -> void:
		if part == &"bank":
			refresh())


func refresh() -> void:
	for i in _slots.size():
		_slots[i].show_item(_state.bank[i] if i < _state.bank.size() else null)
