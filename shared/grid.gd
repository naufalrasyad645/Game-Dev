extends Node
## Map bounds, walkability and tile attributes (autoload "Grid"). Renders nothing, so the server runs the
## same code. The step rule lives in check_step()/resolve_step() and nowhere else (R-31).
## Every map is a rectangle in one shared tile space (shared/data/maps.json); a cell outside all of them
## is out of bounds, so walking off a map edge is refused unless a warp carries the actor across.
## The terrain comes from the real Mirage world (shared/data/world.json, tools/import_mirage_world.py):
## each imported area keeps the client's per-cell zone type, speed, light and stairs.

enum Step { OK, OUT_OF_BOUNDS, BLOCKED, OCCUPIED }
## Mirage's per-cell zone types, in the client's enum order.
enum Zone { PVP, ARENA, NON_PVP, SAFE, TOWN, BLOCKED, LOS_BLOCKED, WALKABLE_NON_PVP, WALKABLE_PVP, STAIRS }
## Mirage's light sources, in the client's enum order.
enum Light { NONE, WHITE_TORCH, WHITE_CANDLE, BLUE_TORCH, BLUE_CANDLE, RED_TORCH, RED_CANDLE, GREEN_TORCH, GREEN_CANDLE, LADDER, LAVA }

const WALKABLE_LAYER := "walkable"
const WORLD_PATH := "res://shared/data/world.json"
const ZONE_PATH := "res://shared/data/world/%s.bin"
## Bytes per imported cell: zone, speed x100, light, stairs.
const CELL_BYTES := 4
## Floor f sits at x + FLOOR_STRIDE * -f, so stairs link the same cell one stride apart.
const FLOOR_STRIDE := 1000
## Stairs codes 1-8 from the importer: up-north, up-east, up-south, up-west, down-north ... down-west.
const STAIR_DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var _blocked: Dictionary[Vector2i, bool] = {}
## Imported areas: {rect: Rect2i, floor: int, data: PackedByteArray}.
var _crops: Array[Dictionary] = []
## The imported area the last lookup fell in: lookups come in runs over neighbouring cells.
var _last_crop := 0
var _maps: Array[Dictionary] = []
## Per imported area, one byte per cell: 1 + the index in `_maps` of the map that owns the cell, 0 for none.
## map_at() is asked several times for every step, shot and monster thought, so it must not scan the maps.
var _owners: Array[PackedByteArray] = []
var _warps: Dictionary[Vector2i, Dictionary] = {}
## Cell -> {type: amount} for heal / damage / safe zones (§3.2).
var _zones: Dictionary[Vector2i, Dictionary] = {}


func _ready() -> void:
	load_maps(Db.maps())


## A cell is blocked if any layer has a tile there whose `walkable` custom data is false (R-11), if a
## map marks it with the `blocked` attribute, or if the imported Mirage zone type blocks it.
func load_from_layers(layers: Array[TileMapLayer]) -> void:
	_blocked.clear()
	for layer in layers:
		if layer.tile_set == null or layer.tile_set.get_custom_data_layer_by_name(WALKABLE_LAYER) < 0:
			continue
		for cell in layer.get_used_cells():
			var data := layer.get_cell_tile_data(cell)
			if data != null and not data.get_custom_data(WALKABLE_LAYER):
				_blocked[cell] = true
	load_maps(Db.maps())


## Attributes are separate from the visual tile (§3.2): they come from the map data, not the art.
func load_maps(maps: Array) -> void:
	_maps.clear()
	_warps.clear()
	_zones.clear()
	_load_world()
	for entry: Dictionary in maps:
		var map := entry.duplicate()
		map.bounds = Db.rect(entry.get("rect"))
		_maps.append(map)
		for warp: Dictionary in entry.get("warps", []):
			_warps[Db.cell(warp.cell)] = {
				"facing": Db.cell(warp.facing), "map": str(warp.to_map), "cell": Db.cell(warp.to_cell),
			}
		for zone: Dictionary in entry.get("zones", []):
			var area := Db.rect(zone.rect)
			for y in range(area.position.y, area.end.y):
				for x in range(area.position.x, area.end.x):
					var cell := Vector2i(x, y)
					if zone.type == "blocked":
						_blocked[cell] = true
					else:
						if not _zones.has(cell):
							_zones[cell] = {}
						_zones[cell][zone.type] = int(zone.get("amount", 0))
	_index_owners()
	for crop in _crops:
		_add_stairs(crop)


## Where map rectangles overlap the first in the list wins, so they are painted last to first.
func _index_owners() -> void:
	_owners.clear()
	for crop in _crops:
		var area: Rect2i = crop.rect
		var owners := PackedByteArray()
		owners.resize(area.get_area())
		for i in range(_maps.size() - 1, -1, -1):
			var part := area.intersection(_maps[i].bounds as Rect2i)
			for y in range(part.position.y, part.end.y):
				var row := (y - area.position.y) * area.size.x - area.position.x
				for x in range(part.position.x, part.end.x):
					owners[row + x] = i + 1
		_owners.append(owners)


func _load_world() -> void:
	_crops.clear()
	var world: Variant = JSON.parse_string(FileAccess.get_file_as_string(WORLD_PATH))
	if not world is Dictionary:
		return
	for crop: Dictionary in world.get("crops", []):
		var data := FileAccess.get_file_as_bytes(ZONE_PATH % crop.id)
		var rect := Db.rect(crop.rect)
		if data.size() != rect.get_area() * CELL_BYTES:
			push_error("World area %s has %d bytes, expected %d" % [crop.id, data.size(), rect.get_area() * CELL_BYTES])
			continue
		_crops.append({"rect": rect, "floor": int(crop.floor), "data": data})


## Mirage stairs (holes and ladders) lead to the same cell one floor down or up; the actor steps off
## in the stairs' direction there. Stairs that would land outside every map stay inert: a few of the
## client's stairs open onto solid rock or a floor area that was never built. A map's own warp on a
## stairs cell wins.
func _add_stairs(crop: Dictionary) -> void:
	var rect: Rect2i = crop.rect
	var data: PackedByteArray = crop.data
	for i in range(3, data.size(), CELL_BYTES):
		var code := data[i]
		if code == 0:
			continue
		var index := i / CELL_BYTES
		var cell := rect.position + Vector2i(index % rect.size.x, index / rect.size.x)
		var down := code > STAIR_DIRS.size()
		var dir := STAIR_DIRS[(code - 1) % STAIR_DIRS.size()]
		var target := cell + Vector2i(FLOOR_STRIDE if down else -FLOOR_STRIDE, 0)
		if _warps.has(cell) or _crop_index(target) < 0:
			continue
		# Stairs are walked into along `dir`; when a wall stands beyond the stairs below/above, step back out.
		var landing := target + dir
		if _zone_blocks(landing):
			landing = target - dir
		if not is_walkable(landing):
			continue
		_warps[cell] = {"facing": Vector2i.ZERO, "map": "", "cell": landing}


func _crop_index(cell: Vector2i) -> int:
	if _last_crop < _crops.size() and (_crops[_last_crop].rect as Rect2i).has_point(cell):
		return _last_crop
	for i in _crops.size():
		if (_crops[i].rect as Rect2i).has_point(cell):
			_last_crop = i
			return i
	return -1


## Byte `field` (0 zone, 1 speed, 2 light, 3 stairs) of an imported cell, or -1 outside every area.
func _world_byte(cell: Vector2i, field: int) -> int:
	var i := _crop_index(cell)
	if i < 0:
		return -1
	var rect: Rect2i = _crops[i].rect
	var local := cell - rect.position
	return (_crops[i].data as PackedByteArray)[(local.y * rect.size.x + local.x) * CELL_BYTES + field]


## The Mirage zone type of a cell, or -1 when the cell is not part of the imported world.
func zone_type(cell: Vector2i) -> int:
	return _world_byte(cell, 0)


## Movement speed multiplier of the ground (1.0 normal; the client stores it, the server applies it).
func speed_at(cell: Vector2i) -> float:
	var value := _world_byte(cell, 1)
	return 1.0 if value <= 0 else value / 100.0


func light_at(cell: Vector2i) -> int:
	return maxi(_world_byte(cell, 2), Light.NONE)


## The imported area containing a cell (camera limits follow it), or an empty rect.
func area_rect(cell: Vector2i) -> Rect2i:
	var i := _crop_index(cell)
	return _crops[i].rect if i >= 0 else Rect2i()


func areas() -> Array[Dictionary]:
	return _crops


func in_bounds(cell: Vector2i) -> bool:
	return not map_at(cell).is_empty()


func is_walkable(cell: Vector2i) -> bool:
	return in_bounds(cell) and not _blocked.has(cell) and not _zone_blocks(cell)


func is_blocked(cell: Vector2i) -> bool:
	return _blocked.has(cell) or not in_bounds(cell) or _zone_blocks(cell)


func _zone_blocks(cell: Vector2i) -> bool:
	var zone := zone_type(cell)
	return zone == Zone.BLOCKED or zone == Zone.LOS_BLOCKED


## Water and other plain BLOCKED cells can be shot across; only LINE_OF_SIGHT_BLOCKED cells (walls)
## stop missiles, as in Mirage.
func blocks_sight(cell: Vector2i) -> bool:
	return _blocked.has(cell) or not in_bounds(cell) or zone_type(cell) == Zone.LOS_BLOCKED


func map_at(cell: Vector2i) -> Dictionary:
	var i := _crop_index(cell)
	if i >= 0:
		var area: Rect2i = _crops[i].rect
		var owner := _owners[i][(cell.y - area.position.y) * area.size.x + cell.x - area.position.x]
		return _maps[owner - 1] if owner > 0 else {}
	# Off the imported world: rooms laid out by hand (the Data Realm).
	for map in _maps:
		if (map.bounds as Rect2i).has_point(cell):
			return map
	return {}


func map_by_id(map_id: String) -> Dictionary:
	for map in _maps:
		if map.id == map_id:
			return map
	return {}


func map_id_at(cell: Vector2i) -> String:
	return str(map_at(cell).get("id", ""))


func maps() -> Array[Dictionary]:
	return _maps


func spawn_of(map_id: String) -> Vector2i:
	return Db.cell(map_by_id(map_id).get("spawn"))


func warp_at(cell: Vector2i) -> Dictionary:
	return _warps.get(cell, {})


## Amount for a zone attribute on this cell (heal / damage), 0 when absent.
func zone(cell: Vector2i, type: String) -> int:
	return int(_zones.get(cell, {}).get(type, 0))


## No combat on a safe map or in a Mirage town or temple (SAFE) zone; no PvP on a safe cell (§3.1, §3.2).
func is_safe_map(cell: Vector2i) -> bool:
	var zone := zone_type(cell)
	return bool(map_at(cell).get("safe", false)) or zone == Zone.SAFE or zone == Zone.TOWN


func is_safe_cell(cell: Vector2i) -> bool:
	return is_safe_map(cell) or _zones.get(cell, {}).has("safe")


## Players may attack each other on a PvP or arena cell, or anywhere on a map flagged pvp.
func is_pvp_cell(cell: Vector2i) -> bool:
	var zone := zone_type(cell)
	if zone == Zone.PVP or zone == Zone.ARENA or zone == Zone.WALKABLE_PVP:
		return true
	return bool(map_at(cell).get("pvp", false)) and not is_safe_cell(cell)


func has_los(a: Vector2i, b: Vector2i) -> bool:
	return Rules.has_los(a, b, blocks_sight)


static func is_valid_dir(dir: Vector2i) -> bool:
	return absi(dir.x) + absi(dir.y) == 1


## Fixed evaluation order, short-circuiting on the first failure (R-04, R-10).
func check_step(from: Vector2i, dir: Vector2i) -> Step:
	var to := from + dir
	if not in_bounds(to):
		return Step.OUT_OF_BOUNDS
	if _blocked.has(to) or _zone_blocks(to):
		return Step.BLOCKED
	if not Occupancy.is_free(to):
		return Step.OCCUPIED
	return Step.OK


## The only place a tile transition is committed: releases the origin, claims the target (R-07).
## Returns the entity's cell afterwards — `from` when the step is refused.
func resolve_step(id: int, from: Vector2i, dir: Vector2i) -> Vector2i:
	if not is_valid_dir(dir) or Occupancy.cell_of(id) != from:
		return from
	if check_step(from, dir) != Step.OK:
		return from
	var to := from + dir
	Occupancy.place(id, to)
	return to


## Nearest free walkable cell to `cell`, searched in growing rings. Used for spawning and save repair.
func find_free_cell(cell: Vector2i, max_radius: int = 8) -> Vector2i:
	for radius in max_radius + 1:
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var candidate := cell + Vector2i(x, y)
				if is_walkable(candidate) and Occupancy.is_free(candidate) and warp_at(candidate).is_empty():
					return candidate
	return Occupancy.NO_CELL


static func chebyshev(a: Vector2i, b: Vector2i) -> int:
	var d := (a - b).abs()
	return maxi(d.x, d.y)


static func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2(cell * Constants.TILE_SIZE) + Vector2.ONE * Constants.TILE_SIZE * 0.5


static func world_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i((pos / Constants.TILE_SIZE).floor())
