class_name Outfits
## Mirage Realms appearance (shared/data/outfits.json, built from the client's enums by
## tools/build_outfits.py). A look is four 11-frame sheets sharing one frame, as the client draws them:
## back item, body (tinted), skin, head (hair or hat, tinted); the back item goes on top only facing north.
## Shared by client and server: the server checks every change against the same unlock rules.

const PATH := "res://shared/data/outfits.json"
const SPRITE_PATH := "res://assets/mirage/sprites/sprite-%d.png"
const NONE := -1
const SLOTS: Array[String] = ["head", "body", "back"]
## Default hair colour (palette "b46c04", brown as on the wiki's vocation sprites); Shaman beards stay white.
const DEFAULT_HAIR := "b46c04"
const WHITE := "ffffff"
const GENDERS: Array[String] = ["male", "female"]

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func colours() -> Array:
	return data().get("colours", [])


static func sprite_path(sprite: int) -> String:
	return "" if sprite < 0 else SPRITE_PATH % sprite


static func entries(slot: String) -> Array:
	return data().get("bodies" if slot == "body" else slot + "s", [])


## The look a new character of this vocation and gender starts with (client creation defaults).
static func default_look(class_id: String, gender: String) -> Dictionary:
	var shaman := class_id == "shaman"
	var heads: Dictionary = data().get("default_heads", {})
	var body := NONE
	for entry: Dictionary in entries("body"):
		if (entry.classes as Array).has(class_id):
			body = int(entry.sprite)
			break
	return {
		"body": body,
		"skin": int(data().get("skins", {}).get("shaman" if shaman else "default", 0)),
		"head": int(heads.get(("shaman_" if shaman else "") + _gender(gender), NONE)),
		"back": NONE,
		"body_colour": str(data().get("class_colours", {}).get(class_id, WHITE)),
		"head_colour": WHITE if shaman else DEFAULT_HAIR,
	}


## Whether `entry` (a head, body or back row) is open to this character. `skills` maps skill -> level.
static func unlocked(slot: String, entry: Dictionary, class_id: String, gender: String, level: int, skills: Dictionary) -> bool:
	var classes: Array = entry.get("classes", [])
	if not classes.is_empty() and not classes.has(class_id):
		return false
	if slot == "head" and str(entry.get("gender", "any")) not in ["any", _gender(gender)]:
		return false
	if level < int(entry.get("level", 0)):
		return false
	for skill: String in Constants.SKILLS:
		if int(skills.get(skill, 0)) < int(entry.get(skill, 0)):
			return false
	return true


static func options(slot: String, class_id: String, gender: String, level: int, skills: Dictionary) -> Array:
	return entries(slot).filter(func(entry: Dictionary) -> bool:
		return unlocked(slot, entry, class_id, gender, level, skills))


## A checked copy of `wanted`, or {} when any part is locked or not a Mirage outfit or colour. Skin and
## the back item are never tinted; "no back item" is always allowed.
static func validated(wanted: Dictionary, class_id: String, gender: String, level: int, skills: Dictionary) -> Dictionary:
	var look := default_look(class_id, gender)
	for slot in SLOTS:
		var sprite := int(wanted.get(slot, NONE))
		if slot == "back" and sprite == NONE:
			look.back = NONE
			continue
		var found := false
		for entry: Dictionary in entries(slot):
			if int(entry.sprite) == sprite and unlocked(slot, entry, class_id, gender, level, skills):
				found = true
				break
		if not found:
			return {}
		look[slot] = sprite
	for key in ["body_colour", "head_colour"]:
		var colour := str(wanted.get(key, "")).to_lower().trim_prefix("#")
		# The palette, or the colour this vocation starts with (class colours sit outside the palette).
		if not colours().has(colour) and colour != str(look[key]):
			return {}
		look[key] = colour
	return look


static func _gender(gender: String) -> String:
	return gender if GENDERS.has(gender) else "male"
