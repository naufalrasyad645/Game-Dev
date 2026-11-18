extends Node
## Soak test for the server rules: bots hammer Sim with random steps and every client action (valid,
## out of range and malformed) on the full world, while the world's invariants are audited.
## Run: godot --headless --path . res://tests/test_soak.tscn [-- ticks seed]   (exit code 0 = clean)
## A script error also fails the run: check the output for "SCRIPT ERROR".

const BOTS := 10
const TICKS := 6000
const AUDIT_EVERY := 50
const REJOIN_EVERY := 700
const PREFIX := "soak_save_"
## Jumlah bot; argumen ketiga untuk uji kapasitas.
var _bots := BOTS
## Where the bots start: Emberton (shops, bank, temple), a hunting field, Jericho (PvP).
const STARTS: Array[Vector2i] = [Vector2i(507, 262), Vector2i(499, 355), Vector2i(570, 352)]
const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const CLASSES: Array[String] = ["knight", "ranger", "mage", "shaman"]
## Arguments no honest client sends.
const GARBAGE: Array = [[], [null], ["x"], [-1], [999999], [1.5], [[1, 2]], [{"a": 1}], [1, 2, 3], ["a", "b"],
		[Vector2i(1, 0)], [-7, -7], [0, "x"], ["x", 0], [true], [0, 0], [0, -1], [0, 1.5], [0, 1, 2, 3]]
## Stock every bot gets and nothing in the game hands out: the totals may only ever go down.
const TRACKED_PER_BOT := 40

var _rng := RandomNumberGenerator.new()
var _heroes: Array[Dictionary] = []
var _items: Array = []
var _spells: Array = []
var _words: Array[String] = []
var _tracked: Array[String] = []
var _tracked_total: Dictionary[String, int] = {}
var _failures: Dictionary[String, int] = {}
## Event name -> how often the server sent it, to show what the run really exercised.
var _seen: Dictionary[StringName, int] = {}
var _guilds_before := ""
## NPCs that offer something (shop, bank, temple, ferry, enchanter, quests).
var _service_npcs: Array[SimEntity] = []
var _world: World


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var ticks := int(args[0]) if args.size() > 0 else TICKS
	_rng.seed = int(args[1]) if args.size() > 1 else 20261112
	_bots = int(args[2]) if args.size() > 2 else BOTS
	SaveStore.prefix = PREFIX
	if FileAccess.file_exists(SocialDesk.GUILD_PATH):
		_guilds_before = FileAccess.get_file_as_string(SocialDesk.GUILD_PATH)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SocialDesk.GUILD_PATH))
	_world = load("res://client/world.tscn").instantiate()
	add_child(_world)
	Occupancy.clear()
	Grid.load_from_layers(_world.layers())
	Sim.start(_rng.seed)
	Sim.event.connect(func(event_name: StringName, _args: Array, _scope: int, _subject: int, _to: Array) -> void:
		_seen[event_name] = int(_seen.get(event_name, 0)) + 1)
	_items = Db.items().keys()
	_spells = Db.skills().keys()
	for spell_id: String in _spells:
		_words.append(str(Db.skill(spell_id).incantation))
	_tracked = _unobtainable()
	for npc: SimEntity in Sim.entities.values():
		if npc.is_npc() and npc.npc_type != "decorative" and not npc.npc_type.begins_with("db_"):
			_service_npcs.append(npc)
	for i in _bots:
		_heroes.append({"id": "soak%d" % i, "name": "Bot %s" % _tag(i), "class": CLASSES[i % CLASSES.size()],
				"gender": "male" if i % 2 == 0 else "female", "member": -1})
		_remove_save(i)
		_join(i)
	for item_id in _tracked:
		_tracked_total[item_id] = _count_everywhere(item_id)
	print("soak: %d bots, %d ticks, seed %d, tracked items %s" % [_bots, ticks, _rng.seed, _tracked])
	var started := Time.get_ticks_msec()
	for tick in ticks:
		for i in _bots:
			_act(i)
		Sim.advance()
		if tick % AUDIT_EVERY == 0:
			_audit()
		if tick % REJOIN_EVERY == REJOIN_EVERY - 1:
			_rejoin(_rng.randi() % _bots)
	_audit()
	print("soak: %.1f ms/tick, %d entities, %d parties, %d trades open" % [
			float(Time.get_ticks_msec() - started) / ticks, Sim.entities.size(), Sim.social._parties.size(),
			Sim.social._trades.size()])
	var covered: Array[String] = []
	for event_name: StringName in [&"moved", &"hit", &"life", &"level_up", &"cast", &"dialogue", &"shop", &"bank_open",
			&"bag_add", &"loot", &"ground_add", &"party", &"party_invites", &"trade", &"invite", &"guild", &"teleported"]:
		covered.append("%s %d" % [event_name, int(_seen.get(event_name, 0))])
	print("soak: events ", ", ".join(covered))
	Sim.stop()
	for i in _bots:
		_remove_save(i)
	if FileAccess.file_exists(SocialDesk.GUILD_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SocialDesk.GUILD_PATH))
	if not _guilds_before.is_empty():
		FileAccess.open(SocialDesk.GUILD_PATH, FileAccess.WRITE).store_string(_guilds_before)
	for message: String in _failures:
		print("FAIL  %s  (x%d)" % [message, _failures[message]])
	print("RESULT: %s (%d kinds of failure)" % ["PASS" if _failures.is_empty() else "FAIL", _failures.size()])
	get_tree().quit(1 if not _failures.is_empty() else 0)


# --- bots ---

func _id(index: int) -> int:
	return index + 1


func _join(index: int) -> void:
	var e := Sim.join_player(_id(index), _heroes[index], STARTS[index % STARTS.size()] + Vector2i(index, 0))
	if e.inventory.count(_tracked[0]) == 0 and not SaveStore.load_save(_heroes[index].id).has("inventory"):
		# A rich, strong character, so shops, the bank, trades and fights all get exercised.
		e.money = 500000
		e.level = mini(2 + index * 6, Constants.LEVEL_CAP)
		for skill_name: String in e.skills:
			e.skills[skill_name].level = 40
		e.rebuild_gear()
		e.hp = e.max_hp()
		e.mp = e.max_mp()
		for item_id in _tracked:
			e.inventory.add(Items.make(item_id, TRACKED_PER_BOT if Items.is_stackable(item_id) else 1))
		for item_id: String in ["wooden_arrow", "health_vial", "meat", "blank_rune"]:
			if Items.exists(item_id):
				e.inventory.add(Items.make(item_id, 50))


## Leaves and comes back: the save round trip, and the party, trade and invitations it was part of.
func _rejoin(index: int) -> void:
	if Sim.entities.has(_id(index)):
		Sim.leave_player(_id(index))
	_join(index)


func _remove_save(index: int) -> void:
	var path := ProjectSettings.globalize_path(SaveStore.path_for(_heroes[index].id))
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _act(index: int) -> void:
	var id := _id(index)
	var e: SimEntity = Sim.entities.get(id)
	if e == null:
		return
	var roll := _rng.randf()
	if roll < 0.35:
		Sim.try_step(id, DIRS[_rng.randi() % DIRS.size()], false)
	elif roll < 0.42:
		var kind: StringName = Net.CLIENT_ACTIONS[_rng.randi() % Net.CLIENT_ACTIONS.size()]
		Sim.action(id, kind, GARBAGE[_rng.randi() % GARBAGE.size()])
	elif roll < 0.8:
		var kind: StringName = Net.CLIENT_ACTIONS[_rng.randi() % Net.CLIENT_ACTIONS.size()]
		Sim.action(id, kind, _plausible(kind, e))
	elif roll < 0.802:
		_visit(e)


## Stands a bot in front of an NPC and uses whatever it offers in one burst (a step would end the talk).
func _visit(e: SimEntity) -> void:
	if not e.is_alive() or _service_npcs.is_empty():
		return
	var npc := _service_npcs[_rng.randi() % _service_npcs.size()]
	Sim.teleport(e, Grid.find_free_cell(npc.cell + Vector2i.DOWN), Vector2i.UP)
	Sim.action(e.id, &"talk", [npc.id])
	if not e.dialogue_actions.is_empty():
		Sim.action(e.id, &"choose", [_rng.randi() % e.dialogue_actions.size()])
	var stock: Array = Sim.npcs._shops.get(npc.npc_id, {}).get("stock", [])
	for i in 8:
		var kind: StringName = [&"buy", &"sell", &"deposit", &"withdraw", &"choose"][_rng.randi() % 5]
		if kind == &"buy" and not stock.is_empty():
			Sim.action(e.id, kind, [stock[_rng.randi() % stock.size()][0], _rng.randi_range(1, 3)])
		else:
			Sim.action(e.id, kind, _plausible(kind, e))


## Stack Selector actions: half the time an amount follows, from nonsense (0, negative) to past any stack.
func _maybe_amount(args: Array) -> Array:
	if _rng.randf() < 0.5:
		args.append(_rng.randi_range(-3, 1200))
	return args


## Arguments of the right shape for an action, pointed at whatever is nearby.
func _plausible(kind: StringName, e: SimEntity) -> Array:
	var slot := _rng.randi_range(-1, Constants.INV_SLOTS)
	match kind:
		&"turn":
			var dir := DIRS[_rng.randi() % DIRS.size()]
			return [dir.x, dir.y]
		&"attack", &"target", &"talk", &"party_invite", &"trade_request", &"guild_invite", &"party_kick", &"party_promote", \
				&"party_revoke":
			return [_someone(e, kind in [&"attack", &"target", &"talk"])]
		&"party_join", &"party_decline":
			return [_rng.randi_range(0, Sim.social._next_party)]
		&"friend_add", &"friend_remove", &"ignore_add", &"ignore_remove":
			var names: Array[String] = ["Bot %s" % _tag(_rng.randi() % _bots), e.display_name, "", "x".repeat(300)]
			return [names[_rng.randi() % names.size()]]
		&"chat":
			return [_chat_line()]
		&"cast":
			return [_spells[_rng.randi() % _spells.size()]]
		&"use_item", &"equip", &"choose":
			return [slot]
		&"drop", &"split", &"deposit", &"trade_offer":
			return _maybe_amount([slot])
		&"withdraw":
			return _maybe_amount([_rng.randi_range(-1, Constants.BANK_SLOTS)])
		&"move_item":
			return _maybe_amount([slot, _rng.randi_range(-1, Constants.INV_SLOTS)])
		&"sell":
			return [slot, _rng.randi_range(-5, 200)]
		&"buy":
			return [_items[_rng.randi() % _items.size()], _rng.randi_range(-3, 50)]
		&"unequip":
			return [Items.EQUIP_SLOTS[_rng.randi() % Items.EQUIP_SLOTS.size()]]
		&"hotbar_set":
			var entry: String = _spells[_rng.randi() % _spells.size()] if _rng.randf() < 0.5 \
					else SpellDesk.ITEM_PREFIX + str(_items[_rng.randi() % _items.size()])
			return [_rng.randi_range(-1, Constants.HOTBAR_SLOTS), entry]
		&"hotbar_use":
			return [_rng.randi_range(-1, Constants.HOTBAR_SLOTS)]
		&"trade_money":
			return [_rng.randi_range(-100, 1000000)]
		&"open_bag":
			return [_a_bag(e)]
		&"take_loot":
			return [_a_bag(e), [0, 1, 2, 7, -1]]
		&"emote_state":
			return [Sim.UI_EMOTES[_rng.randi() % Sim.UI_EMOTES.size()]]
		&"set_appearance":
			return [Outfits.default_look(CLASSES[_rng.randi() % CLASSES.size()], "male")]
	return []


## An entity id: usually something close (a monster or NPC when `any_kind`, else a player), sometimes far.
func _someone(e: SimEntity, any_kind: bool) -> int:
	if _rng.randf() < 0.1:
		return _rng.randi_range(-1200, _bots + 2)
	var best := 0
	var best_distance := 12
	for other: SimEntity in (Sim.entities.values() if any_kind else Sim.players):
		var distance := Grid.chebyshev(e.cell, other.cell)
		if other != e and distance < best_distance and _rng.randf() < 0.7:
			best = other.id
			best_distance = distance
	return best if best != 0 else _id(_rng.randi() % _bots)


func _a_bag(e: SimEntity) -> int:
	for uid: int in Sim.items.bags:
		if int(Sim.items.bags[uid].owner) == e.id:
			return uid
	return _rng.randi_range(0, 50)


func _chat_line() -> String:
	var bot := "Bot %s" % _tag(_rng.randi() % _bots)
	var lines: Array[String] = [
		"hello", "/g hi all", "/p together", "/gc hi", "/party", "/invite " + bot, "/accept", "/decline", "/leave",
		"/kick " + bot, "/promote " + bot, "/trade " + bot, "/w %s psst" % bot, "/w", "/", "/who", "/help",
		"/guild create Soakers %d S%d" % [_rng.randi() % 4, _rng.randi() % 4], "/guild invite " + bot, "/guild leave",
		"/guild promote " + bot, "/guild demote " + bot, "/guild", "/tp emberton", "/level 300", "/give gold 5",
		"/friend " + bot, "/unfriend " + bot, "/ignore " + bot, "/unignore " + bot,
		_words[_rng.randi() % _words.size()], "x".repeat(300),
	]
	return lines[_rng.randi() % lines.size()]


# --- audit ---

func _expect(ok: bool, message: String) -> void:
	if not ok:
		_failures[message] = int(_failures.get(message, 0)) + 1


func _audit() -> void:
	for e: SimEntity in Sim.entities.values():
		if e.is_mob() and e.life == SimEntity.Life.DEAD:
			_expect(Occupancy.cell_of(e.id) == Occupancy.NO_CELL, "a corpse still holds a tile")
			continue
		_expect(Occupancy.occupant(e.cell) == e.id, "%s is not the occupant of its own tile" % SimEntity.Kind.keys()[e.kind])
		_expect(e.hp >= 0 and e.hp <= e.max_hp(), "hp outside 0..max")
		_expect(not e.is_alive() or e.hp > 0 or e.is_npc(), "alive with 0 hp")
	for e in Sim.players:
		_expect(e.money >= 0, "negative money")
		_expect(e.mp >= 0 and e.mp <= e.max_mp(), "mp outside 0..max")
		_expect(e.xp >= 0 and e.level >= 1 and e.level <= Constants.LEVEL_CAP, "xp or level out of range")
		_expect(Grid.is_walkable(e.cell), "a player stands on an unwalkable tile")
		for slot: Variant in e.inventory.slots + e.bank.slots + e.equipment.values():
			if slot is Dictionary:
				var count := int(slot.get("count", 1))
				_expect(Items.exists(str(slot.id)), "an item without a template")
				_expect(count >= 1 and count <= Items.max_stack(str(slot.id)), "a stack outside 1..max")
		for slot_name: String in e.equipment:
			_expect(Items.slot_of(str(e.equipment[slot_name].id)) == slot_name, "an item worn in the wrong slot")
		_expect(e.party == 0 or (Sim.social._parties.has(e.party) and (Sim.social._parties[e.party].members as Array).has(e.id)),
				"a player points at a party that does not list them")
		_expect(not Sim.social._trade_of.has(e.id) or Sim.social._trades.has(Sim.social._trade_of[e.id]),
				"a player points at a trade that is gone")
	for party_id: int in Sim.social._parties:
		var party: Dictionary = Sim.social._parties[party_id]
		var members: Array = party.members
		_expect(not members.is_empty() and members.size() <= Constants.PARTY_MAX, "party size outside 1..6")
		_expect(members.has(party.leader), "a party led by a non-member")
		_expect((party.invited as Array).size() <= Constants.PARTY_MAX_INVITES, "too many open party invitations")
		for id: int in members:
			var member: SimEntity = Sim.entities.get(id)
			_expect(member != null and member.party == party_id, "a party lists someone who is not in it")
		for id: int in party.invited:
			_expect(Sim.entities.has(id) and not members.has(id), "a party invitation for a member or an absent player")
	for trade_id: int in Sim.social._trades:
		var trade: Dictionary = Sim.social._trades[trade_id]
		for id: int in [trade.a, trade.b]:
			_expect(Sim.entities.has(id) and Sim.social._trade_of.get(id, 0) == trade_id, "a trade with an absent or untracked side")
	for item_id in _tracked:
		var total := _count_everywhere(item_id)
		_expect(total <= _tracked_total[item_id], "%s was duplicated" % item_id)
		_tracked_total[item_id] = mini(total, _tracked_total[item_id])


## How many of an item exist anywhere a player could get it back from.
func _count_everywhere(item_id: String) -> int:
	var total := 0
	for e in Sim.players:
		total += e.inventory.count(item_id) + e.bank.count(item_id)
		for slot: Dictionary in e.equipment.values():
			if slot.id == item_id:
				total += int(slot.get("count", 1))
	for entry: Dictionary in Sim.items.ground.values():
		if entry.item.id == item_id:
			total += int(entry.item.get("count", 1))
	for bag: Dictionary in Sim.items.bags.values():
		for item: Dictionary in bag.items:
			if item.id == item_id:
				total += int(item.get("count", 1))
	return total


## One stackable item and one piece of gear that no shop, monster, quest, spell or starter kit gives.
func _unobtainable() -> Array[String]:
	var given := {}
	for npc: Dictionary in Db.npcs().values():
		for row: Array in npc.get("shop", {}).get("stock", []):
			given[str(row[0])] = true
	for mob: Dictionary in Db.mobs().values():
		for row: Array in mob.get("loot", []):
			given[str(row[0])] = true
	for quest: Dictionary in Db.quests().values():
		given[str(quest.get("rewards", {}).get("item", ""))] = true
		given[str(quest.get("item", ""))] = true
	for spell: Dictionary in Db.skills().values():
		given[str(spell.get("conjure", {}).get("item", ""))] = true
	for klass: Dictionary in Db.classes().values():
		for entry: Array in klass.get("starter", []):
			given[str(entry[0])] = true
	for entry: Array in ItemDesk.STARTER_COMMON:
		given[str(entry[0])] = true
	var picked: Array[String] = []
	for want_stack in [true, false]:
		for item_id: String in _items:
			if not given.has(item_id) and Items.is_stackable(item_id) == want_stack and Items.category(item_id) != "ammunition" \
					and (want_stack or Items.is_equipment(item_id)):
				picked.append(item_id)
				break
	return picked


## Nama bot: A..Z, lalu AA, BA, ... untuk lebih dari 26 bot.
func _tag(i: int) -> String:
	return char(65 + i % 26) + ("" if i < 26 else char(65 + i / 26 - 1))
