extends Node
## Bangun Data Realm dari shared/data/data_realm.json: scene maps/data_realm.tscn (tile Mirage), entri di
## maps/index.json, dan baris data_realm di shared/data/maps.json (dinding = zona "blocked").
## Run: godot --headless --path . res://tools/build_data_realm.tscn
## Data Realm tidak ada di cache peta Mirage; lantai, dinding dan obor diambil dari atlas tile yang sama.

const MAP_ID := "data_realm"
const SCENE_PATH := "res://maps/data_realm.tscn"
const MAPS_PATH := "res://shared/data/maps.json"
## Koordinat atlas (assets/mirage/world/tiles.png, 64 kolom).
const FLOOR_TILES := {
	"teal": [Vector2i(24, 30), Vector2i(25, 30), Vector2i(24, 32), Vector2i(25, 32)],
	"purple": [Vector2i(21, 30), Vector2i(22, 30), Vector2i(23, 30), Vector2i(21, 32), Vector2i(22, 32), Vector2i(23, 32)],
	"carpet": [Vector2i(24, 30), Vector2i(25, 30)],
}
const WALL_TOP := Vector2i(51, 16)
const WALL_FACE := Vector2i(52, 18)
## Obor beranimasi 4 frame (strip di baris 137).
const TORCH := Vector2i(59, 137)
const SEED := 2026


func _ready() -> void:
	var def := Db.data_realm()
	var origin := Db.cell(def.origin)
	var size := Db.cell(def.size)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	# sel relatif -> jenis lantai; rect belakangan menimpa yang lebih dulu (karpet di atas lantai)
	var floors: Dictionary[Vector2i, String] = {}
	for f: Dictionary in def.floors:
		var r := Db.rect(f.rect)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				floors[Vector2i(x, y)] = str(f.tile)
	var tile_set: TileSet = load(World.ART_DIR + "tiles.tres")
	var root := Node2D.new()
	root.name = "DataRealm"
	var layers: Array[TileMapLayer] = []
	for n in World.LAYER_COUNT:
		var layer := TileMapLayer.new()
		layer.name = "Layer%d" % n
		layer.tile_set = tile_set
		if n >= World.FADE_LAYER:
			layer.z_index = World.ABOVE_ACTORS_Z
		root.add_child(layer)
		layer.owner = root
		layers.append(layer)
	var blocked: Dictionary[Vector2i, bool] = {}
	for y in size.y:
		for x in size.x:
			var c := Vector2i(x, y)
			if floors.has(c):
				var choices: Array = FLOOR_TILES[floors[c]]
				layers[0].set_cell(c, 0, choices[rng.randi() % choices.size()])
				continue
			blocked[c] = true
			if _touches_floor(c, floors):
				# dinding: muka bata di sisi lantai, puncak di atasnya
				layers[0].set_cell(c, 0, WALL_FACE if floors.has(c + Vector2i.DOWN) else WALL_TOP)
	for t: Array in def.torches:
		var c := Db.cell(t)
		layers[2].set_cell(c, 0, TORCH)
		blocked[c] = true
	var packed := PackedScene.new()
	packed.pack(root)
	ResourceSaver.save(packed, SCENE_PATH)
	root.free()
	_write_index(origin, size)
	_write_map(def, origin, size, blocked)
	print("Data Realm: %d sel lantai, %d sel terblokir" % [floors.size(), blocked.size()])
	get_tree().quit()


func _touches_floor(c: Vector2i, floors: Dictionary[Vector2i, String]) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if floors.has(c + Vector2i(dx, dy)):
				return true
	return false


func _write_index(origin: Vector2i, size: Vector2i) -> void:
	var path := ProjectSettings.globalize_path(World.INDEX_PATH)
	var text := FileAccess.get_file_as_string(World.INDEX_PATH)
	if text.contains("\"data_realm\""):
		return
	var close := text.rfind("}")
	var addition := ",\n\t\"data_realm\": {\n\t\t\"bounds\": [\n\t\t\t%d,\n\t\t\t%d,\n\t\t\t%d,\n\t\t\t%d\n\t\t],\n\t\t\"scene\": \"%s\"\n\t}\n}" % [origin.x, origin.y, size.x, size.y, SCENE_PATH]
	var file := FileAccess.open(World.INDEX_PATH, FileAccess.WRITE)
	file.store_string(text.substr(0, close).strip_edges() + addition)
	file.close()


## Satu baris per map seperti file aslinya; sel terblokir digabung per baris jadi rect.
func _write_map(def: Dictionary, origin: Vector2i, size: Vector2i, blocked: Dictionary[Vector2i, bool]) -> void:
	var zones: Array = []
	for y in size.y:
		var x := 0
		while x < size.x:
			if not blocked.has(Vector2i(x, y)):
				x += 1
				continue
			var start := x
			while x < size.x and blocked.has(Vector2i(x, y)):
				x += 1
			zones.append({"type": "blocked", "rect": [origin.x + start, origin.y + y, x - start, 1]})
	var spawn := origin + Db.cell(def.spawn)
	var entry := {
		"id": MAP_ID, "name": "Data Realm", "rect": [origin.x, origin.y, size.x, size.y], "music": "town",
		"light": 100, "pvp": false, "safe": true, "ambient": 0.55, "spawn": [spawn.x, spawn.y],
		"warps": [], "zones": zones, "npc_spawns": [], "item_spawns": [],
	}
	var lines := FileAccess.get_file_as_string(MAPS_PATH).split("\n")
	var out: Array[String] = []
	for line in lines:
		if not line.contains(MAP_ID):
			out.append(line)
	# baris terakhir sebelum "]" mendapat koma, lalu entri baru tanpa koma
	var close := out.rfind("]")
	var last := close - 1
	while last >= 0 and out[last].strip_edges().is_empty():
		last -= 1
	if not out[last].ends_with(","):
		out[last] += ","
	out.insert(last + 1, "\t" + JSON.stringify(entry))
	var file := FileAccess.open(MAPS_PATH, FileAccess.WRITE)
	file.store_string("\n".join(out))
	file.close()
