class_name MemberCard
extends PanelContainer
## Small card above a member's head: pixelated face, name, NIM and role — all four are required (R-20).

var member_index := -1
var _tween: Tween

@onready var _face: TextureRect = %Face
@onready var _name_label: Label = %NameLabel
@onready var _nim_label: Label = %NimLabel
@onready var _role_label: Label = %RoleLabel


func _ready() -> void:
	_face.custom_minimum_size = Vector2.ONE * Constants.FACE_SIZE * Constants.CARD_FACE_SCALE
	modulate.a = 0.0
	hide()


func set_member(index: int, data: Dictionary) -> void:
	member_index = index
	_face.texture = load(data.face) if ResourceLoader.exists(data.face) else null
	_name_label.text = data.name
	_nim_label.text = "NIM %s" % data.nim
	_role_label.text = data.role
	reset_size()


func fade_in() -> void:
	show()
	_fade_to(1.0)


func fade_out() -> void:
	if visible:
		_fade_to(0.0).tween_callback(_on_faded_out)


func is_active() -> bool:
	return visible and member_index >= 0


func _on_faded_out() -> void:
	hide()
	member_index = -1


func _fade_to(alpha: float) -> Tween:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", alpha, Constants.CARD_FADE)
	return _tween
