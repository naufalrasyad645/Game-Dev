extends Node
## Buat sertifikat DTLS server sekali: res://net/server.crt (masuk repo) + kunci privat (jangan di-commit).
## Run: godot --headless --path . res://tools/make_server_cert.tscn [-- <key out path>]
## Kunci default ke user://server.key; salin ke user:// mesin server (VM) juga.

const VALID_YEARS := 10


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var key_path := args[0] if not args.is_empty() else Net.KEY_PATH
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	var now := Time.get_datetime_dict_from_system(true)
	var from := "%04d%02d%02d000000" % [now.year, now.month, now.day]
	var to := "%04d%02d%02d000000" % [now.year + VALID_YEARS, now.month, now.day]
	var cert := crypto.generate_self_signed_certificate(key, "CN=%s,O=Mirage Team Intro,C=ID" % Net.CERT_NAME, from, to)
	var err := cert.save(Net.CERT_PATH)
	if err == OK:
		err = key.save(key_path)
	print("cert %s, key %s: %s" % [Net.CERT_PATH, key_path, error_string(err)])
	get_tree().quit(0 if err == OK else 1)
