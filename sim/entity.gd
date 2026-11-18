class_name SimEntity
extends RefCounted
## Authoritative state of one actor (player, monster or NPC). Lives only where the rules run: the solo
## game or the host. Clients see it through events and never hold one.
## Players follow the Mirage Realms wiki: Stamina and Spirit grow with level by vocation, and the four
## skills (Melee, Distance, Magic, Defence) grow by use. Monsters carry the wiki's fixed attack values.

enum Kind { PLAYER, MOB, NPC }
enum Life { ALIVE, DEAD, GHOST }
enum Brain { IDLE, WANDER, CHASE, FLEE, RETURN }

## A tick long before the world started: "never happened".
const NEVER := -1000000000

var id := 0
var kind := Kind.PLAYER
var display_name := ""
var sprite := ""
var cell := Vector2i.ZERO
var facing := Vector2i.DOWN
var level := 1
var xp := 0
## Skill name -> {level, exp}. Monsters use only the level, straight from the wiki.
var skills: Dictionary = {}
## Totals from equipment (wiki Stats): stamina, spirit, armour, block, crit, accuracy, skill bonuses,
## regen, potion_bonus, leech, money_find, thorns, omni_resist, exp_loss_reduction, slow.
var gear: Dictionary = {}
var resist: Dictionary = {}
## Recomputed on every change to level, skills or equipment, never cached across one.
var derived: Dictionary = {}
var hp := 1
var mp := 0
var life := Life.ALIVE
var life_until := 0
## melee / distance / magic: which skill the basic attack uses (from the weapon for players).
var attack_type := "melee"
var element := "physical"
## Wiki attack values for monsters (Troll melee 3); unused for players.
var mob_attack: Dictionary = {}
var speed := 1.0

# Timers, all in ticks.
var next_step := 0
var next_turn := 0
var lock_until := 0
var attack_ready := 0
var global_ready := 0
var last_combat := NEVER
## The last "status" flags sent to the owner (combat, hungry, stacked).
var status_sent: Array = []
var last_step := 0
var next_regen := 0
var sitting := false
var target := 0
## Players keep attacking their target until it dies or they stop (wiki auto attack).
var auto_attack := false
## {tick, cell, facing} while held on a warp tile (§2.5).
var pending_warp: Dictionary = {}

# Players.
var member := -1
var member_id := ""
var class_id := ""
var money := 0
var nourishment := 0.0
var playtime_s := 0
var joined_ms := 0
var created := ""
## Made on first use: only players carry anything, and the world holds far more monsters than players.
var inventory: Inventory:
	get:
		if inventory == null:
			inventory = Inventory.new(Constants.INV_SLOTS)
		return inventory
var bank: Inventory:
	get:
		if bank == null:
			bank = Inventory.new(Constants.BANK_SLOTS)
		return bank
## Equipment slot name -> item instance.
var equipment: Dictionary = {}
## Successful hits taken, for durability wear (spec §7.5).
var hits_taken := 0
## HOTBAR_SLOTS entries: "item:<id>" on the item keys, a spell id on the spell keys, or "".
var hotbar: Array[String] = []
var cooldowns: Dictionary = {}
var quest_log: Dictionary = {}
var party := 0
var guild := ""
## Hero names on this character's Friends and Ignore lists (SocialDesk), saved with the character.
var friends: Array[String] = []
var ignored: Array[String] = []
## Mirage appearance (shared/outfits.gd): male/female and the four-layer look.
var gender := "male"
var look: Dictionary = {}
## The temple this player respawns at (a map id); new characters belong to Journey's Dawn.
var home_temple := "journeys_dawn"
## Mirage status emote over the name ("" or an Sim.EMOTES name); `ui_emote` is what the client says it
## is doing (typing, inventory, menu).
var emote := ""
var ui_emote := ""
## PvP (sim/pvp_desk.gd): public skull, lock end tick, unjust kill times (unix s), who attacked this
## player unprovoked (id -> tick the right to fight back ends), skulled players this one hit while unskulled.
var skull := 0
var pvp_lock_until := 0
var pvp_kills: Array = []
var pvp_aggressors: Dictionary = {}
var pvp_yellow: Dictionary = {}
## NPC whose window this player has open; every NPC action re-checks it and the distance.
var talking_to := 0
## The "do" action of each choice in the dialogue page last shown; choose() indexes into it.
var dialogue_actions: Array[String] = []

# Monsters.
var mob_id := ""
var spawn_index := -1
var home := Vector2i.ZERO
var experience := 0
var brain := Brain.IDLE
var brain_until := 0
var goal := Vector2i.ZERO
var stuck_since := -1
## The route a monster is walking (Pathing.find), where it leads and when it may search again.
var path: Array[Vector2i] = []
var path_goal := Vector2i.ZERO
var path_retry := 0
var next_spell := 0
## A monster flees once per fight, then fights to the death (see MobBrain._flee).
var fled := false
## Players who have hurt this monster since it last healed at home (id -> true), for the party bonus.
var hitters: Dictionary[int, bool] = {}

# NPCs.
var npc_id := ""
var npc_type := ""


func is_alive() -> bool:
	return life == Life.ALIVE


func is_player() -> bool:
	return kind == Kind.PLAYER


func is_mob() -> bool:
	return kind == Kind.MOB


func is_npc() -> bool:
	return kind == Kind.NPC


func skill(name: String) -> int:
	return int(skills.get(name, {}).get("level", 0)) + int(gear.get(name, 0))


func skill_levels() -> Dictionary:
	var levels := {}
	for name in Constants.SKILLS:
		levels[name] = int(skills.get(name, {}).get("level", 0))
	return levels


func vocation() -> Dictionary:
	return Db.klass(class_id)


func stamina() -> int:
	var base := Rules.stamina_at(level, int(vocation().get("stamina_per_level", 0))) if is_player() else 0
	return base + int(gear.get("stamina", 0))


func spirit() -> int:
	var base := Rules.spirit_at(level, int(vocation().get("spirit_per_level", 0))) if is_player() else 0
	return base + int(gear.get("spirit", 0))


func weapon() -> Dictionary:
	return Items.template(str(equipment.get("main_hand", {}).get("id", "")))


## Sums equipment into `gear`, works out the attack type and element from the weapon, then recomputes.
func rebuild_gear() -> void:
	var totals := {}
	for slot: String in equipment:
		var stats := Items.stats_of(equipment[slot])
		for key: String in stats:
			totals[key] = float(totals.get(key, 0.0)) + float(stats[key])
	gear = totals
	if is_player():
		var w := weapon()
		match str(w.get("weapon", "")):
			"bow":
				attack_type = "distance"
			"staff", "rod":
				attack_type = "magic"
			_:
				attack_type = "melee"
		element = Items.element_of(equipment.get("main_hand", {})) if not w.is_empty() else "physical"
	recompute()


func recompute() -> void:
	if is_player():
		var voc := vocation()
		var arrows: Dictionary = Items.template(str(equipment.get("off_hand", {}).get("id", "")))
		var skill_value := skill(attack_type) + int(arrows.get("bonus_distance", 0) if attack_type == "distance" else 0)
		var total_resist: Dictionary = (voc.get("resist", {}) as Dictionary).duplicate()
		var omni := float(gear.get("omni_resist", 0.0))
		for element_name in Constants.ELEMENTS:
			total_resist[element_name] = float(total_resist.get(element_name, 0.0)) + omni \
					+ float(gear.get("resist_" + element_name, 0.0))
		derived = {
			"max_hp": Rules.max_hp(stamina()),
			"max_mp": Rules.max_mp(spirit()),
			"attack": Rules.attack_power(float(weapon().get("attack", 0)), skill_value),
			"magic_power": Rules.attack_power(float(weapon().get("attack", 0)), skill("magic")),
			"mitigation": Rules.mitigation(skill("defence"), float(gear.get("armour", 0))),
			"accuracy": Constants.ACCURACY_BASE + float(gear.get("accuracy", 0.0)),
			"block": Constants.BLOCK_BASE + float(gear.get("block", 0.0)),
			"crit": Constants.CRIT_BASE + float(gear.get("crit", 0.0)),
			"hp_regen": Rules.hp_regen(int(voc.get("hp_regen", 5)), stamina(), int(gear.get("hp_regen", 0))),
			"mp_regen": Rules.mp_regen(int(voc.get("mana_regen", 5)), spirit(), int(gear.get("mana_regen", 0))),
			"cap": Rules.cap(level),
			"attack_cd": Constants.ATTACK_CD_TICKS,
			"range": Constants.MELEE_RANGE if attack_type == "melee" else Constants.RANGED_TILES,
			"resist": total_resist,
		}
	else:
		var value := float(mob_attack.get(attack_type, 0))
		derived = {
			"max_hp": derived.get("max_hp", 1),
			"max_mp": 0,
			"attack": Rules.monster_attack_power(value),
			"magic_power": Rules.monster_attack_power(float(mob_attack.get("magic", 0))),
			"mitigation": Rules.mitigation(float(mob_attack.get("defence", 0)), 0.0),
			"accuracy": Constants.ACCURACY_BASE,
			"block": 0.0,
			"crit": Constants.CRIT_BASE,
			"attack_cd": Constants.ATTACK_CD_TICKS,
			"range": Constants.MELEE_RANGE if attack_type == "melee" else Constants.RANGED_TILES,
			"resist": resist.duplicate(),
		}
	hp = clampi(hp, 0, max_hp())
	mp = clampi(mp, 0, max_mp())


func max_hp() -> int:
	return int(derived.get("max_hp", 1))


func max_mp() -> int:
	return int(derived.get("max_mp", 0))


func attack_value() -> float:
	return float(derived.get("attack", 1.0))


func attack_range() -> int:
	return int(derived.get("range", Constants.MELEE_RANGE))


## `_run` is ignored: Mirage has no run mode (kept so the intent protocol stays unchanged).
func step_ticks(_run: bool = false) -> int:
	var base := Rules.step_ticks(level) if is_player() else Rules.monster_step_ticks(speed)
	return Rules.slowed(base, float(gear.get("slow", 0.0)))


## Total weight carried, against the cap (wiki: Cap 400 + 10 per level).
func carried() -> float:
	var total := 0.0
	for slot: Variant in inventory.slots:
		if slot is Dictionary:
			total += Items.weight(slot)
	for slot: String in equipment:
		total += Items.weight(equipment[slot])
	return total
