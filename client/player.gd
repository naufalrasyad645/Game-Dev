class_name Player
extends Actor
## The local player (spec §3). Reads input, keeps a direction queue and asks for steps through
## step_wanted; the owner of the rules answers synchronously with begin_step() or does nothing (reject).

signal step_wanted(dir: Vector2i, run: bool)
signal turn_wanted(dir: Vector2i)

const DIR_ACTIONS: Dictionary[StringName, Vector2i] = {
	&"move_up": Vector2i.UP,
	&"move_down": Vector2i.DOWN,
	&"move_left": Vector2i.LEFT,
	&"move_right": Vector2i.RIGHT,
}

var input_enabled := true

## Held directions in press order; the last one is the active direction.
var _held: Array[Vector2i] = []
var _queue: Array[Vector2i] = []
var _retry_at_ms := 0
var _turn_at_ms := 0


func _ready() -> void:
	step_finished.connect(_on_step_finished)


func _process(delta: float) -> void:
	_advance(delta)
	_track_held()
	if not input_enabled or not is_visible_in_tree():
		_queue.clear()
		return
	if not is_stepping and Time.get_ticks_msec() >= _retry_at_ms:
		var dir := held_direction()
		if dir != Vector2i.ZERO and not Input.is_key_pressed(KEY_CTRL):
			_attempt(dir)


## R-09: the facing row comes from the last non-zero input, never from the movement delta.
func held_direction() -> Vector2i:
	return _held.back() if not _held.is_empty() else Vector2i.ZERO


func queued() -> Array[Vector2i]:
	return _queue.duplicate()


func _track_held() -> void:
	for action in DIR_ACTIONS:
		var dir := DIR_ACTIONS[action]
		if Input.is_action_just_pressed(action):
			_held.erase(dir)
			_held.append(dir)
			_on_direction_pressed(dir)
		elif not Input.is_action_pressed(action):
			_held.erase(dir)


func _on_direction_pressed(dir: Vector2i) -> void:
	if not input_enabled:
		return
	if Input.is_key_pressed(KEY_CTRL):
		# Mirage: Ctrl + direction turns in place without stepping (the server rate-limits it).
		if not is_stepping and dir != facing and Time.get_ticks_msec() >= _turn_at_ms:
			_turn_at_ms = Time.get_ticks_msec() + Constants.TURN_INTERVAL_MS
			face(dir)
			turn_wanted.emit(dir)
		return
	if is_stepping:
		# Spec §3.3: a direction pressed mid-step is queued (max QUEUE_DEPTH, R-06).
		if _queue.size() < Constants.QUEUE_DEPTH:
			_queue.append(dir)
	else:
		# R-08: facing updates on the frame the input arrives, before validation.
		face(dir)


## Asks for one step. A refusal leaves the actor in place but already turned (R-05), and clears
## the queue (spec §3.6). Retrying waits one tick so a held key against a wall never jitters (T-05).
func _attempt(dir: Vector2i) -> void:
	face(dir)
	step_wanted.emit(dir, Input.is_action_pressed(&"run"))
	if not is_stepping:
		_queue.clear()
		_retry_at_ms = Time.get_ticks_msec() + int(Constants.TICK * 1000.0)


func _on_step_finished() -> void:
	if not input_enabled:
		_queue.clear()
		return
	if not _queue.is_empty():
		_attempt(_queue.pop_front())
	elif held_direction() != Vector2i.ZERO:
		_attempt(held_direction())
	else:
		# R-06: the queue is flushed whenever the player becomes idle.
		_queue.clear()
