class_name SaveStore
## Per-member saves in user:// (spec §10). Written only by the authority: the solo game or the host.

const PATH := "user://%s%s.json"

## Test scenes switch this so they never touch (or delete) the players' real saves.
static var prefix := "save_"


static func path_for(member_id: String) -> String:
	return PATH % [prefix, member_id]


static func load_save(member_id: String) -> Dictionary:
	var path := path_for(member_id)
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## `extra` carries the rest of the character (design spec §13): map, level, XP, HP/MP, skills, money...
static func write(member_id: String, tile: Vector2i, facing: Vector2i, playtime_s: int, extra: Dictionary = {}) -> void:
	var existing := load_save(member_id)
	var data := {
		"member_id": member_id,
		"tile": [tile.x, tile.y],
		"facing": [facing.x, facing.y],
		"created": existing.get("created", Time.get_datetime_string_from_system()),
		"playtime_s": playtime_s,
	}
	data.merge(extra, true)
	var file := FileAccess.open(path_for(member_id), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "\t"))


## Hero baru dari Character Creation: nama, vocation, gender, belum punya posisi.
static func write_meta(member_id: String, meta: Dictionary) -> void:
	var data := {"member_id": member_id, "created": Time.get_datetime_string_from_system()}
	data.merge(meta, true)
	var file := FileAccess.open(path_for(member_id), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "\t"))


static func saved_tile(save: Dictionary) -> Vector2i:
	var tile: Array = save.get("tile", [])
	return Vector2i(int(tile[0]), int(tile[1])) if tile.size() == 2 else Occupancy.NO_CELL


static func saved_facing(save: Dictionary) -> Vector2i:
	var facing: Array = save.get("facing", [])
	var dir := Vector2i(int(facing[0]), int(facing[1])) if facing.size() == 2 else Vector2i.DOWN
	return dir if Grid.is_valid_dir(dir) else Vector2i.DOWN


## R-27: a saved tile that is out of bounds or unwalkable is repaired to `spawn`, never rejected.
static func repaired_tile(save: Dictionary, spawn: Vector2i) -> Vector2i:
	var tile := saved_tile(save)
	return tile if Grid.is_walkable(tile) else spawn
