class_name Lighting
extends Node
## Mirage Realms world light (client lighting system): the server sends realm time and the ambient follows
## the clock: full day 06:00-18:59, night (8% grey) before 05:00 and from 20:00, a one-hour ramp at dawn
## and dusk. Underground it is always 6%. The first time snaps; later changes fade over 30 s. In full
## daylight the client skips lighting, so torches and player lights only show when it is darker.

const NIGHT := 0.08
const UNDERGROUND := 0.06
const FADE_S := 30.0
const DAY_MS := 86400000.0
## Lights register in this group; Lighting switches them with the daylight.
const GROUP := &"mirage_lights"

var _modulate: CanvasModulate
var _realm_ms := 0.0
var _have_time := false
var _underground := false
var _current := 1.0
var _snap := true


func _init(canvas_modulate: CanvasModulate) -> void:
	name = "Lighting"
	_modulate = canvas_modulate


## Realm time from the server; `snap` for the entered-realm time (no fade).
func set_realm_time(ms: int, snap: bool = false) -> void:
	_realm_ms = float(ms)
	_have_time = true
	_snap = _snap or snap


func set_underground(underground: bool) -> void:
	_underground = underground


static func ambient_at(ms: float) -> float:
	var minutes := fposmod(ms, DAY_MS) / 60000.0
	var hour := int(minutes / 60.0)
	var minute := fmod(minutes, 60.0)
	if hour >= 6 and hour < 19:
		return 1.0
	if hour == 5:
		return maxf(NIGHT, minute / 60.0)
	if hour == 19:
		return maxf(NIGHT, 1.0 - minute / 60.0)
	return NIGHT


func _process(delta: float) -> void:
	if _have_time:
		_realm_ms = fposmod(_realm_ms + delta * DAY_MS / Constants.REALM_DAY_S, DAY_MS)
	var target := UNDERGROUND if _underground else (ambient_at(_realm_ms) if _have_time else 1.0)
	if _snap:
		_current = target
		_snap = false
	else:
		_current = move_toward(_current, target, delta / FADE_S)
	_modulate.color = Color(_current, _current, _current)
	var lit := _current < 0.999 and Settings.lights_on()
	for light in get_tree().get_nodes_in_group(GROUP):
		(light as Light2D).enabled = lit


## A Mirage light: the client's radial "light" image scaled to `diameter_px`, added over the darkness.
static func make_light(color: Color, diameter_px: float, alpha: float = 1.0) -> PointLight2D:
	var light := PointLight2D.new()
	light.texture = MirageSkin.texture("light")
	light.texture_scale = diameter_px / float(light.texture.get_width())
	light.color = color
	light.energy = alpha
	# Mirage multiplies a lightmap (ambient plus lights, capped) over the scene, so light never makes
	# anything brighter than it is by day; Mix lifts the darkness toward the light instead of adding.
	light.blend_mode = Light2D.BLEND_MODE_MIX
	light.add_to_group(GROUP)
	return light
