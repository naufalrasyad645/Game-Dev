class_name Actor
extends Node2D
## A tile-stepped character. Its logical position is always exactly one tile (R-01); the pixel
## position is interpolation for rendering only (R-02). Actors never decide where they may go: they only
## draw what the simulation already decided (steps, hits, deaths). Equipment draws as overlay strips on
## top of the body, all sharing the body's frame (design spec §7.4 paperdoll).

signal cell_changed(cell: Vector2i)
signal step_finished

## Height from the tile centre to the top of an 18 px sprite, in world px; overlays anchor above it.
const HEAD_HEIGHT := 13.0
const SPRITE_OFFSET := Vector2(0, -4)
const SIT_DROP := 2.0

var cell := Vector2i.ZERO
var facing := Vector2i.DOWN
var display_name := ""
var is_stepping := false
## Simulation entity this actor draws, and what the HUD needs to know about it.
var entity_id := 0
var kind := "player"
var level := 1
var hp := 1
var max_hp := 1
var hostile := false
var life := "alive"
var sitting := false
var npc_id := ""
var vocation := ""
## Wiki "bleeds": blood, slime or water (the hit splash and floor splat).
var bleed := "blood"
var resist: Dictionary = {}

var _sprite := Sprite2D.new()
## Player looks (Outfits): back, skin and head sheets beside the body (_sprite), all on the body's frame.
var _look_layers: Dictionary[String, Sprite2D] = {}
var _frame_size := MirageSprite.FRAME_SIZE
var _frame_count := 11
var _from_px := Vector2.ZERO
var _to_px := Vector2.ZERO
var _duration := Constants.STEP_TIME
var _elapsed := 0.0
var _frame := 0
## Seconds alive, for strips that animate on their own (MirageSprite.looping_frame).
var _clock := 0.0


func _init() -> void:
	_setup_sprite(_sprite)
	add_child(_sprite)


func _setup_sprite(sprite: Sprite2D) -> void:
	sprite.region_enabled = true
	sprite.offset = SPRITE_OFFSET


func setup(name_text: String, strip: Texture2D) -> void:
	display_name = name_text
	_sprite.texture = strip
	_frame_size = MirageSprite.frame_size(strip)
	_frame_count = MirageSprite.frame_count(strip)
	_apply_offset()
	_show_idle()


## Applies a simulation `info` block (Sim.info) to this actor.
func apply_info(id: int, info: Dictionary) -> void:
	entity_id = id
	kind = str(info.get("kind", "player"))
	level = int(info.get("level", 1))
	hp = int(info.get("hp", 1))
	max_hp = int(info.get("max_hp", 1))
	hostile = bool(info.get("hostile", false))
	npc_id = str(info.get("npc", ""))
	vocation = str(info.get("vocation", ""))
	bleed = str(info.get("bleed", "blood"))
	resist = info.get("resist", {})
	set_look(info.get("look", {}))
	set_sitting(bool(info.get("sitting", false)))
	set_life(str(info.get("life", "alive")))


## A Mirage player look (shared/outfits.gd): the body sheet tinted, then skin, head (tinted) and the back
## item, all showing the body's frame. Worn equipment is never drawn, as in the Mirage client.
func set_look(look: Dictionary) -> void:
	for layer: Sprite2D in _look_layers.values():
		layer.queue_free()
	_look_layers.clear()
	if look.is_empty():
		_sprite.modulate = Color.WHITE
		return
	_sprite.texture = _sheet(int(look.get("body", Outfits.NONE)))
	_sprite.modulate = Color(str(look.get("body_colour", Outfits.WHITE)))
	_frame_size = MirageSprite.FRAME_SIZE
	_frame_count = MirageSprite.frame_count(_sprite.texture)
	for part: String in ["skin", "head", "back"]:
		var texture := _sheet(int(look.get(part, Outfits.NONE)))
		if texture == null:
			continue
		var layer := Sprite2D.new()
		_setup_sprite(layer)
		layer.texture = texture
		if part == "head":
			layer.modulate = Color(str(look.get("head_colour", Outfits.WHITE)))
		add_child(layer)
		_look_layers[part] = layer
	_apply_offset()
	_set_frame(_frame)


## [texture, tint] per drawn sheet in draw order, for a corpse that keeps this look.
func body_layers() -> Array:
	var layers: Array = [[_sprite.texture, _sprite.modulate]]
	for part: String in ["skin", "head"]:
		if _look_layers.has(part):
			layers.append([_look_layers[part].texture, _look_layers[part].modulate])
	return layers


## Where this actor's sprite is drawn, in world space (click targeting).
func pick_rect() -> Rect2:
	var size := Vector2.ONE * _frame_size
	return Rect2(position + _sprite.offset - size * 0.5, size)


func strip() -> Texture2D:
	return _sprite.texture


static func _sheet(sprite: int) -> Texture2D:
	var path := Outfits.sprite_path(sprite)
	return load(path) if not path.is_empty() and ResourceLoader.exists(path) else null


func head_height() -> float:
	return HEAD_HEIGHT + (_frame_size - MirageSprite.FRAME_SIZE)


func place_at(new_cell: Vector2i) -> void:
	cell = new_cell
	position = Grid.cell_to_world(cell)
	is_stepping = false
	_show_idle()
	cell_changed.emit(cell)


## R-05/R-08: turning never needs validation, so a blocked step still turns the actor.
func face(dir: Vector2i) -> void:
	if not Grid.is_valid_dir(dir):
		return
	facing = dir
	if not is_stepping:
		_show_idle()


## Starts the pixel interpolation of a step that was already approved by whoever owns the rules.
func begin_step(new_cell: Vector2i, dir: Vector2i, duration: float) -> void:
	facing = dir
	_from_px = position
	_to_px = Grid.cell_to_world(new_cell)
	_duration = duration
	_elapsed = 0.0
	is_stepping = true
	cell = new_cell
	if life != "dead":
		_set_frame(MirageSprite.walk_frame(facing, 0.0, _frame_count))
	cell_changed.emit(cell)


func is_attackable() -> bool:
	return hostile and life == "alive"


## alive / dead (lying corpse frame) / ghost (60% opacity, can walk).
func set_life(state: String) -> void:
	life = state
	modulate.a = Constants.GHOST_ALPHA if state == "ghost" else 1.0
	if state == "dead":
		is_stepping = false
		position = Grid.cell_to_world(cell)
		_set_frame(MirageSprite.dead_frame(_frame_count))
	else:
		_show_idle()


func set_sitting(value: bool) -> void:
	sitting = value
	_apply_offset()


func dead_region() -> Rect2:
	return MirageSprite.region(MirageSprite.dead_frame(_frame_count), _frame_size)


## Feet on the tile: a sprite taller than the 16 px tile overlaps the tile above (§15 depth by y).
func _apply_offset() -> void:
	var lift := -(_frame_size / 2.0 - 5.0) + (SIT_DROP if sitting else 0.0)
	_sprite.offset = Vector2(0, lift)
	for layer: Sprite2D in _look_layers.values():
		layer.offset = Vector2(0, lift)


func _set_frame(frame: int) -> void:
	_frame = frame
	_sprite.region_rect = MirageSprite.region(frame, _frame_size)
	for layer: Sprite2D in _look_layers.values():
		layer.region_rect = MirageSprite.region(frame, _frame_size)
	# Mirage draw order: the back item behind the body, except facing north where it covers the back.
	var back: Sprite2D = _look_layers.get("back")
	if back != null:
		var wanted := get_child_count() - 1 if facing == Vector2i.UP and life != "dead" else 0
		if back.get_index() != wanted:
			move_child(back, wanted)


func _process(delta: float) -> void:
	_advance(delta)


func _advance(delta: float) -> void:
	_clock += delta
	if _frame_count >= MirageSprite.LOOPING_FRAMES and life != "dead":
		_set_frame(MirageSprite.looping_frame(facing, _clock, _frame_count))
	if not is_stepping:
		return
	_elapsed += delta
	var t := minf(_elapsed / _duration, 1.0)
	position = _from_px.lerp(_to_px, t)
	# Movement-driven animation like the Mirage client: the frame follows the step's progress.
	if life != "dead" and _frame_count < MirageSprite.LOOPING_FRAMES:
		_set_frame(MirageSprite.walk_frame(facing, t, _frame_count) if t < 1.0 else MirageSprite.idle_frame(facing, _frame_count))
	if t >= 1.0:
		is_stepping = false
		step_finished.emit()


func _show_idle() -> void:
	if life == "dead":
		return
	_set_frame(MirageSprite.idle_frame(facing, _frame_count))
