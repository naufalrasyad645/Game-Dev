class_name LessonDesk
extends RefCounted
## Materi basis data (shared/data/lessons.json) sebagai quest bertipe "lesson". Tiap langkah dijawab lewat
## dialog NPC; pilihan dikirim sebagai indeks dan dinilai di sini, client tidak pernah tahu jawabannya.

## 3 bintang kalau baris yang dibaca sama dengan optimal, 2 bintang kalau lebihnya tidak sampai segini.
const TWO_STAR_SLACK := 40

var _sim


func _init(sim: Node) -> void:
	_sim = sim


## Dialog langkah aktif yang dijawab di NPC ini, atau {} kalau tidak ada.
func node_for(e: SimEntity, npc_id: String) -> Dictionary:
	for quest_id: String in e.quest_log:
		var step := _current_step(e, quest_id)
		if step.is_empty() or str(step.at) != npc_id:
			continue
		var quest := Db.quest(quest_id)
		var pages: Array = []
		for page: String in step.pages:
			pages.append(fill(page))
		pages[0] = "%s (%d/%d)\n%s" % [quest.name, _sim.quests.progress(e, quest_id) + 1, _sim.quests.goal(quest), pages[0]]
		var choices: Array = []
		for choice: Dictionary in step.choices:
			choices.append({"text": fill(str(choice.text)), "do": "lesson:" + quest_id})
		return {"pages": pages, "choices": choices}
	return {}


## Menilai jawaban, lalu mengembalikan dialog berikutnya: penjelasan plus langkah atau turn-in selanjutnya.
func answer(e: SimEntity, npc_id: String, quest_id: String, index: int) -> Dictionary:
	var step := _current_step(e, quest_id)
	if step.is_empty() or str(step.at) != npc_id or index < 0 or index >= step.choices.size():
		return {}
	var choice: Dictionary = step.choices[index]
	var entry: Dictionary = e.quest_log[quest_id]
	var rows := rows_of(choice)
	entry.rows = int(entry.get("rows", 0)) + rows
	var ok := bool(choice.get("ok", false))
	var verdict := "Benar!" if ok else "Kurang tepat (+%d baris dibaca)." % rows
	if ok:
		entry.progress = int(entry.progress) + 1
		_sim.quests.on_lesson(e, quest_id)
	var feedback := "%s %s" % [verdict, fill(str(choice.get("why", "")))]
	var next := node_for(e, npc_id)
	if next.is_empty():
		var quest_nodes: Array[Dictionary] = _sim.quests.nodes_for(e, npc_id)
		next = quest_nodes[0].duplicate() if not quest_nodes.is_empty() else {"choices": [{"text": "Tutup"}]}
	next.pages = [feedback] + next.get("pages", [])
	return next


## Bintang 1-3 dari total baris yang dibaca dibanding jalur optimal.
func stars(e: SimEntity, quest_id: String) -> int:
	var rows := int(e.quest_log.get(quest_id, {}).get("rows", 0))
	var best := par(str(Db.quest(quest_id).get("lesson", "")))
	if rows <= best:
		return 3
	return 2 if rows <= best + TWO_STAR_SLACK else 1


## Baris paling sedikit kalau tiap langkah langsung dijawab benar.
func par(lesson_id: String) -> int:
	var total := 0
	for step: Dictionary in Db.lesson(lesson_id).get("steps", []):
		var best := -1
		for choice: Dictionary in step.choices:
			if bool(choice.get("ok", false)) and (best < 0 or rows_of(choice) < best):
				best = rows_of(choice)
		total += maxi(best, 0)
	return total


## Bonus uang saat turn-in: 3 bintang +100%, 2 bintang +50%.
func turn_in_bonus(e: SimEntity, quest_id: String, money: int) -> int:
	var score := stars(e, quest_id)
	var rows := int(e.quest_log.get(quest_id, {}).get("rows", 0))
	_sim.system(e.id, "Skor %s: %d/3 bintang, %d baris dibaca (optimal %d)." % [
		Db.quest(quest_id).name, score, rows, par(str(Db.quest(quest_id).lesson))])
	return money * (score - 1) / 2


## Map yang dikunci materi (maps.json "gate") baru terbuka setelah quest-nya di-turn-in.
func gate_open(e: SimEntity, map_id: String) -> bool:
	var gate: Dictionary = Grid.map_by_id(map_id).get("gate", {})
	if gate.is_empty() or _sim.quests.state(e, str(gate.quest)) == QuestDesk.TURNED_IN:
		return true
	_sim.system(e.id, str(gate.get("text", "Jalan ini masih terkunci.")))
	return false


func rows_of(choice: Dictionary) -> int:
	return int(fill(str(choice.get("rows", 0))))


## Angka di teks materi diambil dari data asli: {n} baris tabel items.
static func fill(text: String) -> String:
	var n := Db.items().size()
	return text.replace("{n}", str(n)).replace("{half_n}", str(n / 2)).replace("{log_n}", str(ceili(log(n) / log(2.0))))


func _current_step(e: SimEntity, quest_id: String) -> Dictionary:
	var quest := Db.quest(quest_id)
	if quest.get("type", "") != "lesson" or _sim.quests.state(e, quest_id) != QuestDesk.ACTIVE:
		return {}
	var steps: Array = Db.lesson(str(quest.lesson)).get("steps", [])
	var at := int(e.quest_log[quest_id].progress)
	return steps[at] if at < steps.size() else {}
