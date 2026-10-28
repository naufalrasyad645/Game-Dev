class_name Member
extends Actor
## A teammate standing in the world. Its card is driven by Proximity.

var data: Dictionary
var index := -1


func setup_member(member_index: int, member: Dictionary) -> void:
	index = member_index
	data = member
	setup(member.name, null)
	# Built like a Mirage character of the member's vocation and gender (shared/outfits.gd).
	set_look(Outfits.default_look(str(member.get("class", "knight")), str(member.get("gender", "male"))))


func look_at_cell(target: Vector2i) -> void:
	var delta := target - cell
	if delta == Vector2i.ZERO:
		return
	if absi(delta.x) > absi(delta.y):
		face(Vector2i(signi(delta.x), 0))
	else:
		face(Vector2i(0, signi(delta.y)))
