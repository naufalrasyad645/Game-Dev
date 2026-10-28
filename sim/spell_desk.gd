class_name SpellDesk
extends RefCounted
## Spells, runes and the hotbar (Mirage Realms wiki: Spells, Runes). A vocation knows every spell of its
## level; there are no skill points. Spells are cast from the hotbar or by saying their incantation in chat.
## Each cast costs mana, starts its own cooldown and a 1 second global cooldown (runes share it), and every
## damage spell needs its target in attack range. Damage is a share of base attack, healing of magic power.

const ITEM_PREFIX := "item:"
## Wiki Shapes: Scatter Shot hits the target and enemies near it; Explosion is a targeted 3x3.
const SCATTER_RADIUS := 2
const EXPLOSION_RADIUS := 1
## How the hit roll treats each vocation's spells: knight blows can be blocked, ranger shots can miss.
const SPELL_KIND: Dictionary[String, String] = {"knight": "melee", "ranger": "distance", "mage": "magic", "shaman": "magic"}

var _sim


func _init(sim: Node) -> void:
	_sim = sim


# --- setup and persistence ---

## A new character starts with a potion and food on keys 1 and 2 (it knows no spells at level 1).
func setup_new(e: SimEntity) -> void:
	e.hotbar = _empty_bar()
	e.hotbar[0] = ITEM_PREFIX + "weak_potion"
	e.hotbar[1] = ITEM_PREFIX + "meat"


## Saves from before the v0.9 bar (10 mixed slots led by the attack) are re-sorted: items into the
## item keys and spells into the spell keys, in their old order.
func load_from(e: SimEntity, save: Dictionary) -> void:
	e.hotbar = _empty_bar()
	var saved: Array = save.get("hotbar", [])
	if saved.size() == Constants.HOTBAR_SLOTS:
		for slot in saved.size():
			if _valid_entry(e, str(saved[slot]), slot, true):
				e.hotbar[slot] = str(saved[slot])
		return
	for entry: Variant in saved:
		var text := str(entry)
		var start := 0 if text.begins_with(ITEM_PREFIX) else Constants.HOTBAR_ITEM_SLOTS
		for slot in range(start, Constants.HOTBAR_SLOTS):
			if e.hotbar[slot].is_empty() and _valid_entry(e, text, slot, true):
				e.hotbar[slot] = text
				break


func save_into(e: SimEntity) -> Dictionary:
	return {"hotbar": e.hotbar.duplicate()}


func _empty_bar() -> Array[String]:
	var bar: Array[String] = []
	bar.resize(Constants.HOTBAR_SLOTS)
	bar.fill("")
	return bar


## Spells this character knows: its vocation's, up to its level.
func known(e: SimEntity) -> Array[String]:
	var list: Array[String] = []
	for spell_id: String in Db.skills():
		var spell := Db.skill(spell_id)
		if (spell.get("classes", []) as Array).has(e.class_id) and e.level >= int(spell.level):
			list.append(spell_id)
	return list


## Item keys (slots 0-7) take usable items and gear, which they equip; spell keys (8-15) take spells of
## the vocation, kept even before they unlock.
func _valid_entry(e: SimEntity, entry: String, slot: int, allow_locked: bool = false) -> bool:
	if entry.is_empty():
		return true
	if entry.begins_with(ITEM_PREFIX):
		var item_id := entry.trim_prefix(ITEM_PREFIX)
		return slot < Constants.HOTBAR_ITEM_SLOTS and (Items.is_equipment(item_id)
				or Items.category(item_id) in ["consumable", "food", "drink", "rune", "ammunition"])
	var spell := Db.skill(entry)
	return slot >= Constants.HOTBAR_ITEM_SLOTS and (spell.get("classes", []) as Array).has(e.class_id) \
			and (allow_locked or e.level >= int(spell.level))


func send_spells(e: SimEntity) -> void:
	var cooldowns := {}
	for spell_id: String in e.cooldowns:
		var left := int(e.cooldowns[spell_id]) - int(_sim.tick)
		if left > 0:
			cooldowns[spell_id] = left
	_sim.emit_event(&"skills", [known(e), e.hotbar.duplicate(), cooldowns], Sim.Scope.OWNER, e.id)


# --- hotbar (Mirage v0.9: items on 1-8, spells on Q E R F and Ctrl+Q/E/R/F) ---

func set_hotbar(e: SimEntity, slot: int, entry: String) -> void:
	if slot < 0 or slot >= Constants.HOTBAR_SLOTS or not _valid_entry(e, entry, slot):
		return
	if _sim.in_combat(e) and (_is_spell(entry) or _is_spell(e.hotbar[slot])):
		_sim.system(e.id, "You must be out of combat to change your spells.")
		send_spells(e)
		return
	e.hotbar[slot] = entry
	send_spells(e)


static func _is_spell(entry: String) -> bool:
	return entry != "" and not entry.begins_with(ITEM_PREFIX)


func use_slot(e: SimEntity, slot: int) -> void:
	if slot < 0 or slot >= e.hotbar.size():
		return
	var entry := e.hotbar[slot]
	if entry.begins_with(ITEM_PREFIX):
		var item_id := entry.trim_prefix(ITEM_PREFIX)
		var index := _first_slot_of(e, item_id)
		if index < 0:
			_sim.system(e.id, "You have none left.")
		elif Items.is_equipment(item_id):
			_sim.items.equip(e, index)
		else:
			_sim.items.use(e, index)
	elif not entry.is_empty():
		cast(e, entry)


func _first_slot_of(e: SimEntity, item_id: String) -> int:
	for i in e.inventory.size():
		var slot: Variant = e.inventory.at(i)
		if slot is Dictionary and slot.id == item_id:
			return i
	return -1


## Chat text that is exactly an incantation casts it; the highest known rank wins a shared name.
## Returns true when the words were a spell (cast or not), so chat doesn't also echo them.
func cast_words(e: SimEntity, text: String) -> bool:
	var words := text.strip_edges().to_lower()
	var best := ""
	for spell_id in known(e):
		var spell := Db.skill(spell_id)
		if str(spell.incantation).to_lower() == words and (best.is_empty() or int(spell.level) > int(Db.skill(best).level)):
			best = spell_id
	if best.is_empty():
		return false
	cast(e, best)
	return true


# --- casting ---

func cast(e: SimEntity, spell_id: String) -> bool:
	var spell := Db.skill(spell_id)
	if spell.is_empty() or not known(e).has(spell_id) or not e.is_alive():
		return false
	if _sim.tick < e.global_ready or _sim.tick < int(e.cooldowns.get(spell_id, 0)):
		return false
	if e.mp < int(spell.mana):
		_sim.system(e.id, "Not enough mana for %s." % spell.name)
		return false
	var done := false
	match str(spell.effect):
		"damage", "taunt":
			done = _damage(e, spell)
		"distract":
			done = _distract(e, spell)
		"heal":
			done = _heal(e, spell)
		"conjure":
			done = _conjure(e, spell)
	if not done:
		return false
	e.mp -= int(spell.mana)
	e.cooldowns[spell_id] = _sim.tick + int(spell.cooldown_ticks)
	e.global_ready = _sim.tick + Constants.ticks(Constants.GLOBAL_COOLDOWN_S)
	e.lock_until = maxi(e.lock_until, _sim.tick + Constants.LOCK_CAST)
	if e.sitting:
		_sim.set_sitting(e, false)
	var exp: Dictionary = spell.get("skill_exp", {})
	for skill_name: String in exp:
		_sim.train(e, skill_name, int(exp[skill_name]))
	_sim.emit_event(&"cast", [e.id, spell_id], Sim.Scope.VISIBLE, e.id)
	# Mirage VerbaliseCreatureSpellCommand: the words float over the caster (coral, 3 s).
	_sim.emit_event(&"verbalise", [e.id, str(spell.incantation), "spell"], Sim.Scope.VISIBLE, e.id)
	_sim.send_vitals(e)
	send_spells(e)
	return true


func _target_in_reach(e: SimEntity, reach: int) -> SimEntity:
	var t: SimEntity = _sim.entities.get(e.target)
	if t == null or not _sim.combat.can_harm(e, t):
		_sim.system(e.id, "You need a target.")
		return null
	if not _sim.combat.in_reach(e, t, maxi(reach, 1)):
		_sim.system(e.id, "Your target is out of range.")
		return null
	return t


func _damage(e: SimEntity, spell: Dictionary) -> bool:
	if Grid.is_safe_map(e.cell):
		_sim.system(e.id, "You can't fight here.")
		return false
	var kind: String = SPELL_KIND.get(e.class_id, "melee")
	var value := e.attack_value() * float(spell.power)
	var targets: Array[SimEntity] = []
	var shape := str(spell.shape)
	if shape == "adjacent":
		for other: SimEntity in _sim.entities.values():
			if _sim.combat.can_harm(e, other) and Grid.chebyshev(e.cell, other.cell) == 1:
				targets.append(other)
		_sim.emit_event(&"area", [e.cell, 1, e.element], Sim.Scope.VISIBLE, e.id)
		return _hit_all(e, targets, value, kind, true) or true
	var t := _target_in_reach(e, int(spell.range))
	if t == null:
		return false
	if spell.has("execute") and float(t.hp) / t.max_hp() >= float(spell.execute):
		_sim.system(e.id, "%s only works on a target below %d%% health." % [spell.name, roundi(float(spell.execute) * 100)])
		return false
	match shape:
		"volley":
			if not _sim.items.spend_ammo(e, int(spell.arrows)):
				_sim.system(e.id, "Volley needs %d arrows." % int(spell.arrows))
				return false
			for i in int(spell.arrows):
				targets.append(t)
		"scatter":
			targets.append(t)
			for other: SimEntity in _sim.entities.values():
				if targets.size() >= int(spell.get("max_targets", 25)):
					break
				if other != t and _sim.combat.can_harm(e, other) and Grid.chebyshev(t.cell, other.cell) <= SCATTER_RADIUS \
						and Grid.has_los(t.cell, other.cell):
					targets.append(other)
			var arrows := mini(targets.size(), _sim.items.ammo_count(e))
			if arrows <= 0:
				_sim.system(e.id, "Scatter Shot needs arrows.")
				return false
			targets.resize(arrows)
			_sim.items.spend_ammo(e, arrows)
			_sim.emit_event(&"area", [t.cell, SCATTER_RADIUS, e.element], Sim.Scope.VISIBLE, e.id)
		"explosion":
			for other: SimEntity in _sim.entities.values():
				if _sim.combat.can_harm(e, other) and Grid.chebyshev(t.cell, other.cell) <= EXPLOSION_RADIUS:
					targets.append(other)
			_sim.emit_event(&"area", [t.cell, EXPLOSION_RADIUS, e.element], Sim.Scope.VISIBLE, e.id)
		_:
			if int(spell.get("arrows", 0)) > 0 and not _sim.items.spend_ammo(e, int(spell.arrows)):
				_sim.system(e.id, "You have no arrows.")
				return false
			targets.append(t)
			_sim.emit_event(&"spell", [e.id, t.cell, e.element], Sim.Scope.VISIBLE, e.id)
	_hit_all(e, targets, value, kind, shape in ["scatter", "explosion"])
	if str(spell.effect) == "taunt" and t.is_mob():
		# Challenging Throw forces the monster to attack the caster (monsters only).
		t.target = e.id
		t.brain = SimEntity.Brain.CHASE
	return true


func _hit_all(e: SimEntity, targets: Array[SimEntity], value: float, kind: String, area: bool = false) -> bool:
	for t in targets:
		if t.is_alive():
			_sim.combat.resolve(e, t, value, kind, e.element, area)
	return not targets.is_empty()


## Mind Games / Concussive Shot: the monster turns on another party member or retreats (wiki).
func _distract(e: SimEntity, spell: Dictionary) -> bool:
	var t := _target_in_reach(e, int(spell.range))
	if t == null or not t.is_mob():
		return false
	if int(spell.get("arrows", 0)) > 0 and not _sim.items.spend_ammo(e, int(spell.arrows)):
		_sim.system(e.id, "You have no arrows.")
		return false
	_sim.brains.distract(t, e)
	_sim.emit_event(&"spell", [e.id, t.cell, "mana"], Sim.Scope.VISIBLE, e.id)
	return true


## Healing Hands heals the target ally or yourself; Divine Intervention you and allies in range.
## Shamans' heals can crit (wiki: crit applies to Shaman healing).
func _heal(e: SimEntity, spell: Dictionary) -> bool:
	var amount := float(e.derived.magic_power) * float(spell.power)
	if e.class_id == "shaman" and _sim.rng.randf() < float(e.derived.crit):
		amount *= Constants.CRIT_MULT
	var targets: Array[SimEntity] = []
	if str(spell.shape) == "party":
		targets = _sim.social.party_members_near(e, int(spell.range))
	else:
		var ally: SimEntity = _sim.entities.get(e.target)
		var ok: bool = ally != null and ally.is_player() and ally.is_alive() and _sim.combat.in_reach(e, ally, int(spell.range))
		targets.append(ally if ok else e)
	for t in targets:
		_sim.heal(t, maxi(1, roundi(amount)))
	return true


func _conjure(e: SimEntity, spell: Dictionary) -> bool:
	var conjure: Dictionary = spell.conjure
	if conjure.get("blank_rune", false) and not e.inventory.remove("blank_rune", 1):
		_sim.system(e.id, "You need a Blank Rune.")
		return false
	_sim.items.give(e, Items.make(str(conjure.item), int(conjure.count)))
	return true


# --- runes (wiki: consumables that deal damage or heal your target; they share the global cooldown) ---

func use_rune(e: SimEntity, index: int) -> void:
	var instance: Variant = e.inventory.at(index)
	if not instance is Dictionary or _sim.tick < e.global_ready:
		return
	var rune: Dictionary = Items.template(instance.id).get("rune", {})
	if e.skill("magic") < int(rune.get("magic_req", 0)):
		_sim.system(e.id, "This rune needs Magic %d." % int(rune.magic_req))
		return
	var value := float(e.derived.magic_power) * float(rune.get("power", 1.0))
	if rune.element == "heal":
		var ally: SimEntity = _sim.entities.get(e.target)
		var ok: bool = ally != null and ally.is_player() and ally.is_alive() and _sim.combat.in_reach(e, ally, Constants.RANGED_TILES)
		_sim.heal(ally if ok else e, maxi(1, roundi(value)))
	else:
		var t := _target_in_reach(e, Constants.RANGED_TILES)
		if t == null:
			return
		_sim.emit_event(&"spell", [e.id, t.cell, str(rune.element)], Sim.Scope.VISIBLE, e.id)
		_sim.combat.resolve(e, t, value, "magic", str(rune.element))
		e.last_combat = _sim.tick
	e.inventory.take_at(index, 1)
	e.global_ready = _sim.tick + Constants.ticks(Constants.GLOBAL_COOLDOWN_S)
	_sim.train(e, "magic", 1)
	_sim.items.inventory_changed(e)
