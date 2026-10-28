class_name GroundItems
extends Node2D
## What lies on the current map, under every actor: dropped items (ground_list / ground_add /
## ground_remove) drawn as their icon, and the player's own loot bags (bag_list / bag_add / bag_remove)
## drawn with Mirage's lootbag sprites. Right-click or the interact key next to one takes or opens it.

const ICON_SIZE := 12.0
const BAG_TEXTURES: Dictionary[String, String] = {
	"normal": "res://assets/mirage/ui/lootbag-normal.png",
	# The extracted atlas has no lootbag-equipment region, so gear bags use the normal sprite.
	"equipment": "res://assets/mirage/ui/lootbag-normal.png",
	"looted": "res://assets/mirage/ui/lootbag-looted.png",
}

## uid -> [uid, cell, item_id, color_html, count], as ItemDesk._ground_entry sends it.
var entries: Dictionary[int, Array] = {}
## uid -> [uid, cell, type], as ItemDesk._bag_entry sends it.
var bags: Dictionary[int, Array] = {}


func set_all(list: Array) -> void:
	entries.clear()
	for entry: Array in list:
		entries[int(entry[0])] = entry
	queue_redraw()


func add(entry: Array) -> void:
	entries[int(entry[0])] = entry
	queue_redraw()


func remove(uid: int) -> void:
	entries.erase(uid)
	queue_redraw()


func set_bags(list: Array) -> void:
	bags.clear()
	for entry: Array in list:
		bags[int(entry[0])] = entry
	queue_redraw()


func add_bag(entry: Array) -> void:
	bags[int(entry[0])] = entry
	queue_redraw()


func remove_bag(uid: int) -> void:
	bags.erase(uid)
	queue_redraw()


## True when an item lies on `cell` or a tile next to it (the reach of ItemDesk.pickup).
func any_within_reach(cell: Vector2i) -> bool:
	for entry: Array in entries.values():
		if Grid.chebyshev(cell, entry[1]) <= 1:
			return true
	return false


func has_item_at(cell: Vector2i) -> bool:
	for entry: Array in entries.values():
		if entry[1] == cell:
			return true
	return false


## The nearest unlooted bag within reach of `cell` (on it or next to it), or 0.
func bag_in_reach(cell: Vector2i) -> int:
	var best := 0
	var best_distance := 2
	for entry: Array in bags.values():
		var distance := Grid.chebyshev(cell, entry[1])
		if entry[2] != "looted" and distance < best_distance:
			best = int(entry[0])
			best_distance = distance
	return best


func bag_at(cell: Vector2i) -> int:
	for entry: Array in bags.values():
		if entry[1] == cell and entry[2] != "looted":
			return int(entry[0])
	return 0


## Items and bags are Sprite2D children (drawing them in _draw() came out as solid white squares on the
## Compatibility renderer); queue_redraw() rebuilds them.
func _draw() -> void:
	for child in get_children():
		child.queue_free()
	for entry: Array in entries.values():
		var texture: Texture2D = load(Items.icon_path(str(entry[2])))
		if texture != null:
			var icon := _sprite(texture, entry[1])
			icon.scale = Vector2.ONE * ICON_SIZE / maxf(texture.get_width(), 1.0)
	for entry: Array in bags.values():
		_sprite(load(BAG_TEXTURES.get(str(entry[2]), BAG_TEXTURES.normal)), entry[1])


func _sprite(texture: Texture2D, cell: Vector2i) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.position = Grid.cell_to_world(cell)
	add_child(sprite)
	return sprite
