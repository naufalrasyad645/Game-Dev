class_name TargetWindow
extends MenuPage
## Mirage's Target window (click your current target again): the creature's name and picture, then
## "Resistances": every element it does not take normally, its icon and the percentage, green where it
## takes extra damage and red where it resists (client CzFlqirRObv).

## Client element order and icons (element-0 .. element-7).
const ELEMENTS: Array[String] = ["physical", "fire", "energy", "nature", "ice", "death", "holy", "mana"]
const PICTURE := 100.0
const WEAK := Color.GREEN
const STRONG := Color.RED

var _name := MenuPage.label("")
var _picture := TextureRect.new()
var _level := MenuPage.label("", MirageSkin.LIGHT_GRAY)
var _rows := GridContainer.new()


func _init() -> void:
	super("target", "Target", "", "target", 220.0)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_name)
	_picture.custom_minimum_size = Vector2.ONE * PICTURE
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	content.add_child(MenuPage.centred(_picture))
	_level.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_level)
	_rows.columns = 3
	_rows.add_theme_constant_override("h_separation", 8)
	content.add_child(MenuPage.centred(_rows))
	var actions := add_strip(MirageSkin.BAND_TEAL)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_child(MenuPage.button("Close", close))


func show_actor(actor: Actor) -> void:
	_name.text = actor.display_name
	_level.text = "Level %d   %d / %d HP" % [actor.level, actor.hp, actor.max_hp]
	var strip := actor.strip()
	var frame := MirageSprite.frame_size(strip)
	var picture := AtlasTexture.new()
	picture.atlas = strip
	picture.region = Rect2(0, 0, frame, frame)
	_picture.texture = picture
	for child in _rows.get_children():
		child.queue_free()
	var any := false
	for i in ELEMENTS.size():
		var value := float(actor.resist.get(ELEMENTS[i], 0.0))
		if is_zero_approx(value):
			continue
		if not any:
			var heading := MenuPage.label("Resistances", MirageSkin.YELLOW)
			_rows.add_child(heading)
			_rows.add_child(Control.new())
			_rows.add_child(Control.new())
			any = true
		_rows.add_child(MirageSkin.icon(MirageSkin.texture("element-%d" % i), 16))
		_rows.add_child(MenuPage.label(ELEMENTS[i].capitalize()))
		_rows.add_child(MenuPage.label("%s%%" % str(snappedf(value * 100.0, 0.1)), STRONG if value > 0.0 else WEAK))
	open()
