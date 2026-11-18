class_name ShopWindow
extends MenuPage
## NPC shop (wiki stock and prices) as Mirage cards: icon, name and bundle size, price, stock left and a
## Buy button that asks how many bundles (arrows by the 100, food by 6) in the Stack Selector; Shift buys
## five at once. Backpack clicks sell while the shop is open (the inventory page sits beside it).

const SOLD_OUT_ALPHA := 0.45
const SHIFT_BUNDLES := 5
const LIST_SIZE := Vector2(360, 360)

var npc := 0
var _state: PlayerState
var _stack: StackWindow
var _money := MenuPage.label("", MirageSkin.GOLD)
var _list := VBoxContainer.new()
var _repair := MenuPage.label("", MirageSkin.LIGHT_GRAY)


func _init(state: PlayerState, stack: StackWindow) -> void:
	super("shop", "Shop", "", "shop", 380.0)
	_state = state
	_stack = stack
	_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_money)
	_list.add_theme_constant_override("separation", 6)
	MenuPage.scroll_box(content, LIST_SIZE).add_child(_list)
	content.add_child(_repair)
	state.changed.connect(func(part: StringName) -> void:
		if part == &"sheet" and visible:
			_money.text = Rules.money_text(_state.money()))


## `stock`: [[item_id, left, price, bundle], ...] as NpcDesk.open_shop sends it.
func show_shop(npc_entity: int, npc_name: String, stock: Array, repairs: bool, repair_cost: int) -> void:
	npc = npc_entity
	set_title(npc_name)
	_money.text = Rules.money_text(_state.money())
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for row: Array in stock:
		_list.add_child(_card(str(row[0]), int(row[1]), int(row[2]), int(row[3])))
	_repair.visible = repairs
	_repair.text = "Repairs: %s (choose Repair when talking)" % (Rules.money_text(repair_cost) if repair_cost > 0 else "nothing worn")


func _card(item_id: String, left: int, price: int, bundle: int) -> PanelContainer:
	var card := PanelContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var slot := ItemSlot.new("shop", item_id)
	slot.show_item(Items.make(item_id, bundle))
	slot.focus_mode = Control.FOCUS_NONE
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slot)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_text := Items.display_name(Items.make(item_id))
	text.add_child(MenuPage.label(name_text + (" x%d" % bundle if bundle > 1 else ""), MirageSkin.YELLOW))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.add_child(MenuPage.label(Rules.money_text(price), MirageSkin.GOLD))
	line.add_child(MenuPage.label("%d in stock" % left, MirageSkin.LIGHT_GRAY))
	text.add_child(line)
	row.add_child(text)
	var buy := MenuPage.button("Buy", func() -> void:
		if Input.is_key_pressed(KEY_SHIFT):
			Net.send_action(&"buy", [item_id, SHIFT_BUNDLES])
		elif left <= 1:
			Net.send_action(&"buy", [item_id, 1])
		else:
			_stack.ask("Buy", "Select amount to buy", "Buy", Items.make(item_id, bundle), left,
					func(n: int) -> void: Net.send_action(&"buy", [item_id, n]),
					func(n: int) -> String: return "%d for %s" % [n * bundle, Rules.money_text(price * n)]))
	buy.disabled = left <= 0
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(buy)
	if left <= 0:
		card.modulate.a = SOLD_OUT_ALPHA
	return card
