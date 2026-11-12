extends Node
## Automated checks for the mechanics spec rules (R-xx) against the real map and scenes.
## Run: godot --headless --path . res://tests/test_rules.tscn   (exit code 0 = all passed)

## Emberton's river, west edge (imported Mirage world, game space): a BLOCKED cell with walkable grass west.
const WATER_CELL := Vector2i(462, 330)
const TEST_SAVE_ID := "test_tmp"

var _failures := 0
var _world: World


func _ready() -> void:
	SaveStore.prefix = "test_save_"
	_world = load("res://client/world.tscn").instantiate()
	add_child(_world)
	Occupancy.clear()
	Grid.load_from_layers(_world.layers())

	_test_constants()
	_test_collision()
	await _test_actor_and_player()
	_test_proximity()
	_test_look()
	await _test_card()
	_test_save()
	_test_interest()
	_test_session()
	await _test_main_scene()

	print("RESULT: %s (%d failed)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_constants() -> void:
	for key in Constants.DURATIONS:
		var ticks := Constants.DURATIONS[key] / Constants.TICK
		_check("R-03 %s is a whole number of ticks" % key, absf(ticks - roundf(ticks)) < 0.0001)
	_check("R-22 pixel snapping is on", ProjectSettings.get_setting("rendering/2d/snap/snap_2d_transforms_to_pixel"))
	var viewport := Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"),
			ProjectSettings.get_setting("display/window/size/viewport_height"))
	# The canvas is the Mirage client's 1024x768 window; the HUD's pixel grid is half that (PIXEL_SCALE).
	_check("§1 the canvas is the 1024x768 the constants name", viewport == Vector2(Constants.VIEW_W, Constants.VIEW_H))
	_check("§1 the HUD pixel grid is 512x384", viewport / Constants.PIXEL_SCALE == Vector2(512, 384))
	_check("§1 the base view is 16 tiles wide", viewport.x / (Constants.TILE_SIZE * Constants.CAMERA_ZOOM) == 16.0)


func _test_collision() -> void:
	Occupancy.clear()
	var spawn := _world.marker_cell("Spawn")
	_check("spawn is walkable", Grid.is_walkable(spawn))
	_check("R-11 water is blocked by the Mirage zone type, not physics",
			Grid.zone_type(WATER_CELL) == Grid.Zone.BLOCKED and not Grid.is_walkable(WATER_CELL))
	_check("R-04 out of bounds is refused", Grid.check_step(Vector2i(0, 5), Vector2i.LEFT) == Grid.Step.OUT_OF_BOUNDS)
	_check("R-04 blocked tile is refused", Grid.check_step(WATER_CELL + Vector2i.LEFT, Vector2i.RIGHT) == Grid.Step.BLOCKED)
	# An entity standing on a blocked tile: the blocked check must win (fixed order, R-10).
	Occupancy.place(99, WATER_CELL)
	_check("R-10 blocked is reported before occupied",
			Grid.check_step(WATER_CELL + Vector2i.LEFT, Vector2i.RIGHT) == Grid.Step.BLOCKED)
	Occupancy.place(1, spawn)
	Occupancy.place(2, spawn + Vector2i.UP)
	_check("R-04 occupied tile is refused", Grid.check_step(spawn, Vector2i.UP) == Grid.Step.OCCUPIED)
	_check("R-07 two entities never share a tile", not Occupancy.place(3, spawn))
	_check("diagonal step is refused", Grid.resolve_step(1, spawn, Vector2i(1, -1)) == spawn)
	_check("step from a stale cell is refused", Grid.resolve_step(1, spawn + Vector2i.LEFT, Vector2i.LEFT) == spawn + Vector2i.LEFT)
	var moved := Grid.resolve_step(1, spawn, Vector2i.DOWN)
	_check("valid step moves and releases the origin", moved == spawn + Vector2i.DOWN and Occupancy.is_free(spawn))
	for member in ["Member1", "Member2", "Member3"]:
		_check("%s marker is on a walkable tile" % member, Grid.is_walkable(_world.marker_cell(member)))
	Occupancy.clear()


func _test_actor_and_player() -> void:
	var player := Player.new()
	add_child(player)
	player.setup("Test", load("res://assets/mirage/sprites/sprite-14.png"))
	player.input_enabled = true
	player.place_at(Vector2i(30, 50))
	player.begin_step(Vector2i(30, 49), Vector2i.UP, Constants.STEP_TIME)
	await get_tree().process_frame
	_check("R-01 logical cell jumps to the target at step start", player.cell == Vector2i(30, 49))
	_check("R-02 pixel position is still interpolating", player.position != Grid.cell_to_world(Vector2i(30, 49)))
	await get_tree().create_timer(Constants.STEP_TIME + 0.05).timeout
	_check("step finishes on the tile centre", player.position == Grid.cell_to_world(Vector2i(30, 49)))

	var refuse := func(_dir: Vector2i, _run: bool) -> void: pass
	player.step_wanted.connect(refuse)
	player._attempt(Vector2i.LEFT)
	_check("R-05 a refused step still turns the player", player.facing == Vector2i.LEFT and not player.is_stepping)

	player.is_stepping = true
	for dir in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]:
		player._on_direction_pressed(dir)
	_check("R-06 queue never exceeds QUEUE_DEPTH", player.queued().size() == Constants.QUEUE_DEPTH)
	player.is_stepping = false
	player._on_step_finished()
	_check("§3.6 a refusal clears the queue", player.queued().is_empty())

	player._held = [Vector2i.UP, Vector2i.LEFT]
	_check("R-09 facing source is the last pressed direction", player.held_direction() == Vector2i.LEFT)
	player.queue_free()


func _test_proximity() -> void:
	var p := Proximity.new()
	var cells: Array[Vector2i] = [Vector2i(10, 10), Vector2i(40, 40), Vector2i(12, 10)]
	p.update(Vector2i(12, 12), cells)
	_check("R-14 Chebyshev: (2,2) away counts as distance 2", p.state == Proximity.State.NEAR)
	_check("R-16 tie at equal distance goes to the lowest id", p.target == 0)
	p.update(Vector2i(13, 10), cells)
	_check("R-16 nearest wins", p.target == 2)

	var solo := Proximity.new()
	var one: Array[Vector2i] = [Vector2i(10, 10)]
	solo.update(Vector2i(12, 10), one)
	var near_at_2 := solo.state == Proximity.State.NEAR
	solo.update(Vector2i(13, 10), one)
	var near_at_3 := solo.state == Proximity.State.NEAR
	solo.update(Vector2i(14, 10), one)
	var idle_at_4 := solo.state == Proximity.State.IDLE
	solo.update(Vector2i(13, 10), one)
	var idle_back_at_3 := solo.state == Proximity.State.IDLE
	_check("R-15 enter at <= 2", near_at_2)
	_check("R-15 stay at 3 (hysteresis)", near_at_3)
	_check("R-15 leave beyond 3", idle_at_4)
	_check("R-15 re-entry needs <= 2 again", idle_back_at_3)

	solo.update(Vector2i(12, 10), one)
	solo.toggle_pin()
	_check("§6 E pins a NEAR card", solo.state == Proximity.State.PINNED)
	solo.update(Vector2i(14, 10), one)
	_check("R-19 pinned survives distance 4", solo.state == Proximity.State.PINNED)
	solo.update(Vector2i(15, 10), one)
	_check("R-19 pinned auto-closes beyond 4", solo.state == Proximity.State.COOLDOWN)
	for i in 10:
		solo.toggle_pin()
	_check("T-13 spamming E during cooldown changes nothing", solo.state == Proximity.State.COOLDOWN)
	solo.tick(Constants.UNPIN_COOLDOWN, Vector2i(15, 10), one)
	_check("§6 cooldown ends after UNPIN_COOLDOWN", solo.state == Proximity.State.IDLE)
	var gone: Array[Vector2i] = [Occupancy.NO_CELL]
	solo.update(Vector2i(10, 11), gone)
	_check("a removed member never shows a card", solo.state == Proximity.State.IDLE)


func _test_card() -> void:
	var card: MemberCard = load("res://client/ui/card.tscn").instantiate()
	add_child(card)
	card.set_member(0, Session.members[0])
	await get_tree().process_frame
	_check("R-20 card shows the face", card.get_node("%Face").texture != null)
	_check("R-20 card shows the name", card.get_node("%NameLabel").text == Session.members[0].name)
	_check("R-20 card shows the NIM", str(Session.members[0].nim) in card.get_node("%NimLabel").text)
	_check("R-20 card shows the role", card.get_node("%RoleLabel").text == Session.members[0].role)
	card.queue_free()


## Mirage client draw order: back item behind the body except facing north; every layer on one frame.
func _test_look() -> void:
	var actor := Actor.new()
	add_child(actor)
	var look := Outfits.default_look("knight", "male")
	look.back = 99
	actor.set_look(look)
	var sheets := actor.get_children().filter(func(n: Node) -> bool: return n is Sprite2D)
	_check("a look is four sheets: back, body, skin, head", sheets.size() == 4)
	actor.face(Vector2i.DOWN)
	var back: Sprite2D = sheets.filter(func(s: Sprite2D) -> bool: return s.texture.resource_path.ends_with("sprite-99.png"))[0]
	_check("facing south the back item is drawn behind the body", back.get_index() == 0)
	actor.face(Vector2i.UP)
	_check("facing north the back item is drawn over the body", back.get_index() == actor.get_child_count() - 1)
	_check("every layer shows the same frame", sheets.all(func(s: Sprite2D) -> bool: return s.region_rect == back.region_rect))
	actor.queue_free()


func _test_save() -> void:
	var spawn := _world.marker_cell("Spawn")
	SaveStore.write(TEST_SAVE_ID, Vector2i(30, 40), Vector2i.LEFT, 12)
	var save := SaveStore.load_save(TEST_SAVE_ID)
	_check("§10 save round-trips the tile", SaveStore.saved_tile(save) == Vector2i(30, 40))
	_check("§10 save round-trips facing", SaveStore.saved_facing(save) == Vector2i.LEFT)
	_check("§10 save keeps all fields", save.has_all(["member_id", "tile", "facing", "created", "playtime_s"]))
	_check("R-27 out-of-bounds save is repaired to spawn",
			SaveStore.repaired_tile({"tile": [500, -3]}, spawn) == spawn)
	_check("R-27 save on a blocked tile is repaired to spawn",
			SaveStore.repaired_tile({"tile": [WATER_CELL.x, WATER_CELL.y]}, spawn) == spawn)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.path_for(TEST_SAVE_ID)))


func _test_interest() -> void:
	_check("R-30 bucket of (23,23) is (0,0)", Net.bucket_of(Vector2i(23, 23)) == Vector2i(0, 0))
	_check("R-30 bucket of (24,47) is (1,1)", Net.bucket_of(Vector2i(24, 47)) == Vector2i(1, 1))


func _test_session() -> void:
	var had_choice := FileAccess.file_exists(Session.CHOICE_PATH)
	var previous := FileAccess.get_file_as_string(Session.CHOICE_PATH) if had_choice else ""
	Session.remember_email("miragerealms@gmail.com")
	_check("R-13 the login email is remembered in user://", Session.recalled_email() == "miragerealms@gmail.com")
	if had_choice:
		FileAccess.open(Session.CHOICE_PATH, FileAccess.WRITE).store_string(previous)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Session.CHOICE_PATH))


func _test_main_scene() -> void:
	_world.queue_free()
	await get_tree().process_frame
	Session.hero = Members.hero(1)
	# Leaving the solo scene writes this member's save; don't leave a test artefact behind.
	var save_path := ProjectSettings.globalize_path(SaveStore.path_for(Session.members[1].id))
	var had_save := FileAccess.file_exists(save_path)
	var main: Node = load("res://client/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var player: Player = main.find_child("Player", true, false)
	var members := main.find_children("*", "Member", true, false)
	var chosen_visible := members.any(func(m: Node) -> bool: return m is Member and m.index == 1 and not m.is_queued_for_deletion())
	_check("R-12 the chosen member's static entity is removed", not chosen_visible)
	_check("R-12 the other two members stay", members.filter(func(m: Node) -> bool: return not m.is_queued_for_deletion()).size() == 2)
	var hud: MirageHud = main.find_child("MirageHud", true, false)
	_check("R-23 the HUD lives on a CanvasLayer", hud != null and hud.get_parent() is CanvasLayer)
	var camera: Camera2D = player.get_node("Camera2D")
	var area := Grid.area_rect(Grid.spawn_of("emberton"))
	_check("R-21 camera limits are the imported world area", camera.limit_left == area.position.x * Constants.TILE_SIZE
			and camera.limit_right == area.end.x * Constants.TILE_SIZE and camera.limit_bottom == area.end.y * Constants.TILE_SIZE)
	var start := Occupancy.cell_of(Net.my_id())
	var open_dir := Vector2i.ZERO
	for dir: Vector2i in [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
		if Grid.check_step(start, dir) == Grid.Step.OK:
			open_dir = dir
			break
	_check("a step through the network queue reaches the server", open_dir != Vector2i.ZERO
			and Net.local_step(open_dir, false) == start + open_dir)
	_check("Mirage client: the camera locks onto the player (no smoothing, no deadzone)",
			not camera.position_smoothing_enabled and not camera.drag_horizontal_enabled and not camera.drag_vertical_enabled)
	var chat := InputEventAction.new()
	chat.action = &"chat"
	chat.pressed = true
	main._unhandled_input(chat)
	_check("R-24 opening chat stops movement input", not player.input_enabled)
	hud.close_chat()
	_check("R-24 closing chat gives movement back", player.input_enabled)
	main.queue_free()
	await get_tree().process_frame
	if not had_save:
		DirAccess.remove_absolute(save_path)


func _check(label: String, ok: bool) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_failures += 1
