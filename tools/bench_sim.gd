extends Node
## Simulation benchmark: world fill, memory and tick cost with one player in a hunting ground.
## Run: godot --headless --path . res://tools/bench_sim.tscn

const TICKS := 1200
const PLAYER := 1


func _ready() -> void:
	var before := OS.get_static_memory_usage()
	Sim.start(4242)
	Occupancy.clear()
	var started := Time.get_ticks_usec()
	Sim.advance()
	var fill_ms := (Time.get_ticks_usec() - started) / 1000.0
	var mobs := 0
	for e: SimEntity in Sim.entities.values():
		if e.is_mob():
			mobs += 1
	print("world: %d entities (%d monsters), filled in %.1f ms, %.1f MB" % [
		Sim.entities.size(), mobs, fill_ms, (OS.get_static_memory_usage() - before) / 1048576.0])
	_run("empty world", TICKS)
	var spawns: Array = Grid.map_by_id("carlislian_fields").get("npc_spawns", [])
	var anchor := Db.cell(spawns[spawns.size() / 2].anchor)
	var hero := Sim.join_player(PLAYER, Members.hero(0), anchor)
	# A saved hero joins where it logged out; the benchmark wants it among the monsters.
	Sim.teleport(hero, Grid.find_free_cell(anchor + Vector2i(3, 0)), Vector2i.DOWN)
	hero.hp = 1000000
	hero.derived.max_hp = 1000000
	_run("one player hunted in Carlislian Fields", TICKS)
	var chasing := 0
	for e: SimEntity in Sim.entities.values():
		if e.is_mob() and e.brain == SimEntity.Brain.CHASE:
			chasing += 1
	print("%d monsters chasing, %d damage taken, %d buckets awake" % [chasing, 1000000 - hero.hp, Sim.brains._awake.size()])
	Sim.stop()
	get_tree().quit()


func _run(label: String, ticks: int) -> void:
	var worst := 0
	var started := Time.get_ticks_usec()
	for i in ticks:
		var t := Time.get_ticks_usec()
		Sim.advance()
		worst = maxi(worst, Time.get_ticks_usec() - t)
	var total := Time.get_ticks_usec() - started
	print("%s: %.3f ms/tick average, %.2f ms worst (budget %.0f ms)" % [
		label, total / 1000.0 / ticks, worst / 1000.0, Constants.TICK * 1000.0])
