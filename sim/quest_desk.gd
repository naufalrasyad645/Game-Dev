class_name QuestDesk
extends RefCounted
## Quests (design spec §11): kill, collect, deliver, visit. Progress lives on the character, never the NPC.
## States: unavailable -> available -> active -> complete -> turned_in. Only active / complete / turned_in
## are stored; unavailable vs available is worked out from level and the chain prerequisite.

const UNAVAILABLE := "unavailable"
const AVAILABLE := "available"
const ACTIVE := "active"
const COMPLETE := "complete"
const TURNED_IN := "turned_in"

var _sim


func _init(sim: Node) -> void:
	_sim = sim


func load_from(e: SimEntity, save: Dictionary) -> void:
	e.quest_log.clear()
	var saved: Dictionary = save.get("quests", {})
	for quest_id: String in saved:
		var entry: Variant = saved[quest_id]
		if not Db.quest(quest_id).is_empty() and entry is Dictionary and str(entry.get("state", "")) in [ACTIVE, COMPLETE, TURNED_IN]:
			e.quest_log[quest_id] = {"state": str(entry.state), "progress": maxi(int(entry.get("progress", 0)), 0)}
			if entry.has("rows"):
				e.quest_log[quest_id].rows = maxi(int(entry.rows), 0)


func save_into(e: SimEntity) -> Dictionary:
	return {"quests": e.quest_log.duplicate(true)}


func state(e: SimEntity, quest_id: String) -> String:
	if e.quest_log.has(quest_id):
		return str(e.quest_log[quest_id].state)
	var quest := Db.quest(quest_id)
	var prereq := str(quest.get("prereq", ""))
	if e.level >= int(quest.get("level", 1)) and (prereq.is_empty() or state(e, prereq) == TURNED_IN):
		return AVAILABLE
	return UNAVAILABLE


func goal(quest: Dictionary) -> int:
	if quest.get("type", "") == "lesson":
		return Db.lesson(str(quest.lesson)).get("steps", []).size()
	return int(quest.get("count", 1))


func progress(e: SimEntity, quest_id: String) -> int:
	var quest := Db.quest(quest_id)
	match str(quest.type):
		"collect":
			return mini(e.inventory.count(str(quest.item)), goal(quest))
		"deliver":
			return 1 if state(e, quest_id) in [COMPLETE, TURNED_IN] else 0
	return int(e.quest_log.get(quest_id, {}).get("progress", 0))


## The journal: every quest the character has touched, with counters (§11).
func send_journal(e: SimEntity) -> void:
	var entries: Array = []
	for quest_id: String in e.quest_log:
		entries.append({"id": quest_id, "state": state(e, quest_id), "progress": progress(e, quest_id), "goal": goal(Db.quest(quest_id))})
	_sim.emit_event(&"quests", [entries], Sim.Scope.OWNER, e.id)


# --- dialogue nodes for quest givers ---

## Quest pages an NPC shows this character: turn-ins first, then deliveries, offers, then reminders.
func nodes_for(e: SimEntity, npc_id: String) -> Array[Dictionary]:
	var turn_ins: Array[Dictionary] = []
	var offers: Array[Dictionary] = []
	var reminders: Array[Dictionary] = []
	for quest_id: String in Db.quests():
		var quest := Db.quest(quest_id)
		var current := state(e, quest_id)
		if quest.turn_in == npc_id and current == COMPLETE:
			turn_ins.append({"pages": ["%s — done! You have my thanks." % quest.name], "choices": [
				{"text": "Turn in %s" % quest.name, "do": "turnin:" + quest_id}]})
		elif quest.type == "deliver" and quest.turn_in == npc_id and current == ACTIVE and e.inventory.count(str(quest.item)) > 0:
			turn_ins.append({"pages": ["Is that %s for me?" % Items.template(str(quest.item)).get("name", "")], "choices": [
				{"text": "Hand it over", "do": "deliver:" + quest_id}]})
		elif quest.giver == npc_id and current == AVAILABLE:
			offers.append({"pages": [str(quest.text)], "choices": [
				{"text": "Accept: %s" % quest.name, "do": "accept:" + quest_id}, {"text": "Not now"}]})
		elif quest.giver == npc_id and current == ACTIVE:
			reminders.append({"pages": ["%s (%d/%d)\n%s" % [quest.name, progress(e, quest_id), goal(quest), quest.text]]})
	return turn_ins + offers + reminders


# --- transitions ---

func accept(e: SimEntity, quest_id: String, npc_id: String) -> void:
	var quest := Db.quest(quest_id)
	if quest.is_empty() or quest.giver != npc_id or state(e, quest_id) != AVAILABLE:
		return
	e.quest_log[quest_id] = {"state": ACTIVE, "progress": 0}
	_sim.system(e.id, "Quest accepted: %s" % quest.name)
	if quest.type == "deliver":
		_sim.items.give(e, Items.make(str(quest.item)))
	_check_complete(e, quest_id)
	on_enter(e)
	send_journal(e)


func turn_in(e: SimEntity, quest_id: String, npc_id: String) -> void:
	var quest := Db.quest(quest_id)
	if quest.is_empty() or quest.turn_in != npc_id:
		return
	_check_complete(e, quest_id)
	if state(e, quest_id) != COMPLETE:
		return
	if quest.type == "collect" and quest.get("consume", false):
		if not e.inventory.remove(str(quest.item), goal(quest)):
			return
		_sim.items.inventory_changed(e)
	var rewards: Dictionary = quest.get("rewards", {})
	var money := int(rewards.get("money", 0))
	if quest.type == "lesson":
		money += _sim.lessons.turn_in_bonus(e, quest_id, money)
	e.quest_log[quest_id] = {"state": TURNED_IN, "progress": goal(quest)}
	e.money += money
	_sim.system(e.id, "Quest complete: %s (+%s)" % [quest.name, Rules.money_text(money)])
	_sim.emit_event(&"quest_done", [quest_id], Sim.Scope.OWNER, e.id)
	if rewards.has("item"):
		_sim.items.give(e, Items.make(str(rewards.item)))
	_sim.grant_xp(e, Rules.quest_xp(int(quest.get("level", 1))))
	# §13: quest completion writes the quest state.
	_sim.save_player(e)
	send_journal(e)
	_sim.send_sheet(e)


## Deliver: handing the item to the target NPC completes and turns in the quest at once.
func deliver(e: SimEntity, quest_id: String, npc_id: String) -> void:
	var quest := Db.quest(quest_id)
	if quest.get("type", "") != "deliver" or quest.turn_in != npc_id or state(e, quest_id) != ACTIVE:
		return
	if not e.inventory.remove(str(quest.item), 1):
		return
	_sim.items.inventory_changed(e)
	e.quest_log[quest_id].state = COMPLETE
	turn_in(e, quest_id, npc_id)


# --- progress hooks ---

func on_kill(e: SimEntity, mob_id: String) -> void:
	for quest_id: String in e.quest_log:
		var quest := Db.quest(quest_id)
		if quest.type != "kill" or quest.mob != mob_id or state(e, quest_id) != ACTIVE:
			continue
		var entry: Dictionary = e.quest_log[quest_id]
		entry.progress = mini(int(entry.progress) + 1, goal(quest))
		_sim.system(e.id, "%s: %d/%d" % [quest.name, int(entry.progress), goal(quest)])
		_check_complete(e, quest_id)
		send_journal(e)


func on_inventory(e: SimEntity) -> void:
	var changed := false
	for quest_id: String in e.quest_log:
		if Db.quest(quest_id).type == "collect" and state(e, quest_id) in [ACTIVE, COMPLETE]:
			var before := state(e, quest_id)
			e.quest_log[quest_id].state = ACTIVE
			_check_complete(e, quest_id)
			changed = changed or before != state(e, quest_id)
	if changed:
		send_journal(e)


## Visit quests complete when the player stands on the named map (or tile).
func on_enter(e: SimEntity) -> void:
	for quest_id: String in e.quest_log:
		var quest := Db.quest(quest_id)
		if quest.type != "visit" or state(e, quest_id) != ACTIVE:
			continue
		var on_map: bool = quest.has("map") and Grid.map_id_at(e.cell) == quest.map
		var on_tile: bool = quest.has("cell") and Db.cell(quest.cell) == e.cell
		if on_map or on_tile:
			e.quest_log[quest_id].progress = 1
			_check_complete(e, quest_id)
			send_journal(e)


## Lesson: LessonDesk sudah menaikkan progress, tinggal cek selesai dan kirim journal.
func on_lesson(e: SimEntity, quest_id: String) -> void:
	_check_complete(e, quest_id)
	send_journal(e)


func _check_complete(e: SimEntity, quest_id: String) -> void:
	if state(e, quest_id) != ACTIVE:
		return
	var quest := Db.quest(quest_id)
	if quest.type == "deliver":
		return
	if progress(e, quest_id) >= goal(quest):
		e.quest_log[quest_id].state = COMPLETE
		_sim.system(e.id, "%s is ready to turn in." % quest.name)
