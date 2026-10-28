class_name PinnedPanel
extends PanelContainer
## Full member panel, bottom-centre (spec §6 PINNED): face at 4x, name, NIM, role and one personal line.

var _tween: Tween

@onready var _face: TextureRect = %Face
@onready var _name_label: Label = %NameLabel
@onready var _nim_label: Label = %NimLabel
@onready var _role_label: Label = %RoleLabel
@onready var _detail_label: Label = %DetailLabel


func _ready() -> void:
	_face.custom_minimum_size = Vector2.ONE * Constants.FACE_SIZE * Constants.PANEL_FACE_SCALE
	modulate.a = 0.0
	hide()


func open(data: Dictionary) -> void:
	_face.texture = load(data.face) if ResourceLoader.exists(data.face) else null
	_name_label.text = data.name
	_nim_label.text = "NIM %s" % data.nim
	_role_label.text = data.role
	_detail_label.text = data.get("detail", "")
	show()
	_fade_to(1.0)


func close() -> void:
	if visible:
		_fade_to(0.0).tween_callback(hide)


func _fade_to(alpha: float) -> Tween:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", alpha, Constants.CARD_FADE)
	return _tween
