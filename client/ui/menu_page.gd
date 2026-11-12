class_name MenuPage
extends PanelContainer
## A Mirage Realms v0.9 window ("Equipment / C"): 1 px black, a 3 px frame in the window's colour, 1 px
## black, then a dark title bar with the window's icon, its name in the frame's title colour, "/ key" in
## grey and a close button, over the body. Drag it by the title bar; it remembers where it was for the
## session. Sections below the first get a teal band with a cyan heading, as Stats does.

signal closed

const MARGIN := 4.0
## Window id -> last position, kept for the session only.
static var _positions: Dictionary[String, Vector2] = {}

var page_id := ""
## Where the window first opens (returns a Vector2, or null for the screen centre); set by WindowHost.
var home := func() -> Variant: return null
## Body of the window; subclasses fill it (and may add_section for more).
var content: VBoxContainer
var _box := VBoxContainer.new()
var _title := Label.new()
var _dragging := false
var _drag_offset := Vector2.ZERO


## `key` is the hotkey shown after the name ("" for windows an NPC opens); `look` is a MirageSkin.WINDOWS id.
func _init(id: String, title: String, key: String = "", look: String = "", min_width: float = 0.0) -> void:
	page_id = id
	name = id.capitalize().replace(" ", "") + "Window"
	custom_minimum_size.x = min_width
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style: Dictionary = MirageSkin.WINDOWS.get(look if not look.is_empty() else id, MirageSkin.WINDOWS.inventory)
	add_theme_stylebox_override("panel", MirageSkin.frame(style.frame, style.get("body", MirageSkin.BODY)))
	_box.add_theme_constant_override("separation", 0)
	add_child(_box)
	_box.add_child(_title_bar(style, title, key))
	content = _body()
	hide()


func set_title(text: String) -> void:
	_title.text = text


## A teal band with a cyan heading (and optional icon), then the box below it.
func add_section(title: String, icon: Texture2D = null) -> VBoxContainer:
	var band := PanelContainer.new()
	band.add_theme_stylebox_override("panel", MirageSkin.band(MirageSkin.BAND_TEAL))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	if icon != null:
		row.add_child(MirageSkin.icon(icon, 16))
	row.add_child(MirageSkin.label(title, MirageSkin.CYAN))
	band.add_child(row)
	_box.add_child(band)
	return _body()


## A full-width strip in `color` (currency row, footer), returned so callers can fill it.
func add_strip(color: Color) -> HBoxContainer:
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", MirageSkin.band(color))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	strip.add_child(row)
	_box.add_child(strip)
	return row


## Shows or hides a section made by add_section, its band included.
func set_section_visible(body: VBoxContainer, shown: bool) -> void:
	var margin := body.get_parent() as Control
	margin.visible = shown
	(_box.get_child(margin.get_index() - 1) as Control).visible = shown


func open() -> void:
	var first_open := not visible
	show()
	reset_size()
	move_to_front()
	var view := get_viewport_rect().size
	var start: Vector2 = ((view - size) * 0.5).round() if home.call() == null else home.call()
	position = _clamped(_positions.get(page_id, start))
	if first_open:
		Audio.play("window")


func close() -> void:
	if not visible:
		return
	_positions[page_id] = position
	# A focused slot would keep eating Space and Enter after its window is gone.
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()
	hide()
	closed.emit()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func place(at: Vector2) -> void:
	position = _clamped(at)


## Rebuilds the first section; subclasses call this from refresh() and then fill `content`.
func clear_content() -> void:
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()


func _title_bar(style: Dictionary, title: String, key: String) -> Control:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", MirageSkin.band(MirageSkin.TITLE_BG, 6.0))
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.gui_input.connect(_on_bar_input)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(row)
	if style.has("icon"):
		var picture := MirageSkin.trimmed(style.icon) if style.get("trim", false) else MirageSkin.texture(style.icon)
		row.add_child(MirageSkin.icon(picture, 16))
	_title.text = title
	_title.add_theme_color_override("font_color", style.title)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_title)
	if not key.is_empty():
		var hotkey := MirageSkin.label("/ " + key, MirageSkin.LIGHT_GRAY)
		hotkey.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(hotkey)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	row.add_child(MirageSkin.close_button(close))
	return bar


func _body() -> VBoxContainer:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	_box.add_child(margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	margin.add_child(body)
	return body


func _on_bar_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		_drag_offset = get_global_mouse_position() - global_position
		move_to_front()
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		position = _clamped(get_global_mouse_position() - _drag_offset)
		accept_event()


func _clamped(pos: Vector2) -> Vector2:
	var limit := get_viewport_rect().size - size - Vector2.ONE * MARGIN
	return pos.clamp(Vector2.ONE * MARGIN, limit.max(Vector2.ONE * MARGIN)).round()


static func label(text: String, color: Color = MirageSkin.WHITE) -> Label:
	return MirageSkin.label(text, color)


static func button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void:
		Audio.play("click")
		action.call())
	return b


## A vertical scroll area of `view` size inside `parent`; returns the box to fill.
static func scroll_box(parent: Control, view: Vector2) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = view
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)
	return box


## Wraps a fixed-size control (a slot grid) so it sits centred in its section.
static func centred(control: Control) -> CenterContainer:
	var box := CenterContainer.new()
	box.add_child(control)
	return box
