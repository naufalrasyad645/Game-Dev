class_name PvpDesk
extends RefCounted
## Skulls and the PvP combat lock, from the Mirage Realms wiki (PvP):
## - Hitting a peaceful player unprovoked gives a white skull; hitting a skulled player unprovoked while
##   unskulled gives a yellow skull only the two of you see. Defending against someone who attacked you
##   first is free, unless you carry a skull of your own.
## - Attacking a player locks you out of safe zones for 1 minute, killing one for 10 minutes.
## - 7-13 unjust kills within 7 days make an Outlaw (red skull), 14+ an Exile (black skull); both last
##   7 days after the last kill and survive death.
## - Death penalty: yellow or white 25%, red 50%, black 100% + 10% per kill above 14 (else the normal loss).

enum Skull { NONE, WHITE, RED, BLACK }

const SKULL_NAMES: Array[String] = ["", "white", "red", "black"]
const YELLOW := "yellow"
const LOCK_ATTACK_S := 60.0
const LOCK_KILL_S := 600.0
## How long an unprovoked attack lets the victim fight back freely.
const PROVOKED_S := 60.0
const KILL_WINDOW_S := 7 * 24 * 3600
const OUTLAW_KILLS := 7
const EXILE_KILLS := 14
const PENALTY_SKULL := 0.25
const PENALTY_OUTLAW := 0.5
const PENALTY_EXILE := 1.0
const PENALTY_EXILE_PER_KILL := 0.1
const UPDATE_EVERY_TICKS := 20

var _sim: Node


func _init(sim: Node) -> void:
	_sim = sim


## Every damaging player-on-player hit, before the death check.
func on_hit(attacker: SimEntity, victim: SimEntity) -> void:
	if not attacker.is_player() or not victim.is_player() or attacker == victim:
		return
	var now: int = _sim.tick
	var defending := int(attacker.pvp_aggressors.get(victim.id, -1)) >= now
	if defending and attacker.skull == Skull.NONE:
		return
	victim.pvp_aggressors[attacker.id] = now + Constants.ticks(PROVOKED_S)
	attacker.pvp_lock_until = maxi(attacker.pvp_lock_until, now + Constants.ticks(LOCK_ATTACK_S))
	if defending:
		_send_lock(attacker)
		return
	if victim.skull != Skull.NONE or victim.pvp_yellow.has(attacker.id):
		if attacker.skull == Skull.NONE and not attacker.pvp_yellow.has(victim.id):
			attacker.pvp_yellow[victim.id] = true
			_sim.emit_event(&"skull", [attacker.id, YELLOW], Sim.Scope.LIST, attacker.id, [attacker.id, victim.id])
	elif attacker.skull == Skull.NONE:
		_set_skull(attacker, Skull.WHITE)
	_send_lock(attacker)


## Called from Sim.kill_player before the experience loss: the share of progress this death costs,
## or -1 for the normal penalty.
func death_rate(victim: SimEntity, killer: SimEntity) -> float:
	match victim.skull:
		Skull.WHITE:
			return PENALTY_SKULL
		Skull.RED:
			return PENALTY_OUTLAW
		Skull.BLACK:
			return PENALTY_EXILE + PENALTY_EXILE_PER_KILL * maxi(_recent_kills(victim) - EXILE_KILLS, 0)
	if killer != null and victim.pvp_yellow.has(killer.id):
		return PENALTY_SKULL
	return -1.0


## After a player died: the killer's unjust kill and skull, the victim's skulls and locks reset.
func on_death(victim: SimEntity, killer: SimEntity) -> void:
	if killer != null and killer.is_player() and killer != victim:
		var justified: bool = int(killer.pvp_aggressors.get(victim.id, -1)) >= _sim.tick or victim.skull != Skull.NONE \
				or victim.pvp_yellow.has(killer.id)
		if not justified:
			killer.pvp_kills.append(Time.get_unix_time_from_system())
			_prune(killer)
			var kills := killer.pvp_kills.size()
			_set_skull(killer, Skull.BLACK if kills >= EXILE_KILLS else Skull.RED if kills >= OUTLAW_KILLS else maxi(killer.skull, Skull.WHITE))
			killer.pvp_lock_until = maxi(killer.pvp_lock_until, _sim.tick + Constants.ticks(LOCK_KILL_S))
			_send_lock(killer)
	if victim.skull == Skull.WHITE:
		_set_skull(victim, Skull.NONE)
	_clear_yellow(victim)
	for other: SimEntity in _sim.entities.values():
		if other.is_player() and other.pvp_yellow.has(victim.id):
			other.pvp_yellow.erase(victim.id)
			_sim.emit_event(&"skull", [other.id, ""], Sim.Scope.LIST, other.id, [other.id, victim.id])
	victim.pvp_aggressors.clear()
	victim.pvp_lock_until = 0
	_send_lock(victim)


## A locked player may not step from open ground into a safe zone.
func blocks_step(e: SimEntity, to: Vector2i) -> bool:
	return is_locked(e) and Grid.is_safe_cell(to) and not Grid.is_safe_cell(e.cell)


func is_locked(e: SimEntity) -> bool:
	return _sim.tick < e.pvp_lock_until


func skull_name(e: SimEntity) -> String:
	return SKULL_NAMES[e.skull]


func update() -> void:
	if _sim.tick % UPDATE_EVERY_TICKS != 0:
		return
	for e: SimEntity in _sim.entities.values():
		if not e.is_player():
			continue
		# Catch-all for emote changes no single event announces (party joins, NPC panes closing).
		_sim.refresh_emote(e)
		for id: int in e.pvp_aggressors.keys():
			if int(e.pvp_aggressors[id]) < _sim.tick:
				e.pvp_aggressors.erase(id)
		if e.pvp_lock_until > 0 and not is_locked(e):
			e.pvp_lock_until = 0
			if e.skull == Skull.WHITE:
				_set_skull(e, Skull.NONE)
			_clear_yellow(e)
			_send_lock(e)
		if e.skull >= Skull.RED:
			_prune(e)
			if e.pvp_kills.size() < OUTLAW_KILLS:
				_set_skull(e, Skull.NONE)


func load_from(e: SimEntity, save: Dictionary) -> void:
	e.pvp_kills.clear()
	for t: Variant in save.get("pvp_kills", []):
		e.pvp_kills.append(float(t))
	_prune(e)
	var kills := e.pvp_kills.size()
	e.skull = Skull.BLACK if kills >= EXILE_KILLS else Skull.RED if kills >= OUTLAW_KILLS else Skull.NONE


func save_into(e: SimEntity) -> Dictionary:
	return {"pvp_kills": e.pvp_kills.duplicate()}


func _recent_kills(e: SimEntity) -> int:
	_prune(e)
	return e.pvp_kills.size()


func _prune(e: SimEntity) -> void:
	var since := Time.get_unix_time_from_system() - KILL_WINDOW_S
	e.pvp_kills = e.pvp_kills.filter(func(t: float) -> bool: return t >= since)


func _set_skull(e: SimEntity, skull: int) -> void:
	if e.skull == skull:
		return
	e.skull = skull
	_sim.refresh_emote(e)
	if skull == Skull.RED:
		_sim.system(e.id, "You are now an Outlaw.")
	elif skull == Skull.BLACK:
		_sim.system(e.id, "You are now an Exile.")


## Yellow skulls are private: only the two players involved get the "skull" event ("yellow" or "").
func _clear_yellow(e: SimEntity) -> void:
	for id: int in e.pvp_yellow.keys():
		_sim.emit_event(&"skull", [e.id, ""], Sim.Scope.LIST, e.id, [e.id, id])
	e.pvp_yellow.clear()


func _send_lock(e: SimEntity) -> void:
	_sim.emit_event(&"pvp_lock", [is_locked(e)], Sim.Scope.OWNER, e.id)
