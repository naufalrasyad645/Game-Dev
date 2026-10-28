extends SceneTree
## One-off generator: paints every map except the town into client/world.tscn, following the Mirage Realms
## wiki's geography: Carlislian Fields lies south of Emberton, a small tunnel (B1) runs beneath the Fields,
## and Castle Wolverton is to the south-east. All maps share one tile space (shared/data/maps.json).
## Run: godot --headless --path . -s tools/build_maps.gd
## Re-running repaints everything outside Emberton and Emberton's exits; hand edits to the town are kept.

const WORLD_PATH := "res://client/world.tscn"
const SOURCE_ID := 0
const TOWN := Rect2i(0, 0, 60, 60)
const FIELDS := Rect2i(0, 70, 60, 50)
const TUNNEL := Rect2i(70, 70, 40, 20)
const CASTLE := Rect2i(70, 100, 40, 30)
const KEEP := Rect2i(94, 103, 13, 12)
const BORDER := 2

const GRASS := Vector2i(1, 53)
const DIRT := Vector2i(4, 32)
const SAND := Vector2i(8, 40)
const COBBLE := Vector2i(6, 32)
const CAVE_FLOOR := Vector2i(7, 33)
const STONE_FLOOR := Vector2i(5, 33)
const WOOD_FLOOR := Vector2i(9, 42)
const WATER := Vector2i(4, 28)
const ROCK := Vector2i(3, 37)
const WALL := Vector2i(3, 48)
const VOID := Vector2i(1, 41)
const PIT := Vector2i(33, 47)
const LADDER := Vector2i(27, 51)
const SIGN := Vector2i(30, 50)
const SKULLS := Vector2i(32, 46)
const THORNS := Vector2i(28, 46)
const TORCH := Vector2i(4, 31)
const FLOWERS: Array[Vector2i] = [Vector2i(4, 46), Vector2i(4, 54), Vector2i(5, 55), Vector2i(0, 49)]
const BUSH_PAIRS: Array[Array] = [
	[Vector2i(1, 38), Vector2i(2, 39)],
	[Vector2i(17, 55), Vector2i(0, 37)],
	[Vector2i(16, 48), Vector2i(17, 49)],
	[Vector2i(14, 46), Vector2i(15, 47)],
]

# Landmarks; shared/data/maps.json points its warps, zones and spawns at the same cells.
const TOWN_SOUTH_GAP := 28
const FIELDS_ROAD_X := 29
const FIELDS_EAST_ROAD_Y := 110
const HOLE := Vector2i(12, 100)
const TUNNEL_LADDER := Vector2i(73, 72)
const SHRINE := Rect2i(24, 74, 3, 3)
const THORN_PATCH := Rect2i(40, 104, 5, 4)
const POND_CENTER := Vector2(14, 84)
const POND_RADIUS := Vector2(5, 3)

var _rng := RandomNumberGenerator.new()
var _ground: TileMapLayer
var _decor: TileMapLayer


func _initialize() -> void:
	_rng.seed = 2028
	var world: Node2D = load(WORLD_PATH).instantiate()
	_ground = world.get_node("Ground")
	_decor = world.get_node("Decor")
	_clear_outside_town()
	_fix_town_exits()
	_paint_fields()
	_paint_tunnel()
	_paint_castle()
	var scene := PackedScene.new()
	scene.pack(world)
	ResourceSaver.save(scene, WORLD_PATH)
	print("maps painted -> %s" % WORLD_PATH)
	world.free()
	quit()


func _clear_outside_town() -> void:
	for layer in [_ground, _decor]:
		for cell: Vector2i in layer.get_used_cells():
			if not TOWN.has_point(cell):
				layer.erase_cell(cell)


## Emberton's only road out is south to Carlislian Fields (wiki). The old east gap gets its bushes back.
func _fix_town_exits() -> void:
	for y in [29, 30]:
		_paint(_ground, Vector2i(58, y), GRASS)
		_paint(_ground, Vector2i(59, y), GRASS)
		_place_bush(Vector2i(58, y))
	for y in [TOWN.end.y - 2, TOWN.end.y - 1]:
		for x in range(TOWN_SOUTH_GAP, TOWN_SOUTH_GAP + 4):
			_decor.erase_cell(Vector2i(x, y))
			_paint(_ground, Vector2i(x, y), DIRT if x in [FIELDS_ROAD_X, FIELDS_ROAD_X + 1] else GRASS)


func _paint_fields() -> void:
	var o := FIELDS.position
	_fill(_ground, FIELDS, GRASS)
	for y in range(FIELDS.position.y, FIELDS_EAST_ROAD_Y + 2):
		for w in 2:
			_paint(_ground, Vector2i(FIELDS_ROAD_X + w, y), DIRT)
	for x in range(FIELDS_ROAD_X, FIELDS.end.x):
		for w in 2:
			_paint(_ground, Vector2i(x, FIELDS_EAST_ROAD_Y + w), DIRT)
	for y in FIELDS.size.y:
		for x in FIELDS.size.x:
			if ((Vector2(o.x + x, o.y + y) - POND_CENTER) / POND_RADIUS).length_squared() <= 1.0:
				_paint(_ground, o + Vector2i(x, y), WATER)
	_fill(_ground, SHRINE, COBBLE)
	_paint(_decor, SHRINE.position + Vector2i(-1, 0), TORCH)
	_paint(_decor, Vector2i(SHRINE.end.x, SHRINE.position.y), TORCH)
	for y in range(THORN_PATCH.position.y, THORN_PATCH.end.y):
		for x in range(THORN_PATCH.position.x, THORN_PATCH.end.x):
			_paint(_decor, Vector2i(x, y), THORNS)
	_paint(_decor, HOLE, PIT)
	_paint(_decor, Vector2i(FIELDS_ROAD_X + 2, FIELDS.position.y + 4), SIGN)
	# Bush border with a gap north (to Emberton) and east (to Castle Wolverton).
	for y in range(FIELDS.position.y, FIELDS.end.y):
		var edge := y < FIELDS.position.y + BORDER or y >= FIELDS.end.y - BORDER
		var columns: Array = range(FIELDS.position.x, FIELDS.end.x, 2) if edge else [FIELDS.position.x, FIELDS.end.x - 2]
		for x: int in columns:
			var north_gap := y < FIELDS.position.y + BORDER and x >= TOWN_SOUTH_GAP and x < TOWN_SOUTH_GAP + 4
			var east_gap := x == FIELDS.end.x - 2 and y in [FIELDS_EAST_ROAD_Y, FIELDS_EAST_ROAD_Y + 1]
			if not north_gap and not east_gap:
				_place_bush(Vector2i(x, y))
	_scatter_open(FIELDS, [ROCK], 16, _ground)
	_scatter_open(FIELDS, FLOWERS, 140, _ground)
	for i in 12:
		var cell := _random_open(FIELDS)
		if _is_open(cell + Vector2i.RIGHT):
			_place_bush(cell)


func _paint_tunnel() -> void:
	_fill(_ground, TUNNEL, VOID)
	var inner := TUNNEL.grow(-1)
	_fill(_ground, inner, CAVE_FLOOR)
	# Rough walls: boulders along the edges and a few pillars, leaving one winding passage.
	for x in range(inner.position.x, inner.end.x):
		for y in [inner.position.y, inner.end.y - 1]:
			if _rng.randf() < 0.35:
				_paint(_ground, Vector2i(x, y), ROCK)
	for i in 14:
		var cell := Vector2i(_rng.randi_range(inner.position.x + 3, inner.end.x - 3), _rng.randi_range(inner.position.y + 2, inner.end.y - 3))
		_paint(_ground, cell, ROCK)
	_paint(_ground, TUNNEL_LADDER, CAVE_FLOOR)
	_paint(_decor, TUNNEL_LADDER, LADDER)
	for cell in [TUNNEL_LADDER + Vector2i.DOWN, TUNNEL_LADDER + Vector2i(0, 2), TUNNEL_LADDER + Vector2i(1, 1)]:
		_paint(_ground, cell, CAVE_FLOOR)
	for i in 6:
		_paint(_decor, _random_floor(inner, CAVE_FLOOR), SKULLS)


func _paint_castle() -> void:
	_fill(_ground, CASTLE, GRASS)
	var walls := CASTLE.grow(-1)
	_fill(_ground, walls, WALL)
	_fill(_ground, walls.grow(-1), COBBLE)
	# Gate on the west wall where the Fields road arrives.
	for y in [FIELDS_EAST_ROAD_Y, FIELDS_EAST_ROAD_Y + 1]:
		for x in range(CASTLE.position.x, walls.position.x + 1):
			_paint(_ground, Vector2i(x, y), DIRT)
	_fill(_ground, KEEP, WALL)
	_fill(_ground, KEEP.grow(-1), WOOD_FLOOR)
	_paint(_ground, Vector2i(KEEP.position.x + KEEP.size.x / 2, KEEP.end.y - 1), WOOD_FLOOR)
	for corner in [walls.position + Vector2i.ONE, Vector2i(walls.end.x - 2, walls.position.y + 1),
			Vector2i(walls.position.x + 1, walls.end.y - 2), walls.end - Vector2i(2, 2)]:
		_paint(_decor, corner, TORCH)
	for i in 5:
		_paint(_decor, _random_floor(walls.grow(-1), COBBLE), SKULLS)


# --- helpers ---

func _paint(layer: TileMapLayer, cell: Vector2i, coords: Vector2i) -> void:
	layer.set_cell(cell, SOURCE_ID, coords)


func _fill(layer: TileMapLayer, rect: Rect2i, coords: Vector2i) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			_paint(layer, Vector2i(x, y), coords)


func _place_bush(left: Vector2i) -> void:
	var pair: Array = BUSH_PAIRS[_rng.randi() % BUSH_PAIRS.size()]
	_paint(_decor, left, pair[0])
	_paint(_decor, left + Vector2i.RIGHT, pair[1])


## Open grass away from the roads and gaps, so scatter never blocks a path.
func _is_open(cell: Vector2i) -> bool:
	if _ground.get_cell_atlas_coords(cell) != GRASS or _decor.get_cell_source_id(cell) != -1:
		return false
	if absi(cell.x - FIELDS_ROAD_X) <= 2 or absi(cell.y - FIELDS_EAST_ROAD_Y) <= 2:
		return false
	var d := (cell - HOLE).abs()
	return maxi(d.x, d.y) > 2 and not SHRINE.grow(2).has_point(cell)


func _random_open(rect: Rect2i) -> Vector2i:
	for attempt in 200:
		var cell := Vector2i(_rng.randi_range(rect.position.x + BORDER + 1, rect.end.x - BORDER - 3),
				_rng.randi_range(rect.position.y + BORDER + 1, rect.end.y - BORDER - 2))
		if _is_open(cell):
			return cell
	return rect.get_center()


func _scatter_open(rect: Rect2i, choices: Array, count: int, layer: TileMapLayer) -> void:
	for i in count:
		var cell := _random_open(rect)
		if _is_open(cell):
			_paint(layer, cell, choices[_rng.randi() % choices.size()])


func _random_floor(rect: Rect2i, floor_tile: Vector2i) -> Vector2i:
	for attempt in 100:
		var cell := Vector2i(_rng.randi_range(rect.position.x, rect.end.x - 1), _rng.randi_range(rect.position.y, rect.end.y - 1))
		if _ground.get_cell_atlas_coords(cell) == floor_tile and _decor.get_cell_source_id(cell) == -1:
			return cell
	return rect.position
