class_name PartyWindow
extends MenuPage
## Mirage's Party pane. Outside a party: what a party gives, "Start a party!" and the Invites list with
## Join / Decline per party. Inside ("My Party"): the experience bonus, the members with the leader
## first (the leader may promote or kick each), Leave and, for the leader, "Invite...", then the Invited
## Heroes with Revoke. The wording is the client's (i18n bundle "# Party").

## "Invite..." needs a name typed: the game scene opens the chat line holding this text.
signal chat_wanted(text: String)

const WIDTH := 380.0
const BADGE := 18
const NOT_IN_PARTY := "You are not in a party, boo :(  Join a party with other players to share experience and always get a loot roll on party kills. Parties are also granted an experience bonus for each member that hits a monster, so it is always better to hunt with friends :)"
const MY_PARTY := "Experience is shared equally with other party members and everyone gets a loot roll. You will also gain %d%% bonus experience for each additional party member that was involved, up to a maximum of %d%%."
const NO_INVITES := "When another player invites you to join their party it will appear here."
const NO_INVITED := "Players that have been invited but have not joined will appear here."

var _state: PlayerState
var _invites: VBoxContainer
var _invited: VBoxContainer
## True between "Leave" and the answer to "Are you sure you wish to leave the party?".
var _leaving := false


func _init(state: PlayerState) -> void:
	super("party", "Party", "P", "party", WIDTH)
	_state = state
	_invites = add_section("Invites")
	_invited = add_section("Invited Heroes")
	state.changed.connect(func(part: StringName) -> void:
		if part in [&"party", &"party_invites"]:
			_leaving = false
			refresh())


func refresh() -> void:
	clear_content()
	for box in [_invites, _invited]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	var in_party := _state.in_party()
	set_title("My Party" if in_party else "Party")
	set_section_visible(_invites, not in_party)
	set_section_visible(_invited, in_party)
	if in_party:
		_fill_party()
	else:
		_fill_invites()
	if visible:
		reset_size.call_deferred()


func _fill_invites() -> void:
	content.add_child(_text(NOT_IN_PARTY))
	content.add_child(MenuPage.centred(MenuPage.button("Start a party!", func() -> void: Net.send_action(&"party_start"))))
	if _state.party_invites.is_empty():
		_invites.add_child(_text(NO_INVITES, MirageSkin.LIGHT_GRAY))
	for invite: Dictionary in _state.party_invites:
		var party_id := int(invite.party)
		var row := _row("party_inviter", str(invite.name), str(invite.class))
		row.add_child(MenuPage.label("%d/%d" % [int(invite.size), Constants.PARTY_MAX], MirageSkin.LIGHT_GRAY))
		row.add_child(_button("Join", MirageSkin.GREEN, func() -> void: Net.send_action(&"party_join", [party_id])))
		row.add_child(_button("Decline", MirageSkin.WHITE, func() -> void: Net.send_action(&"party_decline", [party_id])))
		_invites.add_child(row)


func _fill_party() -> void:
	var party := _state.party
	var leader := int(party.leader)
	var leading := _state.is_party_leader()
	content.add_child(_text(MY_PARTY % [roundi(Constants.PARTY_XP_BONUS * 100.0), roundi(Constants.PARTY_XP_BONUS_MAX * 100.0)]))
	var bonus := HBoxContainer.new()
	bonus.add_theme_constant_override("separation", 10)
	bonus.add_child(MenuPage.label("Experience Bonus:", MirageSkin.SKY))
	bonus.add_child(MenuPage.label("%d%%" % int(party.get("bonus", 0)), MirageSkin.GOLD))
	content.add_child(bonus)
	var members: Array = (party.members as Array).duplicate()
	members.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.id) == leader and int(b.id) != leader)
	for member: Dictionary in members:
		var id := int(member.id)
		var row := _row("party_leader" if id == leader else "party_member", str(member.name), str(member.class))
		if leading and id != leader:
			row.add_child(_button("Promote", MirageSkin.GOLD, func() -> void: Net.send_action(&"party_promote", [id])))
			row.add_child(_button("Kick", MirageSkin.RED, func() -> void: Net.send_action(&"party_kick", [id])))
		content.add_child(row)
	content.add_child(_footer(leading and members.size() < Constants.PARTY_MAX))
	if (party.invited as Array).is_empty():
		_invited.add_child(_text(NO_INVITED, MirageSkin.LIGHT_GRAY))
	for hero: Dictionary in party.invited:
		var id := int(hero.id)
		var row := _row("party_invitee", str(hero.name), str(hero.class))
		if leading:
			row.add_child(_button("Revoke", MirageSkin.WHITE, func() -> void: Net.send_action(&"party_revoke", [id])))
		_invited.add_child(row)


## Leave and Invite... on the right; Leave first asks the client's question.
func _footer(can_invite: bool) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 10)
	if _leaving:
		var question := _text("Are you sure you wish to leave the party?", MirageSkin.YELLOW)
		question.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(question)
		row.add_child(_button("Yes", MirageSkin.RED, func() -> void: Net.send_action(&"party_leave")))
		row.add_child(_button("No", MirageSkin.WHITE, _ask_leave.bind(false)))
		return row
	row.add_child(_button("Leave", MirageSkin.WHITE, _ask_leave.bind(true)))
	if can_invite:
		row.add_child(_button("Invite...", MirageSkin.GREEN, func() -> void: chat_wanted.emit("/invite ")))
	return row


func _ask_leave(asking: bool) -> void:
	_leaving = asking
	refresh()


## One hero line: the party emote that fits, the name in its vocation's colour, then room for buttons.
func _row(emote: String, hero_name: String, vocation: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var badge := MirageSkin.icon(MirageSkin.trimmed("emote-%d" % Sim.EMOTES[emote]), BADGE)
	badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(badge)
	var label := MenuPage.label(hero_name, Overlay.CLASS_COLORS.get(vocation, MirageSkin.YELLOW))
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	row.add_child(label)
	return row


static func _button(text: String, color: Color, action: Callable) -> Button:
	var b := MenuPage.button(text, action)
	b.add_theme_color_override("font_color", color)
	return b


static func _text(text: String, color: Color = MirageSkin.WHITE) -> Label:
	var l := MenuPage.label(text, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH - 40.0
	return l
