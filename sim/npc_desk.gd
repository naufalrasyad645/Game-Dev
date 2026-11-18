class_name NpcDesk
extends RefCounted
## Non-player characters (design spec §9): shop, quest giver, healer, banker, signpost, decorative.
## Emberton's shopkeepers, stock and prices come from the Mirage Realms wiki; arrows sell by the 100 and
## food 6 at a time, as Marc and Cyntia do there.
## Dialogue is a page list with optional choices; a page can carry a condition (quest state, level, item
## held), so one NPC serves every stage of a quest. Choices travel as indices and are re-checked here.

## How close a player must stand to talk to or trade with an NPC.
const TALK_TILES := 2
const WANDER_TILES := 3

var _sim
## npc_id -> {stock: [[item_id, count, max]], restock_ticks, restock_at, repair}
var _shops: Dictionary[String, Dictionary] = {}
var _next_id: int
## The NPCs that stroll ("wander" in npcs.json), so the tick does not walk every entity to find them.
var _wanderers: Array[SimEntity] = []


func _init(sim: Node) -> void:
	_sim = sim
	_next_id = Sim.NPC_ID_BASE


func spawn_all() -> void:
	for npc_id: String in Db.npcs():
		var def := Db.npc(npc_id)
		var e := SimEntity.new()
		e.id = _next_id
		_next_id -= 1
		e.kind = SimEntity.Kind.NPC
		e.npc_id = npc_id
		e.npc_type = str(def.get("type", "decorative"))
		e.display_name = str(def.get("name", npc_id))
		e.sprite = str(def.get("sprite", ""))
		e.cell = Grid.find_free_cell(Db.cell(def.get("cell")))
		e.home = e.cell
		e.facing = Db.cell(def.get("facing", [0, 1]))
		e.recompute()
		e.hp = e.max_hp()
		e.brain_until = _sim.tick
		_sim.add_entity(e)
		if def.get("wander", false):
			_wanderers.append(e)
		if def.has("shop"):
			var stock: Array = []
			for row: Array in def.shop.get("stock", []):
				stock.append([str(row[0]), int(row[1]), int(row[1])])
			_shops[npc_id] = {
				"stock": stock, "restock_ticks": Constants.ticks(float(def.shop.get("restock_sec", 0))),
				"restock_at": 0, "repair": bool(def.shop.get("repair", false)),
			}


func update() -> void:
	for e in _wanderers:
		if _sim.tick >= e.brain_until:
			_wander(e)
	for npc_id: String in _shops:
		var shop := _shops[npc_id]
		if int(shop.restock_ticks) > 0 and _sim.tick >= int(shop.restock_at):
			shop.restock_at = _sim.tick + int(shop.restock_ticks)
			for row: Array in shop.stock:
				row[1] = row[2]


## Decorative wander: one step toward a random nearby tile every 2–6 s (§9).
func _wander(e: SimEntity) -> void:
	e.brain_until = _sim.tick + Constants.ticks(_sim.rng.randf_range(Constants.IDLE_MIN_S, Constants.IDLE_MAX_S))
	var dirs: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	var dir := dirs[_sim.rng.randi() % dirs.size()]
	if Grid.chebyshev(e.cell + dir, e.home) <= WANDER_TILES and Grid.warp_at(e.cell + dir).is_empty():
		_sim.step_entity(e, dir, false)


func _near(e: SimEntity, npc: SimEntity) -> bool:
	return npc != null and npc.is_npc() and e.is_alive() and Grid.chebyshev(e.cell, npc.cell) <= TALK_TILES


func npc_talking_to(e: SimEntity) -> SimEntity:
	var npc: SimEntity = _sim.entities.get(e.talking_to)
	return npc if _near(e, npc) else null


# --- dialogue ---

func talk(e: SimEntity, npc_entity_id: int) -> void:
	var npc: SimEntity = _sim.entities.get(npc_entity_id)
	if not _near(e, npc):
		return
	if npc.npc_type.begins_with("db_"):
		e.talking_to = npc.id
		_sim.refresh_emote(e)
		_sim.data.talk(e, npc)
		return
	if npc.npc_type == "decorative":
		_sim.system(e.id, "%s ignores you." % npc.display_name)
		return
	e.talking_to = npc.id
	_sim.refresh_emote(e)
	npc.facing = MobBrain.dir_toward(npc.cell, e.cell)
	_sim.emit_event(&"faced", [npc.id, npc.facing], Sim.Scope.VISIBLE, npc.id)
	_send_node(e, npc, _pick_node(e, npc))


## Dialog dari desk lain (Data Realm) lewat jalur yang sama.
func show_node(e: SimEntity, npc: SimEntity, node: Dictionary) -> void:
	_send_node(e, npc, node)


## Shows one dialogue node (pages and choices) and remembers what each choice does.
func _send_node(e: SimEntity, npc: SimEntity, node: Dictionary) -> void:
	var choices: Array = []
	var actions: Array[String] = []
	for choice: Dictionary in node.get("choices", []):
		choices.append(str(choice.text))
		actions.append(str(choice.get("do", "close")))
	if choices.is_empty():
		choices.append("Goodbye")
		actions.append("close")
	e.dialogue_actions = actions
	_sim.emit_event(&"dialogue", [npc.id, npc.display_name, node.get("pages", []), choices], Sim.Scope.OWNER, e.id)


func _pick_node(e: SimEntity, npc: SimEntity) -> Dictionary:
	var lesson_node: Dictionary = _sim.lessons.node_for(e, npc.npc_id)
	if not lesson_node.is_empty():
		return lesson_node
	var quest_nodes: Array[Dictionary] = _sim.quests.nodes_for(e, npc.npc_id)
	if not quest_nodes.is_empty():
		return quest_nodes[0]
	for node: Dictionary in Db.npc(npc.npc_id).get("dialogue", []):
		if _condition_met(e, node.get("if", {})):
			return node
	return {"pages": ["..."]}


func _condition_met(e: SimEntity, condition: Dictionary) -> bool:
	if condition.has("level_min") and e.level < int(condition.level_min):
		return false
	if condition.has("item") and e.inventory.count(str(condition.item)) <= 0:
		return false
	if condition.has("quest") and _sim.quests.state(e, str(condition.quest)) != str(condition.get("state", "")):
		return false
	return true


func choose(e: SimEntity, index: int) -> void:
	var npc := npc_talking_to(e)
	var actions := e.dialogue_actions.duplicate()
	if npc == null or index < 0 or index >= actions.size():
		return
	e.dialogue_actions.clear()
	var action := str(actions[index])
	var verb := action.get_slice(":", 0)
	var arg := action.get_slice(":", 1) if action.contains(":") else ""
	match verb:
		"db":
			var next: Dictionary = _sim.data.choose(e, npc, arg)
			if not next.is_empty():
				_send_node(e, npc, next)
				return
			if npc_talking_to(e) == null:
				return
		"accept":
			_sim.quests.accept(e, arg, npc.npc_id)
		"turnin":
			_sim.quests.turn_in(e, arg, npc.npc_id)
		"deliver":
			_sim.quests.deliver(e, arg, npc.npc_id)
		"lesson":
			var next: Dictionary = _sim.lessons.answer(e, npc.npc_id, arg, index)
			if not next.is_empty():
				_send_node(e, npc, next)
				return
		"shop":
			open_shop(e, npc)
			return
		"heal":
			_healer(e)
		"bind":
			# Mirage temples: "Yes Please" makes this temple the place the player respawns.
			var home := Grid.map_id_at(npc.home)
			if not home.is_empty() and home != e.home_temple:
				e.home_temple = home
				_sim.system(e.id, "You will now return to %s when you die." % Grid.map_by_id(home).get("name", home))
				_sim.save_player(e)
		"bank":
			_sim.items.send_bank(e)
			_sim.emit_event(&"bank_open", [npc.id], Sim.Scope.OWNER, e.id)
			return
		"repair":
			_sim.items.repair_all(e)
		"ferry":
			_sim.emit_event(&"dialogue_close", [], Sim.Scope.OWNER, e.id)
			_ferry(e, npc, arg)
			return
		"enchant":
			_enchant_menu(e, npc)
			return
		"enchant_item":
			_enchant(e, npc, int(arg))
	_sim.emit_event(&"dialogue_close", [], Sim.Scope.OWNER, e.id)


# --- services ---

## §9: full restore for coin, free below level 5.
func _healer(e: SimEntity) -> void:
	var cost := Rules.healer_cost(e.level)
	if e.money < cost:
		_sim.system(e.id, "Healing costs %s." % Rules.money_text(cost))
		return
	e.money -= cost
	var healed := e.max_hp() - e.hp
	e.hp = e.max_hp()
	e.mp = e.max_mp()
	if healed > 0:
		_sim.emit_event(&"healed", [e.id, healed], Sim.Scope.VISIBLE, e.id)
	_sim.system(e.id, "You feel restored." if cost == 0 else "You feel restored (-%s)." % Rules.money_text(cost))
	_sim.send_vitals(e)
	_sim.send_sheet(e)


## Wiki Category:Ferrys: a ferryman sails to another dock for a fare, once the route's level is reached.
func _ferry(e: SimEntity, npc: SimEntity, destination: String) -> void:
	var route: Dictionary = Db.npc(npc.npc_id).get("ferry", {}).get(destination, {})
	if route.is_empty():
		return
	if _sim.pvp.is_locked(e):
		_sim.system(e.id, "You cannot travel while PVP combat locked!")
		return
	# Mirage client string: you_need_level_n_to_travel_there.
	if e.level < int(route.get("level", 0)):
		_sim.system(e.id, "You need level %d to travel there :(" % int(route.level))
		return
	# A route's fare is copper, or `cost` of an item when it names one (wiki: Karon takes Chaos Fragments).
	var cost := int(route.cost)
	var fare_item := str(route.get("item", ""))
	var fare := Rules.money_text(cost)
	if not fare_item.is_empty():
		fare = "%d %s" % [cost, Items.display_name(Items.make(fare_item))]
	if (e.inventory.count(fare_item) if not fare_item.is_empty() else e.money) < cost:
		_sim.system(e.id, "The fare is %s." % fare)
		return
	if fare_item.is_empty():
		e.money -= cost
	else:
		e.inventory.remove(fare_item, cost)
		_sim.items.inventory_changed(e)
	var place := str(Grid.map_by_id(destination).get("name", destination))
	_sim.system(e.id, ("You sail to %s." % place) if cost == 0 else ("You sail to %s (-%s)." % [place, fare]))
	_sim.send_sheet(e)
	_sim.teleport(e, Db.cell(route.cell), Vector2i.DOWN)


## Wiki Category:Enchanters: each enchanter has one element and a gear level range, and takes one
## material per item type. The menu lists the carried items that qualify (Mirage client strings).
func _enchant_menu(e: SimEntity, npc: SimEntity) -> void:
	var data: Dictionary = Db.npc(npc.npc_id).get("enchant", {})
	var choices: Array = []
	for index in e.inventory.size():
		var instance: Variant = e.inventory.at(index)
		if instance is Dictionary and _enchantable(data, instance):
			var material: String = data.materials[str(Items.template(instance.id).slot)]
			choices.append({"text": "%s (costs %d %s)" % [Items.display_name(instance), Items.enchant_cost(instance.id),
					Items.display_name(Items.make(material))], "do": "enchant_item:%d" % index})
	var element := str(data.element).capitalize()
	var pages: Array = ["I can upgrade equipment between level %d and level %d with the following enchantments..." % [
			int(data.min_level), int(data.max_level)]]
	if choices.is_empty():
		pages.append("You are carrying no items that qualify for this enchant :(")
	else:
		pages.append("%s: a weapon takes on %s; armour gains %d%% %s resist." % [element, element,
				roundi(Constants.ENCHANT_RESIST * 100.0), element])
	choices.append({"text": "Goodbye"})
	_send_node(e, npc, {"pages": pages, "choices": choices})


func _enchantable(data: Dictionary, instance: Dictionary) -> bool:
	var tpl := Items.template(str(instance.id))
	var level := Items.item_level(str(instance.id))
	return (data.get("materials", {}) as Dictionary).has(str(tpl.get("slot", ""))) \
			and level >= int(data.min_level) and level <= int(data.max_level)


func _enchant(e: SimEntity, npc: SimEntity, index: int) -> void:
	var data: Dictionary = Db.npc(npc.npc_id).get("enchant", {})
	var instance: Variant = e.inventory.at(index)
	if not instance is Dictionary or not _enchantable(data, instance):
		return
	var item_name := Items.display_name(instance)
	if str(instance.get("enchant", "")) == str(data.element):
		_sim.system(e.id, "Your %s already has this enchant!" % item_name)
		return
	var material: String = data.materials[str(Items.template(instance.id).slot)]
	var cost := Items.enchant_cost(instance.id)
	if e.inventory.count(material) < cost:
		_sim.system(e.id, "You do not have enough %s to enchant your %s" % [Items.display_name(Items.make(material)), item_name])
		return
	e.inventory.remove(material, cost)
	instance.enchant = str(data.element)
	_sim.system(e.id, "%s enchants your %s with %s." % [npc.display_name, item_name, str(data.element).capitalize()])
	_sim.items.inventory_changed(e)


func open_shop(e: SimEntity, npc: SimEntity) -> void:
	var shop: Dictionary = _shops.get(npc.npc_id, {})
	if shop.is_empty():
		return
	var stock: Array = []
	for row: Array in shop.stock:
		stock.append([row[0], row[1], Items.price(row[0]), Items.bundle(row[0])])
	_sim.emit_event(&"shop", [npc.id, npc.display_name, stock, bool(shop.repair), _sim.items.repair_cost(e)], Sim.Scope.OWNER, e.id)


func _open_shop_of(e: SimEntity) -> Array:
	var npc := npc_talking_to(e)
	if npc == null or not _shops.has(npc.npc_id):
		return []
	return [npc, _shops[npc.npc_id]]


## Buys `bundles` of a stocked item at the wiki price; arrows come 100 to a bundle, food 6.
func buy(e: SimEntity, item_id: String, bundles: int) -> void:
	var open := _open_shop_of(e)
	if open.is_empty():
		return
	for row: Array in open[1].stock:
		if row[0] != item_id:
			continue
		bundles = clampi(bundles, 1, int(row[1]))
		var count := bundles * Items.bundle(item_id)
		var cost := Items.price(item_id) * bundles
		var goods := Items.make(item_id, count)
		goods.count = count
		if int(row[1]) <= 0:
			_sim.system(e.id, "Sold out.")
		elif e.money < cost:
			_sim.system(e.id, "That costs %s." % Rules.money_text(cost))
		elif not e.inventory.can_fit(goods) or not _sim.items.fits_cap(e, goods):
			_sim.system(e.id, "You can't carry that.")
		else:
			e.money -= cost
			row[1] = int(row[1]) - bundles
			_sim.items.give(e, goods)
			_sim.emit_event(&"coin", [], Sim.Scope.OWNER, e.id)
		open_shop(e, open[0])
		return


## Shops pay 30% of an item's value, rounded down, at least 1 copper (spec §8). Soulbound and quest
## items cannot be sold.
func sell(e: SimEntity, index: int, amount: int) -> void:
	var open := _open_shop_of(e)
	var instance: Variant = e.inventory.at(index)
	if open.is_empty() or not instance is Dictionary:
		return
	if instance.get("soulbound", false) or Items.price(instance.id) <= 0 or Items.category(instance.id) == "quest":
		_sim.system(e.id, "The trader won't buy that.")
		return
	var sold := e.inventory.take_at(index, clampi(amount, 1, int(instance.count)))
	var paid := Rules.shop_buy_price(Items.price(sold.id), int(sold.count), Items.bundle(sold.id))
	e.money += paid
	_sim.system(e.id, "Sold %s x%d for %s." % [Items.display_name(sold), int(sold.count), Rules.money_text(paid)])
	_sim.emit_event(&"coin", [], Sim.Scope.OWNER, e.id)
	_sim.items.inventory_changed(e)
	open_shop(e, open[0])


func _at_banker(e: SimEntity) -> bool:
	var npc := npc_talking_to(e)
	return npc != null and npc.npc_type == "banker"


## `amount` -1 moves the whole stack (deposit and withdraw alike).
func bank_deposit(e: SimEntity, index: int, amount: int = -1) -> void:
	var instance: Variant = e.inventory.at(index)
	if not _at_banker(e) or not instance is Dictionary:
		return
	var moved := e.inventory.take_at(index, amount)
	var left := e.bank.add(moved)
	if left > 0:
		moved.count = left
		e.inventory.add(moved)
		_sim.system(e.id, "Your vault is full.")
	_sim.items.send_bank(e)
	_sim.items.inventory_changed(e)


func bank_withdraw(e: SimEntity, index: int, amount: int = -1) -> void:
	var instance: Variant = e.bank.at(index)
	if not _at_banker(e) or not instance is Dictionary:
		return
	var portion: Dictionary = instance.duplicate(true)
	portion.count = int(instance.count) if amount < 0 else clampi(amount, 1, int(instance.count))
	if not e.inventory.can_fit(portion):
		_sim.system(e.id, "No room in your bags.")
		return
	if not _sim.items.fits_cap(e, portion):
		_sim.system(e.id, "That is too heavy to carry.")
		return
	e.inventory.add(e.bank.take_at(index, int(portion.count)))
	_sim.items.send_bank(e)
	_sim.items.inventory_changed(e)

