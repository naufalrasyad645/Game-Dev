class_name AdminDesk
extends RefCounted
## Command developer di chat, hanya untuk hero tim yang ditandai "admin" di members.json (Vijaypal).
## Dijalankan di authority seperti command chat lain; client hanya mengirim teks.

const SPAWN_MAX := 10
const MONEY_MAX := 100000000
const HELP := "/tp map_id | /tp x y   /goto name   /summon name   /heal   /level n   /give item_id [n]   /money n   /spawn mob_id [n]   /maps   /pos   /dbdemo"

var _sim


func _init(sim: Node) -> void:
	_sim = sim


func is_admin(e: SimEntity) -> bool:
	return e.is_player() and e.member >= 0 and e.member < Session.members.size() \
			and bool(Session.members[e.member].get("admin", false))


## true kalau command ini milik admin dan sudah ditangani.
func handle(e: SimEntity, command: String, rest: String) -> bool:
	if not is_admin(e):
		return false
	var args := rest.split(" ", false)
	match command:
		"/ahelp":
			_sim.system(e.id, HELP)
		"/tp":
			_teleport_command(e, args)
		"/goto":
			var target: SimEntity = _sim.social._find_player(rest)[0]
			if target == null:
				_sim.system(e.id, "No player named %s." % rest)
			else:
				_sim.teleport(e, Grid.find_free_cell(target.cell), e.facing)
		"/summon":
			var target: SimEntity = _sim.social._find_player(rest)[0]
			if target == null or target == e:
				_sim.system(e.id, "No player named %s." % rest)
			else:
				_sim.teleport(target, Grid.find_free_cell(e.cell), target.facing)
				_sim.system(target.id, "%s summoned you." % e.display_name)
		"/dbdemo":
			# langsung ke Data Realm untuk presentasi, materi dimulai dari awal
			_sim.data.on_leave(e)
			_sim.data.enter(e)
		"/heal":
			e.hp = e.max_hp()
			e.mp = e.max_mp()
			_sim.send_vitals(e)
			_sim.send_sheet(e)
		"/level":
			if args.is_empty() or not args[0].is_valid_int():
				_sim.system(e.id, "Usage: /level n")
			else:
				e.level = clampi(int(args[0]), 1, Constants.LEVEL_CAP)
				e.xp = 0
				e.rebuild_gear()
				e.hp = e.max_hp()
				e.mp = e.max_mp()
				_sim.send_vitals(e)
				_sim.spells.send_spells(e)
				_sim.send_sheet(e)
				_sim.save_player(e)
		"/give":
			_give(e, args)
		"/money":
			if args.is_empty() or not args[0].is_valid_int():
				_sim.system(e.id, "Usage: /money n")
			else:
				e.money = clampi(e.money + int(args[0]), 0, MONEY_MAX)
				_sim.send_sheet(e)
		"/spawn":
			_spawn(e, args)
		"/maps":
			_sim.system(e.id, "Maps: %s" % ", ".join(Grid.maps().map(func(m: Dictionary) -> String: return m.id)))
		"/pos":
			_sim.system(e.id, "%s (%d, %d)" % [Grid.map_id_at(e.cell), e.cell.x, e.cell.y])
		_:
			return false
	return true


# /tp map_id ke spawn map itu, /tp x y ke sel mana pun yang bisa diinjak
func _teleport_command(e: SimEntity, args: PackedStringArray) -> void:
	var cell := Occupancy.NO_CELL
	if args.size() == 1 and not Grid.map_by_id(args[0]).is_empty():
		cell = _landing(args[0])
	elif args.size() == 2 and args[0].is_valid_int() and args[1].is_valid_int():
		cell = Vector2i(int(args[0]), int(args[1]))
	if cell == Occupancy.NO_CELL or not Grid.in_bounds(cell):
		_sim.system(e.id, "Usage: /tp map_id or /tp x y (see /maps).")
		return
	var free := Grid.find_free_cell(cell)
	if free == Occupancy.NO_CELL:
		_sim.system(e.id, "Nowhere to stand near (%d, %d)." % [cell.x, cell.y])
		return
	_sim.teleport(e, free, e.facing)


# banyak map memakai spawn bawaan di Emberton; kalau spawn di luar map, cari sel kosong dari tengah map
func _landing(map_id: String) -> Vector2i:
	var bounds: Rect2i = Grid.map_by_id(map_id).bounds
	var spawn := Grid.spawn_of(map_id)
	if Grid.map_id_at(spawn) == map_id and Grid.is_walkable(spawn):
		return spawn
	var center := bounds.get_center()
	for radius in range(0, maxi(bounds.size.x, bounds.size.y) / 2 + 1):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var cell := center + Vector2i(x, y)
				if (absi(x) == radius or absi(y) == radius) and bounds.has_point(cell) and Grid.map_id_at(cell) == map_id \
						and Grid.is_walkable(cell) and Occupancy.is_free(cell):
					return cell
	return Occupancy.NO_CELL


func _give(e: SimEntity, args: PackedStringArray) -> void:
	if args.is_empty() or Db.item(args[0]).is_empty():
		_sim.system(e.id, "Usage: /give item_id [count]")
		return
	var count := int(args[1]) if args.size() > 1 and args[1].is_valid_int() else 1
	_sim.items.give(e, Items.make(args[0], maxi(count, 1)))


func _spawn(e: SimEntity, args: PackedStringArray) -> void:
	if args.is_empty() or Db.mob(args[0]).is_empty():
		_sim.system(e.id, "Usage: /spawn mob_id [count]")
		return
	var count := clampi(int(args[1]) if args.size() > 1 and args[1].is_valid_int() else 1, 1, SPAWN_MAX)
	for i in count:
		var cell := Grid.find_free_cell(e.cell + e.facing * 2)
		if cell != Occupancy.NO_CELL:
			_sim.brains.spawn(args[0], cell, -1)
