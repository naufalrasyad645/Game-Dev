class_name Members
## Team member data, shared by client and server. Edit shared/data/members.json, not this file.

const PATH := "res://shared/data/members.json"
## Static member entities use negative ids so they never collide with network peer ids (always >= 1).
const ENTITY_ID_BASE := -100


static func load_all() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Array:
		for entry: Variant in parsed:
			if entry is Dictionary:
				result.append(entry)
	else:
		push_error("members.json is missing or not a JSON array: %s" % PATH)
	return result


static func entity_id(index: int) -> int:
	return ENTITY_ID_BASE - index


## Indeks anggota tim untuk id hero (m1..m3), -1 untuk hero biasa.
static func index_of(hero_id: String) -> int:
	var all := load_all()
	for i in all.size():
		if all[i].id == hero_id:
			return i
	return -1


## Hero bawaan anggota tim, bentuknya sama dengan hero dari AccountStore.
static func hero(index: int) -> Dictionary:
	var data: Dictionary = load_all()[index]
	return {"id": data.id, "name": data.name, "class": str(data.get("class", "knight")),
		"gender": str(data.get("gender", "male")), "member": index}
