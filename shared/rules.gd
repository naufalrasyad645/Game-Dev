class_name Rules
## Every formula as a pure function: no scene, no state, no hidden randomness. Callers pass the RNG, so
## tests and the server get the same answer from the same seed.
## Wiki rules first (Stamina/Spirit, regen, crit, accuracy, block, death loss); the design spec fills the
## gaps the wiki leaves (damage curve, experience curve, skill training, step timing).

enum LevelColor { GREY, GREEN, WHITE, YELLOW, RED }
enum Hit { MISS, BLOCK, HIT }

const LEVEL_COLORS: Array[Color] = [
	Color(0.62, 0.62, 0.62), Color(0.45, 0.95, 0.45), Color(1, 1, 1), Color(1, 0.9, 0.3), Color(1, 0.35, 0.3),
]


# --- movement (spec §2.2; monsters move at the wiki's speed multiplier) ---

## Mirage client: players walk min(2.25 + 0.006 * level, 5) tiles per second (no running).
static func step_ticks(level: int) -> int:
	var speed := minf(Constants.PLAYER_SPEED_BASE + Constants.PLAYER_SPEED_PER_LEVEL * level, Constants.PLAYER_SPEED_MAX)
	return maxi(1, roundi(1.0 / (speed * Constants.TICK)))


## A monster's wiki speed is tiles per second: speed 1.0 takes 1 s a tile, 1.5 takes 0.67 s.
static func monster_step_ticks(speed: float) -> int:
	return maxi(1, roundi(1.0 / (maxf(speed, 0.1) * Constants.TICK)))


static func slowed(ticks: int, slow: float) -> int:
	return maxi(1, roundi(ticks * (1.0 + maxf(slow, 0.0))))


# --- character (wiki: Vocations, Stats) ---

static func stamina_at(level: int, per_level: int) -> int:
	return Constants.START_STAMINA + per_level * (level - 1)


static func spirit_at(level: int, per_level: int) -> int:
	return Constants.START_SPIRIT + per_level * (level - 1)


static func max_hp(stamina: int) -> int:
	return maxi(1, stamina * Constants.HP_PER_STAMINA)


static func max_mp(spirit: int) -> int:
	return maxi(0, spirit * Constants.MP_PER_SPIRIT)


## Health regenerated per 5 s tick: the vocation's base, +1 per 50 Stamina, + item modifiers.
static func hp_regen(base: int, stamina: int, bonus: int) -> int:
	return base + stamina / Constants.REGEN_STAT_STEP + bonus


static func mp_regen(base: int, spirit: int, bonus: int) -> int:
	return base + spirit / Constants.REGEN_STAT_STEP + bonus


static func cap(level: int) -> int:
	return Constants.CAP_BASE + Constants.CAP_PER_LEVEL * level


# --- skills (wiki names; training curve from the spec gap) ---

## Mirage client: ((L-3) * 1.0825^(L-3) + 1.0825 * (L-3) + 30) * the vocation's factor for that skill
## (classes.json skill_factors; a low factor trains fast, Knight Magic at 3075 practically never).
static func skill_exp_to_next(level: int, factor: float) -> int:
	var n := float(level - 3)
	return maxi(1, int((n * pow(1.0825, n) + 1.0825 * n + 30.0) * factor))


## Adds training to a skill. Returns {level, exp, gained}.
static func add_skill_exp(level: int, exp: int, amount: int, factor: float) -> Dictionary:
	var gained := 0
	exp += maxi(amount, 0)
	while exp >= skill_exp_to_next(level, factor):
		exp -= skill_exp_to_next(level, factor)
		level += 1
		gained += 1
	return {"level": level, "exp": exp, "gained": gained}


# --- progression (spec §4.4; monster experience comes straight from the wiki) ---

## Mirage client (the Tibia curve): reaching level L takes 50/3 * (L^3 - 6L^2 + 17L - 12) experience in total.
static func total_xp(level: int) -> int:
	var l := float(level)
	return int(50.0 / 3.0 * (l * l * l - 6.0 * l * l + 17.0 * l - 12.0))


static func xp_to_next(level: int) -> int:
	return total_xp(level + 1) - total_xp(level)


static func mob_xp(mob_level: int) -> int:
	return roundi(Constants.MOB_XP_BASE * pow(mob_level, Constants.MOB_XP_EXP))


static func quest_xp(quest_level: int) -> int:
	return roundi(Constants.QUEST_XP_BASE * pow(quest_level, Constants.QUEST_XP_EXP))


## Wiki monsters have experience, not levels. The display level inverts the spec's mob_xp curve, so name
## colours (§10) still mean something: Butterfly 1, Rat 2, Troll 4, Cyclops 14.
static func level_from_experience(experience: int) -> int:
	return maxi(1, roundi(pow(maxf(experience, 0.0) / Constants.MOB_XP_BASE, 1.0 / Constants.MOB_XP_EXP)))


## Wiki: an innocent death costs 12.5% of experience; a charm takes its reduction off that share.
## Spec §5.8: it comes out of progress toward the next level, never a level.
## `rate` overrides the normal 12.5% (PvP skulls); a negative rate means the normal loss.
static func death_penalty(xp_progress: int, charm_reduction: float, rate: float = -1.0) -> int:
	var base := Constants.DEATH_XP_PENALTY if rate < 0.0 else rate
	return floori(maxi(xp_progress, 0) * maxf(base - charm_reduction, 0.0))


static func add_xp(level: int, xp: int, amount: int) -> Dictionary:
	var gained := 0
	xp += maxi(amount, 0)
	while level < Constants.LEVEL_CAP and xp >= xp_to_next(level):
		xp -= xp_to_next(level)
		level += 1
		gained += 1
	if level >= Constants.LEVEL_CAP:
		xp = 0
	return {"level": level, "xp": xp, "gained_levels": gained}


static func level_color(player_level: int, mob_level: int) -> LevelColor:
	var diff := mob_level - player_level
	var steps := Constants.LEVEL_COLOR_STEPS
	if diff <= steps[0]:
		return LevelColor.GREY
	if diff <= steps[1]:
		return LevelColor.GREEN
	if diff < steps[2]:
		return LevelColor.WHITE
	if diff < steps[3]:
		return LevelColor.YELLOW
	return LevelColor.RED


# --- combat ---

## A player's attack power: weapon attack scaled by the skill that weapon trains.
static func attack_power(weapon_attack: float, skill: float) -> float:
	return maxf(weapon_attack, Constants.UNARMED_ATTACK) * skill * Constants.ATTACK_SKILL_FACTOR


## A monster's wiki attack value (Troll melee 3, Cyclops 14) is its attack power.
static func monster_attack_power(value: float) -> float:
	return value * Constants.MONSTER_ATTACK_FACTOR


static func mitigation(defence_skill: float, armour: float) -> float:
	return maxf(defence_skill * Constants.MITIGATION_PER_DEFENCE + armour * Constants.ARMOUR_WEIGHT, 0.0)


## Spec §5.3 curve: 60 mitigation halves damage, 180 quarters it, nothing reaches zero; floor of 1.
static func damage(attack_value: float, variance: float, mitigation_value: float, resist: float, crit: bool) -> int:
	var raw := attack_value * variance
	var mitigated := raw * (1.0 - mitigation_value / (mitigation_value + Constants.MITIGATION_K))
	var resisted := mitigated * (1.0 - clampf(resist, -1.0, 1.0))
	if crit:
		resisted *= Constants.CRIT_MULT
	return maxi(Constants.DMG_FLOOR, roundi(resisted))


## Wiki: bows can miss (accuracy), melee and bows can be blocked, magic never misses and a player's magic
## cannot be blocked (monster magic can). Returns Hit.MISS, Hit.BLOCK or Hit.HIT.
static func roll_hit(rng: RandomNumberGenerator, kind: String, accuracy: float, block: float, attacker_is_player: bool) -> Hit:
	if kind == "distance" and rng.randf() >= minf(accuracy, 1.0):
		return Hit.MISS
	var blockable := kind != "magic" or not attacker_is_player
	if blockable and rng.randf() < block:
		return Hit.BLOCK
	return Hit.HIT


## The full roll: hit, block, crit, damage. `attacker` / `defender` are derived-stat blocks.
## Returns {hit: Hit, crit, damage}.
static func roll_attack(rng: RandomNumberGenerator, attack_value: float, kind: String, attacker: Dictionary,
		defender: Dictionary, element: String, attacker_is_player: bool) -> Dictionary:
	var hit := roll_hit(rng, kind, float(attacker.get("accuracy", Constants.ACCURACY_BASE)),
			float(defender.get("block", 0.0)), attacker_is_player)
	if hit != Hit.HIT:
		return {"hit": hit, "crit": false, "damage": 0}
	var variance := rng.randf_range(Constants.DMG_VARIANCE.x, Constants.DMG_VARIANCE.y)
	var crit := rng.randf() < float(attacker.get("crit", Constants.CRIT_BASE))
	var resist_table: Dictionary = defender.get("resist", {})
	var amount := damage(attack_value, variance, float(defender.get("mitigation", 0.0)), float(resist_table.get(element, 0.0)), crit)
	return {"hit": hit, "crit": crit, "damage": amount}


## Wiki PvP: all player-vs-player damage is cut 15%, and another 25% when either side is below level 50.
static func pvp_damage(amount: int, attacker_level: int, target_level: int) -> int:
	var scale := 1.0 - Constants.PVP_REDUCTION
	if attacker_level < Constants.PVP_LOW_LEVEL or target_level < Constants.PVP_LOW_LEVEL:
		scale *= 1.0 - Constants.PVP_LOW_LEVEL_REDUCTION
	return maxi(Constants.DMG_FLOOR, roundi(amount * scale))


## +HP / +Mana Regen modifier size by item level (wiki).
static func regen_mod(item_level: int) -> int:
	var bands := Constants.MOD_REGEN_BANDS
	return 3 if item_level >= bands[1] else (2 if item_level >= bands[0] else 1)


# --- line of sight (spec §5.6) ---

## Bresenham walk from `a` to `b`, both included. Integer-only, so every peer gets the same cells.
static func line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var d := (b - a).abs()
	var s := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
	var err := d.x - d.y
	var cell := a
	while true:
		cells.append(cell)
		if cell == b:
			break
		var e2 := err * 2
		if e2 > -d.y:
			err -= d.y
			cell.x += s.x
		if e2 < d.x:
			err += d.x
			cell.y += s.y
	return cells


## True when no cell strictly between `a` and `b` is blocked.
static func has_los(a: Vector2i, b: Vector2i, is_blocked: Callable) -> bool:
	var cells := line(a, b)
	for i in range(1, cells.size() - 1):
		if is_blocked.call(cells[i]):
			return false
	return true


# --- money, items and economy ---

## "2g 15s 40c": wiki prices are in gold, silver and copper (100 each).
static func money_text(copper: int) -> String:
	var gold := copper / (Constants.COPPER_PER_SILVER * Constants.SILVER_PER_GOLD)
	var silver := (copper / Constants.COPPER_PER_SILVER) % Constants.SILVER_PER_GOLD
	var rest := copper % Constants.COPPER_PER_SILVER
	var parts: Array[String] = []
	if gold > 0:
		parts.append("%dg" % gold)
	if silver > 0:
		parts.append("%ds" % silver)
	if rest > 0 or parts.is_empty():
		parts.append("%dc" % rest)
	return " ".join(parts)


## What a shop pays for `count` units of an item it values at `price` per `bundle` (spec §8: 30%, floor 1).
static func shop_buy_price(price: int, count: int = 1, bundle: int = 1) -> int:
	return maxi(1, floori(price * count * Constants.SELL_RATE / maxi(bundle, 1)))


## Splitting takes half, rounded down. Returns [left behind, taken].
static func split_stack(count: int) -> Array[int]:
	var taken := floori(count / 2.0)
	return [count - taken, taken]


static func repair_cost(missing_durability: int, item_level: int) -> int:
	return maxi(missing_durability, 0) * maxi(item_level, 1) * Constants.REPAIR_COPPER_FACTOR


static func healer_cost(level: int) -> int:
	return 0 if level < Constants.HEALER_FREE_BELOW else level * Constants.HEALER_COPPER_PER_LEVEL
