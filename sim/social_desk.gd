class_name SocialDesk
extends RefCounted
## Chat channels, parties, trades and guilds (design spec §12, §8 trade).
## Chat: local (20 tiles, with a bubble), /g global, /p party, /w name whisper, /gc guild, system.
## Party (Mirage client Party pane): max 6, the leader invites, revokes, kicks and promotes; the invited
## join from their Invites list. Experience is split equally within 20 tiles, +5% for every other member who
## hit the monster (max 25%), and every member rolls loot. Party members cannot hurt each other.
## Trade: two-party window (max 10 items a side), both confirm, atomic swap, cancelled after 10 s idle.
## Guild: name, 4-character tag, ranks member / officer / leader, guild chat; saved by the server.
## Friends and Ignore (Mirage Friends pane, Character Details "Add Friend" / "Ignore"): hero names saved with
## the character. Friends show who is online; nothing an ignored hero says or offers reaches you.

const GUILD_PATH := "user://guilds.json"
const INVITE_S := 30.0
const RANKS: Array[String] = ["member", "officer", "leader"]
const MEMBER := 0
const OFFICER := 1
const LEADER := 2
const GUILD_NAME_LEN := Vector2i(3, 16)

var _sim
## party id -> {leader, members: Array[int], invited: Array[int]}
var _parties: Dictionary[int, Dictionary] = {}
var _next_party := 1
## invitee player id -> {kind: guild | trade, from, until}
var _invites: Dictionary[int, Dictionary] = {}
## trade id -> {a, b, offers: {id: {items: {index: the slot as offered}, money}}, ok: {id: bool}, touched}
var _trades: Dictionary[int, Dictionary] = {}
var _trade_of: Dictionary[int, int] = {}
var _next_trade := 1
## guild name -> {tag, members: {member_id: rank}}
var _guilds: Dictionary = {}


func _init(sim: Node) -> void:
	_sim = sim
	if FileAccess.file_exists(GUILD_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GUILD_PATH))
		if parsed is Dictionary:
			_guilds = parsed


func update() -> void:
	for invitee: int in _invites.keys():
		if _sim.tick >= int(_invites[invitee].until):
			_invites.erase(invitee)
	for trade_id: int in _trades.keys():
		var t: Dictionary = _trades[trade_id]
		var a: SimEntity = _sim.entities.get(t.a)
		var b: SimEntity = _sim.entities.get(t.b)
		if a == null or b == null or not _in_trade_range(a, b):
			_close_trade(trade_id, "Trade cancelled: too far apart.")
		elif _sim.tick - int(t.touched) > Constants.ticks(Constants.TRADE_TIMEOUT_S):
			_close_trade(trade_id, "Trade timed out.")


func on_join(e: SimEntity) -> void:
	for guild_name: String in _guilds:
		if (_guilds[guild_name].members as Dictionary).has(e.member_id):
			e.guild = guild_name
	send_guild(e)
	send_lists(e)
	_tell_friends_of(e)


func on_leave(e: SimEntity) -> void:
	_tell_friends_of(e, e)
	_invites.erase(e.id)
	if _trade_of.has(e.id):
		_close_trade(_trade_of[e.id], "Trade cancelled: %s left." % e.display_name)
	if e.party != 0:
		leave_party(e)
	for party_id in party_invites_of(e):
		_parties[party_id].invited.erase(e.id)
		send_party(party_id)


func is_party_leader(e: SimEntity) -> bool:
	return e.party != 0 and _parties.has(e.party) and int(_parties[e.party].leader) == e.id


func tag_of(e: SimEntity) -> String:
	return str(_guilds.get(e.guild, {}).get("tag", ""))


# --- chat ---

func chat(e: SimEntity, text: String) -> void:
	var clean := text.strip_edges().left(Constants.CHAT_MAX_CHARS)
	if clean.is_empty():
		return
	if not clean.begins_with("/"):
		_send_chat(e, "local", clean, _sim.players_near(e.cell, Constants.LOCAL_CHAT_TILES))
		return
	var parts := clean.split(" ", false, 1)
	var command := parts[0].to_lower()
	var rest := parts[1].strip_edges() if parts.size() > 1 else ""
	if _sim.admin.handle(e, command, rest):
		return
	match command:
		"/g":
			if not rest.is_empty():
				_send_chat(e, "global", rest, _sim.players_on_map(""))
		"/p":
			if e.party == 0:
				_sim.system(e.id, "You are not in a party.")
			elif not rest.is_empty():
				_send_chat(e, "party", rest, _parties[e.party].members.duplicate())
		"/gc":
			if e.guild.is_empty():
				_sim.system(e.id, "You are not in a guild.")
			elif not rest.is_empty():
				_send_chat(e, "guild", rest, _online_guild_ids(e.guild))
		"/w":
			_whisper(e, rest)
		"/party":
			start_party(e)
		"/invite":
			invite_party_named(e, rest)
		"/kick":
			_with_player(e, rest, kick)
		"/promote":
			_with_player(e, rest, func(me: SimEntity, other: SimEntity) -> void: promote(me, other.id))
		"/leave":
			leave_party(e)
		"/trade":
			_with_player(e, rest, request_trade)
		"/accept":
			accept(e)
		"/decline":
			if _invites.erase(e.id):
				_sim.system(e.id, "Invitation declined.")
			elif not party_invites_of(e).is_empty():
				decline_party(e, party_invites_of(e)[-1])
		"/guild":
			_guild_command(e, rest)
		"/who":
			var names: Array = []
			for other: SimEntity in _sim.players:
				names.append("%s (Lv %d)" % [other.display_name, other.level])
			_sim.system(e.id, "Online: %s" % ", ".join(names))
		"/help":
			_sim.system(e.id, "/g /p /w name /gc  /party /invite name /accept /decline /leave /kick name /promote name  /trade name  /guild create Name TAG|invite|leave|promote|demote|info  /friend /unfriend /ignore /unignore name")
		"/friend":
			add_friend(e, rest)
		"/unfriend":
			remove_friend(e, rest)
		"/ignore":
			add_ignored(e, rest)
		"/unignore":
			remove_ignored(e, rest)
		_:
			_sim.system(e.id, "Unknown command %s. Try /help." % command)


func _send_chat(e: SimEntity, channel: String, text: String, recipients: Array) -> void:
	var listening := recipients.filter(func(id: int) -> bool: return not ignores(_sim.entities.get(id), e))
	_sim.emit_event(&"chat", [e.id, channel, e.display_name, text], Sim.Scope.LIST, e.id, listening)


func _whisper(e: SimEntity, rest: String) -> void:
	var found := _find_player(rest)
	var target: SimEntity = found[0]
	var message: String = found[1]
	if target == null or message.is_empty():
		_sim.system(e.id, "Usage: /w name message")
		return
	# Ignored: the whisper is dropped without telling the sender.
	if not ignores(target, e):
		_sim.emit_event(&"chat", [e.id, "whisper", "From %s" % e.display_name, message], Sim.Scope.OWNER, target.id)
	_sim.emit_event(&"chat", [e.id, "whisper", "To %s" % target.display_name, message], Sim.Scope.OWNER, e.id)


## Names have spaces, so a player matches by their full name or by its first word, case-insensitive.
## Returns [player or null, the text after the name].
func _find_player(text: String) -> Array:
	var lower := text.to_lower()
	var best: SimEntity = null
	var best_length := 0
	for other: SimEntity in _sim.players:
		for candidate: String in [other.display_name.to_lower(), other.display_name.to_lower().get_slice(" ", 0)]:
			if lower.begins_with(candidate) and candidate.length() > best_length \
					and (lower.length() == candidate.length() or lower[candidate.length()] == " "):
				best = other
				best_length = candidate.length()
	return [best, text.substr(best_length).strip_edges() if best != null else ""]


func _with_player(e: SimEntity, text: String, action: Callable) -> void:
	var target: SimEntity = _find_player(text)[0]
	if target == null:
		_sim.system(e.id, "No player called '%s' is online." % text)
	elif target == e:
		_sim.system(e.id, "That's you.")
	else:
		action.call(e, target)


func _invite(e: SimEntity, target: SimEntity, kind: String, what: String) -> void:
	if _refuses(target, e):
		return
	_invites[target.id] = {"kind": kind, "from": e.id, "until": _sim.tick + Constants.ticks(INVITE_S)}
	_sim.emit_event(&"invite", [kind, e.display_name], Sim.Scope.OWNER, target.id)
	_sim.system(target.id, "%s invites you to %s. Type /accept or /decline." % [e.display_name, what])
	_sim.system(e.id, "Invitation sent to %s." % target.display_name)


## /accept: the pending trade or guild invitation, else the newest party invitation.
func accept(e: SimEntity) -> void:
	var invite: Dictionary = _invites.get(e.id, {})
	_invites.erase(e.id)
	if invite.is_empty() and not party_invites_of(e).is_empty():
		join_party(e, party_invites_of(e)[-1])
		return
	var from: SimEntity = _sim.entities.get(int(invite.get("from", 0)))
	if invite.is_empty() or from == null:
		_sim.system(e.id, "You have no pending invitation.")
		return
	match str(invite.kind):
		"guild":
			_join_guild(e, from)
		"trade":
			_open_trade(from, e)


# --- friends and ignore ---

func load_from(e: SimEntity, save: Dictionary) -> void:
	e.friends = _names(save.get("friends", []), Constants.FRIENDS_MAX)
	e.ignored = _names(save.get("ignored", []), Constants.IGNORED_MAX)


func save_into(e: SimEntity) -> Dictionary:
	return {"friends": e.friends.duplicate(), "ignored": e.ignored.duplicate()}


## Saved names, kept only if they could be hero names, without duplicates.
static func _names(saved: Variant, most: int) -> Array[String]:
	var names: Array[String] = []
	if saved is Array:
		for entry: Variant in saved:
			if entry is String and AccountStore.check_name(entry).is_empty() and _index_of(names, entry) < 0 \
					and names.size() < most:
				names.append(entry)
	return names


static func _index_of(names: Array[String], hero_name: String) -> int:
	var wanted := hero_name.to_lower()
	for i in names.size():
		if names[i].to_lower() == wanted:
			return i
	return -1


## Whether `listener` has `speaker` on their Ignore list.
func ignores(listener: SimEntity, speaker: SimEntity) -> bool:
	return listener != null and speaker != null and _index_of(listener.ignored, speaker.display_name) >= 0


## Invitations from an ignored hero go nowhere; the sender is told they were not taken.
func _refuses(target: SimEntity, from: SimEntity) -> bool:
	if not ignores(target, from):
		return false
	_sim.system(from.id, "%s is not taking invitations from you." % target.display_name)
	return true


## Mirage "Add New Friend": the hero must be online to be found ("Hero not found :(" otherwise).
func add_friend(e: SimEntity, hero_name: String) -> void:
	var other := _online_named(hero_name)
	if other == null:
		_sim.system(e.id, "Hero not found :(")
	elif other == e:
		_sim.system(e.id, "That's you.")
	elif _index_of(e.friends, other.display_name) >= 0:
		_sim.system(e.id, "%s is already your friend." % other.display_name)
	elif e.friends.size() >= Constants.FRIENDS_MAX:
		_sim.system(e.id, "Too many friends :(")
	else:
		_remove_name(e.ignored, other.display_name)
		e.friends.append(other.display_name)
		_sim.system(e.id, "%s is now your friend :)" % other.display_name)
		_lists_changed(e)


func remove_friend(e: SimEntity, hero_name: String) -> void:
	if _remove_name(e.friends, hero_name):
		_lists_changed(e)


## Ignoring a friend takes them off the Friends list; the name must be someone online, as with friends.
func add_ignored(e: SimEntity, hero_name: String) -> void:
	var other := _online_named(hero_name)
	if other == null:
		_sim.system(e.id, "Hero not found :(")
	elif other == e:
		_sim.system(e.id, "That's you.")
	elif _index_of(e.ignored, other.display_name) >= 0:
		_sim.system(e.id, "%s is already ignored." % other.display_name)
	elif e.ignored.size() >= Constants.IGNORED_MAX:
		_sim.system(e.id, "Your ignore list is full.")
	else:
		_remove_name(e.friends, other.display_name)
		e.ignored.append(other.display_name)
		if int(_invites.get(e.id, {}).get("from", 0)) == other.id:
			_invites.erase(e.id)
		_sim.system(e.id, "You are now ignoring %s." % other.display_name)
		_lists_changed(e)


func remove_ignored(e: SimEntity, hero_name: String) -> void:
	if _remove_name(e.ignored, hero_name):
		_sim.system(e.id, "You no longer ignore %s." % hero_name)
		_lists_changed(e)


func _remove_name(names: Array[String], hero_name: String) -> bool:
	var index := _index_of(names, hero_name)
	if index < 0:
		return false
	names.remove_at(index)
	return true


## An online hero whose full name this is, case-insensitive.
func _online_named(hero_name: String) -> SimEntity:
	var wanted := hero_name.strip_edges().to_lower()
	for other: SimEntity in _sim.players:
		if other.display_name.to_lower() == wanted:
			return other
	return null


func _lists_changed(e: SimEntity) -> void:
	send_lists(e)
	_sim.save_player(e)


## The Friends pane: each friend with whether they are online (and their level then), and the Ignore list.
## `gone` is a player on their way out, shown offline.
func send_lists(e: SimEntity, gone: SimEntity = null) -> void:
	var rows: Array = []
	for friend_name in e.friends:
		var other := _online_named(friend_name)
		var online := other != null and other != gone
		rows.append({"name": friend_name, "online": online, "level": other.level if online else 0})
	_sim.emit_event(&"friends", [rows, e.ignored.duplicate()], Sim.Scope.OWNER, e.id)


## Everyone who lists `e` as a friend sees them come online or go.
func _tell_friends_of(e: SimEntity, gone: SimEntity = null) -> void:
	for other: SimEntity in _sim.players:
		if other != e and _index_of(other.friends, e.display_name) >= 0:
			send_lists(other, gone)


# --- party (Mirage client: Party pane and the Character Details menu; texts are the client's) ---

## "Start a party!": a party of one, ready to invite.
func start_party(e: SimEntity) -> void:
	if e.party != 0:
		_sim.system(e.id, "You are already in a party :(")
		return
	_parties[_next_party] = {"leader": e.id, "members": [e.id], "invited": []}
	e.party = _next_party
	_next_party += 1
	_sim.refresh_emote(e)
	send_party(e.party)


## "Invite...": by name, as typed into the Party pane or after /invite.
func invite_party_named(e: SimEntity, player_name: String) -> void:
	var target: SimEntity = _find_player(player_name)[0]
	if target == null:
		_sim.system(e.id, "That player is not online :(")
	elif target == e:
		_sim.system(e.id, "That's you.")
	else:
		invite_party(e, target)


## Inviting without a party starts one. Invitations stay open until joined, declined or revoked.
func invite_party(e: SimEntity, target: SimEntity) -> void:
	if _refuses(target, e):
		return
	if target.party != 0:
		_sim.system(e.id, "They are already in a party :(")
		return
	if e.party != 0 and not is_party_leader(e):
		_sim.system(e.id, "Only the party leader can invite.")
		return
	if e.party == 0:
		start_party(e)
	var party: Dictionary = _parties[e.party]
	var invited: Array = party.invited
	if invited.has(target.id):
		_sim.system(e.id, "They are already invited :P")
	elif (party.members as Array).size() >= Constants.PARTY_MAX:
		_sim.system(e.id, "Party is full :(")
	elif invited.size() >= Constants.PARTY_MAX_INVITES:
		_sim.system(e.id, "Too many open invites :(")
	else:
		invited.append(target.id)
		_sim.system(target.id, "%s wants to party. Open Party (P) or type /accept." % e.display_name)
		_sim.system(e.id, "Invitation sent to %s." % target.display_name)
		send_party(e.party)
		send_party_invites(target)


## Leader only: takes back an open invitation.
func revoke_invite(e: SimEntity, target_id: int) -> void:
	if not is_party_leader(e) or not (_parties[e.party].invited as Array).has(target_id):
		return
	_parties[e.party].invited.erase(target_id)
	send_party(e.party)
	var target: SimEntity = _sim.entities.get(target_id)
	if target != null:
		send_party_invites(target)


func join_party(e: SimEntity, party_id: int) -> void:
	var party: Dictionary = _parties.get(party_id, {})
	if e.party != 0:
		_sim.system(e.id, "You are already in a party :(")
	elif party.is_empty():
		_sim.system(e.id, "That party doesn't exist :(")
	elif not (party.invited as Array).has(e.id):
		_sim.system(e.id, "You aren't invited to that party :(")
	elif (party.members as Array).size() >= Constants.PARTY_MAX:
		_sim.system(e.id, "Party is full :(")
	else:
		_party_notice(party_id, "%s joined the party." % e.display_name)
		party.invited.erase(e.id)
		party.members.append(e.id)
		e.party = party_id
		_sim.system(e.id, "You joined the party.")
		_sim.refresh_emote(e)
		send_party(party_id)
		send_party_invites(e)


func decline_party(e: SimEntity, party_id: int) -> void:
	var party: Dictionary = _parties.get(party_id, {})
	if party.is_empty() or not (party.invited as Array).has(e.id):
		return
	party.invited.erase(e.id)
	_sim.system(int(party.leader), "%s declined your invitation." % e.display_name)
	send_party(party_id)
	send_party_invites(e)


## The party disbands when its last member leaves; a leaving leader hands over to the next member.
func leave_party(e: SimEntity) -> void:
	if e.party == 0:
		return
	var party_id := e.party
	var party: Dictionary = _parties[party_id]
	party.members.erase(e.id)
	e.party = 0
	_sim.emit_event(&"party", [{}], Sim.Scope.OWNER, e.id)
	_sim.refresh_emote(e)
	if (party.members as Array).is_empty():
		_parties.erase(party_id)
		for id: int in party.invited:
			var invitee: SimEntity = _sim.entities.get(id)
			if invitee != null:
				send_party_invites(invitee)
		return
	_party_notice(party_id, "%s left the party." % e.display_name)
	if int(party.leader) == e.id:
		_set_leader(party_id, int(party.members[0]))
	send_party(party_id)


func kick(e: SimEntity, target: SimEntity) -> void:
	if not is_party_leader(e) or target == e or target.party != e.party:
		_sim.system(e.id, "You can't do that.")
		return
	_sim.system(target.id, "You were removed from the party.")
	leave_party(target)


## Leader only: hands the party to another member.
func promote(e: SimEntity, target_id: int) -> void:
	if not is_party_leader(e) or target_id == e.id or not (_parties[e.party].members as Array).has(target_id):
		_sim.system(e.id, "You can't do that.")
		return
	_set_leader(e.party, target_id)
	send_party(e.party)


func _set_leader(party_id: int, leader_id: int) -> void:
	var party: Dictionary = _parties[party_id]
	var before: SimEntity = _sim.entities.get(int(party.leader))
	var leader: SimEntity = _sim.entities.get(leader_id)
	party.leader = leader_id
	for id: int in party.members:
		_sim.system(id, ("You are" if id == leader_id else "%s is" % leader.display_name) + " now the party leader.")
	for changed: SimEntity in [before, leader]:
		if changed != null:
			_sim.refresh_emote(changed)


func _party_notice(party_id: int, text: String) -> void:
	_sim.emit_event(&"system", [text], Sim.Scope.LIST, 0, _parties[party_id].members.duplicate())


## The share of extra experience the Party pane shows: 5% per member after the first, up to 25%.
static func party_bonus(others: int) -> float:
	return minf(others * Constants.PARTY_XP_BONUS, Constants.PARTY_XP_BONUS_MAX)


## The Party pane of every member: who is in, who leads, who has been invited.
func send_party(party_id: int) -> void:
	var party: Dictionary = _parties.get(party_id, {})
	if party.is_empty():
		return
	var state := {
		"id": party_id, "leader": party.leader, "members": _party_rows(party.members), "invited": _party_rows(party.invited),
		"bonus": roundi(party_bonus((party.members as Array).size() - 1) * 100.0),
	}
	_sim.emit_event(&"party", [state], Sim.Scope.LIST, 0, party.members.duplicate())


func _party_rows(ids: Array) -> Array:
	var rows: Array = []
	for id: int in ids:
		var m: SimEntity = _sim.entities.get(id)
		if m != null:
			rows.append({"id": id, "name": m.display_name, "class": m.class_id})
	return rows


## Ids of the parties this player holds an open invitation to, oldest first.
func party_invites_of(e: SimEntity) -> Array[int]:
	var ids: Array[int] = []
	for party_id: int in _parties:
		if (_parties[party_id].invited as Array).has(e.id):
			ids.append(party_id)
	ids.sort()
	return ids


## The player's Invites list: one row per party that asked them.
func send_party_invites(e: SimEntity) -> void:
	var rows: Array = []
	for party_id in party_invites_of(e):
		var party: Dictionary = _parties[party_id]
		var leader: SimEntity = _sim.entities.get(int(party.leader))
		if leader != null:
			rows.append({"party": party_id, "leader": leader.id, "name": leader.display_name, "class": leader.class_id,
					"size": (party.members as Array).size()})
	_sim.emit_event(&"party_invites", [rows], Sim.Scope.OWNER, e.id)


## Living party members on the caster's map within `radius`, always including the caster.
func party_members_near(e: SimEntity, radius: int) -> Array[SimEntity]:
	var members: Array[SimEntity] = [e]
	if e.party == 0:
		return members
	for id: int in _parties[e.party].members:
		var m: SimEntity = _sim.entities.get(id)
		if m != null and m != e and m.is_alive() and Grid.map_id_at(m.cell) == Grid.map_id_at(e.cell) \
				and Grid.chebyshev(m.cell, e.cell) <= radius:
			members.append(m)
	return members


## What each of `members` earns from a kill worth `xp`: an equal split, raised by the bonus for every
## member besides the killer who also hit the monster (`hitters`: player id -> true).
func xp_share(killer: SimEntity, members: Array[SimEntity], xp: int, hitters: Dictionary) -> int:
	var involved := 0
	for m in members:
		if m != killer and hitters.has(m.id):
			involved += 1
	return roundi(xp * (1.0 + party_bonus(involved)) / members.size())


# --- trade (§8) ---

func _in_trade_range(a: SimEntity, b: SimEntity) -> bool:
	return Grid.map_id_at(a.cell) == Grid.map_id_at(b.cell) and Grid.chebyshev(a.cell, b.cell) <= Constants.LOCAL_CHAT_TILES


func request_trade(e: SimEntity, target: SimEntity) -> void:
	if _trade_of.has(e.id) or _trade_of.has(target.id):
		_sim.system(e.id, "One of you is already trading.")
	elif not _in_trade_range(e, target):
		_sim.system(e.id, "%s is too far away to trade." % target.display_name)
	else:
		_invite(e, target, "trade", "trade")


func _open_trade(a: SimEntity, b: SimEntity) -> void:
	if _trade_of.has(a.id) or _trade_of.has(b.id) or not _in_trade_range(a, b):
		return
	var trade_id := _next_trade
	_next_trade += 1
	_trades[trade_id] = {
		"a": a.id, "b": b.id, "touched": _sim.tick,
		"offers": {a.id: {"items": {}, "money": 0}, b.id: {"items": {}, "money": 0}},
		"ok": {a.id: false, b.id: false},
	}
	_trade_of[a.id] = trade_id
	_trade_of[b.id] = trade_id
	_send_trade(trade_id)


func _touch(trade_id: int) -> void:
	var t: Dictionary = _trades[trade_id]
	t.touched = _sim.tick
	for id: int in t.ok:
		t.ok[id] = false
	_send_trade(trade_id)


## Toggles a backpack slot in or out of the offer. Any change clears both confirmations.
## `amount` (Stack Selector) offers part of a stack; -1 offers all of it. The whole slot is remembered as
## seen, so any later change to it still fails the trade.
func offer_item(e: SimEntity, index: int, amount: int = -1) -> void:
	if not _trade_of.has(e.id) or not e.inventory.at(index) is Dictionary:
		return
	if e.inventory.at(index).get("soulbound", false):
		_sim.system(e.id, "That is bound to you.")
		return
	var trade_id := _trade_of[e.id]
	var items: Dictionary = _trades[trade_id].offers[e.id].items
	if items.has(index):
		items.erase(index)
	elif items.size() >= Constants.TRADE_MAX_ITEMS:
		_sim.system(e.id, "You can offer %d items at most." % Constants.TRADE_MAX_ITEMS)
		return
	else:
		var slot: Dictionary = e.inventory.at(index)
		var portion := slot.duplicate(true)
		portion.count = int(slot.count) if amount < 0 else clampi(amount, 1, int(slot.count))
		items[index] = {"seen": slot.duplicate(true), "item": portion}
	_touch(trade_id)


func offer_money(e: SimEntity, amount: int) -> void:
	if not _trade_of.has(e.id):
		return
	var trade_id := _trade_of[e.id]
	_trades[trade_id].offers[e.id].money = clampi(amount, 0, e.money)
	_touch(trade_id)


func confirm_trade(e: SimEntity) -> void:
	if not _trade_of.has(e.id):
		return
	var trade_id := _trade_of[e.id]
	var t: Dictionary = _trades[trade_id]
	t.ok[e.id] = true
	t.touched = _sim.tick
	if t.ok.values().all(func(v: bool) -> bool: return v):
		_execute_trade(trade_id)
	else:
		_send_trade(trade_id)


func cancel_trade(e: SimEntity) -> void:
	if _trade_of.has(e.id):
		_close_trade(_trade_of[e.id], "%s cancelled the trade." % e.display_name)


## The swap is atomic: both sides are checked (items still there, money, room) before anything moves.
func _execute_trade(trade_id: int) -> void:
	var t: Dictionary = _trades[trade_id]
	var a: SimEntity = _sim.entities[t.a]
	var b: SimEntity = _sim.entities[t.b]
	var from_a: Variant = _offered(a, t.offers[a.id])
	var from_b: Variant = _offered(b, t.offers[b.id])
	if from_a == null or from_b == null or a.money < int(t.offers[a.id].money) or b.money < int(t.offers[b.id].money):
		_close_trade(trade_id, "Trade failed: an offer changed.")
		return
	var a_after: Variant = _after_swap(a, t.offers[a.id], from_b)
	var b_after: Variant = _after_swap(b, t.offers[b.id], from_a)
	if a_after == null or b_after == null:
		_close_trade(trade_id, "Trade failed: not enough room in someone's bags.")
		return
	a.inventory = a_after
	b.inventory = b_after
	var money_a := int(t.offers[a.id].money)
	var money_b := int(t.offers[b.id].money)
	a.money += money_b - money_a
	b.money += money_a - money_b
	for side: SimEntity in [a, b]:
		_sim.items.inventory_changed(side)
		# §13: trade completion writes both inventories.
		_sim.save_player(side)
	_close_trade(trade_id, "Trade successful!")


## What a side put up, or null when a slot is no longer exactly what it was when offered (moved, used,
## stacked onto or swapped since).
func _offered(e: SimEntity, offer: Dictionary) -> Variant:
	var list: Array = []
	for index: int in offer.items:
		var slot: Variant = e.inventory.at(index)
		if not slot is Dictionary or slot != offer.items[index].seen or slot.get("soulbound", false):
			return null
		list.append(offer.items[index].item)
	return list


func _after_swap(e: SimEntity, offer: Dictionary, incoming: Array) -> Variant:
	var copy := Inventory.new(e.inventory.size())
	copy.slots = e.inventory.to_array()
	for index: int in offer.items:
		copy.take_at(index, int(offer.items[index].item.count))
	for instance: Dictionary in incoming:
		if copy.add(instance.duplicate(true)) > 0:
			return null
	return copy


func _close_trade(trade_id: int, reason: String) -> void:
	var t: Dictionary = _trades.get(trade_id, {})
	if t.is_empty():
		return
	_trades.erase(trade_id)
	for id: int in [t.a, t.b]:
		_trade_of.erase(id)
		_sim.emit_event(&"trade", [{}], Sim.Scope.OWNER, id)
		_sim.system(id, reason)


func _send_trade(trade_id: int) -> void:
	var t: Dictionary = _trades[trade_id]
	for pair: Array in [[t.a, t.b], [t.b, t.a]]:
		var me: SimEntity = _sim.entities.get(pair[0])
		var them: SimEntity = _sim.entities.get(pair[1])
		if me == null or them == null:
			continue
		_sim.emit_event(&"trade", [{
			"partner": them.display_name,
			"mine": _offer_view(t.offers[me.id]), "theirs": _offer_view(t.offers[them.id]),
			"my_money": t.offers[me.id].money, "their_money": t.offers[them.id].money,
			"my_ok": t.ok[me.id], "their_ok": t.ok[them.id],
		}], Sim.Scope.OWNER, me.id)


func _offer_view(offer: Dictionary) -> Array:
	var view: Array = []
	for index: int in offer.items:
		view.append({"index": index, "item": offer.items[index].item})
	return view


# --- guilds (§12.3) ---

func _guild_command(e: SimEntity, rest: String) -> void:
	var parts := rest.split(" ", false, 1)
	var verb := parts[0].to_lower() if parts.size() > 0 else "info"
	var arg := parts[1].strip_edges() if parts.size() > 1 else ""
	match verb:
		"create":
			var words := arg.split(" ", false)
			if words.size() < 2:
				_sim.system(e.id, "Usage: /guild create Name TAG")
			else:
				create_guild(e, " ".join(words.slice(0, words.size() - 1)), words[words.size() - 1])
		"invite":
			_with_player(e, arg, invite_guild)
		"leave":
			leave_guild(e)
		"promote":
			_with_player(e, arg, func(me: SimEntity, other: SimEntity) -> void: set_rank(me, other, 1))
		"demote":
			_with_player(e, arg, func(me: SimEntity, other: SimEntity) -> void: set_rank(me, other, -1))
		_:
			_guild_info(e)


func create_guild(e: SimEntity, guild_name: String, tag: String) -> void:
	tag = tag.to_upper()
	if not e.guild.is_empty():
		_sim.system(e.id, "Leave your guild first.")
	elif guild_name.length() < GUILD_NAME_LEN.x or guild_name.length() > GUILD_NAME_LEN.y:
		_sim.system(e.id, "Guild names are %d-%d characters." % [GUILD_NAME_LEN.x, GUILD_NAME_LEN.y])
	elif tag.length() < 1 or tag.length() > Constants.GUILD_TAG_LEN or not tag.is_valid_identifier() and not tag.is_valid_int():
		_sim.system(e.id, "Tags are 1-%d letters or digits." % Constants.GUILD_TAG_LEN)
	elif _guilds.has(guild_name) or _guilds.values().any(func(g: Dictionary) -> bool: return g.tag == tag):
		_sim.system(e.id, "That guild name or tag is taken.")
	else:
		_guilds[guild_name] = {"tag": tag, "members": {e.member_id: LEADER}}
		e.guild = guild_name
		_save_guilds()
		_sim.system(e.id, "Guild %s [%s] founded." % [guild_name, tag])
		send_guild(e)


func invite_guild(e: SimEntity, target: SimEntity) -> void:
	if e.guild.is_empty() or _rank(e) < OFFICER:
		_sim.system(e.id, "Only officers and the leader can invite.")
	elif not target.guild.is_empty():
		_sim.system(e.id, "%s already has a guild." % target.display_name)
	else:
		_invite(e, target, "guild", "the guild %s" % e.guild)


func _join_guild(e: SimEntity, inviter: SimEntity) -> void:
	if not e.guild.is_empty() or inviter.guild.is_empty() or not _guilds.has(inviter.guild):
		return
	_guilds[inviter.guild].members[e.member_id] = MEMBER
	e.guild = inviter.guild
	_save_guilds()
	_send_chat_to_guild(e.guild, "%s joined the guild." % e.display_name)
	send_guild(e)


func leave_guild(e: SimEntity) -> void:
	if e.guild.is_empty():
		return
	var guild_name := e.guild
	var members: Dictionary = _guilds[guild_name].members
	var was_leader := int(members.get(e.member_id, 0)) == LEADER
	members.erase(e.member_id)
	e.guild = ""
	if members.is_empty():
		_guilds.erase(guild_name)
	elif was_leader:
		var heir: String = members.keys().reduce(func(best: String, m: String) -> String:
			return m if int(members[m]) > int(members.get(best, -1)) else best, members.keys()[0])
		members[heir] = LEADER
	_save_guilds()
	_sim.system(e.id, "You left %s." % guild_name)
	send_guild(e)
	if _guilds.has(guild_name):
		_send_chat_to_guild(guild_name, "%s left the guild." % e.display_name)


## Leader only: member <-> officer.
func set_rank(e: SimEntity, target: SimEntity, delta: int) -> void:
	if e.guild.is_empty() or _rank(e) != LEADER or target.guild != e.guild or target == e:
		_sim.system(e.id, "Only the guild leader can do that.")
		return
	var members: Dictionary = _guilds[e.guild].members
	members[target.member_id] = clampi(int(members[target.member_id]) + delta, MEMBER, OFFICER)
	_save_guilds()
	_send_chat_to_guild(e.guild, "%s is now %s." % [target.display_name, RANKS[int(members[target.member_id])]])


func _rank(e: SimEntity) -> int:
	return int(_guilds.get(e.guild, {}).get("members", {}).get(e.member_id, -1))


func _guild_info(e: SimEntity) -> void:
	if e.guild.is_empty():
		_sim.system(e.id, "You are not in a guild. /guild create Name TAG")
		return
	var guild: Dictionary = _guilds[e.guild]
	var lines: Array = []
	for member_id: String in guild.members:
		var index := Members.index_of(member_id)
		var member_name := str(SaveStore.load_save(member_id).get("name", Session.members[index].name if index >= 0 else member_id))
		lines.append("%s (%s)" % [member_name, RANKS[int(guild.members[member_id])]])
	_sim.system(e.id, "%s [%s]: %s" % [e.guild, guild.tag, ", ".join(lines)])


func _online_guild_ids(guild_name: String) -> Array:
	var ids: Array = []
	for other: SimEntity in _sim.players:
		if other.guild == guild_name:
			ids.append(other.id)
	return ids


func _send_chat_to_guild(guild_name: String, text: String) -> void:
	_sim.emit_event(&"system", [text], Sim.Scope.LIST, 0, _online_guild_ids(guild_name))


## Guild state for the owner, and the [TAG] everyone sees on the name tag.
func send_guild(e: SimEntity) -> void:
	var guild: Dictionary = _guilds.get(e.guild, {})
	_sim.emit_event(&"guild", [{"name": e.guild, "tag": guild.get("tag", ""), "rank": RANKS[_rank(e)] if _rank(e) >= 0 else ""}],
			Sim.Scope.OWNER, e.id)
	_sim.emit_event(&"guild_tag", [e.id, tag_of(e)], Sim.Scope.VISIBLE, e.id)


func _save_guilds() -> void:
	var file := FileAccess.open(GUILD_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(_guilds, "\t"))
