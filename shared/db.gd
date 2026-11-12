class_name Db
## Read-only game data from shared/data/*.json, loaded once and shared by client and server.
## Content lives in the JSON files; code never hardcodes a mob, item, skill or map.

const DIR := "res://shared/data/%s.json"

static var _cache: Dictionary[String, Variant] = {}


static func maps() -> Array:
	return _load("maps", [])


static func mobs() -> Dictionary:
	return _load("mobs", {})


static func classes() -> Dictionary:
	return _load("classes", {})


static func items() -> Dictionary:
	return _load("items", {})


static func skills() -> Dictionary:
	return _load("skills", {})


static func npcs() -> Dictionary:
	return _load("npcs", {})


static func quests() -> Dictionary:
	return _load("quests", {})


static func lessons() -> Dictionary:
	return _load("lessons", {})


static func lesson(lesson_id: String) -> Dictionary:
	return lessons().get(lesson_id, {})


## Ruang materi basis data (shared/data/data_realm.json).
static func data_realm() -> Dictionary:
	return _load("data_realm", {})


static func map(map_id: String) -> Dictionary:
	for entry: Dictionary in maps():
		if entry.id == map_id:
			return entry
	return {}


static func mob(mob_id: String) -> Dictionary:
	return mobs().get(mob_id, {})


static func klass(class_id: String) -> Dictionary:
	return classes().get(class_id, {})


static func item(item_id: String) -> Dictionary:
	return items().get(item_id, {})


static func skill(skill_id: String) -> Dictionary:
	return skills().get(skill_id, {})


static func npc(npc_id: String) -> Dictionary:
	return npcs().get(npc_id, {})


static func quest(quest_id: String) -> Dictionary:
	return quests().get(quest_id, {})


static func cell(value: Variant) -> Vector2i:
	return Vector2i(int(value[0]), int(value[1])) if value is Array and value.size() == 2 else Occupancy.NO_CELL


static func rect(value: Variant) -> Rect2i:
	return Rect2i(int(value[0]), int(value[1]), int(value[2]), int(value[3])) \
			if value is Array and value.size() == 4 else Rect2i()


static func _load(table: String, empty: Variant) -> Variant:
	if not _cache.has(table):
		var path := DIR % table
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if typeof(parsed) != typeof(empty):
			if FileAccess.file_exists(path):
				push_error("%s is not valid JSON of the expected shape" % path)
			parsed = empty
		if parsed is Dictionary:
			# Keys starting with "_" are notes (sources), not content.
			for key: String in (parsed as Dictionary).keys():
				if key.begins_with("_"):
					(parsed as Dictionary).erase(key)
		_cache[table] = parsed
	return _cache[table]
