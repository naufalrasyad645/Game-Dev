class_name WindowHost
extends Control
## The Mirage v0.9 windows (Equipment / C, Stats / Z, Inventory / I, Spellbook / K, Quests / J, Party / P)
## plus the shop, bank, loot, trade and NPC dialogue they open, the docked hotkeys and the client's
## PlayerState. The game scene hands it every simulation event. Esc closes the dialogue first, then the
## topmost window.

## The inventory opened or closed (Mirage shows an "inventory" emote over the player while it is open).
signal inventory_toggled(open: bool)
## Logout from the Settings window (Main returns to the start screen).
signal logout_requested
## A window wants the chat line opened with this text typed in (Whisper, Invite...).
signal chat_wanted(text: String)

const TOGGLE_KEYS: Dictionary[Key, String] = {
	KEY_I: "inventory", KEY_C: "character", KEY_Z: "stats", KEY_K: "skills", KEY_J: "journal", KEY_L: "appearance",
	KEY_P: "party", KEY_O: "friends",
}
## Mirage v0.9 hotkeys, in hotbar slot order: items on 1-8, spells on Q E R F (Ctrl adds four more).
const ITEM_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8]
## Spell keys per Settings "hotkey_layout".
const SPELL_KEYS: Array = [[KEY_Q, KEY_E, KEY_R, KEY_F], [KEY_F1, KEY_F2, KEY_F3, KEY_F4]]
const SIDE_GAP := 8.0
## Mirage v0.9 opens the main desktop windows at the top edge beside the portrait HUD.
const TOP_ROW_Y := 4.0

var state := PlayerState.new()
var hotbar: Hotbar
var _windows: Dictionary[String, MenuPage] = {}
var _dialogue := DialogueWindow.new()
var _shop: ShopWindow
var _bank: BankWindow
var _loot := LootWindow.new()
var _trade: TradeWindow
var _request := RequestWindow.new()
var _stack := StackWindow.new()
## Set while the server, not the player, closes an NPC pane, so no close_npc goes back.
var _quiet := false
var _handlers: Dictionary[StringName, Callable] = {}


func is_open(window_id: String) -> bool:
	return _windows.has(window_id) and _windows[window_id].visible


func _init() -> void:
	name = "Windows"
	theme = MirageSkin.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hotbar = Hotbar.new(state)
	add_child(hotbar)
	_shop = ShopWindow.new(state, _stack)
	_bank = BankWindow.new(state, _stack)
	_trade = TradeWindow.new(state)
	_windows = {
		"inventory": InventoryWindow.new(state, _stack),
		"character": CharacterWindow.new(state),
		"stats": StatsWindow.new(state),
		"skills": SkillsWindow.new(state),
		"journal": JournalWindow.new(state),
		"appearance": AppearanceWindow.new(state),
		"settings": SettingsWindow.new(),
		"target": TargetWindow.new(state),
		"party": PartyWindow.new(state),
		"friends": FriendsWindow.new(state),
		"shop": _shop,
		"bank": _bank,
		"loot": _loot,
		"trade": _trade,
		"request": _request,
		# Last, so the Stack Selector opens above the window that asked.
		"stack": _stack,
	}
	for window: MenuPage in _windows.values():
		add_child(window)
	for asking: String in ["target", "party", "friends"]:
		_windows[asking].connect(&"chat_wanted", func(text: String) -> void: chat_wanted.emit(text))
	_windows.settings.logout.connect(func() -> void: logout_requested.emit())
	_windows.inventory.visibility_changed.connect(func() -> void: inventory_toggled.emit(_windows.inventory.visible))
	# Mirage keeps its windows in a row along the right: Inventory at the edge, Equipment, then Stats.
	var row: Array[String] = ["inventory", "character", "stats"]
	for i in row.size():
		_windows[row[i]].home = _home_in_row.bind(row, i)
	add_child(_dialogue)
	_dialogue.closed.connect(_on_npc_pane_closed)
	_shop.closed.connect(_on_npc_pane_closed)
	_bank.closed.connect(_on_npc_pane_closed)
	_handlers = {
		&"sheet": func(id: int, sheet: Dictionary) -> void:
			if id == Net.my_id():
				state.set_part(&"sheet", sheet),
		&"inventory": func(list: Array) -> void: state.set_part(&"inventory", list),
		&"equipment": func(worn: Dictionary) -> void: state.set_part(&"equipment", worn),
		&"bank": func(list: Array) -> void: state.set_part(&"bank", list),
		&"skills": state.set_skills,
		&"quests": func(list: Array) -> void: state.set_part(&"quests", list),
		&"party": func(party: Dictionary) -> void: state.set_part(&"party", party),
		&"party_invites": func(invites: Array) -> void: state.set_part(&"party_invites", invites),
		&"friends": state.set_friends,
		&"trade": _on_trade,
		&"invite": _request.show_request,
		&"guild": func(guild: Dictionary) -> void: state.set_part(&"guild", guild),
		&"dialogue": _on_dialogue,
		&"dialogue_close": func() -> void: _close_quiet(_dialogue),
		&"shop": _on_shop,
		&"bank_open": _on_bank_open,
		&"loot": _loot.show_loot,
		&"loot_close": func() -> void: _loot.close(),
		&"coin": func() -> void: Audio.play("coin"),
	}


func handle_event(event_name: StringName, args: Array) -> void:
	var handler: Callable = _handlers.get(event_name, Callable())
	if handler.is_valid():
		handler.callv(args)


## Returns true when the key belonged to the windows or the hotkeys.
func handle_key(event: InputEvent) -> bool:
	if event.is_action_pressed(&"back"):
		return _close_top()
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return false
	if TOGGLE_KEYS.has(key.physical_keycode):
		toggle(TOGGLE_KEYS[key.physical_keycode])
		return true
	var slot := hotkey_slot(key)
	if slot < 0:
		return false
	var spells := _windows.skills as SkillsWindow
	if spells.visible and not spells.selected.is_empty():
		spells.bind_selected(slot)
	else:
		hotbar.use(slot)
	return true


## The hotbar slot a key press stands for, or -1.
static func hotkey_slot(key: InputEventKey) -> int:
	var item := ITEM_KEYS.find(key.physical_keycode)
	if item >= 0 and not key.ctrl_pressed:
		return item
	var keys: Array = SPELL_KEYS[Settings.choice("hotkey_layout")]
	var spell := keys.find(key.physical_keycode)
	if spell < 0:
		return -1
	return Constants.HOTBAR_ITEM_SLOTS + spell + (keys.size() if key.ctrl_pressed else 0)


## Mirage: clicking your current target again opens the Target window.
func show_target(actor: Actor) -> void:
	(_windows.target as TargetWindow).show_actor(actor)


func toggle(window_id: String) -> void:
	var window := _windows[window_id]
	if not window.visible and window.has_method("refresh"):
		window.call("refresh")
	window.toggle()


## Any step ends the conversation on the server (Sim.try_step), so the NPC panes and the loot go too.
func close_npc_windows() -> void:
	for pane: Control in [_dialogue, _shop, _bank]:
		_close_quiet(pane)
	_loot.close()
	_stack.close()
	_set_service("", 0)


func _close_top() -> bool:
	if _dialogue.visible:
		_dialogue.close()
		return true
	for i in range(get_child_count() - 1, -1, -1):
		var window := get_child(i) as MenuPage
		if window != null and window.visible:
			window.close()
			return true
	return false


func _close_quiet(pane: Control) -> void:
	_quiet = true
	pane.call("close")
	_quiet = false


func _on_npc_pane_closed() -> void:
	if _quiet or _dialogue.visible or _shop.visible or _bank.visible or state.service_npc == 0:
		return
	_set_service("", 0)
	Net.send_action(&"close_npc")


func _set_service(service: String, npc: int) -> void:
	state.service = service
	state.service_npc = npc
	(_windows.inventory as InventoryWindow).refresh()


func _on_dialogue(npc: int, npc_name: String, pages: Array, choices: Array) -> void:
	_close_quiet(_shop)
	_close_quiet(_bank)
	_set_service("", npc)
	_dialogue.show_dialogue(npc, npc_name, pages, choices)


func _on_shop(npc: int, npc_name: String, stock: Array, repairs: bool, repair_cost: int) -> void:
	_close_quiet(_dialogue)
	_set_service("shop", npc)
	_shop.show_shop(npc, npc_name, stock, repairs, repair_cost)
	if not _shop.visible:
		_shop.open()
	_beside_inventory(_shop)


## Offers are made from the backpack, so it opens beside the Trade window; a request still on screen goes.
func _on_trade(trade: Dictionary) -> void:
	var starting := state.trade.is_empty() and not trade.is_empty()
	state.set_part(&"trade", trade)
	if starting:
		_request.close()
		_beside_inventory(_trade)


func _on_bank_open(npc: int) -> void:
	_close_quiet(_dialogue)
	_set_service("bank", npc)
	_bank.refresh()
	_bank.open()
	_beside_inventory(_bank)


## Right-aligned from the screen edge, each window left of the one before it in `row`.
func _home_in_row(row: Array[String], index: int) -> Vector2:
	var right := get_viewport_rect().size.x - SIDE_GAP * 2.0
	for i in index:
		var before := _windows[row[i]]
		if before.size.x <= 0.0:
			before.reset_size()
		right -= before.size.x + SIDE_GAP
	return Vector2(right - _windows[row[index]].size.x, TOP_ROW_Y)


## Selling and depositing happen from the backpack, so it opens next to the shop or the bank.
func _beside_inventory(window: MenuPage) -> void:
	var inventory := _windows.inventory as InventoryWindow
	if not inventory.visible:
		inventory.refresh()
		inventory.open()
	var centre := get_viewport_rect().size.x * 0.5
	var total := window.size.x + SIDE_GAP + inventory.size.x
	window.place(Vector2(centre - total * 0.5, window.position.y))
	inventory.place(Vector2(centre - total * 0.5 + window.size.x + SIDE_GAP, inventory.position.y))
