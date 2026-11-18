class_name Overlay
extends Control
## Screen-space layer that follows world actors: name tags, the proximity card, chat bubbles and the
## floating damage numbers (design spec §5.7), which sit above every actor so a busy fight stays readable.
## Drawn at full resolution like Mirage v0.9: name tags in the client's map font (Verdana Bold 11) with a
## small health bar under players and monsters; the pixel teammate cards keep the pixel grid's scale.

const CARD_SCENE := preload("res://client/ui/card.tscn")
const MAP_FONT := preload("res://assets/mirage/ui/mapfont.fnt")
const GAP := 4.0
## Minimum horizontal space between two name tags, so neighbours never read as one name.
const TAG_SPACING := 8.0
const SCREEN_MARGIN := 8.0
const BUBBLE_WIDTH := 280.0
const POPUP_SIZE := 18
const POPUP_CRIT_SIZE := 28
const TAG_FONT_SIZE := 11
const BAR_KINDS: Array[String] = ["player", "mob"]
const SPEECH_S := 3.0

## Mirage vocation colours (local messages, "Class coloured names"); anyone else is yellow.
const CLASS_COLORS := {"knight": Color.CYAN, "mage": Color(1.0, 0.647, 0.0), "ranger": Color(1.0, 0.412, 0.706),
		"shaman": Color("3ef531")}
const NEUTRAL_NAME := Color("ffcc00")

static var NAME_TAG := _tag_settings()

## Set by Main for the nameplate settings: the local player ("my name / HP bar") and the current target.
var local: Actor = null
var target: Actor = null

var _tags: Dictionary[Actor, Label] = {}
var _bars: Dictionary[Actor, ProgressBar] = {}
var _emotes: Dictionary[Actor, TextureRect] = {}
var _speech: Dictionary = {}
var _bubbles: Dictionary[Actor, PanelContainer] = {}
## Two cards so the old one can fade out while the new one fades in (R-17).
var _cards: Array[MemberCard] = []
var _card_actor: Dictionary[MemberCard, Actor] = {}
## Floating numbers: {label, world, age}. They rise from a fixed world point, so the camera can move.
var _popups: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = MirageSkin.theme()
	for i in 2:
		var card: MemberCard = CARD_SCENE.instantiate()
		card.scale = Vector2.ONE * Constants.PIXEL_SCALE
		add_child(card)
		_cards.append(card)
	Settings.changed.connect(_on_setting)
	_on_setting("world_font_scale")


func _on_setting(key: String) -> void:
	match key:
		"world_font_scale":
			NAME_TAG.font_size = roundi(TAG_FONT_SIZE * Settings.font_scale())
			for tag: Label in _tags.values():
				tag.label_settings.font_size = NAME_TAG.font_size
		"health_bar_size":
			for bar: ProgressBar in _bars.values():
				bar.custom_minimum_size = Settings.bar_size()
				bar.size = Settings.bar_size()


func track(actor: Actor) -> void:
	var tag := Label.new()
	tag.label_settings = NAME_TAG
	tag.text = actor.display_name
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tag)
	move_child(tag, 0)
	_tags[actor] = tag
	if actor.kind in BAR_KINDS:
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.size = Settings.bar_size()
		bar.custom_minimum_size = Settings.bar_size()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var back := StyleBoxFlat.new()
		back.bg_color = Color.BLACK
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0, 1, 0)
		fill.set_border_width_all(1)
		fill.border_color = Color.BLACK
		bar.add_theme_stylebox_override("background", back)
		bar.add_theme_stylebox_override("fill", fill)
		add_child(bar)
		_bars[actor] = bar
	actor.tree_exiting.connect(untrack.bind(actor), CONNECT_ONE_SHOT)


func set_tag_color(actor: Actor, color: Color) -> void:
	if _tags.has(actor):
		var settings: LabelSettings = NAME_TAG.duplicate()
		settings.font_color = color
		_tags[actor].label_settings = settings


## Mirage status emote beside the name (Sim.EMOTES: typing, talking, bank, skulls, party...); "" clears it.
func set_emote(actor: Actor, emote: String) -> void:
	if not Sim.EMOTES.has(emote):
		if _emotes.has(actor):
			_emotes[actor].queue_free()
			_emotes.erase(actor)
		return
	if not _emotes.has(actor):
		var icon := TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(icon)
		_emotes[actor] = icon
	var texture := MirageSkin.texture("emote-%d" % Sim.EMOTES[emote])
	_emotes[actor].texture = texture
	_emotes[actor].size = texture.get_size()


## Name tag text, for quest markers on NPCs ("! Elder").
func set_tag_text(actor: Actor, text: String) -> void:
	if _tags.has(actor):
		_tags[actor].text = text


## Damage number, MISS or heal text: rises DMG_RISE_PX world px over DMG_RISE_S, holds DMG_HOLD_S, then
## disappears without fading (Mirage client).
func popup(world_pos: Vector2, text: String, color: Color, big: bool = false, hold_s: float = Constants.DMG_HOLD_S) -> void:
	var label := Label.new()
	var settings: LabelSettings = NAME_TAG.duplicate()
	settings.font = MirageSkin.font()
	settings.font_color = color
	settings.font_size = roundi((POPUP_CRIT_SIZE if big else POPUP_SIZE) * Settings.font_scale())
	label.label_settings = settings
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	_popups.append({"label": label, "world": world_pos + Vector2(0, -Actor.HEAD_HEIGHT * 0.5), "age": 0.0, "hold": hold_s})


func untrack(actor: Actor) -> void:
	if _tags.has(actor):
		_tags[actor].queue_free()
		_tags.erase(actor)
	if _bars.has(actor):
		_bars[actor].queue_free()
		_bars.erase(actor)
	set_emote(actor, "")
	if _speech.has(actor):
		if is_instance_valid(_speech[actor]):
			_speech[actor].queue_free()
		_speech.erase(actor)
	_clear_bubble(actor)
	for card in _cards:
		if _card_actor.get(card) == actor:
			_card_actor.erase(card)
			card.fade_out()


## Shows `actor`'s card, cross-fading from whatever card was up. `null` hides the card.
func show_card(actor: Member) -> void:
	for card in _cards:
		if card.is_active() and _card_actor.get(card) != actor:
			card.fade_out()
	if actor == null:
		return
	for card in _cards:
		if card.is_active() and _card_actor.get(card) == actor:
			return
	var next := _cards[0] if _cards[0].modulate.a <= _cards[1].modulate.a else _cards[1]
	next.set_member(actor.index, actor.data)
	_card_actor[next] = actor
	next.fade_in()


## Mirage's verbalised text (spell words, food noises): floats over the speaker's name for SPEECH_S.
func speak(actor: Actor, text: String, color: Color) -> void:
	if _speech.has(actor) and is_instance_valid(_speech[actor]):
		_speech[actor].queue_free()
	var label := Label.new()
	var settings: LabelSettings = NAME_TAG.duplicate()
	settings.font_color = color
	label.label_settings = settings
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	_speech[actor] = label
	get_tree().create_timer(SPEECH_S).timeout.connect(func() -> void:
		if is_instance_valid(label):
			label.queue_free()
		if _speech.get(actor) == label:
			_speech.erase(actor))


## A local message over the speaker: their name (coloured per Settings "Show local messages") and the text;
## "Off" shows none.
func say(actor: Actor, text: String) -> void:
	_clear_bubble(actor)
	var mode := Settings.choice("local_message")
	if mode == Settings.Local.OFF:
		return
	var name_color := Color.YELLOW
	if mode == Settings.Local.NEUTRAL:
		name_color = NEUTRAL_NAME
	elif mode == Settings.Local.CLASS:
		name_color = CLASS_COLORS.get(actor.vocation, Color.YELLOW)
	var bubble := PanelContainer.new()
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = "[color=#%s]%s:[/color] %s" % [name_color.to_html(false), actor.display_name.replace("[", "[lb]"),
			text.replace("[", "[lb]")]
	var line := "%s: %s" % [actor.display_name, text]
	label.custom_minimum_size.x = minf(BUBBLE_WIDTH, label.get_theme_font("normal_font").get_string_size(
			line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("normal_font_size")).x + 2.0)
	bubble.add_child(label)
	add_child(bubble)
	_bubbles[actor] = bubble
	get_tree().create_timer(Constants.CHAT_BUBBLE_TIME).timeout.connect(_expire_bubble.bind(bubble))


func _process(delta: float) -> void:
	# World to this layer's own coordinates: the camera transform, undone by the PixelLayer scale.
	var to_screen := get_canvas_transform().affine_inverse() * get_viewport().get_canvas_transform()
	_update_popups(delta, to_screen)
	var placed: Array[Rect2] = []
	# Lower actors first, so the tag nearest the camera keeps its spot and others stack above it.
	var actors := _tags.keys()
	actors.sort_custom(func(a: Actor, b: Actor) -> bool: return a.global_position.y > b.global_position.y)
	for actor: Actor in actors:
		var tag := _tags[actor]
		# A Mirage body is a nameless entity: a dead monster's tag goes with its life (players keep theirs).
		var shown := actor.is_visible_in_tree()
		tag.visible = shown and not (actor.life == "dead" and actor.kind != "player") and _shows_name(actor)
		var head := to_screen * (actor.global_position + Vector2(0, -Actor.HEAD_HEIGHT))
		var bar: ProgressBar = _bars.get(actor)
		var bar_room := bar.size.y + 2.0 if bar != null else 0.0
		# The tag and its HP bar move as one block, so a bar never covers a neighbour's name.
		var block_size := Vector2(maxf(tag.size.x, bar.size.x if bar != null else 0.0), tag.size.y + bar_room)
		var block := Rect2((head - Vector2(block_size.x * 0.5, block_size.y + GAP)).round(), block_size)
		if tag.visible:
			block = _unstacked(block, placed)
			placed.append(block)
		var rect := Rect2(Vector2(roundf(block.get_center().x - tag.size.x * 0.5), block.position.y), tag.size)
		tag.position = rect.position
		if _emotes.has(actor):
			var emote := _emotes[actor]
			emote.visible = tag.visible
			emote.position = (rect.position + Vector2(-emote.size.x - 2.0, (rect.size.y - emote.size.y) * 0.5)).round()
		if bar != null:
			bar.visible = shown and actor.life == "alive" and _shows_bar(actor)
			bar.max_value = maxi(actor.max_hp, 1)
			bar.value = actor.hp
			bar.position = Vector2(roundf(rect.get_center().x - bar.size.x * 0.5), rect.end.y + 1.0)
		var top := tag.position.y - GAP
		if _speech.has(actor) and is_instance_valid(_speech[actor]):
			var words: Label = _speech[actor]
			words.visible = shown
			words.position = Vector2(head.x - words.size.x * 0.5, top - words.size.y).round()
			top = words.position.y - GAP
		if _bubbles.has(actor):
			var bubble := _bubbles[actor]
			bubble.position = _clamped(Vector2(head.x - bubble.size.x * 0.5, top - bubble.size.y), bubble.size)
			top = bubble.position.y - GAP
		for card in _cards:
			if card.visible and _card_actor.get(card) == actor:
				var card_size := card.size * card.scale
				card.position = _clamped(Vector2(head.x - card_size.x * 0.5, top - card_size.y), card_size)


func _update_popups(delta: float, to_screen: Transform2D) -> void:
	for popup_entry in _popups.duplicate():
		popup_entry.age += delta
		var label: Label = popup_entry.label
		var t := minf(popup_entry.age / Constants.DMG_RISE_S, 1.0)
		var screen: Vector2 = to_screen * ((popup_entry.world as Vector2) - Vector2(0, Constants.DMG_RISE_PX * t))
		label.position = (screen - Vector2(label.size.x * 0.5, label.size.y)).round()
		if popup_entry.age >= Constants.DMG_RISE_S + float(popup_entry.hold):
			label.queue_free()
			_popups.erase(popup_entry)


## Mirage pins every name over its own creature and lets them overlap; here a name block (tag and HP bar)
## that would touch one already placed this frame climbs straight above it instead, still centred on its
## own creature, so side-by-side monsters read as a staircase of names rather than one run-on line.
func _unstacked(rect: Rect2, placed: Array[Rect2]) -> Rect2:
	const MAX_PASSES := 12
	for pass_index in MAX_PASSES:
		var overlap: Variant = _first_overlap(rect, placed)
		if overlap == null:
			return rect
		var other: Rect2 = overlap
		rect.position.y = other.position.y - rect.size.y - 1.0
	return rect


func _first_overlap(rect: Rect2, placed: Array[Rect2]) -> Variant:
	for other in placed:
		if rect.grow_individual(TAG_SPACING, 0, TAG_SPACING, 0).intersects(other):
			return other
	return null


func _clamped(pos: Vector2, item_size: Vector2) -> Vector2:
	var limit := size - item_size - Vector2.ONE * SCREEN_MARGIN
	return pos.clamp(Vector2.ONE * SCREEN_MARGIN, limit.max(Vector2.ONE * SCREEN_MARGIN)).round()


## Bound to the bubble only: its actor may already be freed when the timer fires.
## The bubble may already be gone (a newer line replaced it, or its speaker left): untyped on purpose.
func _expire_bubble(bubble: Variant) -> void:
	if not is_instance_valid(bubble):
		return
	for actor: Variant in _bubbles.keys():
		if _bubbles[actor] == bubble:
			_bubbles.erase(actor)
			(bubble as Node).queue_free()
			return


## Settings "Show names for" / "Show my name".
func _shows_name(actor: Actor) -> bool:
	if actor == local:
		return Settings.flag("player_name")
	match Settings.choice("show_names"):
		Settings.Who.TARGET:
			return actor == target
		Settings.Who.OTHERS:
			return actor == target or actor.kind == "mob"
	return true


## Settings "Show health bars for" / "Show my HP bar".
func _shows_bar(actor: Actor) -> bool:
	if actor == local:
		return Settings.flag("player_hp_bar")
	match Settings.choice("show_health_bars"):
		Settings.Who.TARGET:
			return actor == target
		Settings.Who.OTHERS:
			return actor.hp < actor.max_hp
	return true


## Mirage's name tags: the map font with a black edge, so they read over any ground.
static func _tag_settings() -> LabelSettings:
	var settings := LabelSettings.new()
	settings.font = MAP_FONT
	settings.font_size = TAG_FONT_SIZE
	settings.font_color = Color.WHITE
	settings.shadow_color = Color.BLACK
	settings.shadow_size = 2
	settings.shadow_offset = Vector2.ZERO
	return settings


func _clear_bubble(actor: Actor) -> void:
	if _bubbles.has(actor):
		_bubbles[actor].queue_free()
		_bubbles.erase(actor)
