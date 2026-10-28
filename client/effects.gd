class_name Effects
extends Node2D
## World-space effects, drawn like the Mirage Realms client (shared/data/fx.json): every effect is one of
## the client's 18x18 strips with its own frame time, tint, random quarter turn and draw layer. A hit is the
## target's bleed splash, then the weapon or spell impact, then a floor splat for 120 s; projectiles fly
## turned toward their heading. `floor_layer` holds splats and corpses and goes under the actors.

const FX_PATH := "res://shared/data/fx.json"
const SHEET_PATH := "res://assets/mirage/effects/%s.png"
const FRAME := 18
## Mirage layers above the creatures: splashes 120, heals 130, impacts and projectiles 140.
const LAYER_Z := {"splash": 1, "heal": 2, "": 3}
## The client's 400 px/s projectiles, for the cosmetic missile of a magic attack.
const MISSILE_PX_PER_S := 400.0
const RING_COLOR := Color(1, 0.85, 0.3)

## Splats, then corpses: below the actors (Mirage LIQUID 20 and BODY 30, creatures at 100).
var floor_layer := Node2D.new()
var _fx: Dictionary = {}
var _frames: Dictionary[String, SpriteFrames] = {}
var _projectiles: Dictionary[int, Node2D] = {}
var _splats: Dictionary[Vector2i, Sprite2D] = {}


func _init() -> void:
	floor_layer.name = "FloorEffects"
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FX_PATH))
	_fx = parsed if parsed is Dictionary else {}


func _ready() -> void:
	z_index = 10


## Plays a Mirage effect once at `world_pos` (centred on the tile, like the client).
func play(effect: String, world_pos: Vector2) -> void:
	var sprite := _sprite(effect)
	if sprite == null:
		return
	sprite.position = world_pos
	add_child(sprite)
	sprite.animation_finished.connect(sprite.queue_free)
	sprite.play()


## A hit: bleed splash (grey block splash for 0 damage), then the impact for the attack, then the splat.
## `impact` is slash / bash / claw / arrow / magic from the server, "" for area hits (splash only).
func hit(world_pos: Vector2, cell: Vector2i, amount: int, impact: String, element: String, bleed: String) -> void:
	play(str(_fx.get("splash", {}).get(bleed, "SPLASH_BLOOD")) if amount > 0 else "SPLASH_BLOCK", world_pos)
	var name := _impact_name(impact, element)
	if not name.is_empty():
		play(name, world_pos)
	if amount > 0:
		splat(cell, bleed)


## MISS poofs; BLOCK and IMMUNE get the grey block splash.
func miss(world_pos: Vector2, text: String) -> void:
	play("ATTACK_MISS_POOF" if text == "MISS" else "SPLASH_BLOCK", world_pos)


## A shot that hit terrain or was body-blocked.
func puff(cell: Vector2i) -> void:
	play("ATTACK_MISS_POOF", Grid.cell_to_world(cell))


func heal(world_pos: Vector2) -> void:
	play("HEALING", world_pos)


func warp(world_pos: Vector2) -> void:
	play("WARP_POOF", world_pos)


## Area spells (whirlwind, scatter, explosion) light up every tile they cover with the element's hit.
func area(cell: Vector2i, radius: int, element: String) -> void:
	var name := _impact_name("magic", element)
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if (x != 0 or y != 0 or radius == 0) and Grid.is_walkable(cell + Vector2i(x, y)):
				play(name, Grid.cell_to_world(cell + Vector2i(x, y)))


## A magic attack's missile: purely cosmetic in the client, it flies straight to the target at 400 px/s
## and vanishes; the impact comes with the hit.
func spell(from: Vector2, cell: Vector2i, element: String) -> void:
	var sprite := _sprite("PROJECTILE_MAGIC_" + _element(element), true)
	if sprite == null:
		return
	var to := Grid.cell_to_world(cell)
	sprite.position = from
	sprite.rotation = (to - from).angle()
	add_child(sprite)
	sprite.play()
	var tween := sprite.create_tween()
	tween.tween_property(sprite, "position", to, maxf(from.distance_to(to) / MISSILE_PX_PER_S, Constants.TICK))
	tween.tween_callback(sprite.queue_free)


## An arrow follows the server's path one tile per tick, turned toward its heading; the server ends it early.
func projectile(id: int, path: Array, element: String, from: Vector2) -> void:
	var shot := _sprite("PROJECTILE_ARROW_" + _element(element), true)
	if shot == null:
		shot = _sprite("PROJECTILE_ARROW_PHYSICAL", true)
	shot.position = from
	add_child(shot)
	shot.play()
	_projectiles[id] = shot
	var tween := shot.create_tween()
	var previous := from
	for cell: Vector2i in path:
		var target := Grid.cell_to_world(cell)
		var heading := (target - previous).angle()
		tween.tween_callback(func() -> void: shot.rotation = heading)
		tween.tween_property(shot, "position", target, Constants.TICK * Constants.PROJECTILE_TICKS_PER_TILE)
		previous = target
	tween.tween_callback(end_projectile.bind(id))


func end_projectile(id: int) -> void:
	if _projectiles.has(id):
		_projectiles[id].queue_free()
		_projectiles.erase(id)


## The client's floor splat: one per tile (a new hit re-rolls it), variant 50/30/20%, a random quarter
## turn, 120 s, then a 1 s fade.
func splat(cell: Vector2i, bleed: String) -> void:
	if not Grid.is_walkable(cell):
		return
	var sheet := "liquid-%d" % int(_fx.get("liquid", {}).get(bleed, 0))
	var texture: Texture2D = load(SHEET_PATH % sheet)
	if texture == null:
		return
	if _splats.has(cell):
		_splats[cell].queue_free()
	var weights: Array = _fx.get("splat_weights", [1.0])
	var roll := randf()
	var variant := 0
	while variant < weights.size() - 1 and roll >= float(weights[variant]):
		roll -= float(weights[variant])
		variant += 1
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.region_enabled = true
	sprite.region_rect = Rect2(variant * FRAME, 0, FRAME, FRAME)
	sprite.rotation = randi() % 4 * PI * 0.5
	sprite.position = Grid.cell_to_world(cell)
	floor_layer.add_child(sprite)
	floor_layer.move_child(sprite, 0)
	_splats[cell] = sprite
	var tween := sprite.create_tween()
	tween.tween_interval(float(_fx.get("splat_s", 120.0)))
	tween.tween_property(sprite, "modulate:a", 0.0, float(_fx.get("splat_fade_s", 1.0)))
	tween.tween_callback(func() -> void:
		if _splats.get(cell) == sprite:
			_splats.erase(cell)
		sprite.queue_free())


## Level-up ring (§4.4), drawn around the actor's feet (the client has no effect sheet for it).
func ring(world_pos: Vector2) -> void:
	var fx := Burst.new()
	fx.position = world_pos
	fx.color = RING_COLOR
	fx.radius = 4.0
	add_child(fx)
	var tween := fx.create_tween().set_parallel()
	tween.tween_property(fx, "radius", 20.0, Constants.LEVEL_RING_S)
	tween.tween_property(fx, "modulate:a", 0.0, Constants.LEVEL_RING_S).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(fx.queue_free)


## A corpse lies on its tile for CORPSE_VISUAL_S (120 s in the Mirage client) once a monster's entity is
## gone or a player has respawned. `layers` is [[texture, tint], ...] in draw order (Actor.body_layers).
func corpse(cell: Vector2i, layers: Array) -> void:
	var body := Node2D.new()
	body.position = Grid.cell_to_world(cell)
	for entry: Array in layers:
		var strip: Texture2D = entry[0]
		if strip == null:
			continue
		var size := MirageSprite.frame_size(strip)
		var sheet := Sprite2D.new()
		sheet.texture = strip
		sheet.modulate = entry[1]
		sheet.region_enabled = true
		sheet.region_rect = MirageSprite.region(MirageSprite.dead_frame(MirageSprite.frame_count(strip)), size)
		sheet.offset = Vector2(0, -(size / 2.0 - 5.0))
		body.add_child(sheet)
	floor_layer.add_child(body)
	var tween := body.create_tween()
	tween.tween_interval(Constants.CORPSE_VISUAL_S - Constants.CORPSE_FADE_S)
	tween.tween_property(body, "modulate:a", 0.0, Constants.CORPSE_FADE_S)
	tween.tween_callback(body.queue_free)


## Mirage element name for an effect (nature is the client's POISON); unknown elements fall back to physical.
func _element(element: String) -> String:
	return str(_fx.get("elements", {}).get(element, "PHYSICAL"))


func _impact_name(impact: String, element: String) -> String:
	var el := _element(element)
	var effects: Dictionary = _fx.get("effects", {})
	var name := ""
	match impact:
		"slash":
			name = "ATTACK_SLASH_" + el
		"bash":
			name = "ATTACK_BASH_" + el
		"claw":
			name = "ATTACK_CLAW_PHYSICAL"
		"arrow":
			name = "ARROW_HIT_" + el
		"magic":
			name = "MAGIC_HIT_" + el
		_:
			return ""
	if effects.has(name):
		return name
	# Elements the client has no sheet for in this style (e.g. a holy slash, a physical arrow): melee falls
	# back to its physical sheet, a physical arrow has no impact at all.
	return name.trim_suffix(el) + "PHYSICAL" if impact in ["slash", "bash"] else ""


func _sprite(effect: String, looping: bool = false) -> AnimatedSprite2D:
	var def: Dictionary = _fx.get("effects", {}).get(effect, {})
	if def.is_empty():
		return null
	var key := effect + ("@loop" if looping else "")
	if not _frames.has(key):
		var texture: Texture2D = load(SHEET_PATH % ("effect-%d" % int(def.sheet)))
		if texture == null:
			return null
		var frames := SpriteFrames.new()
		frames.set_animation_loop(&"default", looping)
		frames.set_animation_speed(&"default", 1.0 / float(def.frame_s))
		for i in texture.get_width() / FRAME:
			var atlas := AtlasTexture.new()
			atlas.atlas = texture
			atlas.region = Rect2(i * FRAME, 0, FRAME, FRAME)
			frames.add_frame(&"default", atlas)
		_frames[key] = frames
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = _frames[key]
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.modulate = Color(str(def.get("tint", "ffffff")))
	sprite.z_index = int(LAYER_Z.get(str(def.get("layer", "")), 3))
	if def.get("rot", false):
		sprite.rotation = randi() % 4 * PI * 0.5
	return sprite


class Burst:
	extends Node2D
	var color := Color.WHITE
	var radius := 1.0:
		set(value):
			radius = value
			queue_redraw()

	func _draw() -> void:
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, color, 1.5)
