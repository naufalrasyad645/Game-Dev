class_name PlayerState
extends RefCounted
## What the local player knows about their own character, filled only from server events.
## Windows and HUD read from here and listen to `changed(part)`; nothing here is authoritative.

signal changed(part: StringName)

var sheet: Dictionary = {}
var inventory: Array = []
var equipment: Dictionary = {}
var bank: Array = []
var skills: Array = []
var hotbar: Array = []
## skill id -> {left_ticks, total_ticks, at_ms}; counted down locally between server updates.
var cooldowns: Dictionary = {}
var statuses: Array = []
var quests: Array = []
var party: Dictionary = {}
var trade: Dictionary = {}
var guild: Dictionary = {}
## Which NPC service window is open: "", "shop", "bank".
var service := ""
var service_npc := 0
var shop: Dictionary = {}


func level() -> int:
	return int(sheet.get("level", 1))


func class_id() -> String:
	return str(sheet.get("class", ""))


## Copper; Rules.money_text shows it as gold, silver and copper (wiki).
func money() -> int:
	return int(sheet.get("money", 0))


## How many of an item the backpack holds, for hotbar counts.
func item_count(item_id: String) -> int:
	var total := 0
	for slot: Variant in inventory:
		if slot is Dictionary and slot.id == item_id:
			total += int(slot.get("count", 1))
	return total


func set_part(part: StringName, value: Variant) -> void:
	match part:
		&"sheet":
			sheet = value
		&"inventory":
			inventory = value
		&"equipment":
			equipment = value
		&"bank":
			bank = value
		&"statuses":
			statuses = value
		&"quests":
			quests = value
		&"party":
			party = value
		&"trade":
			trade = value
		&"guild":
			guild = value
	changed.emit(part)


func set_skills(learned: Array, bar: Array, cooldown_left: Dictionary) -> void:
	skills = learned
	hotbar = bar
	var now := Time.get_ticks_msec()
	for skill_id: String in cooldown_left:
		var total := int(Db.skill(skill_id).get("cooldown_ticks", cooldown_left[skill_id]))
		cooldowns[skill_id] = {"left": int(cooldown_left[skill_id]), "total": total, "at_ms": now}
	changed.emit(&"skills")


## Fraction of a skill's cooldown still to run (0 = ready).
func cooldown_fraction(skill_id: String) -> float:
	var cd: Dictionary = cooldowns.get(skill_id, {})
	if cd.is_empty():
		return 0.0
	var left := float(cd.left) * Constants.TICK - (Time.get_ticks_msec() - int(cd.at_ms)) / 1000.0
	if left <= 0.0:
		cooldowns.erase(skill_id)
		return 0.0
	return left / maxf(float(cd.total) * Constants.TICK, Constants.TICK)


## Client-side copy of QuestDesk.state for markers and the journal: same rules, local data.
func quest_state(quest_id: String) -> String:
	for entry: Dictionary in quests:
		if entry.id == quest_id:
			return str(entry.state)
	var quest := Db.quest(quest_id)
	var prereq := str(quest.get("prereq", ""))
	if level() >= int(quest.get("level", 1)) and (prereq.is_empty() or quest_state(prereq) == QuestDesk.TURNED_IN):
		return QuestDesk.AVAILABLE
	return QuestDesk.UNAVAILABLE


## "!" when the NPC has a quest to offer, "?" when one is ready to hand in there, else "".
func quest_marker(npc_id: String) -> String:
	var marker := ""
	for quest_id: String in Db.quests():
		var quest := Db.quest(quest_id)
		var current := quest_state(quest_id)
		if quest.turn_in == npc_id and (current == QuestDesk.COMPLETE or (quest.type == "deliver" and current == QuestDesk.ACTIVE)):
			return "?"
		if quest.giver == npc_id and current == QuestDesk.AVAILABLE:
			marker = "!"
	return marker
