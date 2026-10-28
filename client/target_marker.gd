class_name TargetMarker
extends Node2D
## Mirage v0.9 marks the current target with a red square around its tile (docs/reference/mirage-ui/20-*).
## It lies on the ground under the actors (Main puts it just before Entities), never under the map tiles.

const COLOR := Color(1, 0.1, 0.1)
const WIDTH := 1.0

var target: Actor = null


func _process(_delta: float) -> void:
	if target != null and not is_instance_valid(target):
		target = null
	visible = target != null
	if visible:
		global_position = target.global_position
	queue_redraw()


func _draw() -> void:
	if target == null:
		return
	var half := Vector2.ONE * Constants.TILE_SIZE * 0.5
	draw_rect(Rect2(-half, half * 2.0), COLOR, false, WIDTH)
