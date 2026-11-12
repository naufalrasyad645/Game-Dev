extends Node2D
## Game scene: world, members, actors, proximity cards, HUD, chat and combat feedback.
## It draws only what arrives as events from Net, so solo, host and client run the same code. SOLO and
## HOST start the simulation locally; a CLIENT predicts its own steps and the server corrects them.

const START_SCENE := "res://client/ui/start.tscn"
const DATA_VIEW_SCRIPT := preload("res://client/data_realm_view.gd")
const ERROR_COLOR := Color(1, 0.45, 0.4)
const CHAT_COLOR := Color(1, 1, 1)
## Mirage client damage text: hits RED (crits one size bigger), heals GREEN.
const HIT_COLOR := Color(1, 0, 0)
## Mirage client advances: level YELLOW, skills in their vocation's colour (Knight CYAN, Ranger PINK,
## Mage ORANGE, Defence WHITE); the chat line in #bfbfbf.
const LEVEL_COLOR := Color(1, 1, 0)
const SKILL_COLORS := {"melee": Color(0, 1, 1), "distance": Color(1, 0.412, 0.706), "magic": Color(1, 0.647, 0), "defence": Color.WHITE}
const ADVANCE_TEXT_COLOR := Color("#bfbfbf")
## Mirage verbalised text: spell words CORAL, food noises and "Aah..." ORANGE (libGDX colours).
const SPELL_WORDS_COLOR := Color(1.0, 0.498, 0.314)
const FOOD_WORDS_COLOR := Color(1.0, 0.647, 0.0)
const PLAYER_LIGHT := Color("fbb67d")
const PLAYER_LIGHT_PX := 320.0
const MISS_COLOR := Color(0.65, 0.65, 0.65)
const HEAL_COLOR := Color(0, 1, 0)
## Mirage v0.9 draws player names in green.
const PLAYER_NAME_COLOR := Color(0, 1, 0)
## §12: one colour per chat channel.
const CHANNEL_COLORS: Dictionary[String, Color] = {
	"local": Color(1, 1, 1), "global": Color(0.55, 0.85, 1), "party": Color(0.45, 1, 0.6),
	"whisper": Color(1, 0.6, 1), "guild": Color(0.6, 1, 0.85), "spell": Color(1, 0.8, 0.4),
}
## Tab only cycles through hostiles this close (about one screen).
const TARGET_RADIUS := 10

## Indexed by member index; null while that member is being played (R-12).
var _members: Array[Member] = []
## Every simulation entity drawn in the scene except the local player.
var _actors: Dictionary[int, Actor] = {}
var _proximity := Proximity.new()
var _sheet: Dictionary = {}
var _target := 0
var _map_id := ""
var _attack_held := false
var _next_attack_ms := 0
var _handlers: Dictionary[StringName, Callable] = {}
var _windows := WindowHost.new()
var _ground := GroundItems.new()
var _data_view: Node2D

@onready var _world: World = $World
@onready var _entities: Node2D = $Entities
@onready var _effects: Effects = $Effects
@onready var _light: CanvasModulate = $Light
@onready var _player: Player = $Entities/Player
@onready var _camera: Camera2D = $Entities/Player/Camera2D
@onready var _overlay: Overlay = $OverlayLayer/Overlay
var _hud := MirageHud.new()
var _marker := TargetMarker.new()
var _death := DeathPanel.new()
var _lighting: Lighting
## Where each dead player fell, so their corpse stays there after they respawn.
var _death_cells: Dictionary[int, Vector2i] = {}
var _public_emotes: Dictionary[int, String] = {}
var _yellow_skulls: Dictionary[int, bool] = {}


func _ready() -> void:
	Occupancy.clear()
	Grid.load_from_layers(_world.layers())
	add_child(_ground)
	move_child(_ground, _entities.get_index())
	# Blood splats and corpses lie under ground items and actors, as in the Mirage client.
	add_child(_effects.floor_layer)
	move_child(_effects.floor_layer, _ground.get_index())
	$MenuLayer.add_child(_hud)
	$MenuLayer.add_child(_windows)
	$MenuLayer.add_child(_death)
	_data_view = DATA_VIEW_SCRIPT.new()
	_entities.add_child(_data_view)
	_lighting = Lighting.new(_light)
	add_child(_lighting)
	# Mirage gives every player creature a warm 320 px light (about ten tiles across).
	_player.add_child(Lighting.make_light(PLAYER_LIGHT, PLAYER_LIGHT_PX))
	add_child(_marker)
	move_child(_marker, _entities.get_index())
	_overlay.local = _player
	_windows.logout_requested.connect(_leave)
	_windows.chat_wanted.connect(_open_chat)
	Settings.changed.connect(_on_setting)
	_apply_ui_scale()
	_windows.state.changed.connect(func(part: StringName) -> void:
		if part in [&"quests", &"sheet"]:
			_refresh_quest_markers()
		elif part in [&"party", &"party_invites"]:
			for id: int in _actors:
				_show_emote(id))
	_spawn_members()
	var me := Session.hero
	_player.setup(me.name, null)
	_player.set_look(Outfits.default_look(str(me.get("class", "knight")), str(me.get("gender", "male"))))
	_player.hide()
	_player.input_enabled = false
	_overlay.track(_player)
	_overlay.set_tag_color(_player, PLAYER_NAME_COLOR)
	_player.step_wanted.connect(_on_step_wanted)
	_player.turn_wanted.connect(func(dir: Vector2i) -> void: Net.send_action(&"turn", [dir.x, dir.y]))
	_player.cell_changed.connect(func(cell: Vector2i) -> void:
		_world.update_view(cell)
		_refresh_proximity()
		_hud.set_zone(_zone_icon(cell)))
	_hud.follow(_player)
	_proximity.target_changed.connect(_on_target_changed)
	_proximity.pinned_changed.connect(_on_pinned_changed)
	_hud.chat_submitted.connect(Net.send_chat)
	_hud.chat_closed.connect(func() -> void:
		_player.input_enabled = _player.visible
		Net.send_action(&"emote_state", ["inventory" if _windows.is_open("inventory") else ""]))
	_windows.inventory_toggled.connect(func(open: bool) -> void:
		if not _hud.is_chat_open():
			Net.send_action(&"emote_state", ["inventory" if open else ""]))
	_hud.set_identity(me)
	_setup_camera()
	_register_handlers()
	Net.event_received.connect(_on_event)
	Net.snapshot_received.connect(_on_snapshot)
	Net.own_corrected.connect(_on_own_corrected)
	Net.disconnected.connect(_on_disconnected)
	Net.spawn_cell = _world.marker_cell("Spawn")
	Net.pvp_locked = false
	Net.member_cells.clear()
	for data in Session.members:
		Net.member_cells.append(_world.marker_cell(data.get("spawn", "")))
	_hud.set_connection(Net.state_label(), 0)
	match Net.mode:
		Net.Mode.OFFLINE:
			_hud.post("Welcome to Mirage Realms, %s." % me.name)
			_hud.post("Walk near a teammate to meet them.")
		Net.Mode.HOST:
			_hud.post("Hosting on port %d." % Constants.PORT)
		Net.Mode.CLIENT:
			_hud.post("Connecting to the host...")
	if Net.is_authority():
		Sim.start()
	Net.enter_world()


func _process(delta: float) -> void:
	_proximity.tick(delta, _player.cell, _member_cells())
	_data_view.set_player_cell(_player.cell)
	if _attack_held and Time.get_ticks_msec() >= _next_attack_ms:
		_attack()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_on_click(event as InputEventMouseButton)
		return
	if _windows.handle_key(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"chat") and not _hud.is_chat_open() and _player.visible:
		_open_chat()
	elif event.is_action_pressed(&"interact"):
		_interact()
	elif event.is_action_pressed(&"attack"):
		_attack_held = true
		_attack()
	elif event.is_action_released(&"attack"):
		_attack_held = false
	elif event.is_action_pressed(&"target_next"):
		_cycle_target()
	elif event.is_action_pressed(&"sit"):
		Net.send_action(&"sit")
	elif event.is_action_pressed(&"back"):
		if _target != 0:
			_set_target(0)
		elif not _proximity.cancel():
			# Last in the Esc chain, as Mirage's game menu: Settings (Logout is in there).
			_windows.toggle("settings")
	else:
		return
	get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	Net.leave()


## R-24: while typing, movement keys type instead of moving. `text` is already typed in for the player.
func _open_chat(text: String = "") -> void:
	if not _player.visible:
		return
	_player.input_enabled = false
	_attack_held = false
	_hud.open_chat(text)
	Net.send_action(&"emote_state", ["chatting"])


# --- setup ---

func _spawn_members() -> void:
	for i in Session.members.size():
		_members.append(null)
		_restore_member(i)


func _restore_member(index: int) -> void:
	if _members[index] != null:
		return
	var data := Session.members[index]
	var member := Member.new()
	_entities.add_child(member)
	member.setup_member(index, data)
	var cell := Grid.find_free_cell(_world.marker_cell(data.get("spawn", "")))
	Occupancy.place(Members.entity_id(index), cell)
	member.place_at(cell)
	_overlay.track(member)
	_members[index] = member


func _remove_member(index: int) -> void:
	var member := _members[index]
	if member == null:
		return
	if Occupancy.cell_of(Members.entity_id(index)) == member.cell:
		Occupancy.release(Members.entity_id(index))
	_members[index] = null
	member.queue_free()
	_refresh_proximity()


func _setup_camera() -> void:
	_camera.zoom = Vector2.ONE * Settings.camera_scale()
	_camera.position_smoothing_enabled = Constants.CAM_SMOOTH > 0.0
	_camera.position_smoothing_speed = Constants.CAM_SMOOTH
	_camera.drag_horizontal_enabled = Constants.CAM_DEADZONE.x > 0.0
	_camera.drag_vertical_enabled = Constants.CAM_DEADZONE.y > 0.0
	# Drag margins are fractions of half the viewport; the deadzone is given in screen pixels.
	var half_view := get_viewport_rect().size * 0.5
	var margin := Constants.CAM_DEADZONE * 0.5 / half_view
	_camera.drag_left_margin = margin.x
	_camera.drag_right_margin = margin.x
	_camera.drag_top_margin = margin.y
	_camera.drag_bottom_margin = margin.y
	_apply_camera_limits(Grid.map_by_id("emberton"))


## R-21: limits keep the camera inside the imported world area (or, off the imported world, the current
## map); never clamp by hand. Named maps inside one area join seamlessly, so the camera never jumps.
func _apply_camera_limits(map: Dictionary) -> void:
	var bounds: Rect2i = map.get("bounds", Rect2i(Vector2i.ZERO, Vector2i(Constants.MAP_W, Constants.MAP_H)))
	var area := Grid.area_rect(bounds.get_center())
	if area.has_area():
		bounds = area
	_camera.limit_left = bounds.position.x * Constants.TILE_SIZE
	_camera.limit_top = bounds.position.y * Constants.TILE_SIZE
	_camera.limit_right = bounds.end.x * Constants.TILE_SIZE
	_camera.limit_bottom = bounds.end.y * Constants.TILE_SIZE


## Called whenever the local player lands on a cell that may belong to another map (§2.5, §3.1).
func _check_map() -> void:
	var map := Grid.map_at(_player.cell)
	if map.is_empty() or map.id == _map_id:
		return
	var first := _map_id.is_empty()
	_map_id = map.id
	var old_limits := Rect2i(_camera.limit_left, _camera.limit_top, _camera.limit_right, _camera.limit_bottom)
	_apply_camera_limits(map)
	if old_limits != Rect2i(_camera.limit_left, _camera.limit_top, _camera.limit_right, _camera.limit_bottom):
		_camera.reset_smoothing()
	_lighting.set_underground(bool(map.get("dark", false)))
	_hud.set_db_visible(str(map.id) == "data_realm")
	_data_view.visible = str(map.id) == "data_realm"
	if not first:
		_hud.show_banner(str(map.get("name", "")))
	_set_target(0)


# --- movement ---

func _on_step_wanted(dir: Vector2i, run: bool) -> void:
	var from := _player.cell
	var to := from
	var ticks := Rules.slowed(Rules.step_ticks(int(_sheet.get("level", 1))), float(_sheet.get("derived", {}).get("slow", 0.0)))
	if Net.is_authority():
		to = Net.local_step(dir, run)
		ticks = Sim.step_ticks_of(Net.my_id(), run)
	else:
		to = Net.predict_step(from, dir, run)
	if to != from:
		_player.begin_step(to, dir, ticks * Constants.TICK)
		_windows.close_npc_windows()


# --- combat input ---

func _attack() -> void:
	if not _player.visible or _hud.is_chat_open():
		_attack_held = false
		return
	Net.send_action(&"attack")
	var cooldown := int(_sheet.get("derived", {}).get("attack_cd", Constants.ATTACK_CD_TICKS))
	_next_attack_ms = Time.get_ticks_msec() + int(cooldown * Constants.TICK * 1000.0)


func _set_target(id: int) -> void:
	if id == _target:
		_refresh_target()
		return
	_target = id
	Net.send_action(&"target", [id])
	_refresh_target()


func _refresh_target() -> void:
	var actor: Actor = _actors.get(_target)
	if actor == null:
		_target = 0
	_hud.set_target(actor, _name_color(actor) if actor != null else Color.WHITE)
	_marker.target = actor
	_overlay.target = actor


## §14.3: Tab cycles nearby targets, nearest first.
func _cycle_target() -> void:
	var candidates: Array[Actor] = []
	for actor: Actor in _actors.values():
		if actor.is_attackable() and Grid.chebyshev(actor.cell, _player.cell) <= TARGET_RADIUS \
				and Grid.map_id_at(actor.cell) == _map_id:
			candidates.append(actor)
	if candidates.is_empty():
		_set_target(0)
		return
	candidates.sort_custom(func(a: Actor, b: Actor) -> bool:
		return Grid.chebyshev(a.cell, _player.cell) < Grid.chebyshev(b.cell, _player.cell))
	var index := candidates.find(_actors.get(_target))
	_set_target(candidates[(index + 1) % candidates.size()].entity_id)


## §14.3: left click targets, right click acts: attack a hostile, talk to an NPC, pick up an item.
func _on_click(event: InputEventMouseButton) -> void:
	var picked := _actor_at(get_global_mouse_position())
	if event.button_index == MOUSE_BUTTON_LEFT:
		if picked != null and picked.entity_id == _target and (picked.is_attackable() or picked.kind == "player"):
			_windows.show_target(picked)
		_set_target(picked.entity_id if picked != null else 0)
	elif event.button_index != MOUSE_BUTTON_RIGHT:
		return
	elif picked != null and picked.is_attackable():
		_set_target(picked.entity_id)
		_attack()
	elif picked != null and picked.kind == "npc":
		Net.send_action(&"talk", [picked.entity_id])
	else:
		var cell := Grid.world_to_cell(get_global_mouse_position())
		if Grid.chebyshev(cell, _player.cell) > 1:
			return
		if _ground.bag_at(cell) != 0:
			Net.send_action(&"open_bag", [_ground.bag_at(cell)])
		elif _ground.has_item_at(cell):
			Net.send_action(&"pickup")
		else:
			return
	get_viewport().set_input_as_handled()


## Interact: talk to the nearest NPC in reach, else open a loot bag, else pick up an item in reach,
## else pin the teammate card.
func _interact() -> void:
	var npc := _nearest_npc()
	var bag := _ground.bag_in_reach(_player.cell)
	if npc != null:
		Net.send_action(&"talk", [npc.entity_id])
	elif bag != 0:
		Net.send_action(&"open_bag", [bag])
	elif _ground.any_within_reach(_player.cell):
		Net.send_action(&"pickup")
	else:
		_proximity.toggle_pin()


func _nearest_npc() -> Actor:
	var best: Actor = null
	var best_distance := NpcDesk.TALK_TILES + 1
	for actor: Actor in _actors.values():
		var distance := Grid.chebyshev(actor.cell, _player.cell)
		if actor.kind == "npc" and distance < best_distance and Grid.map_id_at(actor.cell) == _map_id:
			best = actor
			best_distance = distance
	return best


## The actor whose sprite is under `world_pos` (big monsters are big targets); the front-most wins.
func _actor_at(world_pos: Vector2) -> Actor:
	var best: Actor = null
	for actor: Actor in _actors.values():
		if actor.pick_rect().has_point(world_pos) and (best == null or actor.position.y > best.position.y):
			best = actor
	return best


## §10: monster names are coloured by level relative to the player; everyone else is white.
func _name_color(actor: Actor) -> Color:
	if actor.kind == "player":
		return PLAYER_NAME_COLOR
	if actor.kind != "mob":
		return Color.WHITE
	return Rules.LEVEL_COLORS[Rules.level_color(int(_sheet.get("level", 1)), actor.level)]


# --- proximity cards ---

func _member_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for member in _members:
		cells.append(member.cell if member != null else Occupancy.NO_CELL)
	return cells


func _refresh_proximity() -> void:
	if _player.visible:
		_proximity.update(_player.cell, _member_cells())


func _on_target_changed(_previous: int, current: int) -> void:
	var member: Member = _members[current] if current >= 0 else null
	if member != null:
		member.look_at_cell(_player.cell)
	_overlay.show_card(member)


## While pinned, the big panel replaces the small card so the two never stack over the player.
func _on_pinned_changed(pinned: bool) -> void:
	var member: Member = _members[_proximity.target] if _proximity.target >= 0 else null
	if pinned and member != null:
		_hud.panel.open(member.data)
		_overlay.show_card(null)
	else:
		_hud.panel.close()
		_overlay.show_card(member)


# --- simulation events ---

func _register_handlers() -> void:
	_handlers = {
		&"spawned": _on_spawned,
		&"despawned": _on_despawned,
		&"moved": _on_moved,
		&"teleported": _on_teleported,
		&"attacked": _on_attacked,
		&"hit": _on_hit,
		&"missed": _on_missed,
		&"healed": _on_healed,
		&"puff": _effects.puff,
		&"area": _effects.area,
		&"spell": _on_spell,
		&"projectile": _on_projectile,
		&"projectile_end": _effects.end_projectile,
		&"vitals": _on_vitals,
		&"sheet_vitals": _on_sheet_vitals,
		&"life": _on_life,
		&"level_up": _on_level_up,
		&"skill_up": _on_skill_up,
		&"sheet": _on_sheet,
		&"pose": _on_pose,
		&"chat": _on_chat,
		&"system": _on_system,
		&"roster": _on_roster,
		&"target": _on_server_target,
		&"faced": _on_faced,
		&"look": _on_look,
		&"ground_list": _ground.set_all,
		&"ground_add": _ground.add,
		&"ground_remove": _ground.remove,
		&"bag_list": _ground.set_bags,
		&"bag_add": _ground.add_bag,
		&"bag_remove": _ground.remove_bag,
		&"skull": _on_skull,
		&"emote": _on_emote,
		&"verbalise": func(id: int, text: String, kind: String) -> void:
			var speaker := _actor(id)
			# Settings "Show noises for: Only You" hides other players' eating and drinking.
			if speaker != null and (kind == "spell" or speaker == _player or Settings.choice("eating_and_drinking") == 0):
				_overlay.speak(speaker, text, SPELL_WORDS_COLOR if kind == "spell" else FOOD_WORDS_COLOR),
		&"realm_time": func(ms: int, snap: bool = false) -> void: _lighting.set_realm_time(ms, snap),
		&"pvp_lock": _on_pvp_lock,
		&"status": func(combat: bool, hungry: bool, stacked: bool) -> void:
			_hud.set_status("combat", combat)
			_hud.set_status("hungry", hungry)
			_hud.set_status("stacked", stacked),
		&"db_state": _on_db_state,
		&"db_txn": _on_db_txn,
		&"db_packets": _on_db_packets,
	}


func _on_event(name: StringName, args: Array) -> void:
	var handler: Callable = _handlers.get(name, Callable())
	if handler.is_valid():
		handler.callv(args)
	_windows.handle_event(name, args)


func _actor(id: int) -> Actor:
	return _player if id == Net.my_id() else _actors.get(id)


## Which zone icon a cell shows: arena and PvP before town and safe, as Mirage checks them.
func _zone_icon(cell: Vector2i) -> String:
	var zone := Grid.zone_type(cell)
	if zone == Grid.Zone.ARENA:
		return "arena"
	if Grid.is_pvp_cell(cell):
		return "pvp"
	if zone == Grid.Zone.TOWN:
		return "town"
	return "safe" if Grid.is_safe_cell(cell) else ""


func _on_pvp_lock(locked: bool) -> void:
	Net.pvp_locked = locked
	_hud.set_status("pvp_lock", locked)


## The server's public emote for a creature (typing, talking, bank, skull, party).
func _on_emote(id: int, emote: String) -> void:
	_public_emotes[id] = emote
	_show_emote(id)


## Private skull events: only the two players involved see a yellow skull.
func _on_skull(id: int, skull: String) -> void:
	_yellow_skulls[id] = skull == "yellow"
	_show_emote(id)


func _show_emote(id: int) -> void:
	var actor := _actor(id)
	if actor == null:
		return
	var emote: String = _public_emotes.get(id, "")
	if _yellow_skulls.get(id, false) and (emote.is_empty() or emote == "white_skull"):
		emote = "yellow_skull"
	# Mirage shows who you invited, and who invited you, where nothing more telling is shown.
	if emote.is_empty() and actor.kind == "player":
		emote = _windows.state.party_relation(id)
	_overlay.set_emote(actor, emote)


func _on_spawned(id: int, info: Dictionary) -> void:
	_public_emotes[id] = str(info.get("emote", ""))
	if id == Net.my_id():
		_player.apply_info(id, info)
		_show_emote(id)
		_player.place_at(info.cell)
		_player.face(info.facing)
		_player.show()
		_player.input_enabled = not _hud.is_chat_open()
		_check_map()
		return
	if _actors.has(id):
		_actors[id].queue_free()
	var actor := Actor.new()
	_entities.add_child(actor)
	var sprite := str(info.get("sprite", ""))
	actor.setup(str(info.name), load(sprite) if not sprite.is_empty() else null)
	actor.apply_info(id, info)
	actor.place_at(info.cell)
	actor.face(info.facing)
	_overlay.track(actor)
	_overlay.set_tag_color(actor, _name_color(actor))
	if actor.kind == "player":
		actor.add_child(Lighting.make_light(PLAYER_LIGHT, PLAYER_LIGHT_PX))
	_actors[id] = actor
	_show_emote(id)
	if actor.kind == "npc":
		_refresh_quest_marker(actor)


func _on_despawned(id: int) -> void:
	if _actors.has(id):
		var actor: Actor = _actors[id]
		# The server frees a dead monster's tile at once; its body stays as long as in the Mirage client.
		if actor.kind == "mob" and actor.life == "dead":
			_effects.corpse(actor.cell, actor.body_layers())
		actor.queue_free()
		_actors.erase(id)
	if id == _target:
		_set_target(0)


func _on_moved(id: int, from: Vector2i, to: Vector2i, ticks: int) -> void:
	var actor: Actor = _actors.get(id)
	if actor == null:
		return
	if actor.cell == from and not actor.is_stepping:
		actor.begin_step(to, to - from, ticks * Constants.TICK)
	else:
		actor.place_at(to)


func _on_teleported(id: int, cell: Vector2i, facing: Vector2i) -> void:
	var actor := _actor(id)
	if actor == null:
		return
	actor.place_at(cell)
	actor.face(facing)
	if actor.life == "alive":
		_effects.warp(actor.position)
	if actor == _player:
		_check_map()


func _on_attacked(id: int, facing: Vector2i) -> void:
	var actor := _actor(id)
	if actor != null:
		actor.face(facing)


func _on_hit(id: int, amount: int, crit: bool, impact: String = "", element: String = "physical") -> void:
	var actor := _actor(id)
	if actor == null:
		return
	if _shows_damage(actor):
		_overlay.popup(actor.position, str(amount), HIT_COLOR, crit)
	_effects.hit(actor.position, actor.cell, amount, impact, element, actor.bleed)


func _on_missed(id: int, text: String) -> void:
	var actor := _actor(id)
	if actor != null:
		if _shows_damage(actor):
			_overlay.popup(actor.position, text, MISS_COLOR)
		_effects.miss(actor.position, text)


func _on_healed(id: int, amount: int) -> void:
	var actor := _actor(id)
	if actor != null:
		_overlay.popup(actor.position, "+%d" % amount, HEAL_COLOR)
		_effects.heal(actor.position)


func _on_spell(caster: int, cell: Vector2i, element: String) -> void:
	var actor := _actor(caster)
	_effects.spell(actor.position if actor != null else Grid.cell_to_world(cell), cell, element)


func _on_projectile(id: int, owner: int, path: Array, element: String) -> void:
	var actor := _actor(owner)
	var from := actor.position if actor != null else Grid.cell_to_world(path[0])
	_effects.projectile(id, path, element, from)


func _on_vitals(id: int, hp: int, max_hp: int, mp: int, max_mp: int) -> void:
	var actor := _actor(id)
	if actor != null:
		actor.hp = hp
		actor.max_hp = max_hp
	if id == Net.my_id():
		_sheet.hp = hp
		_sheet.mp = mp
		_hud.set_vitals(hp, max_hp, mp, max_mp)
	if id == _target:
		_refresh_target()


func _on_sheet_vitals(hp: int, mp: int) -> void:
	var derived: Dictionary = _sheet.get("derived", {})
	_hud.set_vitals(hp, int(derived.get("max_hp", hp)), mp, int(derived.get("max_mp", mp)))


func _on_life(id: int, state: String) -> void:
	var actor := _actor(id)
	if actor == null:
		return
	var was_dead := actor.life == "dead"
	if state == "dead" and actor.kind == "player":
		_death_cells[id] = actor.cell
	# The body stays where the player fell (120 s) once they respawn at their temple.
	if state == "alive" and was_dead and _death_cells.has(id):
		_effects.corpse(_death_cells[id], actor.body_layers())
		_death_cells.erase(id)
	actor.set_life(state)
	if actor == _player:
		if state == "dead":
			_death.open()
		else:
			_death.hide()
	if state != "alive" and id == _target:
		_set_target(0)


func _on_level_up(id: int, level: int) -> void:
	var actor := _actor(id)
	if actor == null:
		return
	actor.level = level
	_effects.ring(actor.position)
	_overlay.popup(actor.position, "Level %d" % level, LEVEL_COLOR, false, Constants.ADVANCE_HOLD_S)
	if actor == _player:
		_hud.post("You have advanced to Level %d!" % level, ADVANCE_TEXT_COLOR)
		_sheet.level = level
		for other: Actor in _actors.values():
			_overlay.set_tag_color(other, _name_color(other))


## Mirage client: "Melee 11" over the player in the skill's vocation colour, and the advance in chat.
func _on_skill_up(id: int, skill: String, level: int) -> void:
	var actor := _actor(id)
	if actor == null:
		return
	var text := "%s %d" % [skill.capitalize(), level]
	_overlay.popup(actor.position, text, SKILL_COLORS.get(skill, Color.WHITE), false, Constants.ADVANCE_HOLD_S)
	if actor == _player:
		_hud.post("You have advanced to %s!" % text, ADVANCE_TEXT_COLOR)


func _on_sheet(id: int, sheet: Dictionary) -> void:
	if id != Net.my_id():
		return
	var levelled := int(_sheet.get("level", sheet.level)) != int(sheet.level)
	_sheet = sheet
	_player.level = int(sheet.level)
	_hud.set_sheet(sheet)
	if levelled:
		for other: Actor in _actors.values():
			_overlay.set_tag_color(other, _name_color(other))


func _on_pose(id: int, sitting: bool) -> void:
	var actor := _actor(id)
	if actor != null:
		actor.set_sitting(sitting)


func _on_chat(id: int, channel: String, sender: String, text: String) -> void:
	var actor := _actor(id)
	# §12.1: only local chat draws a bubble.
	if actor != null and channel in ["local", "spell"]:
		_overlay.say(actor, text)
	if actor != null and actor.kind == "player" and Settings.flag("show_player_levels_chat"):
		sender = "%s [%d]" % [sender, actor.level]
	_hud.post("%s: %s" % [sender, text], CHANNEL_COLORS.get(channel, CHAT_COLOR))


## Settings "Show damage for: Only You": only hits on you and on your target.
func _shows_damage(actor: Actor) -> bool:
	return Settings.choice("damage_text") == 0 or actor == _player or actor.entity_id == _target


func _on_setting(key: String) -> void:
	match key:
		"camera_zoom":
			_camera.zoom = Vector2.ONE * Settings.camera_scale()
		"ui_scale":
			_apply_ui_scale()


## Settings "UI scale": the menu layer grows and its full-screen children shrink to match, like PixelLayer.
func _apply_ui_scale() -> void:
	var layer: CanvasLayer = $MenuLayer
	var factor := Settings.ui_scale()
	layer.scale = Vector2.ONE * factor
	for child in layer.get_children():
		var control := child as Control
		if control != null and control.anchor_left == 0.0 and control.anchor_top == 0.0 				and control.anchor_right > 0.0 and control.anchor_bottom > 0.0:
			control.anchor_right = 1.0 / factor
			control.anchor_bottom = 1.0 / factor


func _on_system(text: String) -> void:
	_hud.post(text)


func _on_db_state(value: Dictionary) -> void:
	_hud.set_db_state(value)
	_data_view.set_player_state(value)


func _on_db_txn(value: Dictionary) -> void:
	_hud.set_db_txn(value)
	_data_view.set_transaction(value)


func _on_db_packets(value: Array) -> void:
	_data_view.show_packets(value)


## The server picked a target for us (auto-attack on a hostile that hit first, or an attack command).
func _on_server_target(id: int) -> void:
	_target = id if _actors.has(id) else 0
	_refresh_target()


func _on_faced(id: int, facing: Vector2i) -> void:
	var actor := _actor(id)
	if actor != null:
		actor.face(facing)


func _on_look(id: int, look: Dictionary) -> void:
	var actor := _actor(id)
	if actor != null:
		actor.set_look(look)


func _refresh_quest_markers() -> void:
	for actor: Actor in _actors.values():
		if actor.kind == "npc":
			_refresh_quest_marker(actor)


## "!" over an NPC with a quest to offer, "?" where one can be handed in (design spec §11).
func _refresh_quest_marker(actor: Actor) -> void:
	var marker := _windows.state.quest_marker(actor.npc_id)
	_overlay.set_tag_text(actor, actor.display_name if marker.is_empty() else "%s %s" % [marker, actor.display_name])


func _on_roster(taken: Array, player_count: int) -> void:
	for i in _members.size():
		if taken.has(i):
			_remove_member(i)
		else:
			_restore_member(i)
	_hud.set_connection(Net.state_label(), player_count)


## Snapshots repair anything a lost or late message left wrong; actors mid-step are left alone.
func _on_snapshot(entries: Array) -> void:
	for entry: Array in entries:
		var actor: Actor = _actors.get(entry[0])
		if actor == null or actor.is_stepping:
			continue
		if actor.cell != entry[1]:
			actor.place_at(entry[1])
		actor.face(entry[2])


func _on_own_corrected(cell: Vector2i, facing: Vector2i) -> void:
	_player.place_at(cell)
	_player.face(facing)
	_check_map()


func _on_disconnected(reason: String) -> void:
	_hud.post(reason, ERROR_COLOR)
	_player.input_enabled = false
	await get_tree().create_timer(2.0).timeout
	get_tree().change_scene_to_file(START_SCENE)


func _leave() -> void:
	Net.leave()
	get_tree().change_scene_to_file(START_SCENE)
