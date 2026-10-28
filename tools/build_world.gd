extends SceneTree
## One-off generator: builds assets/mirage/tiles.tres and the first paint of client/world.tscn.
## Run: godot --headless --path . -s tools/build_world.gd
## Afterwards repaint the map by hand in the editor. Re-running overwrites those edits.

## Rebuilt Mirage atlas: 56x56 cells of 16 px, 1 px margin, 2 px separation.
const ATLAS_GRID := 56
const ATLAS_MARGIN := Vector2i(1, 1)
const ATLAS_SEPARATION := Vector2i(2, 2)
const SOURCE_ID := 0
const TILES_PNG := "res://assets/mirage/tiles.png"
const TILESET_PATH := "res://assets/mirage/tiles.tres"
const WORLD_PATH := "res://client/world.tscn"

# Atlas coords picked from the rebuilt Mirage Realms atlas (docs/level-design.md).
# Full tiles (go on Ground):
const GRASS := Vector2i(1, 53)
const FLOWERS: Array[Vector2i] = [Vector2i(4, 46), Vector2i(4, 54), Vector2i(5, 55), Vector2i(0, 49)]
const DIRT := Vector2i(4, 32)
const COBBLE := Vector2i(6, 32)
const CARPET := Vector2i(2, 29)
const WATER := Vector2i(4, 28)
const ROCK := Vector2i(3, 37)
const WALL := Vector2i(3, 48)
const FLOOR := Vector2i(9, 42)
# Transparent pieces (go on Decor over a full tile). Bushes are 2x1 mounds, matched by edge pixels:
# each pair is [left half, right half].
const BUSH_PAIRS: Array[Array] = [
	[Vector2i(1, 38), Vector2i(2, 39)],
	[Vector2i(17, 55), Vector2i(0, 37)],
	[Vector2i(16, 48), Vector2i(17, 49)],
	[Vector2i(14, 46), Vector2i(15, 47)],
]
## First of the three torch flame frames; World animates them.
const TORCH := Vector2i(4, 31)
const BLOCKING: Array[Vector2i] = [
	WATER, ROCK, WALL,
	Vector2i(4, 31), Vector2i(5, 32), Vector2i(6, 33),
	Vector2i(1, 38), Vector2i(2, 39), Vector2i(17, 55), Vector2i(0, 37),
	Vector2i(16, 48), Vector2i(17, 49), Vector2i(14, 46), Vector2i(15, 47),
]

const BORDER := 2
const PLAZA_HALF := 7
const POND_CENTER := Vector2(14, 14)
const POND_RADIUS := Vector2(6, 4)
const HUT := Rect2i(42, 8, 9, 7)
const FIELD_BUSHES := 16

var _rng := RandomNumberGenerator.new()
var _map_size := Vector2i(Constants.MAP_W, Constants.MAP_H)


func _initialize() -> void:
	_rng.seed = 2026
	var tileset := _build_tileset()
	_build_world(tileset)
	quit()


func _build_tileset() -> TileSet:
	var image := Image.load_from_file(ProjectSettings.globalize_path(TILES_PNG))
	var tileset := TileSet.new()
	tileset.tile_size = Vector2i.ONE * Constants.TILE_SIZE
	tileset.add_custom_data_layer()
	tileset.set_custom_data_layer_name(0, "walkable")
	tileset.set_custom_data_layer_type(0, TYPE_BOOL)

	var source := TileSetAtlasSource.new()
	source.texture = load(TILES_PNG)
	source.margins = ATLAS_MARGIN
	source.separation = ATLAS_SEPARATION
	source.texture_region_size = Vector2i.ONE * Constants.TILE_SIZE
	tileset.add_source(source, SOURCE_ID)

	var count := 0
	for y in ATLAS_GRID:
		for x in ATLAS_GRID:
			var coords := Vector2i(x, y)
			var origin := ATLAS_MARGIN + coords * (Constants.TILE_SIZE + ATLAS_SEPARATION.x)
			if image.get_region(Rect2i(origin, Vector2i.ONE * Constants.TILE_SIZE)).is_invisible():
				continue
			source.create_tile(coords)
			source.get_tile_data(coords, 0).set_custom_data("walkable", not BLOCKING.has(coords))
			count += 1
	ResourceSaver.save(tileset, TILESET_PATH, ResourceSaver.FLAG_CHANGE_PATH)
	print("tileset: %d tiles" % count)
	return load(TILESET_PATH)


func _build_world(tileset: TileSet) -> void:
	var world := Node2D.new()
	world.name = "World"
	world.set_script(load("res://client/world.gd"))
	var ground := _add_layer(world, "Ground", tileset)
	var decor := _add_layer(world, "Decor", tileset)
	var markers := Node2D.new()
	markers.name = "Markers"
	world.add_child(markers)
	markers.owner = world

	var center := _map_size / 2
	_fill(ground, Rect2i(Vector2i.ZERO, _map_size), GRASS)

	# Crossroads, two tiles wide, through the middle of the map.
	for i in range(BORDER, _map_size.x - BORDER):
		for w in 2:
			ground.set_cell(Vector2i(i, center.y - 1 + w), SOURCE_ID, DIRT)
			ground.set_cell(Vector2i(center.x - 1 + w, i), SOURCE_ID, DIRT)

	# Plaza with a carpet in the middle and animated torches on its corners.
	var plaza := Rect2i(center - Vector2i.ONE * PLAZA_HALF, Vector2i.ONE * PLAZA_HALF * 2)
	_fill(ground, plaza, COBBLE)
	_fill(ground, Rect2i(center - Vector2i(2, 2), Vector2i(4, 4)), CARPET)
	for corner in [plaza.position, Vector2i(plaza.end.x - 1, plaza.position.y),
			Vector2i(plaza.position.x, plaza.end.y - 1), plaza.end - Vector2i.ONE]:
		decor.set_cell(corner, SOURCE_ID, TORCH)

	# Pond in the north-west.
	for y in _map_size.y:
		for x in _map_size.x:
			if ((Vector2(x, y) - POND_CENTER) / POND_RADIUS).length_squared() <= 1.0:
				ground.set_cell(Vector2i(x, y), SOURCE_ID, WATER)

	# Hut in the north-east: brick walls, wood floor, door gap facing south.
	_fill(ground, HUT, WALL)
	_fill(ground, HUT.grow(-1), FLOOR)
	ground.set_cell(Vector2i(HUT.get_center().x, HUT.end.y - 1), SOURCE_ID, FLOOR)

	# Bush border, two tiles thick, built only from whole 2x1 mounds.
	for y in _map_size.y:
		var columns: Array = range(0, _map_size.x, 2) if y < BORDER or y >= _map_size.y - BORDER \
				else [0, _map_size.x - 2]
		for x: int in columns:
			_place_bush(decor, Vector2i(x, y))

	# A few bushes and rocks out in the field, only on untouched grass.
	var placed := 0
	while placed < FIELD_BUSHES:
		var cell := _random_inner_cell()
		if _is_open_grass(ground, decor, cell) and _is_open_grass(ground, decor, cell + Vector2i.RIGHT):
			_place_bush(decor, cell)
			placed += 1
	_scatter(ground, decor, FLOWERS, 180)
	_scatter(ground, decor, [ROCK], 14)

	_add_marker(markers, "Spawn", Vector2i(center.x, _map_size.y - 8))
	_add_marker(markers, "Member1", center + Vector2i(-4, -4))
	_add_marker(markers, "Member2", center + Vector2i(3, -4))
	_add_marker(markers, "Member3", center + Vector2i(0, 4))

	var scene := PackedScene.new()
	scene.pack(world)
	ResourceSaver.save(scene, WORLD_PATH)
	print("world: %d ground + %d decor cells -> %s" % [
			ground.get_used_cells().size(), decor.get_used_cells().size(), WORLD_PATH])
	world.free()


func _place_bush(decor: TileMapLayer, left: Vector2i) -> void:
	var pair: Array = BUSH_PAIRS[_rng.randi() % BUSH_PAIRS.size()]
	decor.set_cell(left, SOURCE_ID, pair[0])
	decor.set_cell(left + Vector2i.RIGHT, SOURCE_ID, pair[1])


func _random_inner_cell() -> Vector2i:
	return Vector2i(_rng.randi_range(BORDER + 1, _map_size.x - BORDER - 3),
			_rng.randi_range(BORDER + 1, _map_size.y - BORDER - 2))


func _is_open_grass(ground: TileMapLayer, decor: TileMapLayer, cell: Vector2i) -> bool:
	return ground.get_cell_atlas_coords(cell) == GRASS and decor.get_cell_source_id(cell) == -1


func _scatter(ground: TileMapLayer, decor: TileMapLayer, choices: Array, count: int) -> void:
	var placed := 0
	while placed < count:
		var cell := _random_inner_cell()
		if _is_open_grass(ground, decor, cell):
			ground.set_cell(cell, SOURCE_ID, choices[_rng.randi() % choices.size()])
			placed += 1


func _add_layer(world: Node2D, layer_name: String, tileset: TileSet) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.name = layer_name
	layer.tile_set = tileset
	world.add_child(layer)
	layer.owner = world
	return layer


func _add_marker(markers: Node2D, marker_name: String, cell: Vector2i) -> void:
	var marker := Marker2D.new()
	marker.name = marker_name
	marker.position = Vector2(cell * Constants.TILE_SIZE) + Vector2.ONE * Constants.TILE_SIZE * 0.5
	markers.add_child(marker)
	marker.owner = markers.owner


func _fill(layer: TileMapLayer, rect: Rect2i, coords: Vector2i) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			layer.set_cell(Vector2i(x, y), SOURCE_ID, coords)
