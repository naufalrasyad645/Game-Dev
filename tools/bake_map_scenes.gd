extends Node
## Pecah dunia hasil import (assets/mirage/world/layer*.bin) jadi satu scene per map di res://maps/.
## Run: godot --headless --path . res://tools/bake_map_scenes.tscn
## Setelah ini scene map yang jadi sumber; jalankan ulang = edit di editor tertimpa.

const OUT_DIR := "res://maps/"
const TILESET_PATH := World.ART_DIR + "tiles.tres"
const REST_PREFIX := "_rest_"


func _ready() -> void:
	var tile_set := _build_tile_set()
	ResourceSaver.save(tile_set, TILESET_PATH)
	# load ulang supaya scene merujuk tiles.tres, bukan embed
	tile_set = load(TILESET_PATH)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var crops := _crop_ids()
	var scenes: Dictionary[String, Array] = {}
	for n in World.LAYER_COUNT:
		var source := TileMapLayer.new()
		source.tile_set = tile_set
		source.tile_map_data = FileAccess.get_file_as_bytes(World.ART_DIR + "layer%d.bin" % n)
		for cell in source.get_used_cells():
			var id := _owner_of(cell, crops)
			if not scenes.has(id):
				scenes[id] = _new_layers(tile_set)
			(scenes[id][n] as TileMapLayer).set_cell(
				cell, source.get_cell_source_id(cell), source.get_cell_atlas_coords(cell), source.get_cell_alternative_tile(cell)
			)
		source.free()
	var index := {}
	for id in scenes:
		var root := Node2D.new()
		root.name = id.to_pascal_case()
		var bounds := Rect2i()
		for layer: TileMapLayer in scenes[id]:
			root.add_child(layer)
			layer.owner = root
			if not layer.get_used_cells().is_empty():
				var used := layer.get_used_rect()
				bounds = used if not bounds.has_area() else bounds.merge(used)
		var packed := PackedScene.new()
		packed.pack(root)
		var path := OUT_DIR + id + ".tscn"
		var err := ResourceSaver.save(packed, path)
		root.free()
		if err != OK:
			push_error("Gagal simpan %s (%d)" % [path, err])
			continue
		index[id] = {"scene": path, "bounds": [bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y]}
		print("%s: %s" % [id, bounds])
	var file := FileAccess.open(World.INDEX_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(index, "\t", true))
	file.close()
	print("%d scene map ditulis ke %s" % [index.size(), OUT_DIR])
	get_tree().quit()


# pemilik sel sama dengan Grid.map_at, sisa area masuk _rest_<crop>
func _owner_of(cell: Vector2i, crops: Dictionary) -> String:
	var id := Grid.map_id_at(cell)
	if not id.is_empty():
		return id
	return REST_PREFIX + str(crops.get(Grid.area_rect(cell), "outside"))


func _crop_ids() -> Dictionary:
	var ids := {}
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Grid.WORLD_PATH))
	for crop: Dictionary in world.get("crops", []):
		ids[Db.rect(crop.rect)] = str(crop.id)
	return ids


func _new_layers(tile_set: TileSet) -> Array[TileMapLayer]:
	var layers: Array[TileMapLayer] = []
	for n in World.LAYER_COUNT:
		var layer := TileMapLayer.new()
		layer.name = "Layer%d" % n
		layer.tile_set = tile_set
		if n >= World.FADE_LAYER:
			layer.z_index = World.ABOVE_ACTORS_Z
		layers.append(layer)
	return layers


## One atlas source: every world tile on a 64-wide grid, then each animation as a strip of frames.
static func _build_tile_set() -> TileSet:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(World.ART_DIR + "tiles.json"))
	var size := int(info.tile)
	var source := TileSetAtlasSource.new()
	source.texture = load(World.ART_DIR + "tiles.png")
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
