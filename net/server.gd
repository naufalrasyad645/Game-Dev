extends Node
## Server dedicated untuk VM: Sim + Net saja, tanpa hero sendiri, jadi ketiga anggota tim bisa dimainkan.
## Run: godot --headless --path . -- --server

func _ready() -> void:
	Session.dedicated = true
	var world: Variant = JSON.parse_string(FileAccess.get_file_as_string(Grid.WORLD_PATH))
	var markers: Dictionary = world.get("markers", {}) if world is Dictionary else {}
	Net.spawn_cell = Db.cell(markers.get("Spawn"))
	Net.member_cells.clear()
	for data in Session.members:
		Net.member_cells.append(Db.cell(markers.get(str(data.get("spawn", "")))))
	Occupancy.clear()
	# host dulu, baru Sim: NPC yang muncul saat start harus masuk bucket interest Net
	var err := Net.host()
	if err != OK:
		push_error("Could not host on UDP %d: %s" % [Constants.PORT, error_string(err)])
		get_tree().quit(1)
		return
	Sim.start()
	Net.enter_world()
	print("Mirage server on UDP %d, DTLS %s" % [Constants.PORT, "on" if FileAccess.file_exists(Net.KEY_PATH) else "OFF"])
