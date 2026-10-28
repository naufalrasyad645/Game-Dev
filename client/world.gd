class_name World
extends Node2D
## The real Mirage Realms world, rebuilt at load from the client's map cache (tools/import_mirage_world.py).
## Draw layers 0-2 sit under the actors and 3-4 over them. As in the Mirage client, layer 3 fades to 70%
## while the player stands on one of its tiles, and the roof layer (4) hides while any roof tile is within
## one tile of the player. Spawn points are named cells in shared/data/world.json ("markers").

const ART_DIR := "res://assets/mirage/world/"
const LAYER_COUNT := 5
const FADE_LAYER := 3
const ROOF_LAYER := 4
const FADE_ALPHA := 0.7
## Upper layers draw over the y-sorted Entities node, which sits at z 0.
const ABOVE_ACTORS_Z := 1
## Mirage client tile lights: [colour, diameter px, alpha]. Torches 320 px, candles 60.8 px, ladders and
## lava 60.8 px at alpha 0.2.
const LIGHTS := {
	Grid.Light.WHITE_TORCH: [Color("ffa152"), 320.0, 1.0],
	Grid.Light.WHITE_CANDLE: [Color("ffa152"), 60.8, 1.0],
	Grid.Light.BLUE_TORCH: [Color("63d1ff"), 320.0, 1.0],
	Grid.Light.BLUE_CANDLE: [Color("63d1ff"), 60.8, 1.0],
	Grid.Light.RED_TORCH: [Color("ff6363"), 320.0, 1.0],
	Grid.Light.RED_CANDLE: [Color("ff6363"), 60.8, 1.0],
	Grid.Light.GREEN_TORCH: [Color("88ff63"), 320.0, 1.0],
	Grid.Light.GREEN_CANDLE: [Color("88ff63"), 60.8, 1.0],
	Grid.Light.LADDER: [Color.WHITE, 60.8, 0.2],
	Grid.Light.LAVA: [Color("ffa500"), 60.8, 0.2],
}
## Lava fills whole seas (The Abyss, Realm of Loss): one wider light per LAVA_BLOCK square of lava tiles.
const LAVA_BLOCK := 4

var _layers: Array[TileMapLayer] = []
var _markers: Dictionary = {}
var _lit_area := Rect2i()
var _lights: Array[PointLight2D] = []


func _ready() -> void:
	var tile_set := _build_tile_set()
	for n in LAYER_COUNT:
		var layer := TileMapLayer.new()
		layer.name = "Layer%d" % n
		layer.tile_set = tile_set
		layer.tile_map_data = FileAccess.get_file_as_bytes(ART_DIR + "layer%d.bin" % n)
		if n >= FADE_LAYER:
			layer.z_index = ABOVE_ACTORS_Z
		add_child(layer)
		_layers.append(layer)
	var world: Variant = JSON.parse_string(FileAccess.get_file_as_string(Grid.WORLD_PATH))
	if world is Dictionary:
		_markers = world.get("markers", {})


func layers() -> Array[TileMapLayer]:
	return _layers


func marker_cell(marker_name: String) -> Vector2i:
	if not _markers.has(marker_name):
		push_warning("World has no marker named %s" % marker_name)
		return Vector2i.ZERO
	return Db.cell(_markers[marker_name])


## Mirage's layer visibility rule, evaluated for the cell the local player stands on.
func update_view(cell: Vector2i) -> void:
	if _layers.size() < LAYER_COUNT:
		return
	_layers[FADE_LAYER].modulate.a = FADE_ALPHA if _layers[FADE_LAYER].get_cell_source_id(cell) >= 0 else 1.0
	var under_roof := false
	for y in range(-1, 2):
		for x in range(-1, 2):
			if _layers[ROOF_LAYER].get_cell_source_id(cell + Vector2i(x, y)) >= 0:
				under_roof = true
	_layers[ROOF_LAYER].visible = not under_roof
	var area := Grid.area_rect(cell)
	if area != _lit_area:
		_light_area(area)


## One atlas source: every world tile on a 64-wide grid, then each animation as a strip of frames.
static func _build_tile_set() -> TileSet:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ART_DIR + "tiles.json"))
	var size := int(info.tile)
	var source := TileSetAtlasSource.new()
	source.texture = load(ART_DIR + "tiles.png")
	source.texture_region_size = Vector2i(size, size)
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(size, size)
	tile_set.add_source(source, 0)
	var taken: Dictionary[Vector2i, bool] = {}
	for strip: Dictionary in info.animations:
		var coord := Db.cell(strip.coord)
		var durations: Array = strip.durations
		source.create_tile(coord)
		source.set_tile_animation_columns(coord, durations.size())
		source.set_tile_animation_frames_count(coord, durations.size())
		for i in durations.size():
			source.set_tile_animation_frame_duration(coord, i, float(durations[i]))
			taken[coord + Vector2i(i, 0)] = true
	var grid := source.get_atlas_grid_size()
	for y in grid.y:
		for x in grid.x:
			if not taken.has(Vector2i(x, y)):
				source.create_tile(Vector2i(x, y))
	return tile_set


## Every torch, candle, ladder and lava tile of the area the player stands in gets its Mirage light (the
## camera never leaves that area, so other areas stay unlit until entered). Lighting switches them off in
## full daylight, as the client skips its lighting pass then.
func _light_area(rect: Rect2i) -> void:
	_lit_area = rect
	for light in _lights:
		light.queue_free()
	_lights.clear()
	var index := Grid.areas().find_custom(func(a: Dictionary) -> bool: return a.rect == rect)
	if index < 0:
		return
	var data: PackedByteArray = Grid.areas()[index].data
	var lava_sum: Dictionary[Vector2i, Vector2] = {}
	var lava_count: Dictionary[Vector2i, int] = {}
	for i in range(2, data.size(), Grid.CELL_BYTES):
		if not LIGHTS.has(data[i]):
			continue
		var n := i / Grid.CELL_BYTES
		var cell := rect.position + Vector2i(n % rect.size.x, n / rect.size.x)
		if data[i] == Grid.Light.LAVA:
			var block := cell / LAVA_BLOCK
			lava_sum[block] = lava_sum.get(block, Vector2.ZERO) + Grid.cell_to_world(cell)
			lava_count[block] = lava_count.get(block, 0) + 1
		else:
			_place_light(LIGHTS[data[i]], Grid.cell_to_world(cell), 0.0)
	for block in lava_sum:
		_place_light(LIGHTS[Grid.Light.LAVA], lava_sum[block] / lava_count[block], (LAVA_BLOCK - 1) * Constants.TILE_SIZE)


func _place_light(def: Array, at: Vector2, extra_px: float) -> void:
	var light := Lighting.make_light(def[0], def[1] + extra_px, def[2])
	light.position = at
	add_child(light)
	_lights.append(light)
