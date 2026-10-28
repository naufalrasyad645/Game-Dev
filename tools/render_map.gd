extends Node
## Dev tool: renders every map of the world to docs/screenshots/map_full.png.
## Run: godot --path . res://tools/render_map.tscn [-- <out.png>]

const OUT := "res://docs/screenshots/map_full.png"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if not args.is_empty() else ProjectSettings.globalize_path(OUT)
	var world: Node2D = load("res://client/world.tscn").instantiate()
	var ground: TileMapLayer = world.get_node("Ground")
	var viewport := SubViewport.new()
	viewport.size = ground.get_used_rect().end * Constants.TILE_SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	viewport.add_child(world)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	viewport.get_texture().get_image().save_png(out)
	get_tree().quit()
