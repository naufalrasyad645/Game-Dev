class_name JournalWindow
extends MenuPage
## Quest journal (design spec §11) as Mirage cards: quests ready to hand in first, then active ones with
## their progress, then finished ones. Quest text comes from shared/data/quests.json; progress from the
## server.

var _state: PlayerState


func _init(state: PlayerState) -> void:
	super("journal", "Quests", "J", "journal", 360.0)
	_state = state
	state.changed.connect(func(part: StringName) -> void:
		if part in [&"quests", &"sheet"]:
			refresh())


func refresh() -> void:
	clear_content()
	var shown := 0
	for wanted in [QuestDesk.COMPLETE, QuestDesk.ACTIVE, QuestDesk.TURNED_IN]:
		for entry: Dictionary in _state.quests:
			if entry.state == wanted:
				content.add_child(_card(entry, wanted))
				shown += 1
	if shown == 0:
		content.add_child(MenuPage.label("No quests yet. Look for ! above townsfolk.", MirageSkin.LIGHT_GRAY))


func _card(entry: Dictionary, state: String) -> PanelContainer:
	var quest := Db.quest(str(entry.id))
	var card := PanelContainer.new()
	if state == QuestDesk.COMPLETE:
		card.add_theme_stylebox_override("panel", MirageSkin.highlight(8.0))
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	card.add_child(text)
	var top := HBoxContainer.new()
	var title := MenuPage.label(str(quest.name), MirageSkin.YELLOW if state != QuestDesk.TURNED_IN else MirageSkin.GRAY)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var progress := "Done" if state == QuestDesk.TURNED_IN else "%d / %d" % [int(entry.progress), int(entry.goal)]
	top.add_child(MenuPage.label(progress, MirageSkin.GOLD))
	text.add_child(top)
	if state == QuestDesk.TURNED_IN:
		return card
	var giver := str(Db.npc(str(quest.turn_in)).get("name", ""))
	var body := MenuPage.label(str(quest.text) if state == QuestDesk.ACTIVE else "Return to %s." % giver)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(body)
	text.add_child(MenuPage.label(_reward_text(quest.get("rewards", {})), MirageSkin.ORANGE))
	return card


## Quests pay coin (wiki money), sometimes experience and an item.
static func _reward_text(rewards: Dictionary) -> String:
	var parts: Array[String] = []
	if int(rewards.get("money", 0)) > 0:
		parts.append(Rules.money_text(int(rewards.money)))
	if int(rewards.get("xp", 0)) > 0:
		parts.append("%d XP" % int(rewards.xp))
	if rewards.has("item"):
		parts.append(Items.display_name(Items.make(str(rewards.item))))
	return "Reward: " + (", ".join(parts) if not parts.is_empty() else "none")
