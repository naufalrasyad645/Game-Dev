class_name Proximity
extends RefCounted
## Card state machine (spec §6): IDLE -> NEAR -> PINNED -> COOLDOWN -> NEAR.
## Pure tile logic with no scene access, so tests drive it directly.

signal target_changed(previous: int, current: int)
signal pinned_changed(pinned: bool)

enum State { IDLE, NEAR, PINNED, COOLDOWN }

const NONE := -1
const FAR_AWAY := 1 << 30

var state := State.IDLE
## Member index whose card is showing, or NONE.
var target := NONE
var _cooldown_left := 0.0


## `cells[i]` is member i's tile, or Occupancy.NO_CELL when that member is not in the world.
func update(player: Vector2i, cells: Array[Vector2i]) -> void:
	match state:
		State.IDLE, State.NEAR:
			_update_near(player, cells)
		State.PINNED:
			# R-19: a pinned panel closes by itself beyond CARD_BREAK.
			if _distance(player, cells, target) > Constants.CARD_BREAK:
				_unpin()


## E key. Ignored while IDLE and during COOLDOWN, so spamming it cannot corrupt state (T-13).
func toggle_pin() -> void:
	match state:
		State.NEAR:
			state = State.PINNED
			pinned_changed.emit(true)
		State.PINNED:
			_unpin()


## Escape. Returns true when it closed the panel, so the caller does not also treat it as "back".
func cancel() -> bool:
	if state != State.PINNED:
		return false
	_unpin()
	return true


func tick(delta: float, player: Vector2i, cells: Array[Vector2i]) -> void:
	if state != State.COOLDOWN:
		return
	_cooldown_left -= delta
	if _cooldown_left <= 0.0:
		state = State.NEAR if target != NONE else State.IDLE
		update(player, cells)


func _update_near(player: Vector2i, cells: Array[Vector2i]) -> void:
	var best := _nearest_within(player, cells, Constants.CARD_NEAR)
	if target == NONE:
		_set_target(best)
	elif best != NONE and best != target and _closer(player, cells, best, target):
		# R-16: nearest wins, ties to the lowest member id.
		_set_target(best)
	elif _distance(player, cells, target) > Constants.CARD_FAR:
		# R-15: hysteresis — enter at <= CARD_NEAR, leave only beyond CARD_FAR.
		_set_target(best)
	state = State.NEAR if target != NONE else State.IDLE


func _nearest_within(player: Vector2i, cells: Array[Vector2i], radius: int) -> int:
	var best := NONE
	for i in cells.size():
		if _distance(player, cells, i) <= radius and (best == NONE or _closer(player, cells, i, best)):
			best = i
	return best


func _closer(player: Vector2i, cells: Array[Vector2i], a: int, b: int) -> bool:
	var da := _distance(player, cells, a)
	var db := _distance(player, cells, b)
	return da < db or (da == db and a < b)


## R-14: Chebyshev distance in tiles.
func _distance(player: Vector2i, cells: Array[Vector2i], index: int) -> int:
	if index < 0 or index >= cells.size() or cells[index] == Occupancy.NO_CELL:
		return FAR_AWAY
	return Grid.chebyshev(player, cells[index])


func _set_target(index: int) -> void:
	if index == target:
		return
	var previous := target
	target = index
	target_changed.emit(previous, target)


func _unpin() -> void:
	state = State.COOLDOWN
	_cooldown_left = Constants.UNPIN_COOLDOWN
	pinned_changed.emit(false)
