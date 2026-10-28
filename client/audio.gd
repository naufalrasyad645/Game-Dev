extends Node
## Sound (autoload "Audio"), design spec §16: one-shot cues only, no positional falloff, and one music loop
## per region crossfaded on map change. Volumes live in user://options.json with the other options.
## Sounds are CC0 from the Ninja Adventure pack (assets/audio/LICENSE-ninja-adventure.txt); step.wav is ours.

const CUES: Dictionary[String, AudioStream] = {
	"step": preload("res://assets/audio/sfx/step.wav"),
	"hit": preload("res://assets/audio/sfx/hit.wav"),
	"crit": preload("res://assets/audio/sfx/crit.wav"),
	"miss": preload("res://assets/audio/sfx/miss.wav"),
	"level_up": preload("res://assets/audio/sfx/level_up.wav"),
	"cast_physical": preload("res://assets/audio/sfx/cast_physical.wav"),
	"cast_fire": preload("res://assets/audio/sfx/cast_fire.wav"),
	"cast_frost": preload("res://assets/audio/sfx/cast_frost.wav"),
	"cast_shock": preload("res://assets/audio/sfx/cast_shock.wav"),
	"cast_holy": preload("res://assets/audio/sfx/cast_holy.wav"),
	"cast_shadow": preload("res://assets/audio/sfx/cast_shadow.wav"),
	"heal": preload("res://assets/audio/sfx/heal.wav"),
	"coin": preload("res://assets/audio/sfx/coin.wav"),
	"click": preload("res://assets/audio/sfx/click.wav"),
	"window": preload("res://assets/audio/sfx/window.wav"),
	"death": preload("res://assets/audio/sfx/death.wav"),
}
const MUSIC: Dictionary[String, AudioStream] = {
	"town": preload("res://assets/audio/music/town.ogg"),
	"field": preload("res://assets/audio/music/field.ogg"),
}
const OPTIONS_PATH := "user://options.json"
## §16: footsteps get a random pitch within ±10% so a run does not sound mechanical.
const STEP_PITCH_JITTER := 0.10
const CROSSFADE_S := 1.5
const VOICES := 8
const SILENT_DB := -60.0

var options := {"music": 0.6, "sfx": 0.8, "names": true, "fullscreen": false}

var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _music: Array[AudioStreamPlayer] = []
var _current := 0
var _track := ""


func _ready() -> void:
	_load_options()
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.volume_db = SILENT_DB
		add_child(player)
		_music.append(player)
	for stream: AudioStream in MUSIC.values():
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true


func play(cue: String) -> void:
	var stream: AudioStream = CUES.get(cue)
	if stream == null:
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = stream
	voice.volume_db = linear_to_db(maxf(float(options.sfx), 0.001))
	voice.pitch_scale = 1.0 + randf_range(-STEP_PITCH_JITTER, STEP_PITCH_JITTER) if cue == "step" else 1.0
	voice.play()


## Crossfades to the region's loop; the same track keeps playing across a warp within one region.
func play_music(track: String) -> void:
	if track == _track or not MUSIC.has(track):
		return
	_track = track
	var old := _music[_current]
	_current = 1 - _current
	var new := _music[_current]
	new.stream = MUSIC[track]
	new.volume_db = SILENT_DB
	new.play()
	var fade := create_tween().set_parallel()
	fade.tween_property(new, "volume_db", _music_db(), CROSSFADE_S)
	fade.tween_property(old, "volume_db", SILENT_DB, CROSSFADE_S)
	fade.chain().tween_callback(old.stop)


func stop_music() -> void:
	_track = ""
	for player in _music:
		player.stop()


func set_option(key: String, value: Variant) -> void:
	options[key] = value
	if key == "music" and _music[_current].playing:
		_music[_current].volume_db = _music_db()
	if key == "fullscreen":
		get_window().mode = Window.MODE_FULLSCREEN if value else Window.MODE_WINDOWED
	var file := FileAccess.open(OPTIONS_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(options))


func _music_db() -> float:
	return linear_to_db(maxf(float(options.music), 0.001))


func _load_options() -> void:
	if not FileAccess.file_exists(OPTIONS_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OPTIONS_PATH))
	if parsed is Dictionary:
		for key: String in options:
			if parsed.has(key) and typeof(parsed[key]) == typeof(options[key]):
				options[key] = parsed[key]
