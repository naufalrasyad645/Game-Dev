class_name MobBrain
extends RefCounted
## Monster spawning and behaviour. Stats are the wiki's (health, experience, melee / distance / magic /
## defence, speed, element, resistances, spells); behaviour follows design spec §10 where the wiki is silent.
## IDLE (2–6 s) -> WANDER near home; a player within 5 tiles (wiki detection range) -> CHASE; in reach ->
## auto attack; below 25% HP -> FLEE once; beyond the leash or target lost -> RETURN (invulnerable, heals).
## Pathing is greedy: straight at the goal, else the perpendicular axis, else wait a tick.

## A monster stuck on its way home this long is put back at its spawn so it can never hang forever.
const RETURN_GIVE_UP_S := 3.0
## Directional beam length and its share of the monster's attack (wiki Shapes: Beam is directional).
const BEAM_TILES := 4
## Monster self-heals (wiki: Refectio, Divinus): cast below half health, restoring a fifth (assumed; the
## amounts are server-side).
const SELF_HEALS: Array[String] = ["refectio_self", "divinus"]
const SELF_HEAL_BELOW := 0.5
const SELF_HEAL_PCT := 0.2
## A monster volley looses this many arrows, splitting the spell's damage between them.
const VOLLEY_ARROWS := 3

var _sim
var _tables: Array[Dictionary] = []
var _next_id: int
## Players gathered once per tick: only they can be prey, and scanning every entity for every monster
## grows with the square of the monster count.
var _players: Array[SimEntity] = []


func _init(sim: Node) -> void:
	_sim = sim
	_next_id = Sim.MOB_ID_BASE


## One record per spawn-table row; every slot starts due, so the map fills on the first tick.
func setup_spawns() -> void:
	_tables.clear()
	for map: Dictionary in Grid.maps():
		for row: Dictionary in map.get("npc_spawns", []):
			if Db.mob(str(row.mob)).is_empty():
				push_warning("Spawn table on %s names unknown mob %s" % [map.id, row.mob])
				continue
			var due: Array[int] = []
			for i in int(row.count):
				due.append(0)
			_tables.append({
				"mob": str(row.mob), "anchor": Db.cell(row.anchor), "radius": int(row.get("radius", Constants.SPAWN_SEARCH_TILES)),
				"respawn": Constants.ticks(float(row.respawn_sec)), "due": due,
			})


func update() -> void:
	for i in _tables.size():
		_spawn_due(i)
	_players.clear()
	for e: SimEntity in _sim.entities.values():
		if e.is_player():
			_players.append(e)
	for e: SimEntity in _sim.entities.values():
		if not e.is_mob():
			continue
		if e.life == SimEntity.Life.DEAD:
			if _sim.tick >= e.life_until:
				_despawn(e)
			continue
		_think(e)


# --- spawning (spec §3.3) ---

func _spawn_due(index: int) -> void:
	var table := _tables[index]
	var due: Array[int] = table.due
	for slot in range(due.size() - 1, -1, -1):
		if _sim.tick < due[slot]:
			continue
		var cell := _free_cell_near(table.anchor, table.radius)
		if cell == Occupancy.NO_CELL:
			# A spawn that cannot find a free tile retries next tick rather than stacking.
			return
		due.remove_at(slot)
		spawn(table.mob, cell, index)


func _free_cell_near(anchor: Vector2i, radius: int) -> Vector2i:
	for attempt in 12:
		var cell: Vector2i = anchor + Vector2i(_sim.rng.randi_range(-radius, radius), _sim.rng.randi_range(-radius, radius))
		if Grid.is_walkable(cell) and Occupancy.is_free(cell) and Grid.warp_at(cell).is_empty() and not Grid.is_safe_cell(cell):
			return cell
	return Occupancy.NO_CELL


func spawn(mob_id: String, cell: Vector2i, table_index: int) -> SimEntity:
	var def := Db.mob(mob_id)
	var e := SimEntity.new()
	e.id = _next_id
	_next_id -= 1
	e.kind = SimEntity.Kind.MOB
	e.mob_id = mob_id
	e.spawn_index = table_index
	e.display_name = str(def.get("name", mob_id))
	e.sprite = str(def.get("sprite", ""))
	e.experience = int(def.get("experience", 0))
	e.level = Rules.level_from_experience(e.experience)
	e.mob_attack = {
		"melee": int(def.get("melee", 0)), "distance": int(def.get("distance", 0)),
		"magic": int(def.get("magic", 0)), "defence": int(def.get("defence", 0)),
	}
	e.attack_type = str(def.get("attack", _attack_type(e.mob_attack)))
	e.element = str(def.get("element", "physical"))
	e.resist = (def.get("resist", {}) as Dictionary).duplicate()
	e.speed = float(def.get("speed", 1.0))
	e.derived = {"max_hp": int(def.get("health", 1))}
	e.recompute()
	e.hp = e.max_hp()
	e.cell = cell
	e.home = cell
	e.facing = Vector2i.DOWN
	_idle(e)
	_sim.add_entity(e)
	return e


## The attack of a monster without a wiki "attack" type: whichever value is highest, melee first on a tie.
static func _attack_type(values: Dictionary) -> String:
	var best := "melee"
	for kind in ["distance", "magic"]:
		if int(values[kind]) > int(values[best]):
			best = kind
	return best


func _despawn(e: SimEntity) -> void:
	if e.spawn_index >= 0 and e.spawn_index < _tables.size():
		var table := _tables[e.spawn_index]
		(table.due as Array[int]).append(_sim.tick + int(table.respawn))
	_sim.remove_entity(e.id)


# --- behaviour ---

func _think(e: SimEntity) -> void:
	match e.brain:
		SimEntity.Brain.IDLE:
			if _acquire(e):
				return
			if _sim.tick >= e.brain_until:
				e.goal = _wander_goal(e)
				e.brain = SimEntity.Brain.WANDER
		SimEntity.Brain.WANDER:
			if _acquire(e):
				return
			if e.cell == e.goal or not _walk_toward(e, e.goal):
				_idle(e)
		SimEntity.Brain.CHASE:
			_chase(e)
		SimEntity.Brain.FLEE:
			_flee(e)
		SimEntity.Brain.RETURN:
			_return_home(e)


func _idle(e: SimEntity) -> void:
	e.brain = SimEntity.Brain.IDLE
	e.brain_until = _sim.tick + Constants.ticks(_sim.rng.randf_range(Constants.IDLE_MIN_S, Constants.IDLE_MAX_S))


func _wander_goal(e: SimEntity) -> Vector2i:
	for attempt in 6:
		var goal: Vector2i = e.home + Vector2i(
				_sim.rng.randi_range(-Constants.WANDER_TILES, Constants.WANDER_TILES),
				_sim.rng.randi_range(-Constants.WANDER_TILES, Constants.WANDER_TILES))
		if Grid.is_walkable(goal) and Grid.map_id_at(goal) == Grid.map_id_at(e.home):
			return goal
	return e.home


## Monsters detect the nearest living player within 5 tiles (wiki), never one in a safe cell.
func _acquire(e: SimEntity) -> bool:
	var best: SimEntity = null
	var best_distance := Constants.AGGRO_TILES + 1
	for other: SimEntity in _players:
		if not _is_prey(e, other):
			continue
		var distance := Grid.chebyshev(e.cell, other.cell)
		if distance < best_distance:
			best = other
			best_distance = distance
	if best == null:
		return false
	e.target = best.id
	e.brain = SimEntity.Brain.CHASE
	return true


func _is_prey(e: SimEntity, other: SimEntity) -> bool:
	return other.is_player() and other.is_alive() and Grid.map_id_at(other.cell) == Grid.map_id_at(e.cell) \
			and not Grid.is_safe_cell(other.cell)


func _chase(e: SimEntity) -> void:
	var target: SimEntity = _sim.entities.get(e.target)
	if target == null or not _is_prey(e, target) or Grid.chebyshev(e.cell, e.home) > Constants.LEASH_TILES:
		_start_return(e)
		return
	if not e.fled and float(e.hp) / e.max_hp() < Constants.FLEE_HP_PCT:
		e.brain = SimEntity.Brain.FLEE
		e.fled = true
		e.brain_until = _sim.tick + Constants.ticks(Constants.FLEE_MAX_S)
		return
	if _sim.tick >= e.next_spell and _cast_spell(e, target):
		return
	if _sim.combat.in_reach(e, target, e.attack_range()):
		e.facing = dir_toward(e.cell, target.cell)
		_sim.combat.try_attack(e)
		return
	_walk_toward(e, target.cell)


## Wiki monster spells, named <element>_<shape> (Spells#Fixed Shape Spells). Whirlwinds, rings, big and cross
## explosions are fixed shapes around the monster; cones and beams point at the target; targeted and arrow
## explosions burst on it; volleys, scatter shots, axes and single-target spells (Incutio, Nex) strike it.
## Refectio and Divinus heal the monster itself. Shape sizes follow the player spells of the same name.
func _cast_spell(e: SimEntity, target: SimEntity) -> bool:
	var spells: Array = Db.mob(e.mob_id).get("spells", [])
	if spells.is_empty() or Grid.chebyshev(e.cell, target.cell) > BEAM_TILES:
		return false
	return cast(e, target, spells[_sim.rng.randi() % spells.size()])


func cast(e: SimEntity, target: SimEntity, spell: String) -> bool:
	if spell in SELF_HEALS:
		if e.hp > e.max_hp() * SELF_HEAL_BELOW:
			return false
		e.next_spell = _sim.tick + Constants.ticks(Constants.MONSTER_SPELL_S)
		_sim.emit_event(&"cast", [e.id, spell], Sim.Scope.VISIBLE, e.id)
		_sim.heal(e, roundi(e.max_hp() * SELF_HEAL_PCT))
		return true
	var prefix := spell.get_slice("_", 0)
	var element := prefix if prefix in Constants.ELEMENTS else e.element
	var shape := spell.trim_prefix(prefix + "_") if prefix in Constants.ELEMENTS else spell
	var victims: Array[SimEntity] = []
	var hits := 1
	var power := 1.0
	match shape:
		"whirlwind":
			victims = _harmable(e, func(c: Vector2i) -> bool: return Grid.chebyshev(e.cell, c) == 1)
			_sim.emit_event(&"area", [e.cell, 1, element], Sim.Scope.VISIBLE, e.id)
		"ring", "alternative_ring", "big_explosion":
			victims = _harmable(e, func(c: Vector2i) -> bool: return Grid.chebyshev(e.cell, c) in [1, 2])
			_sim.emit_event(&"area", [e.cell, 2, element], Sim.Scope.VISIBLE, e.id)
		"cross_explosion":
			victims = _harmable(e, func(c: Vector2i) -> bool:
				var d := c - e.cell
				return (d.x == 0) != (d.y == 0) and maxi(absi(d.x), absi(d.y)) <= 3)
			_sim.emit_event(&"area", [e.cell, 1, element], Sim.Scope.VISIBLE, e.id)
		"cone_explosion":
			e.facing = dir_toward(e.cell, target.cell)
			victims = _harmable(e, func(c: Vector2i) -> bool:
				var d := c - e.cell
				var along: int = d.x * e.facing.x + d.y * e.facing.y
				var across: int = absi(d.x * e.facing.y + d.y * e.facing.x)
				return along >= 1 and along <= 3 and across < along)
			_sim.emit_event(&"area", [e.cell + e.facing * 2, 1, element], Sim.Scope.VISIBLE, e.id)
		"targeted_explosion", "arrow_explosion":
			if not Grid.has_los(e.cell, target.cell):
				return false
			victims = _harmable(e, func(c: Vector2i) -> bool: return Grid.chebyshev(target.cell, c) <= 1)
			_sim.emit_event(&"area", [target.cell, 1, element], Sim.Scope.VISIBLE, e.id)
		"scatter_shot":
			if not Grid.has_los(e.cell, target.cell):
				return false
			victims = _harmable(e, func(c: Vector2i) -> bool: return Grid.chebyshev(target.cell, c) <= 1 and Grid.has_los(target.cell, c))
			_sim.emit_event(&"area", [target.cell, 1, element], Sim.Scope.VISIBLE, e.id)
		"volley", "throwing_axe", "incutio", "nex":
			if not Grid.has_los(e.cell, target.cell):
				return false
			victims.append(target)
			if shape == "volley":
				hits = VOLLEY_ARROWS
				power = 1.0 / VOLLEY_ARROWS
			_sim.emit_event(&"spell", [e.id, target.cell, element], Sim.Scope.VISIBLE, e.id)
		_:
			# Beams (simple, wide, omnidirectional): a straight line toward the target.
			e.facing = dir_toward(e.cell, target.cell)
			for i in range(1, BEAM_TILES + 1):
				var cell := e.cell + e.facing * i
				if Grid.is_blocked(cell):
					break
				var other: SimEntity = _sim.entities.get(Occupancy.occupant(cell))
				if other != null and _sim.combat.can_harm(e, other):
					victims.append(other)
			_sim.emit_event(&"beam", [e.id, e.facing, BEAM_TILES, element], Sim.Scope.VISIBLE, e.id)
	e.next_spell = _sim.tick + Constants.ticks(Constants.MONSTER_SPELL_S)
	if victims.is_empty():
		return false
	_sim.emit_event(&"cast", [e.id, spell], Sim.Scope.VISIBLE, e.id)
	var area := not shape in ["volley", "throwing_axe", "incutio", "nex"] and not shape.ends_with("beam")
	for victim in victims:
		for i in hits:
			if victim.is_alive():
				_sim.combat.resolve(e, victim, e.attack_value() * power, "magic", element, area)
	return true


## Living things the monster may hit standing on a cell that passes `in_shape`.
func _harmable(e: SimEntity, in_shape: Callable) -> Array[SimEntity]:
	var found: Array[SimEntity] = []
	for other: SimEntity in _players:
		if _sim.combat.can_harm(e, other) and in_shape.call(other.cell):
			found.append(other)
	return found


func _flee(e: SimEntity) -> void:
	var target: SimEntity = _sim.entities.get(e.target)
	if target == null or not _is_prey(e, target) or Grid.chebyshev(e.cell, e.home) > Constants.LEASH_TILES:
		_start_return(e)
		return
	if Grid.chebyshev(e.cell, target.cell) > Constants.AGGRO_TILES or _sim.tick >= e.brain_until:
		e.brain = SimEntity.Brain.CHASE
		return
	if _sim.tick >= e.next_step and _sim.tick >= e.lock_until:
		_greedy(e, e.cell * 2 - target.cell)


## Wiki Mind Games / Concussive Shot: the monster turns on someone else or retreats home.
func distract(e: SimEntity, caster: SimEntity) -> void:
	var others: Array = _sim.social.party_members_near(caster, Constants.AGGRO_TILES).filter(
			func(m: SimEntity) -> bool: return m != caster and m.id != e.target)
	if others.is_empty():
		_start_return(e)
	else:
		e.target = others[_sim.rng.randi() % others.size()].id
		e.brain = SimEntity.Brain.CHASE


func _start_return(e: SimEntity) -> void:
	e.brain = SimEntity.Brain.RETURN
	e.target = 0
	e.stuck_since = -1


func _return_home(e: SimEntity) -> void:
	if e.cell == e.home or Grid.chebyshev(e.cell, e.home) <= 1 and not Occupancy.is_free(e.home):
		_arrive_home(e)
		return
	if _sim.tick < e.next_step:
		return
	if _greedy(e, e.home):
		e.stuck_since = -1
	elif e.stuck_since < 0:
		e.stuck_since = _sim.tick
	elif _sim.tick - e.stuck_since > Constants.ticks(RETURN_GIVE_UP_S):
		_sim.teleport(e, e.home, Vector2i.DOWN)
		_arrive_home(e)


## Monsters heal to full on arrival, which kills endless kiting without anti-kite machinery.
func _arrive_home(e: SimEntity) -> void:
	e.fled = false
	if e.hp < e.max_hp():
		e.hp = e.max_hp()
		_sim.send_vitals(e)
	_idle(e)


## Returns false when the goal cannot be approached this tick (blocked both ways).
func _walk_toward(e: SimEntity, goal: Vector2i) -> bool:
	if _sim.tick < e.next_step or _sim.tick < e.lock_until:
		return true
	return _greedy(e, goal)


## Greedy step: the longer axis first, then the perpendicular one; never onto a warp or a safe cell.
func _greedy(e: SimEntity, goal: Vector2i) -> bool:
	var delta := goal - e.cell
	if delta == Vector2i.ZERO:
		return false
	var primary := Vector2i(signi(delta.x), 0) if absi(delta.x) >= absi(delta.y) else Vector2i(0, signi(delta.y))
	var secondary := Vector2i(0, signi(delta.y)) if primary.x != 0 else Vector2i(signi(delta.x), 0)
	for dir in [primary, secondary]:
		if dir == Vector2i.ZERO:
			continue
		var to: Vector2i = e.cell + dir
		if not Grid.warp_at(to).is_empty() or Grid.is_safe_cell(to) or Grid.map_id_at(to) != Grid.map_id_at(e.home):
			continue
		if _sim.step_entity(e, dir, false):
			return true
	return false


static func dir_toward(from: Vector2i, to: Vector2i) -> Vector2i:
	var delta := to - from
	if delta == Vector2i.ZERO:
		return Vector2i.DOWN
	if absi(delta.x) >= absi(delta.y):
		return Vector2i(signi(delta.x), 0)
	return Vector2i(0, signi(delta.y))
