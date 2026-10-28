class_name MapWindow
extends MenuPage
## World map (design spec Â§14.2): every map drawn from its tiles at one pixel per tile, scaled up, with
## the map names, the player and the NPCs marked.

const SCALE := 1.5
const PLAYER_COLOR := Color(1, 1, 1)
const NPC_COLOR := Color(1, 0.85, 0.3)

var _canvas := MapCanvas.new()


func _init(texture: Texture2D, bounds: Rect2i) -> void:
	super("map", "World Map", "M", "inventory")
	_canvas.texture = texture
	_canvas.bounds = bounds
	_canvas.custom_minimum_size = Vector2(bounds.size) * SCALE
	content.add_child(_canvas)


## `markers`: [[cell, color], ...] redrawn each time the window is shown or the player moves.
func set_markers(player_cell: Vector2i, markers: Array) -> void:
	_canvas.player = player_cell
	_canvas.markers = markers
	_canvas.queue_redraw()


class MapCanvas:
	extends Control
	var texture: Texture2D
	var bounds := Rect2i()
	var player := Vector2i.ZERO
	var markers: Array = []

	func _draw() -> void:
		if texture == null:
			return
		draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)
		for map: Dictionary in Grid.maps():
			var r: Rect2i = map.bounds
			var top_left := _to_local(r.position)
			draw_rect(Rect2(top_left, Vector2(r.size) * MapWindow.SCALE), Color(0.62, 0.5, 0.27), false, 1.0)
			draw_string(ThemeDB.fallback_font, top_left + Vector2(3, 10), str(map.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 8,
					MirageSkin.YELLOW)
		for marker: Array in markers:
			draw_rect(Rect2(_to_local(marker[0]) - Vector2.ONE, Vector2.ONE * 3), marker[1])
		draw_rect(Rect2(_to_local(player) - Vector2.ONE * 1.5, Vector2.ONE * 4), MapWindow.PLAYER_COLOR)

	func _to_local(cell: Vector2i) -> Vector2:
		return Vector2(cell - bounds.position) * MapWindow.SCALE
