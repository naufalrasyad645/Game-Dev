class_name ItemDesk
extends RefCounted
## Inventory, equipment, loot and ground items on the authority (Mirage Realms wiki: Vocations, Stats,
## items; design spec §7 for durability). Every action re-validates what the client asked for: slot indices,
## ownership, requirements, the weight cap and soulbound items.

## Wiki (Vocations): every vocation also starts with 5 Weak Potions and 5 Meat; all but the Meat is soulbound.
const STARTER_COMMON := [["weak_potion", 5], ["meat", 5]]
## The Mirage client's food noises (VerbaliseFoodEatenCommand); the server picks one per bite.
const FOOD_NOISES: Array[String] = [
	"*Chomp*", "*OmNom*", "Mmmm...", "Yum...", "*Gulp*", "*Crunch*", "*Schlurp*", "*Nom*", "*Smack*",
	"*Squeak*", "*Burp!*", "*Oof...*", "*Pfft*", "Hiccup!",
]
const TRADABLE_STARTER := ["meat"]
## Loot bag sprites, as the client's LootBagType: lootbag-normal, lootbag-equipment, lootbag-looted.
const BAG_NORMAL := "normal"
const BAG_EQUIPMENT := "equipment"
const BAG_LOOTED := "looted"

var _sim
## Items lying on the ground: uid -> {uid, cell, item, owner, owner_until, until}.
var ground: Dictionary[int, Dictionary] = {}
## Personal loot bags: uid -> {uid, cell, owner, items, type, until}.
var bags: Dictionary[int, Dictionary] = {}
var _next_uid := 1


func _init(sim: Node) -> void:
	_sim = sim


# --- character setup and persistence ---

func setup_new(e: SimEntity) -> void:
	var kit: Array = (e.vocation().get("starter", []) as Array) + STARTER_COMMON
	for entry: Array in kit:
		var item_id := str(entry[0])
		var instance := Items.make(item_id, int(entry[1]))
		instance.count = int(entry[1])
		if not TRADABLE_STARTER.has(item_id):
			instance.soulbound = true
		var slot := Items.slot_of(item_id)
		if not slot.is_empty() and not e.equipment.has(slot):
			e.equipment[slot] = instance
		else:
			e.inventory.add(instance)
	e.nourishment = Constants.NOURISH_MAX


func load_from(e: SimEntity, save: Dictionary) -> void:
	e.inventory.from_array(save.get("inventory", []))
	e.bank.from_array(save.get("bank", []))
	e.equipment.clear()
	var saved: Dictionary = save.get("equipment", {})
	for slot: String in saved:
		var instance: Variant = saved[slot]
		if Items.EQUIP_SLOTS.has(slot) and instance is Dictionary and Items.slot_of(str(instance.get("id", ""))) == slot:
			e.equipment[slot] = instance
	e.hits_taken = maxi(int(save.get("hits_taken", 0)), 0)


func save_into(e: SimEntity) -> Dictionary:
	return {
		"inventory": e.inventory.to_array(),
		"bank": e.bank.to_array(),
		"equipment": e.equipment.duplicate(true),
		"hits_taken": e.hits_taken,
	}


func send_inventory(e: SimEntity) -> void:
	_sim.emit_event(&"inventory", [e.inventory.to_array()], Sim.Scope.OWNER, e.id)


func send_equipment(e: SimEntity) -> void:
	_sim.emit_event(&"equipment", [e.equipment.duplicate(true)], Sim.Scope.OWNER, e.id)


func send_bank(e: SimEntity) -> void:
	_sim.emit_event(&"bank", [e.bank.to_array()], Sim.Scope.OWNER, e.id)


func inventory_changed(e: SimEntity) -> void:
	send_inventory(e)
	_sim.quests.on_inventory(e)
	_sim.send_sheet(e)


func _gear_changed(e: SimEntity) -> void:
	e.rebuild_gear()
	send_equipment(e)
	_sim.send_vitals(e)
	inventory_changed(e)


# --- giving and the weight cap (wiki: Cap 400 + 10 per level) ---

func fits_cap(e: SimEntity, instance: Dictionary) -> bool:
	return e.carried() + Items.weight(instance) <= float(e.derived.get("cap", Constants.CAP_BASE))


## Puts an instance in the backpack; whatever does not fit (slots or cap) lands at the player's feet.
func give(e: SimEntity, instance: Dictionary) -> void:
	var left := int(instance.count)
	if fits_cap(e, instance):
		left = e.inventory.add(instance)
	if left > 0:
		var rest := instance.duplicate(true)
		rest.count = left
		spawn_ground(e.cell, rest, e.id)
		_sim.system(e.id, "You can't carry that; %s fell to the ground." % Items.display_name(instance))
	inventory_changed(e)


# --- loot: personal bags (Mirage client: LootDropCommand, the Loot window) ---
# Every player who earned the kill rolls separately (party members always get a roll). Coins go
# straight to the purse; items go into a bag on the corpse that only that player sees. Money Find adds
# 3% per piece (wiki).

func drop_loot(mob: SimEntity, rollers: Array[SimEntity]) -> void:
	var def := Db.mob(mob.mob_id)
	for e in rollers:
		var money_range: Array = def.get("money", [0, 0])
		var coins: int = _sim.rng.randi_range(int(money_range[0]), int(money_range[1]))
		coins = roundi(coins * (1.0 + float(e.gear.get("money_find", 0.0))))
		if coins > 0:
			e.money += coins
			_sim.system(e.id, "+%s" % Rules.money_text(coins))
			_sim.emit_event(&"coin", [], Sim.Scope.OWNER, e.id)
			_sim.send_sheet(e)
		var items: Array = []
		for row: Array in def.get("loot", []):
			if _sim.rng.randf() < float(row[1]):
				var count: int = _sim.rng.randi_range(int(row[2]), int(row[3]))
				var drop := Items.roll(str(row[0]), count, _sim.rng)
				drop.count = count if Items.is_stackable(str(row[0])) else 1
				items.append(drop)
		if not items.is_empty():
			spawn_bag(e, mob.cell, items)


func spawn_bag(e: SimEntity, cell: Vector2i, items: Array) -> int:
	var uid := _next_uid
	_next_uid += 1
	var gear := items.any(func(i: Dictionary) -> bool: return Items.is_equipment(str(i.id)))
	bags[uid] = {
		"uid": uid, "cell": cell, "owner": e.id, "items": items, "type": BAG_EQUIPMENT if gear else BAG_NORMAL,
		"until": _sim.tick + Constants.ticks(Constants.LOOT_BAG_S),
	}
	_sim.emit_event(&"bag_add", [_bag_entry(bags[uid])], Sim.Scope.OWNER, e.id)
	return uid


func _bag_entry(bag: Dictionary) -> Array:
	return [bag.uid, bag.cell, bag.type]


func _remove_bag(uid: int) -> void:
	var bag: Dictionary = bags.get(uid, {})
	if bag.is_empty():
		return
	bags.erase(uid)
	_sim.emit_event(&"bag_remove", [uid], Sim.Scope.OWNER, int(bag.owner))


## The owner's bags on their current map, sent on join and after every map change.
func send_bag_list(e: SimEntity) -> void:
	var map_id := Grid.map_id_at(e.cell)
	var entries: Array = []
	for bag: Dictionary in bags.values():
		if int(bag.owner) == e.id and Grid.map_id_at(bag.cell) == map_id:
			entries.append(_bag_entry(bag))
	_sim.emit_event(&"bag_list", [entries], Sim.Scope.OWNER, e.id)


func _reachable_bag(e: SimEntity, uid: int) -> Dictionary:
	var bag: Dictionary = bags.get(uid, {})
	if bag.is_empty() or int(bag.owner) != e.id or not e.is_alive() or Grid.chebyshev(e.cell, bag.cell) > 1:
		return {}
	return bag


## Opens the Loot window: the bag's items with the player's carried weight and cap.
func open_bag(e: SimEntity, uid: int) -> void:
	var bag := _reachable_bag(e, uid)
	if bag.is_empty():
		return
	_sim.emit_event(&"loot", [uid, (bag.items as Array).duplicate(true), snappedf(e.carried(), 0.1), int(e.derived.cap)],
			Sim.Scope.OWNER, e.id)


## Take Selected: moves the chosen items into the backpack, all or nothing on weight and space, as the
## client's "These items are too heavy!" warns. An emptied bag shows as looted, then fades.
func take_loot(e: SimEntity, uid: int, picks: Array) -> void:
	var bag := _reachable_bag(e, uid)
	var items: Array = bag.get("items", [])
	var chosen: Array[int] = []
	for pick: Variant in picks:
		if pick is int and int(pick) >= 0 and int(pick) < items.size() and not chosen.has(int(pick)):
			chosen.append(int(pick))
	if bag.is_empty() or chosen.is_empty():
		return
	var weight := 0.0
	var trial := e.inventory.copy()
	for index in chosen:
		weight += Items.weight(items[index])
		if trial.add((items[index] as Dictionary).duplicate(true)) > 0:
			_sim.system(e.id, "Your bags are full.")
			return
	if e.carried() + weight > float(e.derived.cap):
		_sim.system(e.id, "These items are too heavy!")
		return
	chosen.sort()
	chosen.reverse()
	for index in chosen:
		e.inventory.add(items[index])
		_sim.system(e.id, "Looted %s." % Items.display_name(items[index]))
		items.remove_at(index)
	inventory_changed(e)
	if items.is_empty():
		bag.type = BAG_LOOTED
		bag.until = mini(int(bag.until), _sim.tick + Constants.ticks(Constants.LOOTED_BAG_S))
		_sim.emit_event(&"bag_add", [_bag_entry(bag)], Sim.Scope.OWNER, e.id)
		_sim.emit_event(&"loot_close", [], Sim.Scope.OWNER, e.id)
	else:
		open_bag(e, uid)


## Lays an instance on the nearest walkable cell around `cell` without one already.
func spawn_ground(cell: Vector2i, instance: Dictionary, owner_id: int) -> int:
	var spot := _free_ground_cell(cell)
	var uid := _next_uid
	_next_uid += 1
	ground[uid] = {
		"uid": uid, "cell": spot, "item": instance, "owner": owner_id,
		"owner_until": _sim.tick + Constants.ticks(Constants.LOOT_OWNER_S),
		"until": _sim.tick + Constants.ticks(Constants.ITEM_DESPAWN_S),
	}
	_sim.emit_event(&"ground_add", [_ground_entry(ground[uid])], Sim.Scope.LIST, 0, _sim.players_on_map(Grid.map_id_at(spot)))
	return uid


func _free_ground_cell(cell: Vector2i) -> Vector2i:
	var taken := {}
	for item: Dictionary in ground.values():
		taken[item.cell] = true
	for radius in 3:
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var candidate := cell + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == radius and Grid.is_walkable(candidate) and not taken.has(candidate):
					return candidate
	return cell


func _ground_entry(item: Dictionary) -> Array:
	var instance: Dictionary = item.item
	return [item.uid, item.cell, instance.id, Items.name_color(instance).to_html(), int(instance.get("count", 1))]


func remove_ground(uid: int) -> void:
	var item: Dictionary = ground.get(uid, {})
	if item.is_empty():
		return
	ground.erase(uid)
	_sim.emit_event(&"ground_remove", [uid], Sim.Scope.LIST, 0, _sim.players_on_map(Grid.map_id_at(item.cell)))


## Everything lying on the player's current map, sent on join and after every map change.
func send_ground_list(e: SimEntity) -> void:
	var map_id := Grid.map_id_at(e.cell)
	var entries: Array = []
	for item: Dictionary in ground.values():
		if Grid.map_id_at(item.cell) == map_id:
			entries.append(_ground_entry(item))
	_sim.emit_event(&"ground_list", [entries], Sim.Scope.OWNER, e.id)


func update() -> void:
	for uid: int in ground.keys():
		if _sim.tick >= int(ground[uid].until):
			remove_ground(uid)
	for uid: int in bags.keys():
		if _sim.tick >= int(bags[uid].until):
			_remove_bag(uid)


# --- player actions ---

## Picks up what lies on the player's tile, else on any of the 8 tiles around them.
func pickup(e: SimEntity) -> void:
	if not e.is_alive():
		return
	var best := -1
	var best_distance := 2
	for uid: int in ground.keys():
		var distance := Grid.chebyshev(e.cell, ground[uid].cell)
		if distance < best_distance:
			best = uid
			best_distance = distance
	if best < 0:
		return
	var item: Dictionary = ground[best]
	if int(item.owner) != 0 and int(item.owner) != e.id and _sim.tick < int(item.owner_until):
		_sim.system(e.id, "That belongs to someone else for now.")
		return
	_take_ground(e, best)


func _take_ground(e: SimEntity, uid: int) -> void:
	var instance: Dictionary = ground[uid].item
	if instance.id == "copper":
		e.money += int(instance.count)
		_sim.system(e.id, "+%s" % Rules.money_text(int(instance.count)))
		_sim.emit_event(&"coin", [], Sim.Scope.OWNER, e.id)
		remove_ground(uid)
		_sim.send_sheet(e)
		return
	if not fits_cap(e, instance):
		_sim.system(e.id, "That is too heavy to carry (%s / %d cap)." % [str(snappedf(e.carried(), 0.1)), int(e.derived.cap)])
		return
	var left := e.inventory.add(instance)
	if left == int(instance.count):
		_sim.system(e.id, "Your bags are full.")
		return
	_sim.system(e.id, "Picked up %s." % Items.display_name(instance))
	if left > 0:
		instance.count = left
		_sim.emit_event(&"ground_add", [_ground_entry(ground[uid])], Sim.Scope.LIST, 0, _sim.players_on_map(Grid.map_id_at(e.cell)))
	else:
		remove_ground(uid)
	inventory_changed(e)


func use(e: SimEntity, index: int) -> void:
	var instance: Variant = e.inventory.at(index)
	if not e.is_alive() or not instance is Dictionary:
		return
	match Items.category(instance.id):
		"rune":
			_sim.spells.use_rune(e, index)
		"consumable":
			_drink_potion(e, index, instance)
		"food", "drink":
			_eat(e, index, instance)
		_:
			if Items.is_equipment(instance.id):
				equip(e, index)
			else:
				_sim.system(e.id, "You can't use that.")


## Potions restore their wiki amounts, raised by Potion Bonus modifiers (+2% each).
func _drink_potion(e: SimEntity, index: int, instance: Dictionary) -> void:
	var use_data: Dictionary = Items.template(instance.id).get("use", {})
	var bonus := 1.0 + float(e.gear.get("potion_bonus", 0.0))
	var healed := mini(roundi(int(use_data.get("heal", 0)) * bonus), e.max_hp() - e.hp)
	var mana := mini(roundi(int(use_data.get("mana", 0)) * bonus), e.max_mp() - e.mp)
	if healed <= 0 and mana <= 0:
		_sim.system(e.id, "You are already at full strength.")
		return
	e.inventory.take_at(index, 1)
	e.hp += healed
	e.mp += mana
	if healed > 0:
		_sim.emit_event(&"healed", [e.id, healed], Sim.Scope.VISIBLE, e.id)
	_sim.emit_event(&"verbalise", [e.id, "Aah...", "food"], Sim.Scope.VISIBLE, e.id)
	_sim.send_vitals(e)
	inventory_changed(e)


## Food adds nourishment, up to 60; health and mana only regenerate while it is above 0 (wiki).
func _eat(e: SimEntity, index: int, instance: Dictionary) -> void:
	var nourish := int(Items.template(instance.id).get("use", {}).get("nourish", 0))
	if e.nourishment + nourish > Constants.NOURISH_MAX:
		_sim.system(e.id, "You are full.")
		return
	e.inventory.take_at(index, 1)
	e.nourishment += nourish
	# Mirage VerbaliseFoodEatenCommand: one of the client's food noises floats over the eater (orange, 3 s).
	var noise: String = FOOD_NOISES[_sim.rng.randi() % FOOD_NOISES.size()]
	_sim.emit_event(&"verbalise", [e.id, noise, "food"], Sim.Scope.VISIBLE, e.id)
	inventory_changed(e)


## Equips from a backpack slot; whatever was in that equipment slot goes back into the same backpack slot.
func equip(e: SimEntity, index: int) -> void:
	var instance: Variant = e.inventory.at(index)
	if not instance is Dictionary or not Items.is_equipment(instance.id):
		return
	var check := Items.requirements(instance, e.level, e.skill_levels())
	if not check[0]:
		_sim.system(e.id, check[1])
		return
	var slot := Items.slot_of(instance.id)
	if slot == "off_hand" and Items.template(str(e.equipment.get("main_hand", {}).get("id", ""))).get("two_handed", false):
		_sim.system(e.id, "Your axe needs both hands.")
		return
	var previous: Variant = e.equipment.get(slot)
	var frees_off_hand: bool = slot == "main_hand" and Items.template(instance.id).get("two_handed", false) \
			and e.equipment.has("off_hand")
	if frees_off_hand:
		# The off hand has to fit in the bags once the weapons have swapped, or nothing changes.
		var trial := e.inventory.copy()
		trial.slots[index] = previous
		if not trial.can_fit(e.equipment.off_hand):
			_sim.system(e.id, "No room in your bags.")
			return
	if previous is Dictionary and Items.category(instance.id) == "ammunition" and previous.id == instance.id:
		# Same arrows: top up the quiver instead of swapping stacks.
		var moved := mini(Items.max_stack(instance.id) - int(previous.count), int(instance.count))
		previous.count = int(previous.count) + moved
		e.inventory.take_at(index, moved)
	else:
		e.inventory.slots[index] = previous
		e.equipment[slot] = instance
	if frees_off_hand:
		unequip(e, "off_hand")
	_gear_changed(e)


func unequip(e: SimEntity, slot: String) -> void:
	if not e.equipment.has(slot):
		return
	# Checked before adding: a stack that only partly fits would otherwise end up in both places.
	if not e.inventory.can_fit(e.equipment[slot]):
		_sim.system(e.id, "No room in your bags.")
		return
	e.inventory.add(e.equipment[slot])
	e.equipment.erase(slot)
	_gear_changed(e)


## `amount` -1 is the whole stack; Sim has already refused anything below 1.
func drop(e: SimEntity, index: int, amount: int = -1) -> void:
	var instance: Variant = e.inventory.at(index)
	if not instance is Dictionary:
		return
	if instance.get("soulbound", false) or Items.category(instance.id) == "quest":
		_sim.system(e.id, "That is bound to you.")
		return
	spawn_ground(e.cell, e.inventory.take_at(index, amount), 0)
	inventory_changed(e)


func split(e: SimEntity, index: int, amount: int = -1) -> void:
	if e.inventory.split(index, amount):
		send_inventory(e)


func move(e: SimEntity, from: int, to: int, amount: int = -1) -> void:
	if e.inventory.move(from, to, amount):
		send_inventory(e)


# --- arrows (wiki: bows need ammunition in the off hand; Volley spends 3, Scatter Shot 1 per target) ---

func ammo_count(e: SimEntity) -> int:
	var ammo: Dictionary = e.equipment.get("off_hand", {})
	return int(ammo.get("count", 0)) if Items.category(str(ammo.get("id", ""))) == "ammunition" else 0


func spend_ammo(e: SimEntity, amount: int) -> bool:
	if ammo_count(e) < amount:
		return false
	var ammo: Dictionary = e.equipment.off_hand
	ammo.count = int(ammo.count) - amount
	if int(ammo.count) <= 0:
		e.equipment.erase("off_hand")
		_sim.system(e.id, "You are out of arrows.")
		_gear_changed(e)
	else:
		send_equipment(e)
	return true


# --- durability (spec §7.5; the wiki has none) ---

func wear_on_hit(e: SimEntity) -> void:
	e.hits_taken += 1
	if e.hits_taken % Constants.DURABILITY_PER_HITS == 0:
		_wear(e)


func wear_on_death(e: SimEntity) -> void:
	_wear(e)


func _wear(e: SimEntity) -> void:
	var broke := false
	for slot: String in e.equipment:
		var instance: Dictionary = e.equipment[slot]
		if int(Items.template(instance.id).get("durability", 0)) <= 0 or int(instance.dur) <= 0:
			continue
		instance.dur = int(instance.dur) - 1
		if int(instance.dur) == 0:
			broke = true
			_sim.system(e.id, "%s is broken and no longer helps you. Fitch can repair it." % Items.display_name(instance))
	if broke:
		e.rebuild_gear()
		_sim.send_sheet(e)
	send_equipment(e)


## missing_durability * item_level * 2 copper for every damaged item, worn or carried (spec §7.5).
func repair_cost(e: SimEntity) -> int:
	var total := 0
	for instance: Dictionary in _repairable(e):
		var tpl := Items.template(instance.id)
		total += Rules.repair_cost(int(tpl.durability) - int(instance.dur), Items.item_level(instance.id))
	return total


func repair_all(e: SimEntity) -> void:
	var cost := repair_cost(e)
	if cost <= 0:
		_sim.system(e.id, "Nothing needs repairing.")
		return
	if e.money < cost:
		_sim.system(e.id, "Repairs cost %s." % Rules.money_text(cost))
		return
	e.money -= cost
	for instance: Dictionary in _repairable(e):
		instance.dur = int(Items.template(instance.id).durability)
	_sim.system(e.id, "Everything repaired for %s." % Rules.money_text(cost))
	_sim.emit_event(&"coin", [], Sim.Scope.OWNER, e.id)
	_gear_changed(e)


func _repairable(e: SimEntity) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var all: Array = e.equipment.values() + e.inventory.slots
	for instance: Variant in all:
		if instance is Dictionary:
			var max_dur := int(Items.template(instance.id).get("durability", 0))
			if max_dur > 0 and int(instance.get("dur", max_dur)) < max_dur:
				list.append(instance)
	return list
