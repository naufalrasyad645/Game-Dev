class_name Combat
extends RefCounted
## Combat (Mirage Realms wiki: Stats, Spells; design spec §5 for the order and the damage curve).
## Target-based auto attack: a player picks a target and keeps attacking it every cooldown while it is in
## reach. Melee reaches the 8 surrounding tiles, bows and magic 4 tiles with line of sight.
## Bows spend an arrow per shot and can miss; staves and rods spend mana per shot and never miss; melee
## and arrows can be blocked by a shield, a player's magic cannot. Every attack trains its skill.

var _sim
var _projectiles: Array[Dictionary] = []
var _next_projectile := 1


func _init(sim: Node) -> void:
	_sim = sim


## Space / right click: attack the given target, else keep the current one, else the nearest hostile.
func command_attack(e: SimEntity, target_id: int) -> void:
	var t: SimEntity = _sim.entities.get(target_id)
	if t == null or not can_harm(e, t):
		t = _sim.entities.get(e.target)
	if t == null or not can_harm(e, t):
		t = nearest_hostile(e, Constants.RANGED_TILES + 2)
	if t == null:
		_sim.system(e.id, "No target in sight.")
		return
	e.target = t.id
	e.auto_attack = true
	_sim.emit_event(&"target", [t.id], Sim.Scope.OWNER, e.id)
	try_attack(e)


func stop(e: SimEntity) -> void:
	e.auto_attack = false


func nearest_hostile(e: SimEntity, radius: int) -> SimEntity:
	var best: SimEntity = null
	var best_distance := radius + 1
	for other: SimEntity in _sim.entities.values():
		var distance := Grid.chebyshev(e.cell, other.cell)
		if distance < best_distance and can_harm(e, other):
			best = other
			best_distance = distance
	return best


## Whether `attacker` may damage `target` at all: sides, safe maps and cells, the PvP flag, NPCs.
func can_harm(attacker: SimEntity, target: SimEntity) -> bool:
	if target == null or target == attacker or not target.is_alive() or target.is_npc() or attacker.is_npc():
		return false
	if Grid.map_id_at(target.cell) != Grid.map_id_at(attacker.cell) or Grid.is_safe_map(target.cell):
		return false
	if Grid.is_safe_cell(target.cell) and attacker.is_mob():
		return false
	if attacker.is_player() and target.is_player():
		# Party members never hurt each other (assumed: the rule is server-side in Mirage).
		if attacker.party != 0 and attacker.party == target.party:
			return false
		return Grid.is_pvp_cell(target.cell) and Grid.is_pvp_cell(attacker.cell) \
				and not Grid.is_safe_cell(target.cell) and not Grid.is_safe_cell(attacker.cell)
	return attacker.is_player() != target.is_player()


func in_reach(e: SimEntity, t: SimEntity, reach: int) -> bool:
	var distance := Grid.chebyshev(e.cell, t.cell)
	if distance > reach:
		return false
	return reach <= Constants.MELEE_RANGE or Grid.has_los(e.cell, t.cell)


## One basic attack at the current target if everything allows it. Players and monsters both come here.
func try_attack(e: SimEntity) -> bool:
	if not e.is_alive() or _sim.tick < e.attack_ready:
		return false
	var t: SimEntity = _sim.entities.get(e.target)
	if e.is_player() and Grid.is_safe_map(e.cell):
		e.auto_attack = false
		_sim.system(e.id, "You can't fight in %s." % Grid.map_at(e.cell).get("name", "town"))
		return false
	if t == null or not can_harm(e, t):
		e.auto_attack = false
		return false
	if not in_reach(e, t, e.attack_range()):
		return false
	if e.is_player() and not _pay_for_shot(e):
		e.auto_attack = false
		return false
	e.attack_ready = _sim.tick + int(e.derived.attack_cd)
	e.lock_until = maxi(e.lock_until, _sim.tick + Constants.LOCK_ATTACK)
	e.last_combat = _sim.tick
	e.facing = MobBrain.dir_toward(e.cell, t.cell)
	if e.sitting:
		_sim.set_sitting(e, false)
	_sim.emit_event(&"attacked", [e.id, e.facing], Sim.Scope.VISIBLE, e.id)
	match e.attack_type:
		"distance":
			launch(e, t.cell, e.attack_value(), e.element, "distance", e.attack_range())
		"magic":
			_sim.emit_event(&"spell", [e.id, t.cell, e.element], Sim.Scope.VISIBLE, e.id)
			resolve(e, t, e.attack_value(), "magic", e.element)
		_:
			resolve(e, t, e.attack_value(), "melee", e.element)
	if e.is_player():
		_sim.train(e, e.attack_type, 1)
	return true


## Bows need an arrow in the off hand; staves and rods need their mana per shot (wiki).
func _pay_for_shot(e: SimEntity) -> bool:
	var weapon := e.weapon()
	if e.attack_type == "distance":
		var ammo: Dictionary = e.equipment.get("off_hand", {})
		if Items.category(str(ammo.get("id", ""))) != "ammunition" or int(ammo.get("count", 0)) <= 0:
			_sim.system(e.id, "You have no arrows. Equip some in your off hand.")
			return false
		_sim.items.spend_ammo(e, 1)
	elif e.attack_type == "magic":
		var cost := int(weapon.get("mana_per_shot", 0))
		if e.mp < cost:
			_sim.system(e.id, "Not enough mana.")
			return false
		e.mp -= cost
		_sim.send_vitals(e)
	return true


## The Mirage client's impact for a hit: slash (swords, axes) or bash (maces, bare hands) for player
## melee, claw for a monster's physical melee, arrow or magic for ranged; area hits only splash.
func impact_of(attacker: SimEntity, kind: String) -> String:
	match kind:
		"distance":
			return "arrow"
		"magic":
			return "magic"
	if attacker.is_mob():
		return "claw" if attacker.element == "physical" else "slash"
	return "slash" if str(attacker.weapon().get("weapon", "")) in ["sword", "axe"] else "bash"


## Hit roll, block, crit, damage and the death check for a target already chosen and in reach.
## `area` hits (whirlwinds, explosions) get no impact effect on the client, only the splash.
func resolve(attacker: SimEntity, target: SimEntity, attack_value: float, kind: String, element: String, area: bool = false) -> void:
	attacker.last_combat = _sim.tick
	target.last_combat = _sim.tick
	if target.is_mob() and target.brain == SimEntity.Brain.RETURN:
		# Spec §10: monsters are invulnerable while returning to spawn.
		_sim.emit_event(&"missed", [target.id, "IMMUNE"], Sim.Scope.VISIBLE, target.id)
		return
	var roll := Rules.roll_attack(_sim.rng, attack_value, kind, attacker.derived, target.derived, element, attacker.is_player())
	match int(roll.hit):
		Rules.Hit.MISS:
			_sim.emit_event(&"missed", [target.id, "MISS"], Sim.Scope.VISIBLE, target.id)
			provoke(target, attacker)
			return
		Rules.Hit.BLOCK:
			_sim.emit_event(&"missed", [target.id, "BLOCK"], Sim.Scope.VISIBLE, target.id)
			if target.is_player():
				_sim.train(target, "defence", 1)
			provoke(target, attacker)
			return
	var amount := int(roll.damage)
	if attacker.is_player() and target.is_player():
		amount = Rules.pvp_damage(amount, attacker.level, target.level)
	apply_damage(target, amount, bool(roll.crit), attacker, "" if area else impact_of(attacker, kind), element)
	_modifiers(attacker, target, amount)


## Leech heals the attacker 2% of damage dealt; Thorns reflects 2% of damage taken (wiki: Stats).
func _modifiers(attacker: SimEntity, target: SimEntity, amount: int) -> void:
	var leech := float(attacker.gear.get("leech", 0.0))
	if leech > 0.0 and attacker.is_alive():
		_sim.heal(attacker, maxi(1, roundi(amount * leech)))
	var thorns := float(target.gear.get("thorns", 0.0))
	if thorns > 0.0 and attacker.is_alive():
		apply_damage(attacker, maxi(1, roundi(amount * thorns)), false, null)
		# Thorns have no source (no aggro, no skull), but a monster they finish is still the wearer's kill.
		if attacker.is_mob() and not attacker.is_alive() and target.is_player():
			_reward(attacker, target)


## Apply and the death check. `source` is null for the environment (damage tiles) and reflected damage.
## `impact` and `element` tell the client which Mirage hit effect to play (impact_of).
func apply_damage(target: SimEntity, amount: int, crit: bool, source: SimEntity, impact: String = "", element: String = "physical") -> void:
	if not target.is_alive():
		return
	target.hp -= amount
	target.last_combat = _sim.tick
	target.lock_until = maxi(target.lock_until, _sim.tick + Constants.LOCK_HIT)
	if target.sitting:
		_sim.set_sitting(target, false)
	_sim.emit_event(&"hit", [target.id, amount, crit, impact, element], Sim.Scope.VISIBLE, target.id)
	_sim.send_vitals(target)
	if target.is_player() and source != null:
		_sim.items.wear_on_hit(target)
		_sim.train(target, "defence", 1)
	if source != null:
		provoke(target, source)
		_sim.pvp.on_hit(source, target)
		if target.is_mob() and source.is_player():
			target.hitters[source.id] = true
	if target.hp <= 0:
		_kill(target, source)


func provoke(target: SimEntity, attacker: SimEntity) -> void:
	if target.is_mob() and attacker.is_player() and target.brain != SimEntity.Brain.RETURN:
		target.target = attacker.id
		if target.brain != SimEntity.Brain.FLEE:
			target.brain = SimEntity.Brain.CHASE


func _kill(target: SimEntity, killer: SimEntity) -> void:
	if target.is_player():
		_sim.kill_player(target, killer)
		return
	target.hp = 0
	target.life = SimEntity.Life.DEAD
	target.life_until = _sim.tick + Constants.ticks(Constants.CORPSE_S)
	# The corpse is only a picture: it frees its tile at once.
	Occupancy.release(target.id)
	_sim.emit_event(&"life", [target.id, "dead"], Sim.Scope.VISIBLE, target.id)
	_sim.brains.on_death(target)
	for e: SimEntity in _sim.players:
		if e.target == target.id:
			e.auto_attack = false
	if killer != null and killer.is_player():
		_reward(target, killer)


## The wiki's experience for the monster, split through the party in range (SocialDesk.xp_share); every
## member there counts the kill for quests and rolls their own loot bag.
func _reward(mob: SimEntity, killer: SimEntity) -> void:
	var members: Array[SimEntity] = _sim.social.party_members_near(killer, Constants.PARTY_XP_TILES)
	var share: int = _sim.social.xp_share(killer, members, mob.experience, mob.hitters)
	_sim.items.drop_loot(mob, members)
	for member in members:
		_sim.system(member.id, "%s defeated (+%d EXP)." % [mob.display_name, share])
		_sim.quests.on_kill(member, mob.mob_id)
		_sim.grant_xp(member, share)


# --- projectiles (spec §5.6): arrows travel one tile per tick and strike the first actor in the way ---

func launch(e: SimEntity, aim: Vector2i, attack_value: float, element: String, kind: String, range_tiles: int) -> void:
	var path := Rules.line(e.cell, aim)
	path.remove_at(0)
	if path.size() > range_tiles:
		path.resize(range_tiles)
	if path.is_empty():
		return
	var id := _next_projectile
	_next_projectile += 1
	_projectiles.append({"id": id, "owner": e.id, "path": path, "index": -1, "element": element, "attack": attack_value, "kind": kind})
	_sim.emit_event(&"projectile", [id, e.id, path, element], Sim.Scope.VISIBLE, e.id)


func update() -> void:
	for e: SimEntity in _sim.players:
		if e.auto_attack:
			try_attack(e)
	for p in _projectiles.duplicate():
		p.index += 1
		var path: Array[Vector2i] = p.path
		if p.index >= path.size():
			_end_projectile(p, Occupancy.NO_CELL)
			continue
		var cell := path[p.index]
		if Grid.blocks_sight(cell):
			_end_projectile(p, cell)
			continue
		var occupant_id := Occupancy.occupant(cell)
		if occupant_id == 0 or occupant_id == p.owner:
			continue
		var owner: SimEntity = _sim.entities.get(p.owner)
		var target: SimEntity = _sim.entities.get(occupant_id)
		if owner != null and target != null and can_harm(owner, target):
			_end_projectile(p, Occupancy.NO_CELL)
			resolve(owner, target, float(p.attack), str(p.kind), p.element)
		else:
			# Anything else on the path body-blocks the shot.
			_end_projectile(p, cell)


func _end_projectile(p: Dictionary, puff_cell: Vector2i) -> void:
	_projectiles.erase(p)
	_sim.emit_event(&"projectile_end", [p.id], Sim.Scope.ALL, 0)
	if puff_cell != Occupancy.NO_CELL:
		_sim.emit_event(&"puff", [puff_cell], Sim.Scope.VISIBLE, p.owner)
