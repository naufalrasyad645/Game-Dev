extends Node
## Potret UI yang dibangun lewat kode (layar awal, HUD, hotkey, tiap window) jadi scene di
## res://client/ui/scenes/, supaya bisa dibuka dan dilihat di editor seperti scene map di res://maps/.
## Scene hasilnya pajangan tanpa script: game tetap membangun UI dari kode yang sama, jadi jalankan ulang
## setelah UI berubah. ui_gallery.tscn menjajarkan semuanya, game_screen.tscn satu frame permainan utuh.
## Run (butuh jendela, bukan --headless): godot --path . res://tools/bake_ui_scenes.tscn

const OUT_DIR := "res://client/ui/scenes/"
const THEME_PATH := OUT_DIR + "mirage_theme.tres"
const START_SCENE := "res://client/ui/start.tscn"
const GAME_SCENE := "res://client/main.tscn"
## Urutan sama dengan enum Screen di client/ui/start.gd.
const START_SCREENS: Array[String] = ["login_screen", "sign_up_screen", "hero_selection_screen",
		"vocation_selection_screen", "hero_creation_screen"]
const TOGGLED_WINDOWS: Array[String] = ["inventory", "character", "stats", "skills", "journal", "appearance", "party", "settings"]
## Window yang terbuka di game_screen.tscn, seperti baris kanan Mirage.
const SCREEN_WINDOWS: Array[String] = ["inventory", "character", "stats"]
const SHOPKEEPER := "char"
const TARGET_MOB := "troll"
## Potret diambil di kota awal, bukan di tempat hero terakhir disimpan.
const STAGE_MAP := "emberton"
const SETTLE_FRAMES := 6
const GALLERY_GAP := 48.0
const GALLERY_WIDTH := 6400.0
const CAPTION_SIZE := 36
## Layer atas tilemap digambar di z 1 (World.ABOVE_ACTORS_Z); UI harus tetap di atasnya.
const INTERFACE_Z := 10
const STAGE_SEARCH := 30
const ROOF_CLEARANCE := 3

var _view := Vector2.ZERO
var _auto_name := RegEx.create_from_string("^[@_][A-Za-z0-9]+[@_][0-9]+$")
## [nama file, ukuran] tiap scene, urut tampil di galeri.
var _baked: Array[Array] = []


func _ready() -> void:
	_view = get_viewport().get_visible_rect().size
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	# theme disimpan sekali supaya tiap scene merujuknya, bukan embed
	ResourceSaver.save(MirageSkin.theme(), THEME_PATH)
	MirageSkin.theme().take_over_path(THEME_PATH)
	await _bake_start()
	await _bake_game()
	_bake_gallery()
	print("%d scene UI ditulis ke %s" % [_baked.size() + 1, OUT_DIR])
	get_tree().quit()


# --- layar awal ---

func _bake_start() -> void:
	var start: Node = load(START_SCENE).instantiate()
	add_child(start)
	var heroes: Array = []
	for i in mini(2, Members.load_all().size()):
		var hero := Members.hero(i)
		heroes.append({"name": hero.name, "class": hero.class, "level": 1,
				"look": Outfits.default_look(str(hero.class), str(hero.gender))})
	start.set("_heroes", heroes)
	for i in START_SCREENS.size():
		start.call("_show", i)
		await _settle()
		var root := _screen_root(START_SCREENS[i])
		# latar digambar di grid pixel (PixelLayer), jadi ikut diperbesar
		var back := Control.new()
		back.name = "Background"
		back.size = _view / Constants.PIXEL_SCALE
		back.scale = Vector2.ONE * Constants.PIXEL_SCALE
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(back)
		for layer: Control in start.get_node("UI").get_children():
			var copy: Control = _copy(layer)
			copy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			back.add_child(copy)
		var screens: Control = _copy(start.get_node("%Screens"))
		# email yang diingat tidak boleh ikut tersimpan
		for field: LineEdit in screens.find_children("*", "LineEdit", true, false):
			field.text = ""
		root.add_child(screens)
		_save(root, START_SCREENS[i])
	start.queue_free()
	await _settle()


# --- dalam permainan ---

func _bake_game() -> void:
	Session.hero = Members.hero(0)
	var game: Node = load(GAME_SCENE).instantiate()
	add_child(game)
	await get_tree().create_timer(1.5).timeout
	var hud: MirageHud = game.find_child("MirageHud", true, false)
	var windows: WindowHost = game.find_child("Windows", true, false)
	var death: DeathPanel = game.find_child("DeathPanel", true, false)
	var pages: Dictionary = windows.get("_windows")
	var me: SimEntity = Sim.entities.get(Net.my_id())
	var home := me.cell
	var home_facing := me.facing
	Sim.teleport(me, Grid.find_free_cell(Grid.spawn_of(STAGE_MAP)), Vector2i.DOWN)
	await get_tree().create_timer(1.0).timeout
	Sim.teleport(me, _open_air(game.find_child("World", true, false), me.cell), Vector2i.DOWN)
	await get_tree().create_timer(1.0).timeout
	Net.send_chat("Halo, salam kenal!")
	await _settle()

	_save(_hud_copy(hud), "hud")
	_save(_at_origin(_copy(windows.hotbar)), "hotbar")
	for id in TOGGLED_WINDOWS:
		windows.toggle(id)
		await _settle()
		_save(_at_origin(_copy(pages[id])), id + "_window")
		windows.toggle(id)
	await _bake_game_screen(game, hud, windows, pages)

	# monster di samping pemain supaya Target window punya isi
	var mob := Sim.brains.spawn(TARGET_MOB, Grid.find_free_cell(me.cell + Vector2i(2, 0)), -1)
	await get_tree().create_timer(0.4).timeout
	var actor: Variant = game.get("_actors").get(mob.id)
	if actor != null:
		windows.show_target(actor)
		await _settle()
		_save(_at_origin(_copy(pages.target)), "target_window")
		(pages.target as MenuPage).close()

	var bag := Sim.items.spawn_bag(me, me.cell + Vector2i.RIGHT, [Items.make("apple", 3), Items.make("troll_fur", 2)])
	await get_tree().create_timer(0.3).timeout
	Net.send_action(&"open_bag", [bag])
	await get_tree().create_timer(0.5).timeout
	_save(_at_origin(_copy(pages.loot)), "loot_window")
	windows.close_npc_windows()

	windows.handle_event(&"bank_open", [0])
	await _settle()
	_save(_at_origin(_copy(pages.bank)), "bank_window")
	windows.close_npc_windows()

	# toko dan percakapan lewat jalur asli: berdiri di depan penjaga toko lalu bicara
	var keeper: SimEntity = null
	for e: SimEntity in Sim.entities.values():
		if e.npc_id == SHOPKEEPER:
			keeper = e
	if keeper != null:
		Sim.teleport(me, Grid.find_free_cell(keeper.cell + Vector2i.DOWN), Vector2i.UP)
		await get_tree().create_timer(0.5).timeout
		Sim.npcs.talk(me, keeper.id)
		await get_tree().create_timer(0.4).timeout
		_save(_at_origin(_copy(windows.find_child("Dialogue", false, false))), "dialogue")
		Sim.npcs.open_shop(me, keeper)
		await get_tree().create_timer(0.4).timeout
		_save(_at_origin(_copy(pages.shop)), "shop_window")
		windows.close_npc_windows()

	death.open()
	await _settle()
	_save(_at_origin(_copy(death)), "death_panel")
	death.hide()
	# hero kembali ke tempat semula supaya save pemain tidak berubah
	Sim.teleport(me, home, home_facing)
	await get_tree().create_timer(0.5).timeout
	Net.leave()
	game.queue_free()
	await _settle()


## Satu frame permainan: tilemap di sekitar pemain, aktor, name tag, HUD, hotkey dan tiga window.
func _bake_game_screen(game: Node, hud: MirageHud, windows: WindowHost, pages: Dictionary) -> void:
	for id in SCREEN_WINDOWS:
		windows.toggle(id)
	await _settle()
	var camera := get_viewport().get_camera_2d()
	var root := _screen_root("game_screen")
	var world := Node2D.new()
	world.name = "World"
	world.scale = camera.zoom
	world.position = (_view * 0.5 - camera.get_screen_center_position() * camera.zoom).round()
	root.add_child(world)
	var seen := Rect2(camera.get_screen_center_position() - _view * 0.5 / camera.zoom, _view / camera.zoom)
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(World.INDEX_PATH))
	for id: String in (game.find_child("World", true, false) as World).loaded_maps():
		var bounds := Db.rect(index[id].bounds)
		var area := Rect2(bounds.position * Constants.TILE_SIZE, bounds.size * Constants.TILE_SIZE)
		if not area.intersects(seen):
			continue
		# scene map tetap instance, tidak disalin ke dalam scene ini
		var map: Node2D = load(str(index[id].scene)).instantiate()
		map.position = area.position
		world.add_child(map)
	var actors: Node2D = _copy(game.find_child("Entities", true, false))
	for cam in actors.find_children("*", "Camera2D", true, false):
		cam.free()
	world.add_child(actors)
	var interface := Control.new()
	interface.name = "Interface"
	interface.size = _view
	interface.z_index = INTERFACE_Z
	interface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(interface)
	interface.add_child(_copy(game.find_child("Overlay", true, false)))
	interface.add_child(_hud_copy(hud))
	interface.add_child(_copy(windows.hotbar))
	for id in SCREEN_WINDOWS:
		interface.add_child(_copy(pages[id]))
		windows.toggle(id)
	_save(root, "game_screen")


## Sel terdekat di luar ruangan: di bawah atap game menyembunyikan layer atap, potret tidak.
func _open_air(world: World, from: Vector2i) -> Vector2i:
	for radius in STAGE_SEARCH:
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var cell := from + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == radius and Grid.is_walkable(cell) and Occupancy.is_free(cell) 						and not _roofed(world, cell):
					return cell
	return from


func _roofed(world: World, cell: Vector2i) -> bool:
	for y in range(-ROOF_CLEARANCE, ROOF_CLEARANCE + 1):
		for x in range(-ROOF_CLEARANCE, ROOF_CLEARANCE + 1):
			for layer in [World.FADE_LAYER, World.ROOF_LAYER]:
				if world.call("_has_tile", layer, cell + Vector2i(x, y)):
					return true
	return false


## Minimap aslinya SubViewport ke dunia yang sedang jalan; di potret diganti gambarnya.
func _hud_copy(hud: MirageHud) -> Control:
	var live: SubViewport = hud.find_children("*", "SubViewport", true, false)[0]
	var container: Control = live.get_parent()
	var frame := container.get_parent()
	var picture := TextureRect.new()
	picture.name = "Minimap"
	picture.texture = ImageTexture.create_from_image(live.get_texture().get_image())
	picture.custom_minimum_size = container.custom_minimum_size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in container.get_children():
		if not child is Viewport:
			picture.add_child(child.duplicate(0))
	# gambar menggantikan viewport hanya selama HUD disalin
	frame.remove_child(container)
	frame.add_child(picture)
	var copy: Control = _copy(hud)
	frame.remove_child(picture)
	picture.free()
	frame.add_child(container)
	copy.set_anchors_preset(Control.PRESET_TOP_LEFT)
	copy.size = _view
	return copy


# --- galeri ---

## Semua scene berjajar dengan namanya, tiap satu instance scene aslinya.
func _bake_gallery() -> void:
	var root := Control.new()
	root.name = "UiGallery"
	root.theme = MirageSkin.theme()
	var at := Vector2.ZERO
	var row_height := 0.0
	for entry in _baked:
		var item_size: Vector2 = entry[1]
		if at.x > 0.0 and at.x + item_size.x > GALLERY_WIDTH:
			at = Vector2(0.0, at.y + row_height + GALLERY_GAP * 2.0)
			row_height = 0.0
		var caption := Label.new()
		caption.name = str(entry[0]).to_pascal_case() + "Caption"
		caption.text = str(entry[0]).capitalize()
		caption.add_theme_font_size_override("font_size", CAPTION_SIZE)
		caption.add_theme_color_override("font_color", MirageSkin.YELLOW)
		caption.position = at
		root.add_child(caption)
		var item: Control = load(OUT_DIR + str(entry[0]) + ".tscn").instantiate()
		item.position = at + Vector2(0.0, GALLERY_GAP)
		root.add_child(item)
		var caption_width := MirageSkin.font().get_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, CAPTION_SIZE).x
		at.x += maxf(item_size.x, caption_width) + GALLERY_GAP
		row_height = maxf(row_height, item_size.y + GALLERY_GAP)
	root.size = Vector2(GALLERY_WIDTH, at.y + row_height)
	_save(root, "ui_gallery", false)


# --- alat ---

func _settle() -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame


## Akar seukuran layar untuk potret satu layar penuh.
func _screen_root(file: String) -> Control:
	var root := Control.new()
	root.name = file.to_pascal_case()
	root.theme = MirageSkin.theme()
	root.size = _view
	root.clip_contents = true
	return root


## Salinan tanpa script, sinyal dan grup: tinggal node bawaan dengan propertinya.
func _copy(source: Node) -> Node:
	var copy := source.duplicate(0)
	_plain(copy)
	return copy


func _plain(node: Node) -> void:
	node.scene_file_path = ""
	node.unique_name_in_owner = false
	# node buatan kode bernama "@Label@12" (tersalin jadi "_Label_12"); pakai nama kelasnya
	if _auto_name.search(node.name) != null:
		node.name = node.get_class()
	for child in node.get_children():
		_plain(child)


## Window berdiri sendiri di pojok kiri atas scenenya, memakai theme Mirage.
func _at_origin(window: Control) -> Control:
	window.set_anchors_preset(Control.PRESET_TOP_LEFT)
	window.position = Vector2.ZERO
	window.show()
	window.theme = MirageSkin.theme()
	return window


func _save(root: Control, file: String, listed: bool = true) -> void:
	_own(root, root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, OUT_DIR + file + ".tscn")
	if err != OK:
		push_error("Gagal simpan %s (%d)" % [file, err])
	elif listed:
		_baked.append([file, root.size])
	print("%s: %s" % [file, root.size])
	root.free()


# anak scene yang di-instance (scene map, scene UI lain) tetap utuh sebagai instance
func _own(node: Node, root: Node) -> void:
	for child in node.get_children():
		child.owner = root
		if child.scene_file_path.is_empty():
			_own(child, root)
