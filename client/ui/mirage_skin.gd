class_name MirageSkin
extends RefCounted
## Mirage Realms' own menu skin, rebuilt from the client's uiskin.json and graphics.atlas: the same
## 9-patch panes and buttons (splits copied from the atlas), Droid Sans 18 from defaultfont.fnt, and the
## libGDX named colours the client paints its text with. Images live in assets/mirage/ui (sync_assets.py).

const UI_PATH := "res://assets/mirage/ui/%s.png"
const FONT_PATH := "res://assets/mirage/ui/defaultfont.fnt"
const FONT_SIZE := 18

# libGDX Color constants, as the Mirage client uses them.
const WHITE := Color(1, 1, 1)
const YELLOW := Color(1, 1, 0)
const GOLD := Color(1, 0.843, 0)
const ORANGE := Color(1, 0.647, 0)
const SKY := Color(0.529, 0.808, 0.922)
const LIME := Color(0.196, 0.804, 0.196)
const GREEN := Color(0, 1, 0)
const RED := Color(1, 0.25, 0.25)
const LIGHT_GRAY := Color(0.75, 0.75, 0.75)
const GRAY := Color(0.5, 0.5, 0.5)
## Selected spell card: the pane tinted yellow under a yellow frame (sampled from the client).
const HIGHLIGHT_FILL := Color(0.22, 0.22, 0, 0.9)
const CYAN := Color(0, 1, 1)
const SALMON := Color(0.98, 0.502, 0.447)

# v0.9 windows, sampled from docs/reference/mirage-ui (Equipment / C, Stats / Z, Inventory / I).
const TITLE_BG := Color8(43, 42, 42)
const BODY := Color8(58, 58, 58)
const WARM_BODY := Color8(73, 72, 71)
const BAND_TEAL := Color8(15, 73, 73)
const TAB_STRIP := Color8(61, 35, 35)
const CURRENCY_STRIP := Color8(45, 62, 68)
const FOOTER_OLIVE := Color8(52, 57, 10)
## Row labels ("Attack Power") and the green "+" of bonus rows.
const LABEL_YELLOW := Color8(232, 240, 118)
const PLUS_GREEN := Color8(0, 220, 0)
## Per window: frame colour, title colour, icon (assets/mirage/ui) and body. Equipment, Stats and
## Inventory are sampled; the rest are picked to sit with them.
const WINDOWS: Dictionary[String, Dictionary] = {
	"equipment": {"frame": Color8(37, 161, 32), "title": Color(0, 1, 0), "icon": "equipment"},
	"stats": {"frame": Color8(160, 97, 88), "title": SALMON, "icon": "skills", "body": WARM_BODY},
	"inventory": {"frame": Color8(99, 135, 147), "title": SKY, "icon": "backpack"},
	"skills": {"frame": Color8(122, 96, 160), "title": Color8(190, 160, 255), "icon": "blank-rune"},
	"journal": {"frame": Color8(170, 140, 80), "title": GOLD, "icon": "scroll"},
	"shop": {"frame": Color8(184, 150, 50), "title": YELLOW, "icon": "shop"},
	"bank": {"frame": Color8(99, 135, 147), "title": SKY, "icon": "gold"},
	"loot": {"frame": Color8(150, 110, 60), "title": YELLOW, "icon": "loot"},
	"appearance": {"frame": Color8(176, 90, 140), "title": Color8(255, 170, 220), "icon": "appearance"},
	"settings": {"frame": Color8(110, 110, 110), "title": LIGHT_GRAY, "icon": "check-on"},
	"target": {"frame": Color8(150, 45, 45), "title": YELLOW, "icon": "combat"},
	"party": {"frame": Color8(70, 130, 180), "title": SKY, "icon": "emote-12", "trim": true},
	"trade": {"frame": Color8(184, 150, 50), "title": GOLD, "icon": "emote-2", "trim": true},
}

## Atlas splits as [left, right, top, bottom] and padding where the atlas gives one.
const SPLITS: Dictionary[String, Array] = {
	"translucent-pane": [1, 1, 1, 1], "more-translucent-pane": [1, 1, 1, 1], "translucent-pane-light": [1, 1, 1, 1],
	"tooltip-pane": [1, 1, 1, 1], "default-pane": [1, 1, 1, 1], "default-pane-white": [1, 1, 1, 1],
	"default-round": [5, 5, 5, 4], "default-round-down": [5, 5, 5, 4], "default-round-large": [5, 5, 5, 4],
	"default-scroll": [2, 2, 2, 2], "default-slider": [2, 2, 2, 2], "textfield": [3, 3, 3, 3],
	"square-button": [6, 6, 4, 4], "square-button-selection": [6, 6, 4, 4],
}

static var _theme: Theme
static var _font: Font
static var _trimmed: Dictionary[String, Texture2D] = {}


static func font() -> Font:
	if _font == null:
		_font = load(FONT_PATH)
	return _font


static func texture(name: String) -> Texture2D:
	return load(UI_PATH % name)


## A skin image cut down to its drawn pixels: the emotes sit in a corner of their 16 px cell.
static func trimmed(name: String) -> Texture2D:
	if not _trimmed.has(name):
		var cut := AtlasTexture.new()
		cut.atlas = texture(name)
		cut.region = Rect2(cut.atlas.get_image().get_used_rect())
		_trimmed[name] = cut
	return _trimmed[name]


## A 9-patch from the skin; `pad` is the content margin on every side (the splits when -1).
static func pane(name: String, pad: float = -1.0) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = texture(name)
	var split: Array = SPLITS.get(name, [0, 0, 0, 0])
	box.texture_margin_left = split[0]
	box.texture_margin_right = split[1]
	box.texture_margin_top = split[2]
	box.texture_margin_bottom = split[3]
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		box.set_content_margin(side, pad if pad >= 0.0 else float(split[side_index(side)]))
	return box


static func side_index(side: Side) -> int:
	return {SIDE_LEFT: 0, SIDE_RIGHT: 1, SIDE_TOP: 2, SIDE_BOTTOM: 3}[side]


## The selected-card frame: Mirage draws a 2 px yellow border over a yellow-tinted pane.
static func highlight(pad: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = HIGHLIGHT_FILL
	box.border_color = YELLOW
	box.set_border_width_all(2)
	box.set_content_margin_all(pad)
	return box


## The v0.9 window frame: 1 px black, 3 px `frame` colour, 1 px black, around the body.
static func frame(frame_color: Color, body: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = body
	box.border_color = frame_color
	box.set_border_width_all(3)
	box.shadow_color = Color.BLACK
	box.shadow_size = 1
	box.set_expand_margin_all(1)
	box.set_content_margin_all(4)
	return box


## A full-width band (title bar, teal section heading, strips) with black lines above and below.
static func band(color: Color, pad: float = 6.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = Color.BLACK
	box.border_width_top = 1
	box.border_width_bottom = 1
	box.content_margin_left = pad + 2.0
	box.content_margin_right = pad
	box.content_margin_top = pad * 0.5
	box.content_margin_bottom = pad * 0.5
	return box


static func icon(tex: Texture2D, px: int) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2.ONE * px
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## A v0.9 hotkey: a dark icon well inside a grey rim with a lighter top edge (sampled); green when
## hovered or active.
static func hotkey_frame(active: bool = false) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color8(21, 21, 21)
	box.border_color = Color(0, 0.55, 0) if active else Color8(56, 56, 56)
	box.set_border_width_all(4)
	box.border_width_top = 5
	box.set_corner_radius_all(4)
	box.shadow_color = Color8(88, 88, 88) if not active else Color(0, 0.8, 0)
	box.shadow_size = 1
	return box


## The red X on a dark square at the right of every v0.9 title bar.
static func close_button(action: Callable) -> Button:
	var b := Button.new()
	b.icon = texture("close")
	b.expand_icon = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(24, 24)
	var square := StyleBoxFlat.new()
	square.bg_color = Color8(52, 50, 50)
	square.set_corner_radius_all(2)
	square.set_content_margin_all(4)
	var hover := square.duplicate() as StyleBoxFlat
	hover.bg_color = Color8(80, 60, 60)
	for state in ["normal", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, square)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.pressed.connect(func() -> void:
		Audio.play("click")
		action.call())
	return b


static func label(text: String, color: Color = WHITE, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_color_override("font_color", color)
	return l


## The theme every menu control inherits from WindowHost.
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = FONT_SIZE
	t.set_color("font_color", "Label", WHITE)
	for state in ["normal", "hover", "focus"]:
		t.set_stylebox(state, "Button", pane("default-round", 6.0))
	t.set_stylebox("pressed", "Button", pane("default-round-down", 6.0))
	t.set_stylebox("disabled", "Button", pane("default-round-down", 6.0))
	t.set_color("font_color", "Button", WHITE)
	t.set_color("font_hover_color", "Button", YELLOW)
	t.set_color("font_focus_color", "Button", YELLOW)
	t.set_color("font_pressed_color", "Button", RED)
	t.set_color("font_disabled_color", "Button", GRAY)
	t.set_stylebox("panel", "PanelContainer", pane("translucent-pane", 8.0))
	t.set_stylebox("panel", "TooltipPanel", pane("tooltip-pane", 6.0))
	t.set_color("font_color", "TooltipLabel", WHITE)
	t.set_font("font", "TooltipLabel", font())
	t.set_font_size("font_size", "TooltipLabel", FONT_SIZE)
	t.set_stylebox("normal", "LineEdit", pane("textfield", 4.0))
	t.set_stylebox("focus", "LineEdit", pane("textfield", 4.0))
	t.set_stylebox("scroll", "VScrollBar", pane("default-scroll"))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(state, "VScrollBar", pane("default-round-large"))
	var bar_back := pane("default-pane", 0.0)
	var bar_fill := pane("default-pane-white", 0.0)
	bar_fill.modulate_color = YELLOW
	t.set_stylebox("background", "ProgressBar", bar_back)
	t.set_stylebox("fill", "ProgressBar", bar_fill)
	_theme = t
	return t
