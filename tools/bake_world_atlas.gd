extends Node
## Satu scene berisi seluruh dunia: tiap scene map di res://maps/ di-instance pada posisi dunianya,
## dikelompokkan per lantai dan diberi nama, supaya semua tilemap terlihat sekaligus di editor.
## Hanya untuk dilihat; game tetap memuat map satu per satu lewat client/world.gd.
## Run: godot --headless --path . res://tools/bake_world_atlas.tscn (setelah tools/bake_map_scenes.tscn)

const ATLAS_PATH := "res://maps/world_atlas.tscn"
const REST_PREFIX := "_rest_"
const LABEL_Z := 2
const MAP_FONT_SIZE := 64
const FLOOR_FONT_SIZE := 400
const OUTLINE := 16


func _ready() -> void:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(World.INDEX_PATH))
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Grid.WORLD_PATH))
	var root := Node2D.new()
	root.name = "WorldAtlas"
	var floors: Array[Dictionary] = []
	for crop: Dictionary in world.get("crops", []):
		var rect := Db.rect(crop.rect)
		var group := _group(root, str(crop.id).to_pascal_case())
		var title := _label("FloorLabel", "Floor %d  (%s)" % [int(crop.floor), crop.id], FLOOR_FONT_SIZE)
		title.position = Vector2(rect.position * Constants.TILE_SIZE) - Vector2(0.0, FLOOR_FONT_SIZE * 1.5)
		group.add_child(title)
		floors.append({"rect": rect, "group": group})
	# ruangan di luar dunia hasil import (Data Realm)
	var other := _group(root, "Other")
	var ids := index.keys()
	ids.sort()
	for id: String in ids:
		var bounds := Db.rect(index[id].bounds)
		var group := other
		for entry in floors:
			if (entry.rect as Rect2i).has_point(bounds.position):
				group = entry.group
		var map: Node2D = load(str(index[id].scene)).instantiate()
		map.position = Vector2(bounds.position * Constants.TILE_SIZE)
		group.add_child(map)
		if id.begins_with(REST_PREFIX):
			group.move_child(map, 0)
			continue
		var caption := _label(id.to_pascal_case() + "Label", str(Db.map(id).get("name", id)), MAP_FONT_SIZE)
		caption.position = map.position + Vector2(bounds.size * Constants.TILE_SIZE) * 0.5 - Vector2(0.0, MAP_FONT_SIZE)
		group.add_child(caption)
	_own(root, root)
	var packed := PackedScene.new()
	packed.pack(root)
	var err := ResourceSaver.save(packed, ATLAS_PATH)
	print("%s: %d map, error %d" % [ATLAS_PATH, ids.size(), err])
	root.free()
	get_tree().quit()


func _group(root: Node2D, group_name: String) -> Node2D:
	var group := Node2D.new()
	group.name = group_name
	root.add_child(group)
	return group


func _label(label_name: String, text: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = label_name
	label.text = text
	label.z_index = LABEL_Z
	label.add_theme_font_override("font", MirageSkin.font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", MirageSkin.YELLOW)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", OUTLINE)
	return label


# scene map tetap instance: anak-anaknya tidak ikut disimpan di sini
func _own(node: Node, root: Node) -> void:
	for child in node.get_children():
		child.owner = root
		if child.scene_file_path.is_empty():
			_own(child, root)
