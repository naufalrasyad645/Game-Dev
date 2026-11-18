extends Node
const DATA_DESK_SCRIPT := preload("res://sim/data_desk.gd")
## Authoritative game simulation (autoload "Sim"). Runs in the solo game and on the host, never on a
## client. Owns every SimEntity and advances the world at the 20 Hz tick (design spec §1.2).
## It renders nothing: every change leaves as an `event`, and Net delivers each event to the players
## allowed to see it (scope). The game scene draws only what those events describe.
## Rules follow the Mirage Realms wiki where it has data and the design spec where it doesn't; they are
## split into desks: combat, monsters, items, spells, NPCs, quests and social.

signal event(name: StringName, args: Array, scope: Scope, subject: int, recipients: Array)

## Who receives an event: everyone who can see `subject`, only the player `subject`, everybody, or an
## explicit list of player ids.
enum Scope { VISIBLE, OWNER, ALL, LIST }

## Entity id ranges: players use network peer ids (>= 1), members -100.., NPCs -500.., monsters -1000...
const NPC_ID_BASE := -500
const MOB_ID_BASE := -1000
## Radius cadangan saat tile tujuan masuk dunia penuh atau tidak bisa diinjak.
const JOIN_SEARCH_RADIUS := 48
const LIFE_NAMES: Array[String] = ["alive", "dead", "ghost"]
## Mirage creature emotes (client enum AHXnlQ8L2gWGxpmXW -> emote-N): one status icon beside the name.
const EMOTES: Dictionary[String, int] = {
	"chatting": 0, "npc_interaction": 1, "trade_request": 2, "game_menu": 3, "inventory": 4, "disconnected": 5,
	"retreat": 6, "bank": 7, "white_skull": 8, "yellow_skull": 9, "red_skull": 10, "sign": 11, "party_leader": 12,
	"party_member": 13, "party_invitee": 14, "party_inviter": 15, "black_skull": 16,
}
## Emotes a client may claim for itself; everything else the server works out.
const UI_EMOTES: Array[String] = ["", "chatting", "inventory", "game_menu"]

var running := false
var tick := 0
var rng := RandomNumberGenerator.new()
var entities: Dictionary[int, SimEntity] = {}
## The players among `entities`, kept apart: most per-tick work is about them, not the monsters.
var players: Array[SimEntity] = []
var combat: Combat
var brains: MobBrain
var items: ItemDesk
var spells: SpellDesk
var npcs: NpcDesk
var quests: QuestDesk
var lessons: LessonDesk
var admin: AdminDesk
var social: SocialDesk
var pvp: PvpDesk
var data: RefCounted

var _accum := 0.0


## Starts a fresh world. `rng_seed` 0 picks a random seed; tests pass a fixed one.
func start(rng_seed: int = 0) -> void:
	stop()
	running = true
	tick = 0
	_accum = 0.0
	rng.seed = rng_seed if rng_seed != 0 else int(Time.get_ticks_usec())
	combat = Combat.new(self)
	brains = MobBrain.new(self)
	items = ItemDesk.new(self)
	spells = SpellDesk.new(self)
	npcs = NpcDesk.new(self)
	quests = QuestDesk.new(self)
	lessons = LessonDesk.new(self)
	admin = AdminDesk.new(self)
	social = SocialDesk.new(self)
	pvp = PvpDesk.new(self)
	data = DATA_DESK_SCRIPT.new(self)
	brains.setup_spawns()
	npcs.spawn_all()
	data.spawn_all()


func stop() -> void:
	if not running:
		return
	for id: int in entities.keys():
		if entities[id].is_player():
			save_player(entities[id])
		Occupancy.release(id)
	entities.clear()
	players.clear()
	running = false


func _process(delta: float) -> void:
	if not running:
		return
	_accum += delta
	while _accum >= Constants.TICK:
		_accum -= Constants.TICK
		advance()


## One simulation tick. Movement intents first, so a step and an attack in the same tick resolve in
## arrival order, then monsters, attacks, projectiles and timers.
func advance() -> void:
	tick += 1
	Net.server_tick()
	for e in players.duplicate():
		_update_player(e)
	brains.update()
	npcs.update()
	combat.update()
	items.update()
	social.update()
	pvp.update()
	data.update()
	if tick % Constants.ticks(Constants.REALM_SYNC_S) == 0:
		emit_event(&"realm_time", [realm_ms()], Scope.ALL, 0)
	if tick % Constants.ticks(Constants.SAVE_INTERVAL) == 0:
		for e in players:
			save_player(e)


func emit_event(name: StringName, args: Array, scope: Scope, subject: int, recipients: Array = []) -> void:
	event.emit(name, args, scope, subject, recipients)


func system(player_id: int, text: String) -> void:
	emit_event(&"system", [text], Scope.OWNER, player_id)


# --- players ---

## Brings a hero ({id, name, class, gender, member}, from AccountStore or Members.hero) into the world as
## player `id`. `fallback` is used when the hero has no position yet.
func join_player(id: int, data: Dictionary, fallback: Vector2i) -> SimEntity:
	var save := SaveStore.load_save(data.id)
	var e := SimEntity.new()
	e.id = id
	e.kind = SimEntity.Kind.PLAYER
	e.member = int(data.get("member", -1))
	e.member_id = data.id
	e.display_name = data.name
	e.class_id = str(data.get("class", "knight"))
	if Db.klass(e.class_id).is_empty():
		e.class_id = "knight"
	e.level = clampi(int(save.get("level", 1)), 1, Constants.LEVEL_CAP)
	e.xp = maxi(int(save.get("xp", 0)), 0)
	e.money = maxi(int(save.get("money", 0)), 0)
	var saved_skills: Dictionary = save.get("skills", {})
	for skill_name in Constants.SKILLS:
		var entry: Dictionary = saved_skills.get(skill_name, {})
		e.skills[skill_name] = {
			"level": maxi(int(entry.get("level", Constants.START_SKILL)), Constants.START_SKILL),
			"exp": maxi(int(entry.get("exp", 0)), 0),
		}
	e.playtime_s = int(save.get("playtime_s", 0))
	e.created = str(save.get("created", Time.get_datetime_string_from_system()))
	e.joined_ms = Time.get_ticks_msec()
	# A save from before the wiki model is a new character as far as gear and spells go.
	if save.has("skills") and save.has("inventory"):
		items.load_from(e, save)
		spells.load_from(e, save)
		e.nourishment = clampf(float(save.get("nourishment", 0.0)), 0.0, Constants.NOURISH_MAX)
	else:
		items.setup_new(e)
		spells.setup_new(e)
	quests.load_from(e, save)
	pvp.load_from(e, save)
	social.load_from(e, save)
	e.gender = str(data.get("gender", "male"))
	var home := str(save.get("home", e.home_temple))
	e.home_temple = home if not Grid.map_by_id(home).is_empty() else e.home_temple
	e.look = Outfits.validated(save.get("look", {}), e.class_id, e.gender, e.level, skill_levels(e))
	if e.look.is_empty():
		e.look = Outfits.default_look(e.class_id, e.gender)
	e.rebuild_gear()
	e.hp = clampi(int(save.get("hp", e.max_hp())), 1, e.max_hp())
	e.mp = clampi(int(save.get("mp", e.max_mp())), 0, e.max_mp())
	# A save off the world (e.g. from before the Mirage map import) starts over where new characters do.
	var wanted := fallback if save.is_empty() else SaveStore.repaired_tile(save, fallback)
	# Logged out while dead: wake at the home temple, healed, as pressing Respawn would have done.
	if not save.is_empty() and int(save.get("hp", 1)) <= 0:
		wanted = Grid.spawn_of(e.home_temple)
		e.hp = e.max_hp()
		e.mp = e.max_mp()
	e.cell = Grid.find_free_cell(wanted)
	# ramai/tile rusak: cari lebih jauh, lalu di spawn kuil; jangan pernah masuk di NO_CELL
	if e.cell == Occupancy.NO_CELL:
		e.cell = Grid.find_free_cell(wanted, JOIN_SEARCH_RADIUS)
	if e.cell == Occupancy.NO_CELL:
		e.cell = Grid.find_free_cell(Grid.spawn_of(e.home_temple), JOIN_SEARCH_RADIUS)
	e.facing = SaveStore.saved_facing(save)
	e.next_regen = tick + Constants.ticks(Constants.REGEN_INTERVAL_S)
	add_entity(e)
	social.on_join(e)
	send_full_state(e)
	return e


## Everything the owner's HUD and windows need, sent on join.
func send_full_state(e: SimEntity) -> void:
	send_sheet(e)
	items.send_inventory(e)
	items.send_equipment(e)
	spells.send_spells(e)
	quests.send_journal(e)
	items.send_ground_list(e)
	items.send_bag_list(e)
	social.send_party_invites(e)
	# Mirage sends the realm time with the entered-realm packet; the client snaps to it.
	emit_event(&"realm_time", [realm_ms(), true], Scope.OWNER, e.id)
	data.send_on_enter(e)


func leave_player(id: int) -> void:
	var e: SimEntity = entities.get(id)
	if e == null:
		return
	social.on_leave(e)
	data.on_leave(e)
	save_player(e)
	remove_entity(id)


func add_entity(e: SimEntity) -> void:
	Occupancy.place(e.id, e.cell)
	entities[e.id] = e
	if e.is_player():
		players.append(e)
	emit_event(&"spawned", [e.id, info(e)], Scope.VISIBLE, e.id)


func remove_entity(id: int) -> void:
	if not entities.has(id):
		return
	emit_event(&"despawned", [id], Scope.VISIBLE, id)
	Occupancy.release(id)
	players.erase(entities[id])
	entities.erase(id)


## What a client needs to draw an entity. Plain values only, so it crosses the network as-is.
func info(e: SimEntity) -> Dictionary:
	return {
		"kind": SimEntity.Kind.keys()[e.kind].to_lower(),
		"name": e.display_name,
		"sprite": e.sprite,
		"cell": e.cell,
		"facing": e.facing,
		"level": e.level,
		"hp": e.hp,
		"max_hp": e.max_hp(),
		"life": LIFE_NAMES[e.life],
		"member": e.member,
		"sitting": e.sitting,
		"hostile": e.is_mob(),
		"npc": e.npc_id,
		"npc_type": e.npc_type,
		"vocation": e.class_id,
		"look": e.look.duplicate() if e.is_player() else {},
		"guild_tag": social.tag_of(e) if e.is_player() else "",
		"emote": e.emote,
		# Wiki "bleeds": the client's hit splash and floor splat (players and NPCs bleed blood).
		"bleed": str(Db.mob(e.mob_id).get("bleeds", "blood")) if e.is_mob() else "blood",
		# The Target window's "Resistances" (players show their own through Stats).
		"resist": (Db.mob(e.mob_id).get("resist", {}) as Dictionary).duplicate() if e.is_mob() else {},
	}


## Milliseconds into the realm day (Mirage CurrentTimeCommand), driven by the simulation clock.
func realm_ms() -> int:
	var day_ms := 86400000.0
	var elapsed := tick * Constants.TICK / Constants.REALM_DAY_S * day_ms
	return int(fmod(Constants.REALM_START_HOUR * 3600000.0 + elapsed, day_ms))


## The one status emote a player shows: what they are doing, else a public skull, else their party role.
func emote_of(e: SimEntity) -> String:
	if not e.ui_emote.is_empty():
		return e.ui_emote
	var npc: SimEntity = entities.get(e.talking_to)
	if npc != null:
		return "bank" if npc.npc_type == "banker" else "npc_interaction"
	var skull := pvp.skull_name(e)
	if not skull.is_empty():
		return skull + "_skull"
	if e.party != 0:
		return "party_leader" if social.is_party_leader(e) else "party_member"
	return ""


func refresh_emote(e: SimEntity) -> void:
	if not e.is_player():
		return
	var emote := emote_of(e)
	if emote != e.emote:
		e.emote = emote
		emit_event(&"emote", [e.id, emote], Scope.VISIBLE, e.id)


## Base skill levels (no gear bonus), for outfit unlocks.
func skill_levels(e: SimEntity) -> Dictionary:
	var levels := {}
	for skill_name in Constants.SKILLS:
		levels[skill_name] = int(e.skills.get(skill_name, {}).get("level", Constants.START_SKILL))
	return levels


func send_sheet(e: SimEntity) -> void:
	if e.is_player():
		emit_event(&"sheet", [e.id, sheet(e)], Scope.OWNER, e.id)


## The owner's character sheet (§14.2 character window, HUD bars).
func sheet(e: SimEntity) -> Dictionary:
	var skill_view := {}
	var factors: Dictionary = e.vocation().get("skill_factors", {})
	for skill_name in Constants.SKILLS:
		var entry: Dictionary = e.skills[skill_name]
		skill_view[skill_name] = {
			"level": int(entry.level), "bonus": int(e.gear.get(skill_name, 0)), "exp": int(entry.exp),
			"next": Rules.skill_exp_to_next(int(entry.level), float(factors.get(skill_name, 1.0))),
		}
	return {
		"name": e.display_name,
		"class": e.class_id,
		"gender": e.gender,
		"look": e.look.duplicate(),
		"level": e.level,
		"xp": e.xp,
		"xp_next": Rules.xp_to_next(e.level),
		"money": e.money,
		"stamina": e.stamina(),
		"spirit": e.spirit(),
		"skills": skill_view,
		"derived": e.derived.duplicate(true),
		"gear": e.gear.duplicate(),
		"hp": e.hp,
		"mp": e.mp,
		"nourishment": int(e.nourishment),
		"carried": snappedf(e.carried(), 0.1),
		"attack_type": e.attack_type,
		"element": e.element,
		"playtime_s": e.playtime_s + (Time.get_ticks_msec() - e.joined_ms) / 1000,
	}


func send_vitals(e: SimEntity) -> void:
	emit_event(&"vitals", [e.id, e.hp, e.max_hp(), e.mp, e.max_mp()], Scope.VISIBLE, e.id)


## Saved per character (spec §13): position and map, level and experience, skills, health and mana,
## nourishment, inventory, equipment and durability, bank, hotbar, quest log, money, guild, play time.
func save_player(e: SimEntity) -> void:
	var now := Time.get_ticks_msec()
	e.playtime_s += (now - e.joined_ms) / 1000
	e.joined_ms = now
	var data := {
		"map": Grid.map_id_at(e.cell),
		"class": e.class_id,
		"level": e.level,
		"xp": e.xp,
		"skills": e.skills.duplicate(true),
		"hp": e.hp,
		"mp": e.mp,
		"nourishment": snappedf(e.nourishment, 0.01),
		"money": e.money,
		"guild": e.guild,
		"created": e.created,
		"look": e.look.duplicate(),
		"home": e.home_temple,
		"name": e.display_name,
		"gender": e.gender,
	}
	data.merge(items.save_into(e))
	data.merge(spells.save_into(e))
	data.merge(quests.save_into(e))
	data.merge(pvp.save_into(e))
	data.merge(social.save_into(e))
	SaveStore.write(e.member_id, e.cell, e.facing, e.playtime_s, data)


## Adds experience, rolling levels over. Each level adds the vocation's Stamina and Spirit (wiki), restores
## health and mana and shows a ring with a local announcement (spec §4.4).
func grant_xp(e: SimEntity, amount: int) -> void:
	if amount <= 0 or not e.is_player():
		return
	var result := Rules.add_xp(e.level, e.xp, amount)
	var gained := int(result.gained_levels)
	e.level = int(result.level)
	e.xp = int(result.xp)
	if gained > 0:
		e.rebuild_gear()
		e.hp = e.max_hp()
		e.mp = e.max_mp()
		emit_event(&"level_up", [e.id, e.level], Scope.VISIBLE, e.id)
		send_vitals(e)
		# Mirage client text; the player's own "You have advanced to Level N!" comes from the level_up event.
		var others := players_near(e.cell, Constants.LOCAL_CHAT_TILES).filter(func(id: int) -> bool: return id != e.id)
		emit_event(&"system", ["%s has advanced to Level %d!" % [e.display_name, e.level]], Scope.LIST, 0, others)
		quests.send_journal(e)
		spells.send_spells(e)
		save_player(e)
	send_sheet(e)


## Skills grow by use (wiki); the vocation's factor decides how fast (Mirage client curve, Rules.skill_exp_to_next).
func train(e: SimEntity, skill_name: String, amount: int) -> void:
	if not e.is_player() or not e.skills.has(skill_name):
		return
	var entry: Dictionary = e.skills[skill_name]
	var factor := float(e.vocation().get("skill_factors", {}).get(skill_name, 1.0))
	var result := Rules.add_skill_exp(int(entry.level), int(entry.exp), amount, factor)
	entry.level = int(result.level)
	entry.exp = int(result.exp)
	if int(result.gained) > 0:
		e.rebuild_gear()
		emit_event(&"skill_up", [e.id, skill_name, int(entry.level)], Scope.OWNER, e.id)
		send_vitals(e)
		send_sheet(e)


func heal(target: SimEntity, amount: int) -> void:
	var gained := mini(amount, target.max_hp() - target.hp)
	if gained <= 0 or not target.is_alive():
		return
	target.hp += gained
	emit_event(&"healed", [target.id, gained], Scope.VISIBLE, target.id)
	send_vitals(target)


func local_announce(origin: Vector2i, text: String) -> void:
	emit_event(&"system", [text], Scope.LIST, 0, players_near(origin, Constants.LOCAL_CHAT_TILES))


## Player ids on the same map within `radius` tiles of `origin`.
func players_near(origin: Vector2i, radius: int) -> Array:
	var ids: Array = []
	var map_id := Grid.map_id_at(origin)
	for e in players:
		if Grid.chebyshev(origin, e.cell) <= radius and Grid.map_id_at(e.cell) == map_id:
			ids.append(e.id)
	return ids


## Player ids on a map; an empty map id means every player in the world.
func players_on_map(map_id: String) -> Array:
	var ids: Array = []
	for e in players:
		if map_id.is_empty() or Grid.map_id_at(e.cell) == map_id:
			ids.append(e.id)
	return ids


# --- movement (spec §2) ---

func can_step(id: int) -> bool:
	var e: SimEntity = entities.get(id)
	return e != null and tick >= e.next_step - Constants.STEP_TICK_TOLERANCE


## The authoritative step: facing always updates (unless dead), then locks, timing and Grid decide.
## Returns the entity's cell afterwards.
func try_step(id: int, dir: Vector2i, run: bool) -> Vector2i:
	var e: SimEntity = entities.get(id)
	if e == null:
		return Occupancy.NO_CELL
	if not Grid.is_valid_dir(dir) or e.life == SimEntity.Life.DEAD:
		return e.cell
	e.facing = dir
	if tick < e.lock_until or not e.pending_warp.is_empty() or tick < e.next_step - Constants.STEP_TICK_TOLERANCE:
		return e.cell
	if e.is_player() and pvp.blocks_step(e, e.cell + dir):
		system(e.id, "You cannot enter a protection zone while PVP combat locked!")
		return e.cell
	if not step_entity(e, dir, run):
		return e.cell
	if e.is_player():
		e.talking_to = 0
		_check_warp(e)
	return e.cell


## Commits one step for any entity. Monsters call this directly; players come through try_step.
func step_entity(e: SimEntity, dir: Vector2i, run: bool) -> bool:
	var from := e.cell
	var to := Grid.resolve_step(e.id, from, dir)
	e.facing = dir
	if to == from:
		return false
	var ticks := e.step_ticks(run)
	e.cell = to
	e.next_step = tick + ticks
	e.last_step = tick
	if e.sitting:
		set_sitting(e, false)
	emit_event(&"moved", [e.id, from, to, ticks], Scope.VISIBLE, e.id)
	return true


func step_ticks_of(id: int, run: bool) -> int:
	var e: SimEntity = entities.get(id)
	return e.step_ticks(run) if e != null else Rules.step_ticks(1)


## §2.5: a warp fires when the actor steps onto it facing the warp's direction (any, for holes and
## ladders); it is held 8 ticks.
func _check_warp(e: SimEntity) -> void:
	var warp := Grid.warp_at(e.cell)
	if warp.is_empty() or (warp.facing != Vector2i.ZERO and warp.facing != e.facing):
		return
	if not lessons.gate_open(e, Grid.map_id_at(warp.cell)):
		return
	var facing: Vector2i = warp.facing if warp.facing != Vector2i.ZERO else e.facing
	e.pending_warp = {"tick": tick + Constants.LOCK_WARP, "cell": warp.cell, "facing": facing}
	e.lock_until = maxi(e.lock_until, tick + Constants.LOCK_WARP)


func teleport(e: SimEntity, cell: Vector2i, facing: Vector2i) -> void:
	var free := cell if Grid.is_walkable(cell) and Occupancy.is_free(cell) else Grid.find_free_cell(cell)
	if free == Occupancy.NO_CELL:
		return
	var old_map := Grid.map_id_at(e.cell)
	Occupancy.place(e.id, free)
	e.cell = free
	e.facing = facing if Grid.is_valid_dir(facing) else e.facing
	e.next_step = tick
	e.target = 0
	e.auto_attack = false
	emit_event(&"teleported", [e.id, free, e.facing], Scope.VISIBLE, e.id)
	if e.is_player() and Grid.map_id_at(free) != old_map:
		e.talking_to = 0
		items.send_ground_list(e)
		items.send_bag_list(e)
		quests.on_enter(e)
		data.send_on_enter(e)


func set_sitting(e: SimEntity, value: bool) -> void:
	if e.sitting == value:
		return
	e.sitting = value
	emit_event(&"pose", [e.id, value], Scope.VISIBLE, e.id)


# --- per-tick upkeep ---

func _update_player(e: SimEntity) -> void:
	if not e.pending_warp.is_empty() and tick >= int(e.pending_warp.tick):
		var warp := e.pending_warp
		e.pending_warp = {}
		teleport(e, warp.cell, warp.facing)
	match e.life:
		SimEntity.Life.ALIVE:
			e.nourishment = maxf(e.nourishment - Constants.TICK / Constants.NOURISH_POINT_S, 0.0)
			if tick >= e.next_regen:
				e.next_regen = tick + Constants.ticks(Constants.REGEN_INTERVAL_S)
				_regenerate(e)
			if tick % Constants.ticks(1.0) == 0:
				_apply_zones(e)
				_send_status(e)


func in_combat(e: SimEntity) -> bool:
	return tick - e.last_combat < Constants.ticks(Constants.COMBAT_S)


## Wiki (Stats): another player on the same tile disables regeneration.
func is_stacked(e: SimEntity) -> bool:
	for other in players:
		if other != e and other.cell == e.cell and other.life == SimEntity.Life.ALIVE:
			return true
	return false


## The owner's status icons that are not zones (Mirage StatusIcons): PvE combat, hungry, stacked.
func _send_status(e: SimEntity) -> void:
	var flags: Array = [in_combat(e), e.nourishment <= 0.0, is_stacked(e)]
	if flags != e.status_sent:
		e.status_sent = flags
		emit_event(&"status", flags, Scope.OWNER, e.id)


func _set_life(e: SimEntity, life: SimEntity.Life, duration_ticks: int) -> void:
	e.life = life
	e.life_until = tick + duration_ticks
	emit_event(&"life", [e.id, LIFE_NAMES[life]], Scope.VISIBLE, e.id)


## Dead, a ghost for 3 s, then respawn (spec §5.8). Wiki: 12.5% experience lost, less an equipped charm,
## which crumbles to dust; a skull raises the loss (PvpDesk.death_rate). No item loss.
func kill_player(e: SimEntity, killer: SimEntity = null) -> void:
	e.hp = 0
	e.sitting = false
	e.pending_warp = {}
	e.target = 0
	e.auto_attack = false
	var reduction := float(e.gear.get("exp_loss_reduction", 0.0))
	var lost := Rules.death_penalty(e.xp, reduction, pvp.death_rate(e, killer))
	pvp.on_death(e, killer)
	e.xp -= lost
	if e.equipment.has("charm"):
		system(e.id, "Your %s crumbles into dust." % Items.display_name(e.equipment.charm))
		e.equipment.erase("charm")
	items.wear_on_death(e)
	e.rebuild_gear()
	_set_life(e, SimEntity.Life.DEAD, Constants.ticks(Constants.DEAD_S))
	e.lock_until = e.life_until
	system(e.id, "You died and lost %d experience." % lost if lost > 0 else "You died.")
	items.send_equipment(e)
	send_sheet(e)


## Mirage: the dead wait on "You are dead." until they press Respawn, then wake at their home temple.
func _respawn(e: SimEntity) -> void:
	var spawn := Grid.spawn_of(e.home_temple)
	if Grid.map_by_id(e.home_temple).is_empty():
		spawn = Grid.spawn_of("journeys_dawn")
	e.life = SimEntity.Life.ALIVE
	e.hp = e.max_hp()
	e.mp = e.max_mp()
	e.last_combat = SimEntity.NEVER
	teleport(e, spawn, Vector2i.DOWN)
	emit_event(&"life", [e.id, LIFE_NAMES[e.life]], Scope.VISIBLE, e.id)
	send_vitals(e)
	send_sheet(e)


## Wiki (Stats): health and mana regenerate their full regen every 5 seconds, only with nourishment above 0,
## outside a safe zone and not stacked on another player. Mirage has no pose bonus (spec §4.5's sitting x2 /
## standing x1.5 was dropped to match the game).
func _regenerate(e: SimEntity) -> void:
	if e.nourishment <= 0.0 or Grid.is_safe_cell(e.cell) or (e.hp >= e.max_hp() and e.mp >= e.max_mp()) or is_stacked(e):
		return
	e.hp = mini(e.max_hp(), e.hp + int(e.derived.hp_regen))
	e.mp = mini(e.max_mp(), e.mp + int(e.derived.mp_regen))
	send_vitals(e)


## §3.2 heal / damage attributes, applied once per second while stood on.
func _apply_zones(e: SimEntity) -> void:
	var amount := Grid.zone(e.cell, "heal")
	if amount > 0 and e.hp < e.max_hp():
		heal(e, amount)
	var damage := Grid.zone(e.cell, "damage")
	if damage > 0:
		combat.apply_damage(e, damage, false, null)


# --- player actions (validated: anything a client sends is untrusted) ---

func action(id: int, kind: StringName, args: Array) -> void:
	var e: SimEntity = entities.get(id)
	if e == null or not e.is_player():
		return
	match kind:
		&"emote_state":
			if args.size() == 1 and UI_EMOTES.has(str(args[0])):
				e.ui_emote = str(args[0])
				refresh_emote(e)
		&"respawn":
			if e.life == SimEntity.Life.DEAD and tick >= e.life_until:
				_respawn(e)
		&"set_appearance":
			# Mirage REQUEST_PLAYER_SET_APPEARANCE: back, body, body colour, head, head colour; the server
			# rejects anything the character has not unlocked or a colour outside the palette.
			if args.size() == 1 and args[0] is Dictionary:
				var look := Outfits.validated(args[0], e.class_id, e.gender, e.level, skill_levels(e))
				if look.is_empty():
					system(e.id, "You can't wear that yet.")
				elif look != e.look:
					e.look = look
					emit_event(&"look", [e.id, look], Scope.VISIBLE, e.id)
					send_sheet(e)
		&"turn":
			# Mirage: Ctrl + direction turns in place, at most once per 100 ms.
			if _ints(args, 2) and tick >= e.next_turn:
				var dir := Vector2i(int(args[0]), int(args[1]))
				if Grid.is_valid_dir(dir) and e.life != SimEntity.Life.DEAD:
					e.facing = dir
					e.next_turn = tick + Constants.ticks(Constants.TURN_INTERVAL_MS / 1000.0)
					emit_event(&"faced", [e.id, dir], Scope.VISIBLE, e.id)
		&"attack":
			if e.is_alive():
				combat.command_attack(e, int(args[0]) if _ints(args, 1) else 0)
		&"stop_attack":
			combat.stop(e)
		&"target":
			if _ints(args, 1):
				var t: SimEntity = entities.get(args[0])
				e.target = t.id if t != null and t.id != e.id else 0
				if e.target == 0:
					e.auto_attack = false
		&"sit":
			if e.is_alive() and tick >= e.next_step:
				set_sitting(e, not e.sitting)
		&"chat":
			if _strings(args, 1) and not spells.cast_words(e, args[0]):
				social.chat(e, args[0])
		&"cast":
			if _strings(args, 1):
				spells.cast(e, args[0])
		&"pickup":
			items.pickup(e)
		&"open_bag":
			if _ints(args, 1):
				items.open_bag(e, args[0])
		&"take_loot":
			if args.size() == 2 and args[0] is int and args[1] is Array and (args[1] as Array).size() <= Constants.INV_SLOTS:
				items.take_loot(e, args[0], args[1])
		&"use_item":
			if _ints(args, 1):
				items.use(e, args[0])
		&"equip":
			if _ints(args, 1):
				items.equip(e, args[0])
		&"unequip":
			if _strings(args, 1):
				items.unequip(e, args[0])
		&"drop":
			if _with_amount(args, 1):
				items.drop(e, args[0], _amount_of(args, 1))
		&"split":
			if _with_amount(args, 1):
				items.split(e, args[0], _amount_of(args, 1))
		&"move_item":
			if _with_amount(args, 2):
				items.move(e, args[0], args[1], _amount_of(args, 2))
		&"hotbar_set":
			if args.size() == 2 and args[0] is int and args[1] is String:
				spells.set_hotbar(e, args[0], args[1])
		&"hotbar_use":
			if _ints(args, 1):
				spells.use_slot(e, args[0])
		&"talk":
			if _ints(args, 1):
				npcs.talk(e, args[0])
		&"choose":
			if _ints(args, 1):
				npcs.choose(e, args[0])
		&"buy":
			if args.size() == 2 and args[0] is String and args[1] is int:
				npcs.buy(e, args[0], args[1])
		&"sell":
			if _ints(args, 2):
				npcs.sell(e, args[0], args[1])
		&"deposit":
			if _with_amount(args, 1):
				npcs.bank_deposit(e, args[0], _amount_of(args, 1))
		&"withdraw":
			if _with_amount(args, 1):
				npcs.bank_withdraw(e, args[0], _amount_of(args, 1))
		&"close_npc":
			e.talking_to = 0
			refresh_emote(e)
		&"party_start":
			social.start_party(e)
		&"party_join":
			if _ints(args, 1):
				social.join_party(e, args[0])
		&"party_decline":
			if _ints(args, 1):
				social.decline_party(e, args[0])
		&"party_revoke":
			if _ints(args, 1):
				social.revoke_invite(e, args[0])
		&"party_promote":
			if _ints(args, 1):
				social.promote(e, args[0])
		&"party_kick":
			if _ints(args, 1):
				var member: SimEntity = entities.get(args[0])
				if member != null and member.is_player():
					social.kick(e, member)
		&"party_invite", &"trade_request", &"guild_invite":
			if kind == &"party_invite" and _strings(args, 1):
				# The Party pane's "Invite..." names the player instead of pointing at them.
				social.invite_party_named(e, str(args[0]).left(Constants.CHAT_MAX_CHARS))
			elif _ints(args, 1):
				var other: SimEntity = entities.get(args[0])
				if other != null and other.is_player() and other != e:
					match kind:
						&"party_invite":
							social.invite_party(e, other)
						&"trade_request":
							social.request_trade(e, other)
						_:
							social.invite_guild(e, other)
		&"accept":
			social.accept(e)
		&"party_leave":
			social.leave_party(e)
		&"friend_add":
			if _strings(args, 1):
				social.add_friend(e, args[0])
		&"friend_remove":
			if _strings(args, 1):
				social.remove_friend(e, args[0])
		&"ignore_add":
			if _strings(args, 1):
				social.add_ignored(e, args[0])
		&"ignore_remove":
			if _strings(args, 1):
				social.remove_ignored(e, args[0])
		&"trade_offer":
			if _with_amount(args, 1):
				social.offer_item(e, args[0], _amount_of(args, 1))
		&"trade_money":
			if _ints(args, 1):
				social.offer_money(e, args[0])
		&"trade_confirm":
			social.confirm_trade(e)
		&"trade_cancel":
			social.cancel_trade(e)


static func _ints(args: Array, count: int) -> bool:
	return args.size() == count and args.all(func(a: Variant) -> bool: return a is int)


## Stack Selector: `count` ints, optionally followed by how many of the stack (at least 1; the desks cap it
## at the stack size).
static func _with_amount(args: Array, count: int) -> bool:
	return _ints(args, count) or (_ints(args, count + 1) and int(args[count]) >= 1)


## The trailing amount, or -1 (the whole stack) when there is none.
static func _amount_of(args: Array, count: int) -> int:
	return int(args[count]) if args.size() > count else -1


static func _strings(args: Array, count: int) -> bool:
	return args.size() == count and args.all(func(a: Variant) -> bool: return a is String)
