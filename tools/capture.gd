extends Node
## Dev tool: loads a scene, optionally walks the player, and saves screenshots.
## Run: godot --path . res://tools/capture.tscn -- <scene> <out_dir> [member] [steps] [net] [wait_s] [hold_s]
##   steps: string of U/D/L/R (one step each), E (press interact), C (send a chat line), A (attack),
##          T (Tab: next target), S (sit), "." (wait 0.5 s), P (screenshot shot_<n>.png), Y (pick the first
##          dialogue choice), B (lay a test loot bag beside the player and open it), O (wear a test outfit), ! (die), M (a Troll beside you; then T targets it, A attacks), K (kill a Cyclops beside you), N (night), G (game menu: Settings), @ (go to env CAPTURE_AT "x,y"), X (Target window), Q (Stack Selector), V (Friends with sample rows), I (a row of imps above you), F (Kel's dock); a lowercase letter or a digit presses that key (i inventory, 1-0 hotbar). "-" for none.
##   net:   offline | host | join (join connects to 127.0.0.1).
##   wait_s: seconds to wait before walking (lets the other instance connect).
##   hold_s: seconds to stay alive after walking (lets another instance reconnect), then held.png.
## Saves before.png, then after.png once the steps are done.

const SETTLE_FRAMES := 10
const DIRS := {"U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <scene> <out_dir> [member] [steps] [net] [wait_s]")
		get_tree().quit(1)
		return
	var out_dir := args[1]
	Session.hero = Members.hero(int(args[2]) if args.size() > 2 else 0)
	var steps := args[3] if args.size() > 3 and args[3] != "-" else ""
	var net := args[4] if args.size() > 4 else "offline"
	var wait_s := float(args[5]) if args.size() > 5 else 0.0
	var hold_s := float(args[6]) if args.size() > 6 else 0.0
	Net.debug = net != "offline"
	match net:
		"host":
			Net.host()
		"join":
			Net.join("127.0.0.1")

	var scene: Node = load(args[0]).instantiate()
	add_child(scene)
	await get_tree().create_timer(wait_s).timeout
	await _shot(out_dir.path_join("before.png"))
	var player := scene.find_child("Player", true, false) as Player
	if player:
		print("CELL_BEFORE %s" % player.cell)
	if player and not steps.is_empty():
		var shots := 0
		for letter in steps:
			if letter in ["A", "T", "S"]:
				var action: StringName = {"A": &"attack", "T": &"target_next", "S": &"sit"}[letter]
				_press(action)
				await get_tree().create_timer(Constants.ATTACK_CD_TICKS * Constants.TICK).timeout
				_release(action)
				continue
			if letter == ".":
				await get_tree().create_timer(0.5).timeout
				continue
			if letter == "P":
				shots += 1
				await _shot(out_dir.path_join("shot_%d.png" % shots))
				continue
			if letter == "C":
				Net.send_chat("Halo, salam kenal!")
				await get_tree().create_timer(Constants.CARD_FADE).timeout
				continue
			if letter == "B":
				var me: SimEntity = Sim.entities.get(Net.my_id())
				var bag := Sim.items.spawn_bag(me, me.cell + Vector2i.RIGHT, [Items.make("apple", 3), Items.make("troll_fur", 2),
						Items.roll("plain_ring", 1, Sim.rng)])
				await get_tree().create_timer(0.3).timeout
				Net.send_action(&"open_bag", [bag])
				await get_tree().create_timer(0.5).timeout
				continue
			if letter == "K":
				# A Cyclops beside the player, killed at once (to see the dead body and corpse).
				var slayer: SimEntity = Sim.entities.get(Net.my_id())
				if slayer == null:
					continue
				if Grid.is_safe_cell(slayer.cell):
					Sim.teleport(slayer, _nearest_open(slayer.cell), Vector2i.RIGHT)
					await get_tree().create_timer(0.5).timeout
				var cyclops := Sim.brains.spawn("cyclops", Grid.find_free_cell(slayer.cell + Vector2i(2, 0)), -1)
				await get_tree().create_timer(0.3).timeout
				Sim.combat.apply_damage(cyclops, cyclops.hp + 1, false, slayer, "bash", "physical")
				await get_tree().create_timer(1.0).timeout
				continue
			if letter == "@":
				# Stand on the cell in env CAPTURE_AT ("x,y"), host only.
				var visitor: SimEntity = Sim.entities.get(Net.my_id())
				var at := OS.get_environment("CAPTURE_AT").split(",")
				if visitor != null and at.size() == 2:
					Sim.teleport(visitor, Grid.find_free_cell(Vector2i(int(at[0]), int(at[1]))), Vector2i.UP)
				await get_tree().create_timer(0.5).timeout
				continue
			if letter == "X":
				# The Target window for the current target (as clicking it again does).
				var picked: Variant = scene.get("_actors").get(scene.get("_target"))
				if picked != null:
					(scene.find_child("Windows", true, false) as WindowHost).show_target(picked)
				await get_tree().create_timer(0.3).timeout
				continue
			if letter == "Q":
				# The Stack Selector over a stack, as depositing one at the bank asks.
				var host := scene.find_child("Windows", true, false) as WindowHost
				(host.get("_stack") as StackWindow).ask("Deposit", "Confirm Deposit", "Deposit",
						Items.make("health_vial", 37), 37, func(_n: int) -> void: pass)
				await get_tree().create_timer(0.3).timeout
				continue
			if letter == "V":
				# The Friends window filled with made-up rows (one online, two offline, one ignored).
				var friends_host := scene.find_child("Windows", true, false) as WindowHost
				friends_host.state.set_friends([{"name": "Aldric Stonehelm", "online": true, "level": 42},
						{"name": "Mirabel", "online": false, "level": 0}, {"name": "Quintus Varro", "online": false, "level": 0}],
						["Griefer Joe"])
				if not friends_host.is_open("friends"):
					friends_host.toggle("friends")
				await get_tree().create_timer(0.3).timeout
				continue
			if letter == "G":
				(scene.find_child("Windows", true, false) as WindowHost).toggle("settings")
				await get_tree().create_timer(0.3).timeout
				continue
			if letter == "F":
				# Stand on Emberton's dock beside Kel the ferryman.
				var traveller: SimEntity = Sim.entities.get(Net.my_id())
				if traveller != null:
					Sim.teleport(traveller, Db.cell(Db.npc("kel").cell) + Vector2i.DOWN, Vector2i.UP)
				await get_tree().create_timer(0.5).timeout
				continue
			if letter == "N":
				# Night: realm time 23:00, snapped (to see torches and player lights).
				var lighting := scene.find_child("Lighting", true, false) as Lighting
				if lighting:
					lighting.set_realm_time(23 * 3600000, true)
				await get_tree().create_timer(0.3).timeout
				continue
			if letter == "I":
				# A row of imps side by side above the player, to check that name tags never collide.
				var watcher: SimEntity = Sim.entities.get(Net.my_id())
				if watcher != null:
					var row: Array[String] = ["imp_knight", "imp", "imp_knight", "imp_ranger"]
					for i in row.size():
						Sim.brains.spawn(row[i], Grid.find_free_cell(watcher.cell + Vector2i(i - 1, -2)), -1)
				await get_tree().create_timer(0.6).timeout
				continue
			if letter == "M":
				# A Troll beside the player, targeted and attacked (to see hit effects).
				var hunter: SimEntity = Sim.entities.get(Net.my_id())
				if hunter == null:
					continue  # only the authority runs the sim
				if Grid.is_safe_cell(hunter.cell):
					Sim.teleport(hunter, _nearest_open(hunter.cell), Vector2i.RIGHT)
					await get_tree().create_timer(0.5).timeout
				Sim.brains.spawn("troll", Grid.find_free_cell(hunter.cell + Vector2i.RIGHT), -1)
				await get_tree().create_timer(0.25).timeout
				continue
			if letter == "!":
				var victim: SimEntity = Sim.entities.get(Net.my_id())
				Sim.combat.apply_damage(victim, victim.hp + 1, false, null)
				await get_tree().create_timer(0.5).timeout
				continue
			if letter == "O":
				# A level 1 outfit change any vocation may make: backpack, another hairstyle, red body.
				var me_data: Dictionary = Session.hero
				var look := Outfits.default_look(str(me_data.get("class", "knight")), str(me_data.get("gender", "male")))
				look.back = 93
				look.head = 6
				look.body_colour = "d30000"
				Net.send_action(&"set_appearance", [look])
				await get_tree().create_timer(0.5).timeout
				continue
			if letter == "Y":
				Net.send_action(&"choose", [0])
				await get_tree().create_timer(0.5).timeout
				continue
			if letter == letter.to_lower() and letter != letter.to_upper() or letter.is_valid_int():
				var key := InputEventKey.new()
				key.physical_keycode = OS.find_keycode_from_string(letter.to_upper())
				key.pressed = true
				Input.parse_input_event(key)
				await get_tree().create_timer(0.3).timeout
				continue
			if letter == "E":
				var press := InputEventAction.new()
				press.action = &"interact"
				press.pressed = true
				Input.parse_input_event(press)
				await get_tree().create_timer(Constants.CARD_FADE * 2).timeout
				continue
			player.face(DIRS[letter])
			player.step_wanted.emit(DIRS[letter], false)
			await get_tree().create_timer(Constants.STEP_TIME + 0.05).timeout
		await get_tree().create_timer(0.5).timeout
		await _shot(out_dir.path_join("after.png"))
		print("CELL_AFTER %s" % player.cell)
	if hold_s > 0.0:
		await get_tree().create_timer(hold_s).timeout
		await _shot(out_dir.path_join("held.png"))
	for id in Occupancy.ids():
		print("OCC %d %s" % [id, Occupancy.cell_of(id)])
	var overlay := scene.find_child("Overlay", true, false)
	if overlay:
		for label: Label in overlay.find_children("*", "Label", false, false):
			print("TAG '%s' pos %s size %s" % [label.text, label.position, label.size])
	Net.leave()
	get_tree().quit()


func _press(action: StringName) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	Input.parse_input_event(press)


func _release(action: StringName) -> void:
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)


## The closest walkable, free tile outside any safe zone (where fighting is allowed).
func _nearest_open(from: Vector2i) -> Vector2i:
	for radius in range(1, 20):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var cell := from + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == radius and Grid.is_walkable(cell) and not Grid.is_safe_cell(cell) \
						and Occupancy.is_free(cell) and Grid.is_walkable(cell + Vector2i.RIGHT):
					return cell
	return from


func _shot(path: String) -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
