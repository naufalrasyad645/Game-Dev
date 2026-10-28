class_name PixelLayer
extends CanvasLayer
## A UI layer laid out on the 640x360 pixel grid and drawn at Constants.PIXEL_SCALE on the 1280x720
## canvas, so the pixel-font HUD, name tags and start screen keep their size while the Mirage menu
## (client/ui/window_host.gd) renders at full resolution. Full-rect children are fitted to the grid.


func _ready() -> void:
	scale = Vector2.ONE * Constants.PIXEL_SCALE
	for child in get_children():
		var control := child as Control
		if control != null and is_equal_approx(control.anchor_right, 1.0) and is_equal_approx(control.anchor_bottom, 1.0):
			control.anchor_right = 1.0 / Constants.PIXEL_SCALE
			control.anchor_bottom = 1.0 / Constants.PIXEL_SCALE
