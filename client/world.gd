@tool
class_name World
extends Node2D
## The real Mirage Realms world, drawn from one scene per map (res://maps/, baked by tools/bake_map_scenes.tscn).
## Only the maps near the local player are loaded.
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

## Scene per map hasil tools/bake_map_scenes.tscn, beserta bounds-nya.
const INDEX_PATH := "res://maps/index.json"
## Scene dalam jarak ini (tile) dari pemain dimuat; zoom terjauh melihat 64x48 tile.
const STREAM_MARGIN := Vector2i(48, 40)
## Scene baru dilepas setelah sejauh ini, supaya tidak bolak-balik load di tepi.
const UNLOAD_MARGIN := STREAM_MARGIN * 2

var _markers: Dictionary = {}
var _lit_area := Rect2i()
var _lights: Array[PointLight2D] = []
var _index: Dictionary[String, Dictionary] = {}
var _loaded: Dictionary[String, Array] = {}


func _ready() -> void:
	var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX_PATH))
	if not index is Dictionary:
		push_error("Map index %s missing; run tools/bake_map_scenes.tscn" % INDEX_PATH)
		return
	for id: String in index:
		_index[id] = {"scene": str(index[id].scene), "bounds": Db.rect(index[id].bounds)}
	# di editor tampilkan seluruh dunia sebagai preview, tidak ikut tersimpan
	if Engine.is_editor_hint():
		for id in _index:
			_load_map(id)
		return
	var world: Variant = JSON.parse_string(FileAccess.get_file_as_string(Grid.WORLD_PATH))
	if world is Dictionary:
		_markers = world.get("markers", {})


## Layers of every map scene loaded right now.
func layers() -> Array[TileMapLayer]:
	var all: Array[TileMapLayer] = []
	for map_layers: Array in _loaded.values():
		all.append_array(map_layers)
	return all


func loaded_maps() -> Array[String]:
	return _loaded.keys()


func marker_cell(marker_name: String) -> Vector2i:
	if not _markers.has(marker_name):
		push_warning("World has no marker named %s" % marker_name)
		return Vector2i.ZERO
	return Db.cell(_markers[marker_name])


## Mirage's layer visibility rule, evaluated for the cell the local player stands on.
func update_view(cell: Vector2i) -> void:
	_stream(cell)
	var faded := _has_tile(FADE_LAYER, cell)
	var under_roof := false
	for y in range(-1, 2):
		for x in range(-1, 2):
			if _has_tile(ROOF_LAYER, cell + Vector2i(x, y)):
				under_roof = true
	for map_layers: Array in _loaded.values():
		(map_layers[FADE_LAYER] as TileMapLayer).modulate.a = FADE_ALPHA if faded else 1.0
		(map_layers[ROOF_LAYER] as TileMapLayer).visible = not under_roof
	var area := Grid.area_rect(cell)
	if area != _lit_area:
		_light_area(area)


# muat scene yang dekat pemain, lepas yang sudah jauh
func _stream(cell: Vector2i) -> void:
	var near := Rect2i(cell - STREAM_MARGIN, STREAM_MARGIN * 2)
	var keep := Rect2i(cell - UNLOAD_MARGIN, UNLOAD_MARGIN * 2)
	for id in _index:
		var bounds: Rect2i = _index[id].bounds
		if _loaded.has(id):
			if not keep.intersects(bounds):
				(_loaded[id][0] as Node).get_parent().queue_free()
				_loaded.erase(id)
		elif near.intersects(bounds):
			_load_map(id)


func _load_map(id: String) -> void:
	var scene: PackedScene = load(_index[id].scene)
	if scene == null:
		push_error("Map scene %s failed to load" % _index[id].scene)
		return
	var root: Node2D = scene.instantiate()
	root.position = Vector2((_index[id].bounds as Rect2i).position * Constants.TILE_SIZE)
	var map_layers: Array[TileMapLayer] = []
	for n in LAYER_COUNT:
		map_layers.append(root.get_node("Layer%d" % n))
	add_child(root)
	_loaded[id] = map_layers


func _has_tile(layer: int, cell: Vector2i) -> bool:
	for id in _loaded:
		var origin: Vector2i = (_index[id].bounds as Rect2i).position
		if (_loaded[id][layer] as TileMapLayer).get_cell_source_id(cell - origin) >= 0:
			return true
	return false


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
