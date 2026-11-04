class_name AccountStore
extends RefCounted
## Akun (email + password) dan tiga slot hero, hanya dipegang authority (server VM, atau PC sendiri saat
## Offline). Password disimpan sebagai PBKDF2-HMAC-SHA256 dengan salt acak, tidak pernah teks biasa.

const PATH := "user://%saccounts.json"
## Akun tim (miragerealms@gmail.com): slotnya tiga anggota tim, hash dibuat di luar game.
const SEED_PATH := "res://net/seed_account.json"
const SLOTS := 3
const ITERATIONS := 10000
const SALT_BYTES := 16
const PASSWORD_MIN := 6
const PASSWORD_MAX := 64
const NAME_MIN := 3
const NAME_MAX := 16
const GENDERS: Array[String] = ["male", "female"]

## Tes memakai prefix lain supaya akun asli tidak tersentuh.
static var prefix := ""

## email -> {salt, hash, iterations, heroes: [hero id atau ""] x SLOTS}
var _accounts: Dictionary = {}


func _init() -> void:
	var path := PATH % prefix
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			_accounts = parsed.get("accounts", {})
	_seed()


## "" kalau berhasil, selain itu pesan untuk pemain.
func sign_up(email: String, password: String) -> String:
	email = normalize(email)
	if not is_email(email):
		return "Enter a valid email address."
	if password.length() < PASSWORD_MIN or password.length() > PASSWORD_MAX:
		return "Password must be %d to %d characters." % [PASSWORD_MIN, PASSWORD_MAX]
	if _accounts.has(email):
		return "An account with this email already exists."
	var salt := Crypto.new().generate_random_bytes(SALT_BYTES)
	var heroes: Array = []
	heroes.resize(SLOTS)
	heroes.fill("")
	_accounts[email] = {"salt": salt.hex_encode(), "hash": hash_password(password, salt, ITERATIONS),
		"iterations": ITERATIONS, "heroes": heroes}
	_write()
	return ""


func log_in(email: String, password: String) -> String:
	var account: Dictionary = _accounts.get(normalize(email), {})
	if account.is_empty():
		return "Wrong email or password."
	var digest := hash_password(password, str(account.salt).hex_decode(), int(account.iterations))
	return "" if _same(digest, str(account.hash)) else "Wrong email or password."


## Tiga slot untuk Hero Selection; slot kosong = {}.
func heroes(email: String) -> Array:
	var result: Array = []
	var account: Dictionary = _accounts.get(normalize(email), {})
	for slot in SLOTS:
		var id := str((account.get("heroes", []) as Array)[slot]) if account.has("heroes") else ""
		result.append(_summary(id) if not id.is_empty() else {})
	return result


## Hero di slot itu milik akun ini, atau {} kalau bukan.
func hero_of(email: String, slot: int) -> Dictionary:
	if slot < 0 or slot >= SLOTS:
		return {}
	return heroes(email)[slot]


func create_hero(email: String, slot: int, hero_name: String, class_id: String, gender: String) -> String:
	email = normalize(email)
	var account: Dictionary = _accounts.get(email, {})
	if account.is_empty():
		return "Log in first."
	if slot < 0 or slot >= SLOTS or not str(account.heroes[slot]).is_empty():
		return "That slot is already taken."
	hero_name = hero_name.strip_edges()
	var name_error := check_name(hero_name)
	if not name_error.is_empty():
		return name_error
	if _name_taken(hero_name):
		return "That name is already taken."
	if Db.klass(class_id).is_empty():
		return "Pick a vocation."
	if not GENDERS.has(gender):
		return "Pick male or female."
	var id := "h_%s" % Crypto.new().generate_random_bytes(6).hex_encode()
	SaveStore.write_meta(id, {"name": hero_name, "class": class_id, "gender": gender})
	account.heroes[slot] = id
	_write()
	return ""


static func check_name(hero_name: String) -> String:
	if hero_name.length() < NAME_MIN or hero_name.length() > NAME_MAX:
		return "Name must be %d to %d characters." % [NAME_MIN, NAME_MAX]
	var allowed := RegEx.create_from_string("^[A-Za-z]+( [A-Za-z]+)*$")
	if allowed.search(hero_name) == null:
		return "Name may only use letters and single spaces."
	return ""


static func normalize(email: String) -> String:
	return email.strip_edges().to_lower()


static func is_email(email: String) -> bool:
	return email.length() <= 64 and RegEx.create_from_string("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$").search(email) != null


## PBKDF2-HMAC-SHA256, satu blok 32 byte, hasil hex.
static func hash_password(password: String, salt: PackedByteArray, iterations: int) -> String:
	var key := password.to_utf8_buffer()
	var first := salt.duplicate()
	first.append_array(PackedByteArray([0, 0, 0, 1]))
	var u := _hmac(key, first)
	var out := u.duplicate()
	for i in iterations - 1:
		u = _hmac(key, u)
		for j in out.size():
			out[j] = out[j] ^ u[j]
	return out.hex_encode()


static func _hmac(key: PackedByteArray, message: PackedByteArray) -> PackedByteArray:
	var ctx := HMACContext.new()
	ctx.start(HashingContext.HASH_SHA256, key)
	ctx.update(message)
	return ctx.finish()


# bandingkan tanpa berhenti di byte pertama yang beda
static func _same(a: String, b: String) -> bool:
	if a.length() != b.length():
		return false
	var diff := 0
	for i in a.length():
		diff |= a.unicode_at(i) ^ b.unicode_at(i)
	return diff == 0


func _summary(id: String) -> Dictionary:
	var save := SaveStore.load_save(id)
	var member := Members.index_of(id)
	var team: Dictionary = Members.load_all()[member] if member >= 0 else {}
	var class_id := str(save.get("class", team.get("class", "knight")))
	var gender := str(save.get("gender", team.get("gender", "male")))
	var look: Dictionary = save.get("look", {})
	return {
		"id": id,
		"name": str(save.get("name", team.get("name", id))),
		"class": class_id,
		"gender": gender,
		"level": clampi(int(save.get("level", 1)), 1, Constants.LEVEL_CAP),
		"look": look if not look.is_empty() else Outfits.default_look(class_id, gender),
		"member": member,
	}


func _name_taken(hero_name: String) -> bool:
	var wanted := hero_name.to_lower()
	for email: String in _accounts:
		for id: Variant in _accounts[email].get("heroes", []):
			if not str(id).is_empty() and str(_summary(str(id)).name).to_lower() == wanted:
				return true
	return false


func _seed() -> void:
	if not FileAccess.file_exists(SEED_PATH):
		return
	var seed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SEED_PATH))
	if not seed is Dictionary or _accounts.has(str(seed.email)):
		return
	_accounts[str(seed.email)] = {"salt": str(seed.salt), "hash": str(seed.hash), "iterations": int(seed.iterations),
		"heroes": (seed.heroes as Array).duplicate()}
	_write()


func _write() -> void:
	var file := FileAccess.open(PATH % prefix, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"accounts": _accounts}, "\t"))
