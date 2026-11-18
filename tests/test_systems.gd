extends Node
## Automated checks for the game systems: Mirage Realms wiki rules where it has data, design spec otherwise.
## Run: godot --headless --path . res://tests/test_systems.tscn   (exit code 0 = all passed)

const PLAYER := 1
const MAGE := 0
const RANGER := 1
const KNIGHT := 2
## Cells on the imported Mirage world (game space, see shared/data/world.json).
## Open tunnel floor in Carlislian Fields (B1): free tiles at least 8 in every direction.
const FIELD := Vector2i(1450, 358)
## Open grass in Carlislian Fields, where the spec §3.2 heal and damage tiles sit.
const FIELDS := Vector2i(499, 355)
const SHRINE := Vector2i(498, 354)
const THORNS := Vector2i(502, 358)
## Inside Emberton's TOWN zone.
const TOWN := Vector2i(507, 262)
## An Emberton hole down to the sewers (stairs "down-south"); its ladder is the same cell one floor down.
const HOLE := Vector2i(455, 274)
const SEWER_LADDER := Vector2i(1455, 274)
## Jericho's island: a PvP zone.
const JERICHO := Vector2i(570, 352)

var _failures := 0
var _world: World
var _events: Array[Array] = []
var _stashed: Dictionary[String, String] = {}


func _ready() -> void:
	SaveStore.prefix = "test_save_"
	_test_formulas()
	_test_items_data()
	_setup_world()
	_test_data_consistency()
	_test_maps()
	_test_warps_and_locks()
	_test_melee_auto_attack()
	_test_ranged_and_magic()
	_test_death_and_charms()
	_test_regen_and_nourishment()
	_test_levels_and_skills()
	_test_monsters()
	_test_pathing()
	_test_monster_scheduling()
	_test_spawn_tables()
	_test_world_regions()
	_test_shots_over_water()
	_test_spells()
	_test_runes()
	_test_inventory()
	_test_stack_selector()
	_test_equipment()
	_test_loot()
	_test_quests()
	_test_npcs()
	_test_enchanting()
	_test_ferry()
	_test_monster_spells()
	_test_pvp()
	_test_appearance()
	_test_emotes()
	_test_chat_and_party()
	_test_trade()
	_test_friends()
	_test_guild()
	_test_save_round_trip()
	_test_accounts()
	_test_admin()
	_test_data_realm()
	_teardown_world()
	print("RESULT: %s (%d failed)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(1 if _failures > 0 else 0)


# --- pure formulas ---

func _test_formulas() -> void:
	_check("wiki: a new character has 5 Stamina = 25 HP", Rules.max_hp(Rules.stamina_at(1, 3)) == 25)
	_check("wiki: 1 Spirit = 5 mana", Rules.max_mp(Rules.spirit_at(1, 3)) == 5)
	_check("wiki: a Knight gains 3 Stamina a level", Rules.stamina_at(11, 3) == 35)
	_check("wiki: a Mage gains 3 Spirit a level", Rules.spirit_at(11, 3) == 31)
	_check("wiki: +1 regen per 50 Stamina", Rules.hp_regen(10, 99, 0) == 11 and Rules.hp_regen(10, 100, 0) == 12)
	_check("wiki: cap is 400 + 10 per level", Rules.cap(1) == 410 and Rules.cap(20) == 600)
	_check("wiki: crit is 1.5x", Rules.damage(100, 1.0, 0, 0, true) == 150)
	_check("spec §5.3: 60 mitigation halves damage", Rules.damage(100, 1.0, 60, 0, false) == 50)
	_check("spec §5.2: a fully mitigated hit still does 1", Rules.damage(1, 0.85, 100000, 0.9, false) == 1)
	_check("wiki: 12.5% experience lost on death", Rules.death_penalty(1000, 0.0) == 125)
	_check("wiki: Charm of Fate cancels an innocent's loss", Rules.death_penalty(1000, 0.125) == 0)
	_check("wiki: PvP damage -15%, -25% more below level 50", Rules.pvp_damage(100, 60, 60) == 85 and Rules.pvp_damage(100, 10, 60) == 64)
	_check("wiki: regen modifier by item level", Rules.regen_mod(10) == 1 and Rules.regen_mod(40) == 2 and Rules.regen_mod(80) == 3)
	_check("Mirage client: monster speed is tiles per second (1.5 -> 13 ticks, 1.0 -> 20)", Rules.monster_step_ticks(1.5) == 13 and Rules.monster_step_ticks(1.0) == 20)
	_check("Mirage client: players walk 2.25 + 0.006 x level tiles/s (9 ticks at 1, 7 at 100)", Rules.step_ticks(1) == 9 and Rules.step_ticks(100) == 7)
	_check("wiki monster experience maps to a display level", Rules.level_from_experience(50) == 4 and Rules.level_from_experience(5) == 1)
	_check("money reads in gold, silver and copper", Rules.money_text(21540) == "2g 15s 40c" and Rules.money_text(0) == "0c")
	_check("spec §8: arrows sell back by the bundle, 30%", Rules.shop_buy_price(10, 100, 100) == 3)
	_check("skill training gets slower each level", Rules.skill_exp_to_next(20, 1.0) > Rules.skill_exp_to_next(10, 1.0))
	_check("Mirage client: a higher vocation factor needs more exp", Rules.skill_exp_to_next(10, 10.0) > 10 * Rules.skill_exp_to_next(10, 1.0) - 10)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var misses := 0
	var blocks := 0
	for i in 1000:
		if Rules.roll_hit(rng, "melee", 0.0, 0.0, true) != Rules.Hit.HIT:
			misses += 1
		if Rules.roll_hit(rng, "magic", 0.0, 1.0, true) != Rules.Hit.HIT:
			blocks += 1
	_check("wiki: melee never misses", misses == 0)
	_check("wiki: a player's magic can't be blocked", blocks == 0)
	_check("wiki: monster magic can be blocked", Rules.roll_hit(rng, "magic", 1.0, 1.0, false) == Rules.Hit.BLOCK)
	var bow_misses := 0
	for i in 2000:
		if Rules.roll_hit(rng, "distance", Constants.ACCURACY_BASE, 0.0, true) == Rules.Hit.MISS:
			bow_misses += 1
	_check("wiki: bows hit 95% of the time", bow_misses > 50 and bow_misses < 160)
	var straight := Rules.line(Vector2i(0, 0), Vector2i(4, 0))
	_check("spec §5.6: Bresenham line", straight.size() == 5 and straight[4] == Vector2i(4, 0))
	var wall := func(cell: Vector2i) -> bool: return cell == Vector2i(2, 0)
	_check("spec §5.6: a blocked tile breaks LOS", not Rules.has_los(Vector2i(0, 0), Vector2i(4, 0), wall))


func _test_items_data() -> void:
	_check("wiki: 370 items generated", Db.items().size() >= 360)
	_check("wiki: Spiked Club has attack 3 and costs 2 silver", int(Db.item("spiked_club").attack) == 3 and Items.price("spiked_club") == 200)
	_check("wiki: Health Vial restores 200", int(Db.item("health_vial").use.heal) == 200)
	_check("wiki: Meat gives 5 nourishment", int(Db.item("meat").use.nourish) == 5)
	_check("wiki: staves are Mana, rods Nature", Db.item("warped_staff").element == "mana" and Db.item("cracked_rod").element == "nature")
	_check("wiki: Wooden Shield blocks 10%", is_equal_approx(float(Db.item("wooden_shield").block), 0.10))
	_check("wiki: charms reduce death loss", is_equal_approx(float(Db.item("charm_of_war").exp_loss_reduction), 0.5))
	_check("every item icon exists", Db.items().keys().all(func(id: String) -> bool: return ResourceLoader.exists(Items.icon_path(id))))
	_check("every spell icon exists", Db.skills().values().all(func(s: Dictionary) -> bool:
		return ResourceLoader.exists(Items.ICON_PATH % s.icon)))
	_check("every monster sprite exists", Db.mobs().values().all(func(m: Dictionary) -> bool: return ResourceLoader.exists(m.sprite)))
	_check("every NPC sprite exists", Db.npcs().values().all(func(n: Dictionary) -> bool: return ResourceLoader.exists(n.sprite)))
	var loot_ok := true
	for mob: Dictionary in Db.mobs().values():
		for row: Array in mob.loot:
			loot_ok = loot_ok and Items.exists(str(row[0]))
	_check("every loot item exists", loot_ok)
	var stock_ok := true
	for npc: Dictionary in Db.npcs().values():
		for row: Array in npc.get("shop", {}).get("stock", []):
			stock_ok = stock_ok and Items.exists(str(row[0]))
	_check("every shop item exists", stock_ok)


## Cross-checks every data file against the others, printing each inconsistency it finds.
func _test_data_consistency() -> void:
	var problems: Array[String] = []
	var elements := Constants.ELEMENTS
	for id: String in Db.mobs():
		var m: Dictionary = Db.mob(id)
		if not elements.has(str(m.element)):
			problems.append("mob %s element %s" % [id, m.element])
		for e: String in m.get("resist", {}):
			if not elements.has(e):
				problems.append("mob %s resist %s" % [id, e])
		if str(m.get("bleeds", "")) not in ["blood", "slime", "water"]:
			problems.append("mob %s bleeds %s" % [id, m.get("bleeds")])
		if float(m.speed) <= 0.0 or int(m.health) <= 0:
			problems.append("mob %s speed/health" % id)
	for id: String in Db.items():
		var item: Dictionary = Db.item(id)
		if item.has("element") and not elements.has(str(item.element)):
			problems.append("item %s element %s" % [id, item.element])
		for skill: String in item.get("skill_req", {}):
			if not Constants.SKILLS.has(skill):
				problems.append("item %s skill_req %s" % [id, skill])
		if item.has("slot") and not Items.EQUIP_SLOTS.has(str(item.slot)):
			problems.append("item %s slot %s" % [id, item.slot])
	for id: String in Db.classes():
		var klass: Dictionary = Db.klass(id)
		for row: Array in klass.get("starter", []):
			if not Items.exists(str(row[0])):
				problems.append("class %s starter %s" % [id, row[0]])
		if (klass.get("skill_factors", {}) as Dictionary).keys().size() != Constants.SKILLS.size():
			problems.append("class %s skill_factors" % id)
	for id: String in Db.skills():
		var spell: Dictionary = Db.skill(id)
		for c: String in spell.classes:
			if Db.klass(c).is_empty():
				problems.append("spell %s class %s" % [id, c])
		if spell.has("conjure") and not Items.exists(str(spell.conjure.item)):
			problems.append("spell %s conjures %s" % [id, spell.conjure.item])
	for id: String in Db.quests():
		var q: Dictionary = Db.quest(id)
		for npc_key in ["giver", "turn_in"]:
			if Db.npc(str(q.get(npc_key, ""))).is_empty():
				problems.append("quest %s %s %s" % [id, npc_key, q.get(npc_key)])
		if q.has("mob") and Db.mob(str(q.mob)).is_empty():
			problems.append("quest %s mob %s" % [id, q.mob])
		if q.has("item") and not Items.exists(str(q.item)):
			problems.append("quest %s item %s" % [id, q.item])
		if q.has("map") and Grid.map_by_id(str(q.map)).is_empty():
			problems.append("quest %s map %s" % [id, q.map])
		if q.has("prereq") and Db.quest(str(q.prereq)).is_empty():
			problems.append("quest %s prereq %s" % [id, q.prereq])
	for map: Dictionary in Grid.maps():
		for row: Dictionary in map.get("npc_spawns", []):
			if Db.mob(str(row.mob)).is_empty():
				problems.append("map %s spawns %s" % [map.id, row.mob])
			if not Grid.is_walkable(Db.cell(row.anchor)):
				problems.append("map %s spawn anchor %s not walkable" % [map.id, row.anchor])
		for warp: Dictionary in map.get("warps", []):
			var to := Db.cell(warp.to_cell)
			if not Grid.is_walkable(to) or Grid.map_id_at(to) != str(warp.to_map):
				problems.append("map %s warp %s lands at %s" % [map.id, warp.cell, warp.to_cell])
	for id: String in Db.npcs():
		for dest: String in Db.npc(id).get("ferry", {}):
			var route: Dictionary = Db.npc(id).ferry[dest]
			if Grid.map_by_id(dest).is_empty() or Grid.map_id_at(Db.cell(route.cell)) != dest or not Grid.is_walkable(Db.cell(route.cell)):
				problems.append("ferry %s -> %s lands at %s" % [id, dest, route.cell])
			if route.has("item") and Items.template(str(route.item)).is_empty():
				problems.append("ferry %s -> %s fare %s" % [id, dest, route.item])
	for slot in Outfits.SLOTS:
		for entry: Dictionary in Outfits.entries(slot):
			if int(entry.sprite) >= 0 and not ResourceLoader.exists(Outfits.sprite_path(int(entry.sprite))):
				problems.append("outfit %s sprite %d" % [entry.id, entry.sprite])
	for member: Dictionary in Session.members:
		if Db.klass(str(member.get("class", ""))).is_empty():
			problems.append("member %s class %s" % [member.id, member.get("class")])
	for problem in problems:
		print("  DATA ", problem)
	_check("every data file agrees with the others (%d problems)" % problems.size(), problems.is_empty())


# --- simulation (real map, real Sim autoload) ---

func _setup_world() -> void:
	_world = load("res://client/world.tscn").instantiate()
	add_child(_world)
	Occupancy.clear()
	Grid.load_from_layers(_world.layers())
	Sim.event.connect(_record)
	# Tests must never read or clobber a real character or guild: park those files for the run.
	for path in _parked_paths():
		if FileAccess.file_exists(path):
			_stashed[path] = FileAccess.get_file_as_string(path)
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _teardown_world() -> void:
	Sim.stop()
	Sim.event.disconnect(_record)
	for path in _parked_paths():
		if _stashed.has(path):
			FileAccess.open(path, FileAccess.WRITE).store_string(_stashed[path])
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_world.queue_free()
	Occupancy.clear()


func _parked_paths() -> Array[String]:
	var paths: Array[String] = [SocialDesk.GUILD_PATH]
	for data in Session.members:
		paths.append(SaveStore.path_for(data.id))
	return paths


## [name, args, scope, subject, recipients]
func _record(name: StringName, args: Array, scope: int, subject: int, recipients: Array) -> void:
	_events.append([name, args, scope, subject, recipients])


func _named(name: StringName) -> Array[Array]:
	return _events.filter(func(e: Array) -> bool: return e[0] == name)


func _advance(ticks: int) -> void:
	for i in ticks:
		Sim.advance()


## A fresh world with player 1 (member `index`) standing on `cell`. Monsters spawn on the first tick.
func _fresh(index: int, cell: Vector2i) -> SimEntity:
	Sim.start(4242)
	Occupancy.clear()
	_events.clear()
	# No ambient spawns: each test places exactly the monsters it is about.
	Sim.brains._tables.clear()
	# Restarting saved the previous player; each test starts from a brand new character.
	for data in Session.members:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.path_for(data.id)))
	return Sim.join_player(PLAYER, Members.hero(index), cell)


func _spawn_mob(mob_id: String, cell: Vector2i) -> SimEntity:
	return Sim.brains.spawn(mob_id, Grid.find_free_cell(cell), -1)


func _slot_of(e: SimEntity, item_id: String) -> int:
	for i in e.inventory.size():
		var slot: Variant = e.inventory.at(i)
		if slot is Dictionary and slot.id == item_id:
			return i
	return -1


func _npc(npc_id: String) -> SimEntity:
	for e: SimEntity in Sim.entities.values():
		if e.npc_id == npc_id:
			return e
	return null


## Moves a player next to an NPC and opens its window, as walking up and pressing E would.
func _talk_to(e: SimEntity, npc_id: String) -> SimEntity:
	var npc := _npc(npc_id)
	var spot := Grid.find_free_cell(npc.cell + Vector2i.DOWN, 2)
	Occupancy.place(e.id, spot)
	e.cell = spot
	Sim.npcs.talk(e, npc.id)
	return npc


func _choose(e: SimEntity, prefix: String) -> void:
	var index := -1
	for i in e.dialogue_actions.size():
		if e.dialogue_actions[i].begins_with(prefix):
			index = i
	Sim.npcs.choose(e, index)


## Kills a monster for `e` with guaranteed hits, so tests don't depend on dice.
func _kill_for(e: SimEntity, mob: SimEntity) -> void:
	Sim.combat.apply_damage(mob, mob.hp + 999, false, e)


func _test_maps() -> void:
	_check("wiki: Emberton is a safe town", Grid.is_safe_map(Grid.spawn_of("emberton")) and Grid.is_safe_map(TOWN))
	_check("Mirage map: Emberton's holes lead down to Emberton Sewers", Grid.map_id_at(Grid.warp_at(HOLE).cell) == "emberton_sewers")
	_check("Mirage map: the sewer ladder leads back up to Emberton", Grid.map_id_at(Grid.warp_at(SEWER_LADDER).cell) == "emberton")
	_check("wiki: Journey's Dawn exits by a hole into Emberton Sewers", Grid.map_id_at(Grid.warp_at(Vector2i(395, 333)).cell) == "emberton_sewers")
	_check("wiki: a Carlislian Fields hole leads to Carlislian Fields (B1)", Grid.map_id_at(Grid.warp_at(Vector2i(470, 364)).cell) == "carlislian_b1")
	_check("wiki: Castle Wolverton's holes lead to Castle Wolverton (B1)", Grid.map_id_at(Grid.warp_at(Vector2i(588, 417)).cell) == "wolverton_b1")
	_check("Mirage map: Carlislian Fields lie south of Emberton", Grid.map_id_at(TOWN + Vector2i(0, 90)) == "carlislian_fields")
	_check("Mirage map: water is blocked, walls also block sight", not Grid.is_walkable(Vector2i(462, 330)) and Grid.has_los(Vector2i(461, 330), Vector2i(464, 330)))
	_check("Jericho is a PvP zone", Grid.is_pvp_cell(Vector2i(570, 352)) and not Grid.is_pvp_cell(FIELDS))
	_check("every map spawn is walkable", Grid.maps().all(func(m: Dictionary) -> bool: return Grid.is_walkable(Db.cell(m.spawn))))
	_check("wiki: The Underworld (B3)'s West Portal leads to Kolasi", Grid.map_id_at(Grid.warp_at(Vector2i(3358, 450)).cell) == "kolasi")
	_check("wiki: the Lowlands' rightmost hole leads to Lowland Mines (B1)", Grid.map_id_at(Grid.warp_at(Vector2i(635, 628)).cell) == "lowland_mines")
	var b3: Vector2i = Grid.warp_at(Vector2i(2735, 650)).get("cell", Vector2i.ZERO)
	_check("Mirage map: stairs facing a wall below step back out (Ghostlands B2 -> B3)", Grid.map_id_at(b3) == "ghostlands_b3" and Grid.is_walkable(b3))
	_check("every NPC stands on a walkable tile", Db.npcs().values().all(func(n: Dictionary) -> bool:
		return Grid.find_free_cell(Db.cell(n.cell), 1) != Occupancy.NO_CELL))
	_check("spec §2.4: the gap between maps is out of bounds", not Grid.in_bounds(Vector2i(65, 30)))
	_check("spec §3.2: heal and damage attributes in the Fields", Grid.zone(SHRINE, "heal") > 0 and Grid.zone(THORNS, "damage") > 0)
	_test_map_scenes()


# tiap map punya scene sendiri, sel tidak keluar dari rect map
func _test_map_scenes() -> void:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(World.INDEX_PATH))
	_check("every map has its own scene", Grid.maps().all(func(m: Dictionary) -> bool:
		return index.has(m.id) and ResourceLoader.exists(index[m.id].scene)))
	_check("map scenes stay inside their map", Grid.maps().all(func(m: Dictionary) -> bool:
		return (m.bounds as Rect2i).encloses(Db.rect(index[m.id].bounds))))
	_world.update_view(Grid.spawn_of("emberton"))
	_check("the town loads its own scene and its neighbours only", _world.loaded_maps().has("emberton")
		and _world.loaded_maps().has("carlislian_fields") and not _world.loaded_maps().has("kolasi"))
	_world.update_view(Grid.spawn_of("kolasi"))
	_check("walking away unloads far map scenes", _world.loaded_maps().has("kolasi") and not _world.loaded_maps().has("emberton"))


func _test_warps_and_locks() -> void:
	var e := _fresh(MAGE, HOLE + Vector2i(0, -2))
	Sim.try_step(PLAYER, Vector2i.DOWN, false)
	_advance(Constants.BASE_STEP_TICKS)
	Sim.try_step(PLAYER, Vector2i.DOWN, false)
	_check("spec §2.5: stepping onto the hole holds the player", e.cell == HOLE and not e.pending_warp.is_empty())
	_advance(Constants.LOCK_WARP)
	_check("spec §2.5: after 8 ticks the player is in Emberton Sewers, south of the ladder",
			Grid.map_id_at(e.cell) == "emberton_sewers" and e.cell == SEWER_LADDER + Vector2i.DOWN)
	_check("spec §2.5: a map change sends the ground list", not _named(&"ground_list").is_empty())
	Sim.try_step(PLAYER, Vector2i.UP, false)
	_advance(Constants.LOCK_WARP + Constants.BASE_STEP_TICKS)
	_check("climbing the ladder lands north of the hole", e.cell == HOLE + Vector2i.UP)
	var hole := _fresh(MAGE, HOLE + Vector2i.RIGHT)
	Sim.try_step(PLAYER, Vector2i.LEFT, false)
	_advance(Constants.LOCK_WARP)
	_check("a hole works from any direction", Grid.map_id_at(hole.cell) == "emberton_sewers")
	var k := _fresh(KNIGHT, FIELD)
	var mob := _spawn_mob("butterfly", k.cell + Vector2i.RIGHT)
	Sim.combat.command_attack(k, mob.id)
	var before := k.cell
	Sim.try_step(PLAYER, Vector2i.UP, false)
	_check("spec §2.3: an attack locks movement", k.cell == before)
	_check("spec §2.1: facing updates even when the step fails", k.facing == Vector2i.UP)


func _test_melee_auto_attack() -> void:
	var k := _fresh(KNIGHT, FIELD)
	_check("wiki: a Knight starts with a Spiked Club, Wooden Shield and Cloth Shirt",
			k.equipment.main_hand.id == "spiked_club" and k.equipment.off_hand.id == "wooden_shield" and k.equipment.body.id == "cloth_shirt")
	_check("wiki: skills start at 10", k.skill("melee") == 10 and k.skill("defence") == 10)
	_check("wiki: a shield gives 10% block", is_equal_approx(float(k.derived.block), 0.10))
	var troll := _spawn_mob("troll", k.cell + Vector2i(1, 1))
	_check("wiki: a Troll has 65 health", troll.hp == 65)
	Sim.combat.command_attack(k, troll.id)
	_check("wiki: melee reaches the diagonal tiles", not _named(&"attacked").is_empty())
	var swings := 0
	while troll.is_alive() and swings < 40:
		_advance(Constants.ATTACK_CD_TICKS)
		swings += 1
	_check("wiki auto attack keeps swinging until the target dies", not troll.is_alive())
	_check("wiki: the Troll's 50 experience is awarded", k.xp == 50)
	_check("wiki: melee attacks train Melee", int(k.skills.melee.exp) > 0 or int(k.skills.melee.level) > 10)
	_check("auto attack stops once the target is dead", not k.auto_attack)
	var far := _spawn_mob("troll", k.cell + Vector2i(3, 0))
	Sim.combat.command_attack(k, far.id)
	_check("melee can't reach 3 tiles", far.hp == far.max_hp())
	var safe := _fresh(KNIGHT, TOWN)
	Sim.combat.command_attack(safe, 0)
	_check("wiki: no fighting in a safe town", _named(&"attacked").is_empty())


func _test_ranged_and_magic() -> void:
	var r := _fresh(RANGER, FIELD)
	_check("wiki: a Ranger starts with a Wooden Bow and 1000 Wooden Arrows",
			r.equipment.main_hand.id == "wooden_bow" and int(r.equipment.off_hand.count) == 1000)
	var troll := _spawn_mob("troll", r.cell + Vector2i(4, 0))
	Sim.combat.command_attack(r, troll.id)
	_check("wiki: a bow shot spends an arrow", int(r.equipment.off_hand.count) == 999)
	_check("wiki: bows reach 4 tiles", not _named(&"projectile").is_empty())
	_advance(5)
	_check("the arrow arrives one tile per tick", troll.hp < troll.max_hp() or not _named(&"missed").is_empty())
	r.equipment.off_hand.count = 1
	_advance(Constants.ATTACK_CD_TICKS)
	_advance(Constants.ATTACK_CD_TICKS)
	_check("wiki: no arrows, no shooting", not r.equipment.has("off_hand") and not r.auto_attack)
	var m := _fresh(MAGE, FIELD)
	_check("wiki: a Mage starts with a Warped Staff", m.equipment.main_hand.id == "warped_staff" and m.attack_type == "magic")
	var mob := _spawn_mob("troll", m.cell + Vector2i(0, 3))
	var mana := m.mp
	Sim.combat.command_attack(m, mob.id)
	_check("wiki: a staff costs its mana per shot", m.mp == mana - 1)
	_check("wiki: magic never misses", _named(&"missed").is_empty() and mob.hp < mob.max_hp())
	_check("wiki: magic trains Magic", int(m.skills.magic.exp) > 0)
	m.mp = 0
	_advance(Constants.ATTACK_CD_TICKS)
	_check("wiki: no mana, no magic", not m.auto_attack)


func _test_death_and_charms() -> void:
	var e := _fresh(KNIGHT, FIELD)
	e.xp = 64
	Sim.combat.apply_damage(e, e.hp + 50, false, null)
	_check("spec §5.8: HP 0 enters dead", e.life == SimEntity.Life.DEAD)
	_check("wiki: 12.5% experience lost", e.xp == 56)
	Sim.action(PLAYER, &"respawn", [])
	_check("Mirage client: Respawn waits out the short death pause", e.life == SimEntity.Life.DEAD)
	_advance(Constants.ticks(Constants.DEAD_S) + 20)
	_check("Mirage client: the dead stay down until they press Respawn", e.life == SimEntity.Life.DEAD)
	Sim.action(PLAYER, &"respawn", [])
	_check("wiki: a new character wakes in Journey's Dawn with full health", e.life == SimEntity.Life.ALIVE
			and e.hp == e.max_hp() and Grid.chebyshev(e.cell, Grid.spawn_of("journeys_dawn")) <= 2)
	_talk_to(e, "temple")
	_choose(e, "bind")
	Sim.combat.apply_damage(e, e.hp + 50, false, null)
	_advance(Constants.ticks(Constants.DEAD_S) + 1)
	Sim.action(PLAYER, &"respawn", [])
	_check("Mirage temples: 'Yes Please' makes the Emberton temple home", e.home_temple == "emberton"
			and Grid.chebyshev(e.cell, Grid.spawn_of("emberton")) <= 2)
	var c := _fresh(KNIGHT, FIELD)
	c.level = 20
	c.equipment.charm = Items.make("charm_of_war")
	c.rebuild_gear()
	c.xp = 100
	Sim.combat.apply_damage(c, c.hp + 50, false, null)
	_check("wiki: a charm cancels the loss", c.xp == 100)
	_check("wiki: and crumbles to dust", not c.equipment.has("charm"))


func _test_regen_and_nourishment() -> void:
	var e := _fresh(KNIGHT, FIELD)
	_check("a new character starts nourished", is_equal_approx(e.nourishment, Constants.NOURISH_MAX))
	e.hp = 1
	_advance(Constants.ticks(Constants.REGEN_INTERVAL_S) + 1)
	_check("wiki: a Knight regains 10 health every 5 s, whatever the pose", e.hp == 1 + 10)
	e.nourishment = 0.0
	e.hp = 1
	_advance(Constants.ticks(Constants.REGEN_INTERVAL_S) + 1)
	_check("wiki: no regeneration without nourishment", e.hp == 1)
	e.inventory.add(Items.make("meat"))
	Sim.items.use(e, _slot_of(e, "meat"))
	_check("wiki: Meat adds 5 nourishment", int(e.nourishment) == 5)
	_check("Mirage: eating floats a food noise", _named(&"verbalise").any(func(ev: Array) -> bool:
		return ev[1][0] == e.id and ItemDesk.FOOD_NOISES.has(ev[1][1])))
	var other := Sim.join_player(PLAYER + 1, Members.hero(MAGE), e.cell)
	other.cell = e.cell  # town tiles let players stack; here we force it
	e.hp = 1
	_advance(Constants.ticks(Constants.REGEN_INTERVAL_S) + 1)
	_check("wiki: no regeneration while stacked on another player", e.hp == 1 and Sim.is_stacked(e)
			and _named(&"status").back()[1][2] == true)
	Sim.leave_player(other.id)
	e.nourishment = Constants.NOURISH_MAX
	Sim.items.use(e, _slot_of(e, "meat"))
	_check("wiki: nourishment caps at 60", int(e.nourishment) == Constants.NOURISH_MAX)
	_advance(Constants.ticks(Constants.NOURISH_POINT_S))
	_check("wiki: a point of nourishment lasts a minute", int(e.nourishment) == Constants.NOURISH_MAX - 1)
	var town := _fresh(KNIGHT, TOWN)
	town.hp = 1
	_advance(Constants.ticks(Constants.REGEN_INTERVAL_S) + 1)
	_check("wiki: no regeneration in a safe zone", town.hp == 1)
	var shrine := _fresh(KNIGHT, SHRINE)
	shrine.hp = 1
	_advance(Constants.ticks(1.0))
	_check("spec §3.2: the heal tile heals", shrine.hp > 1)


func _test_levels_and_skills() -> void:
	var e := _fresh(KNIGHT, FIELD)
	var hp := e.max_hp()
	e.hp = 1
	_check("Mirage client: the Tibia curve (100 xp to level 2, 15,694,800 total to level 100)",
			Rules.xp_to_next(1) == 100 and Rules.total_xp(100) == 15694800)
	_check("Mirage client: skill exp at 10 is 49 x the vocation factor (a Mage's Magic 0.8 -> 39)",
			Rules.skill_exp_to_next(10, 0.8) == 39)
	Sim.grant_xp(e, Rules.xp_to_next(1))
	_check("level up", e.level == 2)
	_check("wiki: a Knight level adds 3 Stamina (15 HP)", e.max_hp() == hp + 15)
	_check("spec §4.4: level up restores health", e.hp == e.max_hp())
	_check("level up is announced", not _named(&"level_up").is_empty())
	var exp_needed := Rules.skill_exp_to_next(10, float(e.vocation().skill_factors.defence))
	Sim.train(e, "defence", exp_needed)
	_check("wiki: skills grow by use", e.skill("defence") == 11)
	_check("training a skill raises mitigation", float(e.derived.mitigation) > Rules.mitigation(10, 0))
	_check("wiki: Knights train Defence faster than Mages do",
			Rules.skill_exp_to_next(10, float(Db.klass("knight").skill_factors.defence)) < Rules.skill_exp_to_next(10, float(Db.klass("mage").skill_factors.defence)))


func _test_monsters() -> void:
	var e := _fresh(KNIGHT, FIELD)
	var troll := _spawn_mob("troll", e.cell + Vector2i(5, 0))
	_advance(2)
	_check("wiki: monsters detect players 5 tiles away", troll.brain == SimEntity.Brain.CHASE and troll.target == PLAYER)
	var far := _spawn_mob("troll", e.cell + Vector2i(0, 7))
	_advance(1)
	_check("wiki: but not 7 tiles away", far.brain != SimEntity.Brain.CHASE)
	_advance(140)
	_check("chasing monsters close in and attack", Grid.chebyshev(troll.cell, e.cell) <= 1 and e.hp < e.max_hp())
	var cyclops := _spawn_mob("cyclops", FIELD + Vector2i(-6, -6))
	_check("wiki: a Cyclops has 250 health and 425 experience", cyclops.hp == 250 and cyclops.experience == 425)
	_check("wiki: a Cyclops moves at speed 1.4", cyclops.step_ticks(false) == Rules.monster_step_ticks(1.4))
	var mage := _spawn_mob("troll_mage", FIELD + Vector2i(6, -6))
	_check("wiki: a Troll Mage attacks with Mana magic", mage.attack_type == "magic" and mage.element == "mana")
	_check("wiki: Trolls are weak to fire", is_equal_approx(float(troll.derived.resist.fire), -0.05))
	var returning := _spawn_mob("troll", e.cell + Vector2i(0, 3))
	returning.brain = SimEntity.Brain.RETURN
	var hp := returning.hp
	Sim.combat.resolve(e, returning, 999.0, "melee", "physical")
	_check("spec §10: returning monsters are invulnerable", returning.hp == hp)


func _test_pathing() -> void:
	# A wall along x = 3 from y = -4 to y = 6 inside a 25 x 25 yard: the short way round is over the top.
	var wall := func(cell: Vector2i) -> bool: return not (cell.x == 3 and cell.y >= -4 and cell.y <= 6) and absi(cell.x) <= 12 and absi(cell.y) <= 12
	var route := Pathing.find(Vector2i.ZERO, Vector2i(6, 0), 0, wall)
	var legal := not route.is_empty()
	var at := Vector2i.ZERO
	for step in route:
		legal = legal and Grid.is_valid_dir(step - at) and wall.call(step)
		at = step
	_check("pathing: a route goes round a wall one legal step at a time", legal and at == Vector2i(6, 0))
	_check("pathing: and it is the shortest one (16 steps over the top)", route.size() == 16)
	_check("pathing: reach 1 stops beside the goal", Pathing.find(Vector2i.ZERO, Vector2i(6, 0), 1, wall).size() == 14)
	_check("pathing: already in reach needs no steps", Pathing.find(Vector2i.ZERO, Vector2i(1, 1), 1, wall).is_empty())
	var sealed := func(cell: Vector2i) -> bool: return cell.x < 3 and absi(cell.x) <= 12 and absi(cell.y) <= 12
	_check("pathing: no way through gives no route", Pathing.find(Vector2i.ZERO, Vector2i(6, 0), 0, sealed).is_empty())
	_check("pathing: the search gives up at its limit", Pathing.find(Vector2i.ZERO, Vector2i(6, 0), 0, wall, 8).is_empty())
	# In the world: a monster with a wall of other monsters in its way still reaches the player.
	var e := _fresh(KNIGHT, FIELD)
	e.hp = e.max_hp()
	var hunter := _spawn_mob("troll", e.cell + Vector2i(4, 0))
	for y in range(-1, 2):
		var blocker := _spawn_mob("troll", e.cell + Vector2i(2, y))
		blocker.brain = SimEntity.Brain.RETURN
		blocker.home = blocker.cell
	_advance(1)
	var walked_round := false
	for i in 200:
		Sim.advance()
		if Grid.chebyshev(hunter.cell, e.cell) <= 1:
			walked_round = true
			break
		for other: SimEntity in Sim.entities.values():
			if other.is_mob() and other != hunter:
				other.brain = SimEntity.Brain.IDLE
				other.brain_until = Sim.tick + 1000
				other.target = 0
	_check("pathing: a monster walks round what blocks the straight line", walked_round)


func _test_monster_scheduling() -> void:
	var e := _fresh(KNIGHT, FIELD)
	var near := _spawn_mob("troll", e.cell + Vector2i(8, 0))
	var asleep := _spawn_mob("troll", FIELDS)
	near.brain_until = Sim.tick
	asleep.brain_until = Sim.tick
	_advance(2)
	_check("monsters near a player think", near.brain != SimEntity.Brain.IDLE)
	_check("monsters with no player around sleep", asleep.brain == SimEntity.Brain.IDLE)
	Sim.teleport(e, Grid.find_free_cell(FIELDS + Vector2i(8, 0)), Vector2i.DOWN)
	_advance(2)
	_check("and wake when one arrives", asleep.brain != SimEntity.Brain.IDLE)
	# A corpse far from everyone still frees its spawn slot, so the world refills behind the players.
	Sim.brains._tables.append({"mob": "rat", "anchor": FIELD + Vector2i(0, 6), "radius": 1, "respawn": 40, "due": [Sim.tick] as Array[int]})
	Sim.brains._waiting[Sim.brains._tables.size() - 1] = true
	_advance(1)
	var rat: SimEntity = null
	for other: SimEntity in Sim.entities.values():
		if other.mob_id == "rat":
			rat = other
	_check("a spawn row fills its slot", rat != null and Sim.brains._waiting.is_empty())
	Sim.combat.apply_damage(rat, 9999, false, e)
	_check("a dead monster leaves a corpse", rat.life == SimEntity.Life.DEAD and Sim.entities.has(rat.id))
	_advance(Constants.ticks(Constants.CORPSE_S) + 1)
	_check("the corpse is cleared with no player near", not Sim.entities.has(rat.id))
	_advance(45)
	var again := 0
	for other: SimEntity in Sim.entities.values():
		if other.mob_id == "rat" and other.is_alive():
			again += 1
	_check("and the monster respawns after its respawn time", again == 1)


## The whole Mirage world is imported: every hunting ground can be walked, climbed, warped or sailed to
## from Emberton, and every wiki monster lives somewhere.
func _test_world_regions() -> void:
	var docks: Dictionary[Vector2i, Array] = {}
	for id: String in Db.npcs():
		var routes: Dictionary = Db.npc(id).get("ferry", {})
		if not routes.is_empty():
			docks[Db.cell(Db.npc(id).cell)] = routes.values().map(func(route: Dictionary) -> Vector2i: return Db.cell(route.cell))
	var seen: Dictionary[Vector2i, bool] = {}
	var reached: Dictionary[String, bool] = {}
	var queue: Array[Vector2i] = [Grid.spawn_of("emberton")]
	var steps: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		if seen.has(cell) or not Grid.is_walkable(cell):
			continue
		seen[cell] = true
		reached[Grid.map_id_at(cell)] = true
		var warp := Grid.warp_at(cell)
		if not warp.is_empty():
			queue.append(warp.cell)
		for step in steps:
			queue.append(cell + step)
			if docks.has(cell + step):
				queue.append_array(docks[cell + step])
	var cut_off: Array[String] = []
	var living: Dictionary[String, bool] = {}
	for map: Dictionary in Grid.maps():
		var spawns: Array = map.get("npc_spawns", [])
		if not spawns.is_empty() and not reached.has(str(map.id)):
			cut_off.append(str(map.id))
		for row: Dictionary in spawns:
			living[str(row.mob)] = true
	if not cut_off.is_empty():
		print("  cut off: ", cut_off)
	_check("world: every hunting ground is reachable from Emberton", cut_off.is_empty())
	var homeless: Array = Db.mobs().keys().filter(func(id: String) -> bool: return not id.begins_with("_") and not living.has(id))
	if not homeless.is_empty():
		print("  no spawn: ", homeless)
	_check("world: every wiki monster has a home", homeless.is_empty())
	_check("world: 49 hunting grounds, as the wiki lists", Grid.maps().filter(func(map: Dictionary) -> bool: return not (map.get("npc_spawns", []) as Array).is_empty()).size() == 49)
	_check("world: Hidden Grove's portal leads into the Creeping Caverns", str(Grid.warp_at(Vector2i(483, 350)).get("map", "")) == "creeping_caverns")
	_check("wiki: the Blind Cyclops rows to Braconis for 5 Giant Toes", str(Db.npc("blind_cyclops").ferry.braconis.item) == "giant_toe" and int(Db.npc("blind_cyclops").ferry.braconis.cost) == 5)
	for id: String in ["hedge", "parker", "shell"]:
		_check("wiki: enchanter %s stands in the imported world" % id, Grid.is_walkable(Db.cell(Db.npc(id).cell)))


## The shipped spawn tables (tools/place_spawns.py): every point stands on ground a monster may hold.
func _test_spawn_tables() -> void:
	Sim.start(4242)
	var rows := 0
	var bad_ground := 0
	var unknown := 0
	var thin: Array[String] = []
	for map: Dictionary in Grid.maps():
		var spawns: Array = map.get("npc_spawns", [])
		rows += spawns.size()
		for row: Dictionary in spawns:
			var anchor := Db.cell(row.anchor)
			if not Grid.is_walkable(anchor) or Grid.is_safe_cell(anchor) or Grid.map_id_at(anchor) != str(map.id) \
					or not Grid.warp_at(anchor).is_empty():
				bad_ground += 1
			if Db.mob(str(row.mob)).is_empty():
				unknown += 1
		# The smallest wiki regions (Hidden Grove, Skittering Tunnel, King's End) hold about a dozen.
		if not spawns.is_empty() and spawns.size() < 10:
			thin.append(str(map.id))
	_check("spawns: every point is walkable, unsafe ground of its own map", bad_ground == 0)
	_check("spawns: every row names a wiki monster", unknown == 0)
	_check("spawns: no hunting ground is nearly empty", thin.is_empty())
	Occupancy.clear()
	Sim.advance()
	var alive := 0
	for other: SimEntity in Sim.entities.values():
		if other.is_mob():
			alive += 1
	_check("spawns: the whole world fills on the first tick", alive == rows and rows > 1000)
	var started := Time.get_ticks_usec()
	for i in 200:
		Sim.advance()
	var per_tick_ms := (Time.get_ticks_usec() - started) / 200000.0
	_check("spawns: a full, playerless world costs under 5 ms a tick", per_tick_ms < 5.0)


## Mirage: water (BLOCKED) cannot be walked but can be shot across; only walls stop a missile.
func _test_shots_over_water() -> void:
	var bank := Vector2i(-1, -1)
	var area := Grid.map_by_id("carlislian_fields").bounds as Rect2i
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x - 2):
			var cell := Vector2i(x, y)
			if Grid.is_walkable(cell) and not Grid.is_safe_cell(cell) and Grid.zone_type(cell + Vector2i.RIGHT) == Grid.Zone.BLOCKED \
					and Grid.is_walkable(cell + Vector2i(2, 0)) and not Grid.is_safe_cell(cell + Vector2i(2, 0)) \
					and Grid.warp_at(cell).is_empty() and Grid.warp_at(cell + Vector2i(2, 0)).is_empty():
				bank = cell
				break
		if bank.x >= 0:
			break
	if bank.x < 0:
		_check("water: Carlislian Fields has a one-tile stream to shoot across", false)
		return
	var e := _fresh(RANGER, bank)
	var rat := _spawn_mob("rat", bank + Vector2i(2, 0))
	rat.brain = SimEntity.Brain.IDLE
	rat.brain_until = Sim.tick + 1000
	_check("water: the target stands across one tile of water", e.cell == bank and rat.cell == bank + Vector2i(2, 0))
	Sim.combat.launch(e, rat.cell, 9999.0, "physical", "distance", Constants.RANGED_TILES)
	var hit := false
	for i in 6:
		Sim.combat.update()
		if not _named(&"hit").is_empty() or not _named(&"missed").is_empty():
			hit = true
	_check("water: an arrow flies over it and reaches the target", hit)


func _test_spells() -> void:
	var k := _fresh(KNIGHT, FIELD)
	_check("wiki: no spells at level 1", Sim.spells.known(k).is_empty())
	k.level = 15
	_check("wiki: a level 15 Knight knows Throwing Axe, Devastate and Execute",
			Sim.spells.known(k).has("throwing_axe") and Sim.spells.known(k).has("devastate") and Sim.spells.known(k).has("execute"))
	k.rebuild_gear()
	k.mp = k.max_mp()
	var troll := _spawn_mob("troll", k.cell + Vector2i.RIGHT)
	k.target = troll.id
	_check("wiki: Devastate hits the target", Sim.spells.cast(k, "devastate") and troll.hp < troll.max_hp())
	_check("wiki: spells cost their mana", k.mp == k.max_mp() - 10)
	_check("Mirage: the spell words float over the caster", _named(&"verbalise").any(func(ev: Array) -> bool:
		return ev[1][0] == k.id and ev[1][2] == "spell"))
	var before := k.hotbar[Constants.HOTBAR_ITEM_SLOTS]
	Sim.spells.set_hotbar(k, Constants.HOTBAR_ITEM_SLOTS, "throwing_axe" if before != "throwing_axe" else "")
	_check("wiki: spells cannot be changed in combat", Sim.in_combat(k) and k.hotbar[Constants.HOTBAR_ITEM_SLOTS] == before)
	_check("wiki: the 1 s global cooldown blocks the next spell", not Sim.spells.cast(k, "throwing_axe"))
	_advance(Constants.ticks(Constants.GLOBAL_COOLDOWN_S))
	_check("wiki: Execute needs the target below 20% health", not Sim.spells.cast(k, "execute"))
	troll.hp = 5
	_check("wiki: and works once it is", Sim.spells.cast(k, "execute") and not troll.is_alive())
	_check("Mirage: the combat icon is on while fighting", _named(&"status").back()[1][0] == true)
	_advance(Constants.ticks(Constants.GLOBAL_COOLDOWN_S))
	var mob := _spawn_mob("troll", k.cell + Vector2i(0, 1))
	k.target = mob.id
	k.mp = k.max_mp()
	k.cooldowns.erase("devastate")
	_check("wiki: say the incantation to cast", Sim.spells.cast_words(k, "evasto") and mob.hp < mob.max_hp())
	_check("wiki: Devastate's cooldown is 4 s", int(k.cooldowns.devastate) - Sim.tick == 80)
	k.level = 25
	k.rebuild_gear()
	k.mp = k.max_mp()
	_advance(Constants.ticks(Constants.GLOBAL_COOLDOWN_S))
	var a := _spawn_mob("butterfly", k.cell + Vector2i(-1, 0))
	var b := _spawn_mob("butterfly", k.cell + Vector2i(-1, -1))
	Sim.spells.cast(k, "whirlwind")
	_check("wiki: Whirlwind hits every adjacent enemy", (a.hp < a.max_hp() or not a.is_alive()) and (b.hp < b.max_hp() or not b.is_alive()))

	var r := _fresh(RANGER, FIELD)
	r.level = 10
	r.rebuild_gear()
	r.mp = r.max_mp()
	var t := _spawn_mob("troll", r.cell + Vector2i(3, 0))
	r.target = t.id
	Sim.spells.cast(r, "volley")
	_check("wiki: Volley spends 3 arrows", int(r.equipment.off_hand.count) == 997)

	var shaman := _fresh(MAGE, FIELD)
	var ally := Sim.join_player(2, Members.hero(KNIGHT), FIELD + Vector2i(2, 0))
	shaman.class_id = "shaman"
	shaman.level = 5
	shaman.rebuild_gear()
	shaman.mp = shaman.max_mp()
	ally.hp = 1
	shaman.target = ally.id
	_check("wiki: Healing Hands heals an ally", Sim.spells.cast(shaman, "healing_hands") and ally.hp > 1)
	var s := _fresh(MAGE, FIELD)
	s.level = 10
	s.rebuild_gear()
	s.mp = s.max_mp()
	_check("wiki: conjuring a rune needs a Blank Rune", not Sim.spells.cast(s, "conjure_light_mana_missile"))
	s.inventory.add(Items.make("blank_rune"))
	_check("wiki: and makes 3 Light Mana Missiles", Sim.spells.cast(s, "conjure_light_mana_missile")
			and s.inventory.count("light_mana_missile") == 3 and s.inventory.count("blank_rune") == 0)


func _test_runes() -> void:
	var m := _fresh(MAGE, FIELD)
	m.inventory.add(Items.make("light_mana_missile", 3))
	var troll := _spawn_mob("troll", m.cell + Vector2i(2, 0))
	m.target = troll.id
	Sim.items.use(m, _slot_of(m, "light_mana_missile"))
	_check("wiki: Light Mana Missile needs Magic 25", m.inventory.count("light_mana_missile") == 3)
	m.skills.magic.level = 25
	m.rebuild_gear()
	Sim.items.use(m, _slot_of(m, "light_mana_missile"))
	_check("wiki: a rune hits the target and spends a charge", troll.hp < troll.max_hp() and m.inventory.count("light_mana_missile") == 2)
	Sim.items.use(m, _slot_of(m, "light_mana_missile"))
	_check("wiki: runes share the global cooldown", m.inventory.count("light_mana_missile") == 2)


func _test_inventory() -> void:
	var bag := Inventory.new(4)
	_check("spec §7.3: potions stack to 99", bag.add(Items.make("health_vial", 99)) == 0 and bag.add(Items.make("health_vial", 50)) == 0)
	_check("a full stack spills into the next slot", int(bag.at(0).count) == 99 and int(bag.at(1).count) == 50)
	var quiver := Inventory.new(2)
	var arrows := Items.make("wooden_arrow")
	arrows.count = 1000
	_check("wiki: arrows stack to 1000", quiver.add(arrows) == 0 and int(quiver.at(0).count) == 1000)
	var split := Inventory.new(3)
	split.add(Items.make("health_vial", 7))
	split.split(0)
	_check("spec §7.3: split takes half rounded down", int(split.at(0).count) == 4 and int(split.at(1).count) == 3)
	var e := _fresh(KNIGHT, FIELD)
	_check("wiki: every vocation starts with 5 Weak Potions and 5 Meat", e.inventory.count("weak_potion") == 5 and e.inventory.count("meat") == 5)
	Sim.items.drop(e, _slot_of(e, "weak_potion"))
	_check("wiki: starting items are soulbound", e.inventory.count("weak_potion") == 5)
	e.hp = 1
	Sim.items.use(e, _slot_of(e, "weak_potion"))
	_check("wiki: a Weak Potion restores 50 health", e.hp == mini(51, e.max_hp()))
	var anvil := Items.make("chain_armour")
	for i in 20:
		e.inventory.add(Items.make("chain_armour"))
	_check("wiki: the weight cap stops looting", not Sim.items.fits_cap(e, anvil))
	var other := _fresh(MAGE, FIELD)
	var uid := Sim.items.spawn_ground(other.cell, Items.make("apple", 2), 99)
	Sim.items.pickup(other)
	_check("spec §10: someone else's loot is protected for a while", Sim.items.ground.has(uid))
	Sim.tick += Constants.ticks(Constants.LOOT_OWNER_S)
	Sim.items.pickup(other)
	_check("then anyone may take it", not Sim.items.ground.has(uid) and other.inventory.count("apple") == 2)


## Mirage's Stack Selector: sell, buy, deposit, withdraw, drop, trade and split take an amount. The server
## refuses amounts below 1 or of the wrong type and caps the rest at the stack.
func _test_stack_selector() -> void:
	var bag := Inventory.new(4)
	bag.add(Items.make("health_vial", 7))
	_check("split with an amount takes exactly that many", bag.split(0, 2) and int(bag.at(0).count) == 5 and int(bag.at(1).count) == 2)
	_check("a split must leave something behind", not bag.split(0, 5) and not bag.split(0, 0) and int(bag.at(0).count) == 5)
	_check("part of a stack moves onto an empty slot", bag.move(0, 2, 1) and int(bag.at(0).count) == 4 and int(bag.at(2).count) == 1)
	_check("and merges onto an equal stack", bag.move(0, 1, 3) and int(bag.at(0).count) == 1 and int(bag.at(1).count) == 5)
	bag.add(Items.make("apple", 3))
	_check("part of a stack never swaps with another item", not bag.move(1, 3, 2) and bag.at(3).id == "apple" and int(bag.at(1).count) == 5)
	_check("the whole stack still swaps", bag.move(1, 3, 5) and bag.at(3).id == "health_vial" and bag.at(1).id == "apple")

	var e := _fresh(KNIGHT, TOWN)
	e.inventory.add(Items.make("apple", 6))
	var apples := _slot_of(e, "apple")
	Sim.action(PLAYER, &"drop", [apples, 0])
	Sim.action(PLAYER, &"drop", [apples, -4])
	Sim.action(PLAYER, &"drop", [apples, 1.5])
	Sim.action(PLAYER, &"drop", [apples, 1, 1])
	_check("amounts below 1 or of the wrong type are refused", e.inventory.count("apple") == 6 and Sim.items.ground.is_empty())
	Sim.action(PLAYER, &"drop", [apples, 2])
	_check("drop leaves the rest of the stack", e.inventory.count("apple") == 4 and int(Sim.items.ground.values()[0].item.count) == 2)
	Sim.action(PLAYER, &"split", [apples, 1])
	_check("split with an amount through Sim", e.inventory.count("apple") == 4 and int(e.inventory.at(apples).count) == 3)
	Sim.action(PLAYER, &"move_item", [apples, Constants.INV_SLOTS - 1, 2])
	_check("move_item with an amount", int(e.inventory.at(apples).count) == 1 and int(e.inventory.at(Constants.INV_SLOTS - 1).count) == 2)

	e.money = 1000
	_talk_to(e, "marc")
	_choose(e, "shop")
	Sim.action(PLAYER, &"buy", ["stone_arrow", 3])
	_check("buy takes the chosen number of bundles", e.inventory.count("stone_arrow") == 300 and e.money == 1000 - 75)
	var money := e.money
	Sim.action(PLAYER, &"sell", [_slot_of(e, "stone_arrow"), 40])
	_check("sell takes part of a stack", e.inventory.count("stone_arrow") == 260 and e.money == money + Rules.shop_buy_price(25, 40, 100))
	money = e.money
	Sim.action(PLAYER, &"sell", [_slot_of(e, "stone_arrow"), 99999])
	_check("an amount past the stack sells only the stack", e.inventory.count("stone_arrow") == 0
			and e.money == money + Rules.shop_buy_price(25, 260, 100))

	_talk_to(e, "banker")
	_choose(e, "bank")
	e.inventory.add(Items.make("health_vial", 10))
	Sim.action(PLAYER, &"deposit", [_slot_of(e, "health_vial"), 4])
	_check("deposit takes part of a stack", e.bank.count("health_vial") == 4 and e.inventory.count("health_vial") == 6)
	Sim.action(PLAYER, &"withdraw", [0, 3])
	_check("withdraw takes part of a stack", e.bank.count("health_vial") == 1 and e.inventory.count("health_vial") == 9)
	Sim.action(PLAYER, &"withdraw", [0, 0])
	_check("withdraw refuses 0", e.bank.count("health_vial") == 1)
	Sim.action(PLAYER, &"withdraw", [0])
	_check("withdraw without an amount takes the whole stack", e.bank.count("health_vial") == 0 and e.inventory.count("health_vial") == 10)

	var a := _fresh(MAGE, FIELD)
	var b := Sim.join_player(2, Members.hero(RANGER), FIELD + Vector2i(2, 0))
	a.inventory.add(Items.make("apple", 5))
	Sim.social.request_trade(a, b)
	Sim.social.accept(b)
	Sim.action(PLAYER, &"trade_offer", [_slot_of(a, "apple"), 2])
	Sim.social.confirm_trade(a)
	Sim.social.confirm_trade(b)
	_check("trade moves only the amount offered", a.inventory.count("apple") == 3 and b.inventory.count("apple") == 2)
	Sim.social.request_trade(a, b)
	Sim.social.accept(b)
	var offered := _slot_of(a, "apple")
	Sim.action(PLAYER, &"trade_offer", [offered, 2])
	Sim.social.confirm_trade(b)
	Sim.items.drop(a, offered, 1)
	Sim.social.confirm_trade(a)
	_check("a partly offered stack that shrank still cancels the trade", a.inventory.count("apple") == 2 and b.inventory.count("apple") == 2)


func _test_equipment() -> void:
	var e := _fresh(KNIGHT, FIELD)
	e.inventory.add(Items.make("primitive_sword"))
	Sim.items.equip(e, _slot_of(e, "primitive_sword"))
	_check("wiki: a Primitive Sword needs Melee 15", e.equipment.main_hand.id == "spiked_club")
	e.skills.melee.level = 15
	e.rebuild_gear()
	Sim.items.equip(e, _slot_of(e, "primitive_sword"))
	_check("and is wielded once Melee is 15", e.equipment.main_hand.id == "primitive_sword" and e.inventory.count("spiked_club") == 1)
	_check("weapon attack feeds attack power", is_equal_approx(float(e.derived.attack), Rules.attack_power(4, 15)))
	e.inventory.add(Items.make("steel_axe"))
	Sim.items.equip(e, _slot_of(e, "steel_axe"))
	_check("wiki: axes need both hands", e.equipment.main_hand.id == "steel_axe" and not e.equipment.has("off_hand"))
	e.inventory.add(Items.make("iron_armour"))
	Sim.items.equip(e, _slot_of(e, "iron_armour"))
	_check("wiki: Iron Armour needs level 10", e.equipment.body.id == "cloth_shirt")
	e.level = 10
	e.rebuild_gear()
	Sim.items.equip(e, _slot_of(e, "iron_armour"))
	_check("wiki: armour adds to mitigation", e.equipment.body.id == "iron_armour" and float(e.gear.armour) >= 2.0)
	var dur := int(e.equipment.body.dur)
	for i in Constants.DURABILITY_PER_HITS:
		Sim.items.wear_on_hit(e)
	_check("spec §7.5: 1 durability per 300 hits taken", int(e.equipment.body.dur) == dur - 1)
	e.equipment.body.dur = 1
	Sim.items.wear_on_death(e)
	_check("spec §7.5: at 0 the item stops contributing", float(e.gear.get("armour", 0)) < 2.0)
	e.money = 100000
	Sim.items.repair_all(e)
	_check("spec §7.5: repairs restore it", int(e.equipment.body.dur) == int(Db.item("iron_armour").durability))
	_check("Mirage client: worn gear never changes the character's look", Sim.info(e).look == e.look)
	# A quiver that only partly fits in the bags stays where it is, whole.
	e.equipment.main_hand = Items.make("spiked_club")
	e.equipment.off_hand = Items.make("wooden_arrow", 800)
	for i in e.inventory.size():
		e.inventory.slots[i] = Items.make("spiked_club")
	e.inventory.slots[0] = Items.make("wooden_arrow", 600)
	Sim.items.unequip(e, "off_hand")
	_check("arrows that do not all fit are not unequipped (and not duplicated)",
			int(e.equipment.off_hand.count) == 800 and e.inventory.count("wooden_arrow") == 600)
	e.inventory.slots[1] = Items.make("steel_axe")
	Sim.items.equip(e, 1)
	_check("a two-handed weapon is refused while the off hand cannot go into the bags",
			e.equipment.main_hand.id == "spiked_club" and int(e.equipment.off_hand.count) == 800)
	# Thorns: a monster that dies on the reflected damage is still the wearer's kill.
	e.equipment.clear()
	e.rebuild_gear()
	e.gear.thorns = 1.0
	var mob := _spawn_mob("troll", Grid.find_free_cell(e.cell + Vector2i.RIGHT))
	mob.hp = 1
	var xp_before := e.xp
	Sim.combat._modifiers(mob, e, 5)
	_check("wiki Thorns: a kill by reflected damage gives its experience", mob.life == SimEntity.Life.DEAD and e.xp > xp_before)


func _test_loot() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var rolled := 0
	var mods_ok := true
	for i in 300:
		var drop := Items.roll("plain_ring", 1, rng)
		if not (drop.rolls as Dictionary).is_empty():
			rolled += 1
		mods_ok = mods_ok and (drop.mods as Array).size() == Items.MODS_PER_ITEM
	_check("wiki: drops roll primary and secondary stats", rolled > 200)
	_check("wiki: drops roll two bonus modifiers", mods_ok)
	var plain := Items.make("plain_ring")
	_check("wiki: shop stock has no rolls", (plain.rolls as Dictionary).is_empty() and (plain.mods as Array).is_empty())
	var fortified := Items.make("iron_helmet")
	fortified.mods = ["fortified"]
	_check("wiki: Fortified adds armour by item level", int(Items.stats_of(fortified).armour) == 1 + 1)
	var e := _fresh(KNIGHT, FIELD)
	var troll := _spawn_mob("troll", e.cell + Vector2i.RIGHT)
	var money_before := e.money
	_kill_for(e, troll)
	_check("Mirage: coins from a kill go straight to the purse", e.money > money_before)
	_check("Mirage: kills no longer scatter loot on the ground", Sim.items.ground.is_empty())
	var uid := Sim.items.spawn_bag(e, e.cell + Vector2i.RIGHT, [Items.make("apple", 3), Items.make("plain_ring")])
	_check("Mirage: a bag holding gear is an equipment bag", Sim.items.bags[uid].type == ItemDesk.BAG_EQUIPMENT)
	var other := SimEntity.new()
	other.id = 99
	other.cell = e.cell + Vector2i.DOWN
	Sim.items.take_loot(other, uid, [0])
	_check("Mirage: only the bag's owner can loot it", (Sim.items.bags[uid].items as Array).size() == 2)
	Sim.items.take_loot(e, uid, [0, 0, 7])
	_check("Take Selected takes each chosen item once", e.inventory.count("apple") == 3
			and (Sim.items.bags[uid].items as Array).size() == 1)
	Sim.items.take_loot(e, uid, [0])
	_check("an emptied bag shows as looted", Sim.items.bags[uid].type == ItemDesk.BAG_LOOTED)
	Sim.tick += Constants.ticks(Constants.LOOTED_BAG_S)
	Sim.items.update()
	_check("a looted bag fades", not Sim.items.bags.has(uid))


func _test_quests() -> void:
	var e := _fresh(MAGE, TOWN)
	_talk_to(e, "elder")
	_choose(e, "accept:town_1")
	_check("spec §11: accept makes it active", Sim.quests.state(e, "town_1") == QuestDesk.ACTIVE)
	Sim.teleport(e, FIELDS, Vector2i.DOWN)
	_check("spec §11: visit completes in Carlislian Fields", Sim.quests.state(e, "town_1") == QuestDesk.COMPLETE)
	Sim.teleport(e, TOWN, Vector2i.UP)
	_talk_to(e, "elder")
	_choose(e, "turnin:town_1")
	_check("spec §11: turn in pays money, experience and the item", Sim.quests.state(e, "town_1") == QuestDesk.TURNED_IN
			and e.money == 50 and e.inventory.count("health_vial") == 1 and e.xp > 0)
	_talk_to(e, "elder")
	_choose(e, "accept:town_2")
	Sim.teleport(e, FIELDS, Vector2i.UP)
	_talk_to(e, "ranger_captain")
	_choose(e, "deliver:town_2")
	_check("spec §11: delivering the letter completes it", Sim.quests.state(e, "town_2") == QuestDesk.TURNED_IN)
	e.level = 2
	_talk_to(e, "ranger_captain")
	_choose(e, "accept:field_1")
	for i in 6:
		Sim.quests.on_kill(e, "troll")
	_check("spec §11: kill quests count Trolls", Sim.quests.state(e, "field_1") == QuestDesk.COMPLETE)
	Sim.teleport(e, TOWN, Vector2i.UP)
	_talk_to(e, "elder")
	_choose(e, "accept:town_3")
	e.inventory.add(Items.make("troll_fur", 5))
	Sim.quests.on_inventory(e)
	_talk_to(e, "elder")
	_choose(e, "turnin:town_3")
	_check("spec §11: collect consumes the Troll Fur", e.inventory.count("troll_fur") == 0 and Sim.quests.state(e, "town_3") == QuestDesk.TURNED_IN)
	_test_lessons()


# materi basis data: jawaban dinilai server, skor dari baris yang dibaca, gerbang Wolverton B1
func _test_lessons() -> void:
	for quest_id: String in Db.quests():
		var quest := Db.quest(quest_id)
		if quest.type != "lesson":
			continue
		var steps: Array = Db.lesson(str(quest.get("lesson", ""))).get("steps", [])
		_check("lesson %s: every step has a right answer at a real NPC" % quest_id, not steps.is_empty() and steps.all(
			func(s: Dictionary) -> bool: return not Db.npc(str(s.at)).is_empty() and s.choices.any(func(c: Dictionary) -> bool: return c.ok)))
	var e := _fresh(MAGE, TOWN)
	_talk_to(e, "lyra")
	_choose(e, "accept:data_1")
	_answer_lesson(e, "data_1", false)
	_check("lesson: a wrong answer costs rows but no progress", Sim.quests.progress(e, "data_1") == 0 and int(e.quest_log.data_1.rows) > 0)
	_check("lesson: the same question comes back after a wrong answer", e.dialogue_actions.size() == 3 and e.dialogue_actions[0] == "lesson:data_1")
	for i in 3:
		_answer_lesson(e, "data_1", true)
	_check("lesson: right answers finish the lesson", Sim.quests.state(e, "data_1") == QuestDesk.COMPLETE)
	var stars := Sim.lessons.stars(e, "data_1")
	_talk_to(e, "lyra")
	_choose(e, "turnin:data_1")
	_check("lesson: a wrong answer drops the score below 3 stars", stars < 3)
	_check("lesson: turn in pays the stars bonus", Sim.quests.state(e, "data_1") == QuestDesk.TURNED_IN and e.money == 100 + 100 * (stars - 1) / 2)
	_check("lesson: Castle Wolverton (B1) is gated until Two-Phase Commit", not Sim.lessons.gate_open(e, "wolverton_b1") and Sim.lessons.gate_open(e, "castle_wolverton"))
	var hole := Vector2i(588, 417)
	for dir: Vector2i in Grid.STAIR_DIRS:
		if Grid.is_walkable(hole - dir) and Grid.warp_at(hole - dir).is_empty():
			Sim.teleport(e, hole - dir, dir)
			_advance(Constants.BASE_STEP_TICKS)
			Sim.try_step(PLAYER, dir, false)
			break
	_check("lesson: the gated hole holds no warp", e.cell == hole and e.pending_warp.is_empty())
	e.level = 3
	for quest_id in ["data_2", "data_3"]:
		_talk_to(e, "lyra")
		_choose(e, "accept:" + quest_id)
		for i in Sim.quests.goal(Db.quest(quest_id)):
			_answer_lesson(e, quest_id, true)
		_talk_to(e, "lyra")
		_choose(e, "turnin:" + quest_id)
	_check("lesson: replication visits all three nodes", Db.lesson("replikasi").steps.map(func(s: Dictionary) -> String: return s.at).has("node_wolverton")
		and Sim.quests.state(e, "data_2") == QuestDesk.TURNED_IN)
	_check("lesson: a perfect run scores 3 stars", Sim.lessons.stars(e, "data_3") == 3 and Sim.lessons.gate_open(e, "wolverton_b1"))
	_talk_to(e, "odo")
	_choose(e, "accept:query_1")
	_talk_to(e, "odo")
	_check("lesson: index numbers come from the real items table", e.dialogue_actions.size() == 3
		and LessonDesk.fill("{n}/{log_n}") == "%d/%d" % [Db.items().size(), ceili(log(Db.items().size()) / log(2.0))])


# akun: login/sign up, slot hero, dan semua keputusan di authority (Net._handle_account)
func _test_accounts() -> void:
	AccountStore.prefix = "test_"
	var path := AccountStore.PATH % AccountStore.prefix
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var store := AccountStore.new()
	_check("account: the team account logs in with its password", store.log_in("MirageRealms@gmail.com ", "pass123").is_empty())
	_check("account: a wrong password is refused", not store.log_in("miragerealms@gmail.com", "pass124").is_empty())
	var team := store.heroes("miragerealms@gmail.com")
	_check("account: the team account's slots are the three members with their vocations", team.size() == 3
		and team.map(func(h: Dictionary) -> String: return h.id) == ["m1", "m2", "m3"]
		and team.map(func(h: Dictionary) -> String: return h.class) == ["mage", "ranger", "knight"]
		and team.map(func(h: Dictionary) -> int: return h.member) == [0, 1, 2])
	_check("account: sign up rejects a bad email and a short password", not store.sign_up("nope", "secret1").is_empty()
		and not store.sign_up("a@b.co", "123").is_empty())
	_check("account: sign up works once per email", store.sign_up("Tester@Example.com", "secret1").is_empty()
		and not store.sign_up("tester@example.com", "secret2").is_empty())
	_check("account: a new account has three empty slots", store.heroes("tester@example.com").all(func(h: Dictionary) -> bool: return h.is_empty()))
	_check("account: names are checked", not store.create_hero("tester@example.com", 0, "x", "mage", "male").is_empty()
		and not store.create_hero("tester@example.com", 0, "Bad_Name1", "mage", "male").is_empty())
	_check("account: a hero fills its slot", store.create_hero("tester@example.com", 1, "Aria Vale", "shaman", "female").is_empty()
		and str(store.heroes("tester@example.com")[1].name) == "Aria Vale" and store.heroes("tester@example.com")[1].level == 1)
	_check("account: a taken slot or name is refused", not store.create_hero("tester@example.com", 1, "Other One", "mage", "male").is_empty()
		and not store.create_hero("tester@example.com", 2, "aria vale", "mage", "male").is_empty())
	_check("account: passwords are stored only as salted hashes", not FileAccess.get_file_as_string(path).contains("secret1"))
	Net._accounts = null
	var peer := 77
	_check("account: entering before login is refused", not Net._handle_account(peer, &"enter", [0]).ok)
	_check("account: bad argument types are refused", not Net._handle_account(peer, &"login", [1, 2]).ok)
	var login := Net._handle_account(peer, &"login", ["tester@example.com", "secret1"])
	_check("account: login returns the hero slots", login.ok and (login.heroes as Array).size() == 3)
	_check("account: an empty slot cannot be entered", not Net._handle_account(peer, &"enter", [0]).ok)
	var enter := Net._handle_account(peer, &"enter", [1])
	_check("account: entering picks the account's own hero", enter.ok and str(enter.hero.name) == "Aria Vale" and int(enter.hero.member) == -1)
	var e := Sim.join_player(PLAYER + 5, enter.hero, Grid.spawn_of("journeys_dawn"))
	_check("account: a created hero joins with its vocation and gender", e.class_id == "shaman" and e.gender == "female" and e.display_name == "Aria Vale")
	Sim.leave_player(PLAYER + 5)
	for i in Net.MAX_LOGIN_FAILS:
		Net._handle_account(peer + 1, &"login", ["tester@example.com", "wrong%d" % i])
	_check("account: too many wrong passwords lock the connection", not Net._handle_account(peer + 1, &"login", ["tester@example.com", "secret1"]).ok)
	Net._sessions.clear()
	Net._accounts = null
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.path_for(str(enter.hero.id))))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	AccountStore.prefix = ""


# command developer hanya untuk hero admin (Vijaypal), ditolak untuk pemain lain
func _test_admin() -> void:
	var dev := _fresh(MAGE, TOWN)
	var other := Sim.join_player(PLAYER + 1, Members.hero(RANGER), FIELD)
	_check("admin: only the developer hero is an admin", Sim.admin.is_admin(dev) and not Sim.admin.is_admin(other))
	var other_cell := other.cell
	Sim.social.chat(other, "/tp kolasi")
	_check("admin: other players cannot teleport", other.cell == other_cell)
	Sim.social.chat(dev, "/tp kolasi")
	_check("admin: /tp map_id teleports to that map", Grid.map_id_at(dev.cell) == "kolasi")
	Sim.social.chat(dev, "/tp 481 321")
	_check("admin: /tp x y teleports to the cell", Grid.chebyshev(dev.cell, Vector2i(481, 321)) <= 2)
	Sim.social.chat(dev, "/goto Maria")
	_check("admin: /goto moves next to a player", Grid.chebyshev(dev.cell, other.cell) <= 2)
	Sim.social.chat(dev, "/give health_vial 3")
	Sim.social.chat(dev, "/level 50")
	_check("admin: /give and /level", dev.inventory.count("health_vial") >= 3 and dev.level == 50 and dev.hp == dev.max_hp())
	var mobs_before := Sim.entities.values().filter(func(x: SimEntity) -> bool: return x.is_mob()).size()
	Sim.social.chat(dev, "/spawn troll 2")
	_check("admin: /spawn places monsters", Sim.entities.values().filter(func(x: SimEntity) -> bool: return x.is_mob()).size() == mobs_before + 2)
	Sim.leave_player(PLAYER + 1)


func _answer_lesson(e: SimEntity, quest_id: String, correct: bool) -> void:
	var steps: Array = Db.lesson(str(Db.quest(quest_id).lesson)).steps
	var step: Dictionary = steps[Sim.quests.progress(e, quest_id)]
	_talk_to(e, str(step.at))
	var pick := -1
	for i in step.choices.size():
		if bool(step.choices[i].ok) == correct and pick < 0:
			pick = i
	Sim.npcs.choose(e, pick)


## Wiki Hog: the Ice enchanter in Cyclopian Lands, gear level 30-100, Ice Shards for weapons.
func _test_enchanting() -> void:
	var e := _fresh(KNIGHT, FIELD)
	var weapon_id := ""
	var helmet_id := ""
	for id: String in Db.items():
		var tpl := Items.template(id)
		var level := Items.item_level(id)
		if level >= 30 and level <= 100 and weapon_id.is_empty() and tpl.get("slot", "") == "main_hand" and tpl.get("weapon", "") == "sword":
			weapon_id = id
		if level >= 30 and level <= 100 and helmet_id.is_empty() and tpl.get("slot", "") == "head":
			helmet_id = id
	e.inventory.add(Items.make(weapon_id))
	e.inventory.add(Items.make(helmet_id))
	e.inventory.add(Items.make("blue_ear", Items.enchant_cost(helmet_id)))
	_talk_to(e, "hog")
	_choose(e, "enchant")
	_check("wiki Hog: lists the carried gear that qualifies", e.dialogue_actions.size() == 3)
	var weapon_slot := _slot_of(e, weapon_id)
	_choose(e, "enchant_item:%d" % weapon_slot)
	_check("Mirage: no Ice Shards, no weapon enchant", str(e.inventory.at(weapon_slot).get("enchant", "")) == "")
	e.inventory.add(Items.make("ice_shard", Items.enchant_cost(weapon_id)))
	_talk_to(e, "hog")
	_choose(e, "enchant")
	_choose(e, "enchant_item:%d" % weapon_slot)
	_check("wiki Elements: an enchanted weapon takes the enchanter's element",
			Items.element_of(e.inventory.at(weapon_slot)) == "ice" and e.inventory.count("ice_shard") == 0)
	_talk_to(e, "hog")
	_choose(e, "enchant")
	_choose(e, "enchant_item:%d" % _slot_of(e, helmet_id))
	# Straight onto the paperdoll: equip rules (level 30 gear on a level 1 knight) are tested elsewhere.
	e.equipment["main_hand"] = e.inventory.take_at(_slot_of(e, weapon_id))
	e.equipment["head"] = e.inventory.take_at(_slot_of(e, helmet_id))
	e.rebuild_gear()
	var base := float(e.vocation().get("resist", {}).get("ice", 0.0))
	_check("Mirage client: the weapon swings Ice once equipped", e.element == "ice")
	_check("wiki Elements: an enchanted helmet adds Ice resist", is_equal_approx(float(e.derived.resist.ice), base + Constants.ENCHANT_RESIST))


func _test_npcs() -> void:
	var e := _fresh(RANGER, TOWN)
	e.money = 1000
	_talk_to(e, "marc")
	_choose(e, "shop")
	_check("wiki: Marc's archery shop opens", not _named(&"shop").is_empty())
	var arrows := int(e.equipment.off_hand.count)
	Sim.action(PLAYER, &"buy", ["stone_arrow", 1])
	_check("wiki: 100 Stone Arrows for 25 copper", e.inventory.count("stone_arrow") == 100 and e.money == 975)
	Sim.action(PLAYER, &"sell", [_slot_of(e, "stone_arrow"), 100])
	_check("spec §8: sold back at 30%", e.money == 975 + Rules.shop_buy_price(25, 100, 100))
	_check("selling arrows can't print money", e.money < 1000 and int(e.equipment.off_hand.count) == arrows)
	var money := e.money
	_talk_to(e, "fitch")
	_choose(e, "shop")
	Sim.action(PLAYER, &"buy", ["wooden_shield", 1])
	_check("wiki: Fitch sells a Wooden Shield for 2 silver", e.inventory.count("wooden_shield") == 1 and e.money == money - 200)
	Sim.action(PLAYER, &"sell", [_slot_of(e, "weak_potion"), 1])
	_check("soulbound items can't be sold", e.inventory.count("weak_potion") == 5)
	e.hp = 1
	_talk_to(e, "temple")
	_choose(e, "heal")
	_check("the temple heals for free below level 5", e.hp == e.max_hp())
	_talk_to(e, "banker")
	_choose(e, "bank")
	Sim.action(PLAYER, &"deposit", [_slot_of(e, "wooden_shield")])
	_check("the banker stores items", e.bank.count("wooden_shield") == 1)
	Sim.action(PLAYER, &"withdraw", [0])
	_check("and gives them back", e.inventory.count("wooden_shield") == 1)
	_talk_to(e, "elder")
	_check("dialogue offers the first quest", e.dialogue_actions.has("accept:town_1"))


func _test_chat_and_party() -> void:
	var a := _fresh(MAGE, FIELD)
	var b := Sim.join_player(2, Members.hero(RANGER), FIELD + Vector2i(2, 0))
	Sim.join_player(3, Members.hero(KNIGHT), TOWN)
	_events.clear()
	Sim.social.chat(a, "hello")
	_check("spec §12.1: local chat reaches players within 20 tiles", _named(&"chat").size() == 1)
	_events.clear()
	Sim.social.chat(a, "/g hi all")
	_check("spec §12.1: /g is global", _named(&"chat")[0][1][1] == "global")
	var c: SimEntity = Sim.entities[3]
	Sim.action(a.id, &"party_start", [])
	_check("Mirage party: Start a party makes a party of one, led by its founder", a.party != 0 and Sim.social.is_party_leader(a))
	_events.clear()
	Sim.action(a.id, &"party_invite", [b.display_name])
	var invites := _named(&"party_invites")
	_check("Mirage party: an invitation shows in the invited player's Invites list",
			b.party == 0 and invites.size() == 1 and invites[0][1][0].size() == 1 and int(invites[0][1][0][0].party) == a.party)
	_check("Mirage party: the pane lists invited heroes", (_named(&"party")[-1][1][0].invited as Array).size() == 1)
	Sim.action(c.id, &"party_join", [a.party])
	_check("Mirage party: nobody joins without an invitation", c.party == 0)
	Sim.action(a.id, &"party_revoke", [b.id])
	Sim.action(b.id, &"party_join", [a.party])
	_check("Mirage party: a revoked invitation no longer admits", b.party == 0)
	Sim.social.chat(a, "/invite %s" % b.display_name)
	Sim.social.accept(b)
	_check("Mirage party: invite and join form a party", a.party != 0 and a.party == b.party)
	Sim.action(b.id, &"party_invite", [c.id])
	_check("Mirage party: only the leader invites", Sim.social.party_invites_of(c).is_empty())
	_events.clear()
	Sim.action(a.id, &"party_promote", [b.id])
	_check("Mirage party: the leader can hand the party over", Sim.social.is_party_leader(b) and not Sim.social.is_party_leader(a))
	_check("Mirage party: everyone is told who leads now", _named(&"system").any(func(e: Array) -> bool:
		return str(e[1][0]).ends_with("now the party leader.")))
	Sim.action(a.id, &"party_kick", [b.id])
	_check("Mirage party: a member cannot kick", b.party == a.party)
	Sim.action(b.id, &"party_promote", [a.id])
	_check("Mirage party: experience bonus is 5% per extra member, at most 25%",
			is_equal_approx(SocialDesk.party_bonus(1), 0.05) and is_equal_approx(SocialDesk.party_bonus(9), 0.25))
	var mob := _spawn_mob("troll", Grid.find_free_cell(FIELD + Vector2i(0, 2)))
	mob.experience = 40
	Sim.combat.apply_damage(mob, 1, false, b)
	a.xp = 0
	b.xp = 0
	_kill_for(a, mob)
	_check("Mirage party: experience is split equally, +5% when the other member also hit", a.xp == 21 and b.xp == 21)
	mob = _spawn_mob("troll", Grid.find_free_cell(FIELD + Vector2i(0, 2)))
	mob.experience = 40
	a.xp = 0
	b.xp = 0
	_kill_for(a, mob)
	_check("Mirage party: no bonus for a member who was not involved", a.xp == 20 and b.xp == 20)
	Occupancy.place(a.id, JERICHO)
	a.cell = JERICHO
	Occupancy.place(b.id, JERICHO + Vector2i.RIGHT)
	b.cell = JERICHO + Vector2i.RIGHT
	_check("party members cannot hurt each other, even in a PvP zone", not Sim.combat.can_harm(a, b))
	Sim.action(a.id, &"party_kick", [b.id])
	_check("Mirage party: the leader kicks a member", b.party == 0 and a.party != 0)
	_check("out of the party, PvP rules apply again", Sim.combat.can_harm(a, b))
	Sim.action(a.id, &"party_invite", [b.id])
	Sim.leave_player(b.id)
	_check("an invitation ends when the invited player leaves the realm", (Sim.social._parties[a.party].invited as Array).is_empty())
	Sim.social.leave_party(a)
	_check("Mirage party: the party disbands when the last member leaves", a.party == 0 and Sim.social._parties.is_empty())


func _test_trade() -> void:
	var a := _fresh(MAGE, FIELD)
	var b := Sim.join_player(2, Members.hero(RANGER), FIELD + Vector2i(2, 0))
	a.inventory.add(Items.make("apple", 3))
	Sim.social.request_trade(a, b)
	Sim.social.accept(b)
	Sim.social.offer_item(a, _slot_of(a, "weak_potion"))
	_check("soulbound items can't be offered", a.inventory.count("weak_potion") == 5)
	Sim.social.offer_item(a, _slot_of(a, "apple"))
	Sim.social.confirm_trade(a)
	Sim.social.confirm_trade(b)
	_check("spec §8: both confirm: an atomic swap", a.inventory.count("apple") == 0 and b.inventory.count("apple") == 3)
	# The offered slot must still be what the other side saw when the trade goes through.
	a.inventory.add(Items.make("apple", 2))
	Sim.social.request_trade(a, b)
	Sim.social.accept(b)
	var offered := _slot_of(a, "apple")
	Sim.social.offer_item(a, offered)
	Sim.social.confirm_trade(b)
	a.inventory.add(Items.make("apple", 4))
	Sim.social.confirm_trade(a)
	_check("a stack that grew after it was offered cancels the trade (no duplicated items)",
			a.inventory.count("apple") == 6 and b.inventory.count("apple") == 3)
	a.inventory.add(Items.make("health_vial", 1))
	Sim.social.request_trade(a, b)
	Sim.social.accept(b)
	Sim.social.offer_item(a, _slot_of(a, "health_vial"))
	Sim.social.confirm_trade(b)
	Sim.items.move(a, _slot_of(a, "apple"), _slot_of(a, "health_vial"))
	Sim.social.confirm_trade(a)
	_check("swapping another item into an offered slot cancels the trade",
			a.inventory.count("health_vial") == 1 and b.inventory.count("health_vial") == 0 and b.inventory.count("apple") == 3)


## Mirage Friends pane and Character Details "Add Friend" / "Ignore".
func _test_friends() -> void:
	var a := _fresh(MAGE, FIELD)
	var b := Sim.join_player(2, Members.hero(RANGER), FIELD + Vector2i(2, 0))
	_events.clear()
	Sim.action(PLAYER, &"friend_add", [b.display_name.to_upper()])
	_check("a friend is added by full name, any case", a.friends == [b.display_name])
	var rows: Array = _named(&"friends")[-1][1][0]
	_check("the Friends pane shows them online with their level", rows.size() == 1 and rows[0].online and int(rows[0].level) == b.level)
	Sim.action(PLAYER, &"friend_add", ["Nobody Here"])
	Sim.action(PLAYER, &"friend_add", [a.display_name])
	Sim.action(PLAYER, &"friend_add", [42])
	Sim.action(PLAYER, &"friend_add", [b.display_name.get_slice(" ", 0) + "x"])
	_check("unknown, own, malformed and partial names are refused", a.friends.size() == 1)
	_events.clear()
	Sim.leave_player(2)
	rows = _named(&"friends")[-1][1][0]
	_check("a friend going offline updates the pane", _named(&"friends")[-1][3] == PLAYER and not rows[0].online)
	b = Sim.join_player(2, Members.hero(RANGER), FIELD + Vector2i(2, 0))
	_check("and coming back online too", _named(&"friends")[-1][1][0][0].online)
	Sim.save_player(a)
	var saved: Dictionary = SaveStore.load_save(a.member_id)
	_check("spec §13: the lists are saved with the character", saved.get("friends", []) == [b.display_name])

	Sim.action(2, &"ignore_add", [a.display_name])
	_check("ignore takes a name", b.ignored == [a.display_name])
	_events.clear()
	Sim.social.chat(a, "hello")
	Sim.social.chat(a, "/g hi all")
	_check("chat from an ignored hero never reaches the ignorer",
			_named(&"chat").size() == 2 and _named(&"chat").all(func(ev: Array) -> bool: return not (ev[4] as Array).has(2)))
	_events.clear()
	Sim.social.chat(a, "/w %s psst" % b.display_name)
	_check("nor does a whisper (the sender still sees theirs)", _named(&"chat").size() == 1 and _named(&"chat")[0][3] == PLAYER)
	Sim.action(PLAYER, &"party_invite", [2])
	Sim.action(PLAYER, &"trade_request", [2])
	_check("nor party or trade invitations", Sim.social.party_invites_of(b).is_empty() and not Sim.social._invites.has(2))
	Sim.action(2, &"friend_add", [a.display_name])
	_check("adding an ignored hero as a friend unignores them", b.friends == [a.display_name] and b.ignored.is_empty())
	Sim.action(PLAYER, &"ignore_add", [b.display_name])
	_check("ignoring a friend takes them off the Friends list", a.friends.is_empty() and a.ignored == [b.display_name])
	Sim.action(PLAYER, &"ignore_remove", [b.display_name.to_lower()])
	Sim.action(PLAYER, &"friend_remove", ["Nobody Here"])
	_check("unignore by name, any case", a.ignored.is_empty())
	var loaded := SimEntity.new()
	Sim.social.load_from(loaded, {"friends": ["Ok Name", "ok name", 7, "Bad!", "x"], "ignored": "nope"})
	_check("a tampered save keeps only valid, unique names", loaded.friends == ["Ok Name"] and loaded.ignored.is_empty())


func _test_guild() -> void:
	var a := _fresh(MAGE, FIELD)
	var b := Sim.join_player(2, Members.hero(RANGER), FIELD + Vector2i(2, 0))
	Sim.social.chat(a, "/guild create Mirage Devs MRD")
	_check("spec §12.3: a guild with a tag", a.guild == "Mirage Devs" and Sim.social.tag_of(a) == "MRD")
	Sim.social.chat(a, "/guild invite %s" % b.display_name)
	Sim.social.accept(b)
	_check("spec §12.3: members join by invite", b.guild == "Mirage Devs")


func _test_monster_spells() -> void:
	var e := _fresh(KNIGHT, FIELDS)
	var failed: Array[String] = []
	for mob_id: String in Db.mobs():
		for spell: String in Db.mob(mob_id).get("spells", []):
			e.life = SimEntity.Life.ALIVE
			e.hp = e.max_hp()
			var mob := Sim.brains.spawn(mob_id, Grid.find_free_cell(e.cell + Vector2i.RIGHT), -1)
			mob.hp = mob.max_hp() / 4
			Sim.brains._players.assign([e])
			if Grid.chebyshev(mob.cell, e.cell) != 1 or not Sim.brains.cast(mob, e, spell):
				failed.append("%s:%s" % [mob_id, spell])
			Sim.remove_entity(mob.id)
	_check("wiki: every monster spell lands from beside its target (failed: %s)" % [failed], failed.is_empty())


func _test_ferry() -> void:
	var e := _fresh(RANGER, TOWN)
	e.money = 600
	_talk_to(e, "kel")
	_choose(e, "ferry:gilead")
	_check("wiki: the Gilead route needs level 10", Grid.map_id_at(e.cell) != "gilead" and e.money == 600)
	e.level = 10
	e.money = 400
	_talk_to(e, "kel")
	_choose(e, "ferry:gilead")
	_check("wiki: Kel's fare to Gilead is 5 silver", Grid.map_id_at(e.cell) != "gilead" and e.money == 400)
	e.money = 600
	_talk_to(e, "kel")
	_choose(e, "ferry:gilead")
	_check("wiki: Kel sails to Gilead", Grid.map_id_at(e.cell) == "gilead" and e.money == 100)
	_talk_to(e, "lisa")
	var lisa_routes := ["ferry:emberton", "ferry:lorule_fortress", "ferry:kings_end", "ferry:isle_of_conquest"]
	_check("wiki: Lisa sails to Emberton, Lorule Fortress, King's End and Isle of Conquest",
			lisa_routes.all(func(action: String) -> bool: return e.dialogue_actions.has(action)) and e.dialogue_actions.size() == 5)
	e.level = 130
	_talk_to(e, "karon")
	_choose(e, "ferry:realm_of_loss")
	_check("wiki: Karon's fare to the Realm of Loss is 5 Chaos Fragments", Grid.map_id_at(e.cell) != "realm_of_loss")
	e.inventory.add(Items.make("chaos_fragments", 6))
	_talk_to(e, "karon")
	_choose(e, "ferry:realm_of_loss")
	_check("wiki: Karon sails to the Realm of Loss", Grid.map_id_at(e.cell) == "realm_of_loss" and e.inventory.count("chaos_fragments") == 1)


func _test_pvp() -> void:
	var spot := Grid.find_free_cell(JERICHO)
	var a := _fresh(KNIGHT, spot)
	var b := Sim.join_player(2, Members.hero(RANGER), spot + Vector2i(2, 0))
	var c := Sim.join_player(3, Members.hero(MAGE), spot + Vector2i(0, 2))
	_check("wiki: Jericho lets players fight", Sim.combat.can_harm(a, b))
	Sim.combat.apply_damage(b, 1, false, a)
	_check("wiki: hitting a peaceful player gives a white skull", a.skull == PvpDesk.Skull.WHITE and Sim.pvp.is_locked(a))
	_check("wiki: the PvP lock keeps you out of safe zones", Sim.pvp.blocks_step(a, TOWN))
	Sim.combat.apply_damage(a, 1, false, b)
	_check("wiki: defending yourself gives no skull", b.skull == PvpDesk.Skull.NONE and not Sim.pvp.is_locked(b))
	Sim.combat.apply_damage(a, 1, false, c)
	_check("wiki: hitting a skulled player unprovoked gives a yellow skull", c.pvp_yellow.has(a.id) and c.skull == PvpDesk.Skull.NONE)
	b.xp = 80
	Sim.combat.apply_damage(b, b.hp + 999, false, a)
	_check("wiki: an innocent victim loses the normal 12.5%", b.xp == 70)
	_check("wiki: an unjust kill counts and locks for 10 minutes", a.pvp_kills.size() == 1
			and a.pvp_lock_until >= Sim.tick + Constants.ticks(PvpDesk.LOCK_KILL_S) - 1)
	a.xp = 100
	Sim.combat.apply_damage(a, a.hp + 999, false, c)
	_check("wiki: a white skull loses 25% and the skull on death", a.xp == 75 and a.skull == PvpDesk.Skull.NONE)
	_check("wiki: a yellow skull ends when its target dies", c.pvp_yellow.is_empty())
	var now := Time.get_unix_time_from_system()
	c.pvp_kills = [now, now, now, now, now, now]
	_advance(Constants.ticks(Constants.DEAD_S) + 1)
	Sim.action(a.id, &"respawn", [])
	Sim.teleport(a, c.cell + Vector2i(1, 0), Vector2i.LEFT)
	Sim.combat.apply_damage(a, a.hp + 999, false, c)
	_check("wiki: 7 unjust kills in 7 days make an Outlaw", c.skull == PvpDesk.Skull.RED)
	c.xp = 100
	Sim.combat.apply_damage(c, c.hp + 999, false, null)
	_check("wiki: an Outlaw loses 50% and keeps the skull", c.xp == 50 and c.skull == PvpDesk.Skull.RED)


func _test_appearance() -> void:
	var knight := Outfits.default_look("knight", "male")
	_check("Mirage client: a Knight is body 1 + skin 0 + head 4, body tinted b4b4b4",
			knight.body == 1 and knight.skin == 0 and knight.head == 4 and knight.body_colour == "b4b4b4" and knight.back == Outfits.NONE)
	var shaman := Outfits.default_look("shaman", "female")
	_check("Mirage client: a Shaman has its own body, skin and default head", shaman.body == 123 and shaman.skin == 122 and shaman.head == 88)
	_check("wiki Outfits: 57 heads, 5 bodies, 51 back items, 72 colours", Outfits.entries("head").size() == 57
			and Outfits.entries("body").size() == 5 and Outfits.entries("back").size() == 51 and Outfits.colours().size() == 72)
	var e := _fresh(KNIGHT, TOWN)
	_check("a player joins with their vocation's look", e.look == Outfits.default_look("knight", e.gender) and Sim.info(e).look == e.look)
	var wanted := e.look.duplicate()
	wanted.head = 37
	Sim.action(PLAYER, &"set_appearance", [wanted])
	_check("wiki: the Knight Helmet needs level 40", e.look.head == 4)
	e.level = 40
	_events.clear()
	Sim.action(PLAYER, &"set_appearance", [wanted])
	_check("wiki: at level 40 a Knight can wear it, and everyone nearby sees it", e.look.head == 37 and not _named(&"look").is_empty())
	var staff := e.look.duplicate()
	staff.back = 107
	Sim.action(PLAYER, &"set_appearance", [staff])
	_check("wiki: a Knight can't carry a Mage's staff on the back", e.look.back == Outfits.NONE)
	var sword := e.look.duplicate()
	sword.back = 99
	Sim.action(PLAYER, &"set_appearance", [sword])
	_check("wiki: a level 10+ Knight can carry the Wooden Sword on the back", e.look.back == 99)
	var female_hair := e.look.duplicate()
	female_hair.head = 81
	Sim.action(PLAYER, &"set_appearance", [female_hair])
	_check("wiki: hairstyles follow gender", e.look.head == 37)
	var painted := e.look.duplicate()
	painted.body_colour = "123456"
	Sim.action(PLAYER, &"set_appearance", [painted])
	_check("only the client's 72 colours can be painted", e.look.body_colour == "b4b4b4")
	painted.body_colour = "d30000"
	Sim.action(PLAYER, &"set_appearance", [painted])
	_check("a palette colour paints the body", e.look.body_colour == "d30000")
	Sim.save_player(e)
	var saved := e.look.duplicate()
	Sim.stop()
	Occupancy.clear()
	Sim.start(4242)
	var back := Sim.join_player(PLAYER, Members.hero(KNIGHT), TOWN)
	_check("the look is saved with the character", back.look == saved)


func _test_emotes() -> void:
	var e := _fresh(RANGER, TOWN)
	Sim.action(PLAYER, &"emote_state", ["chatting"])
	_check("Mirage emote: typing shows the chat bubble to everyone", e.emote == "chatting" and Sim.info(e).emote == "chatting")
	Sim.action(PLAYER, &"emote_state", ["teleport"])
	_check("a client can't claim any other emote", e.emote == "chatting")
	Sim.action(PLAYER, &"emote_state", [""])
	_talk_to(e, "marc")
	_check("Mirage emote: talking to an NPC", e.emote == "npc_interaction")
	Sim.action(PLAYER, &"close_npc", [])
	_talk_to(e, "banker")
	_check("Mirage emote: at the bank", e.emote == "bank")
	Sim.action(PLAYER, &"close_npc", [])
	_check("the emote clears when the pane closes", e.emote == "")
	e.skull = PvpDesk.Skull.WHITE
	Sim.refresh_emote(e)
	_check("Mirage emote: a white skull shows over a white-skulled player", e.emote == "white_skull")


func _test_save_round_trip() -> void:
	var e := _fresh(KNIGHT, FIELD)
	e.money = 777
	Sim.train(e, "melee", 500)
	Sim.save_player(e)
	var melee := e.skill("melee")
	var cell := e.cell
	Sim.stop()
	Occupancy.clear()
	Sim.start(4242)
	var back := Sim.join_player(PLAYER, Members.hero(KNIGHT), TOWN)
	_check("spec §13: a rejoin restores money, skills and position", back.money == 777 and back.skill("melee") == melee and back.cell == cell)
	_check("spec §13: and the equipment", back.equipment.main_hand.id == "spiked_club")
	Sim.stop()
	SaveStore.write(e.member_id, Vector2i(500, -3), Vector2i.DOWN, 0, {"level": 1, "skills": {}, "inventory": []})
	Occupancy.clear()
	Sim.start(4242)
	var repaired := Sim.join_player(PLAYER, Members.hero(KNIGHT), TOWN)
	_check("spec §13: an out-of-bounds save is repaired to the start cell", Grid.chebyshev(repaired.cell, TOWN) <= 2)


## The Data Realm (sim/data_desk.gd): the three database lessons, played through their dialogue choices.
func _test_data_realm() -> void:
	var e := _fresh(KNIGHT, FIELD)
	var data: DataDesk = Sim.data
	var missing := 0
	for obj: Dictionary in Db.data_realm().objects:
		if data.entity(str(obj.key)) == null:
			missing += 1
	_check("data realm: every object of the room is in the world", missing == 0)
	data.enter(e)
	_check("data realm: entering lands on walkable ground inside it", data.in_realm(e) and Grid.is_walkable(e.cell))
	var regions: Array[String] = ["emberton", "carlislian", "wolverton"]
	# Fragmentation: each region's fragment on its own node reads with no latency.
	for region in regions:
		data.choose(e, data.entity("archive"), "take|" + region)
		data.choose(e, data.entity("node_" + region), "store")
	data.choose(e, data.entity("operator_a"), "run_queries")
	var st := data.state(e)
	var local := (st.failed as Array).is_empty()
	for region in regions:
		local = local and int((st.latency as Dictionary).get(region, -1)) == 0
	_check("data realm: fragments on their own nodes are read locally (latency 0)", local)
	data.choose(e, data.entity("operator_a"), "fail_node")
	_check("data realm: without replication a dead node fails its queries", (st.failed as Array) == ["wolverton"])
	data.choose(e, data.entity("node_wolverton"), "restore")
	data.choose(e, data.entity("node_emberton"), "replicate")
	data.choose(e, data.entity("operator_a"), "fail_node")
	_check("data realm: with replication the query fails over to a live replica",
			(st.failed as Array).is_empty() and int((st.latency as Dictionary).get("wolverton", 0)) > 0)
	data.choose(e, data.entity("node_emberton"), "update")
	_check("data realm: an update leaves the dead node a version behind",
			int(st.nodes.emberton.version) == int(st.nodes.carlislian.version) and int(st.nodes.wolverton.version) < int(st.nodes.emberton.version))
	data.choose(e, data.entity("node_wolverton"), "restore")
	_check("data realm: the restored node catches up", int(st.nodes.wolverton.version) == int(st.nodes.emberton.version))
	# Query optimisation: a sequential scan reads every shelf, the index three pages.
	data.choose(e, data.entity("librarian"), "start_scan")
	for shelf in range(1, 11):
		data.choose(e, data.entity("scan_%d" % shelf), "scan")
	_check("data realm: the full scan reads 300 rows", int(st.explain.scan) == 300)
	data.choose(e, data.entity("librarian"), "start_index")
	data.choose(e, data.entity("leaf_0_2"), "leaf")
	_check("data realm: a leaf cannot be read before the root and its branch", int(st.rows) == 0 and not bool(st.found))
	data.choose(e, data.entity("idx_root"), "index")
	data.choose(e, data.entity("idx_1"), "index")
	data.choose(e, data.entity("idx_0"), "index")
	data.choose(e, data.entity("leaf_0_2"), "leaf")
	_check("data realm: the index scan reads 3 rows", int(st.explain.index) == 3 and bool(st.found))
	# Two-phase commit: all three operators vote YES, the gate opens, the chest pays once.
	var money := e.money
	data.choose(e, data.entity("reward"), "claim")
	_check("data realm: the chest stays shut before a COMMIT", e.money == money)
	data.choose(e, data.entity("coordinator"), "txn_start")
	_check("data realm: starting a transaction sends PREPARE", str(data.txn().phase) == "prepare" and not data.gate_open())
	var committed := false
	for i in 300:
		Sim.advance()
		committed = committed or str(data.txn().phase) == "committed"
	_check("data realm: three YES votes COMMIT and open the gate", committed and data.gate_open())
	data.choose(e, data.entity("reward"), "claim")
	data.choose(e, data.entity("reward"), "claim")
	_check("data realm: the chest pays its reward once", e.money == money + int(Db.data_realm().reward_money))
	# The result stays on the crystal a few seconds before a new transaction may start.
	_advance(Constants.ticks(5.0))
	data.choose(e, data.entity("coordinator"), "txn_start_fail")
	var aborted := false
	var wrongly_committed := false
	for i in 300:
		Sim.advance()
		aborted = aborted or str(data.txn().phase) == "aborted"
		wrongly_committed = wrongly_committed or str(data.txn().phase) == "committed"
	_check("data realm: one NO vote rolls the transaction back", aborted and not wrongly_committed)
	_advance(Constants.ticks(float(Db.data_realm().gate_open_s)))
	_check("data realm: the gate closes again", not data.gate_open())
	# Through the real player path: talk to the exit portal and take its first choice.
	var portal := data.entity("portal_exit")
	Sim.teleport(e, Grid.find_free_cell(portal.cell), Vector2i.DOWN)
	Sim.action(PLAYER, &"talk", [portal.id])
	Sim.action(PLAYER, &"choose", [0])
	_check("data realm: the portal's dialogue choice leads back to Emberton", Grid.map_id_at(e.cell) == "emberton")


func _check(label: String, ok: bool) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_failures += 1
