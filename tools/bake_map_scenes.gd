extends Node
## Pecah dunia hasil import (assets/mirage/world/layer*.bin) jadi satu scene per map di res://maps/.
## Tile tiap scene mulai dari (0,0); posisi dunianya ada di maps/index.json.
## Run: godot --headless --path . res://tools/bake_map_scenes.tscn
## Setelah ini scene map yang jadi sumber; jalankan ulang = edit di editor tertimpa.
## Lalu jalankan tools/bake_world_atlas.tscn supaya maps/world_atlas.tscn ikut diperbarui.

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
	# id -> per layer [sel global, source, atlas, alternative]
	var cells: Dictionary[String, Array] = {}
	var bounds_of: Dictionary[String, Rect2i] = {}
	for n in World.LAYER_COUNT:
		var source := TileMapLayer.new()
		source.tile_set = tile_set
		source.tile_map_data = FileAccess.get_file_as_bytes(World.ART_DIR + "layer%d.bin" % n)
		for cell in source.get_used_cells():
			var id := _owner_of(cell, crops)
			if not cells.has(id):
				cells[id] = []
				for i in World.LAYER_COUNT:
					cells[id].append([])
				bounds_of[id] = Rect2i(cell, Vector2i.ONE)
			cells[id][n].append([cell, source.get_cell_source_id(cell), source.get_cell_atlas_coords(cell), source.get_cell_alternative_tile(cell)])
			bounds_of[id] = bounds_of[id].merge(Rect2i(cell, Vector2i.ONE))
		source.free()
	var index := _hand_built_rooms()
	for id in cells:
		var root := Node2D.new()
		root.name = id.to_pascal_case()
		var bounds := bounds_of[id]
		var layers := _new_layers(tile_set)
		for n in World.LAYER_COUNT:
			var layer := layers[n]
			# geser ke (0,0) supaya map langsung kelihatan di editor
			for c: Array in cells[id][n]:
				layer.set_cell(c[0] - bounds.position, c[1], c[2], c[3])
			root.add_child(layer)
			layer.owner = root
		var packed := PackedScene.new()
		packed.pack(root)
		var path := OUT_DIR + id + ".tscn"
		var err := ResourceSaver.save(packed, path)
		root.free()
		if err != OK:
			push_error("Gagal simpan %s (%d)" % [path, err])
			continue
		# bounds global; sel di scene relatif ke bounds.position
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


## Ruangan buatan tangan di luar dunia hasil import (Data Realm) tetap punya barisnya di index.
func _hand_built_rooms() -> Dictionary:
	var kept := {}
	var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(World.INDEX_PATH))
	if old is Dictionary:
		for id: String in old:
			if not Grid.area_rect(Db.rect(old[id].bounds).position).has_area():
				kept[id] = old[id]
	return kept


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
