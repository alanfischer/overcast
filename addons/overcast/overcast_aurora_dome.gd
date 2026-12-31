extends RefCounted
## A sky's aurora, marched ahead of time all round into a panorama (shaders/aurora_dome.gdshader)
## for the sky to look up (OvercastSky.aurora_ahead): marched per pixel it costs the most of a night
## sky once the clouds have their own (OvercastCloudDome), and more the bigger the screen; a headset
## has two. A strip a frame, over and over: it drifts too slowly for the join between a new strip
## and an old one to show. It is so far off that it is the same from wherever the camera stands.

const _Pass = preload("res://addons/overcast/overcast_pass.gd")
const _DomeShader = preload("res://addons/overcast/shaders/aurora_dome.gdshader")
const SIZE := Vector2i(2048, 768)
const STRIPS := 8

## The dome shader's parameters the sky sets, by name.
static var _inputs: Array[StringName] = []

var _sky: RID
## The panorama, a _Pass; made on the first draw.
var _dome := {}
## The strip drawn next, counted from the first ever: once past STRIPS the dome is drawn whole.
var _strip := 0


func _init(sky: RID) -> void:
	_sky = sky


## Once a frame: draws the next strip, while there is an aurora to see (`seen`).
func tick(seen: bool) -> void:
	if not seen:
		if _strip > 0:
			free_dome()
		return
	if _dome.is_empty():
		_dome = _Pass.make_strips(SIZE, _DomeShader)
		if _inputs.is_empty():
			_inputs = _Pass.inputs(_DomeShader, ["strip", "aurora_dome"])
	if _strip == STRIPS:
		RenderingServer.material_set_param(_sky, &"aurora_dome", RenderingServer.viewport_get_texture(_dome["viewport"]))
		RenderingServer.material_set_param(_sky, &"aurora_dome_on", 1.0)
	_Pass.write(_dome["material"], _inputs, _Pass.read(_sky, _inputs))
	_Pass.draw_strip(_dome, _strip % STRIPS, STRIPS, SIZE)
	_strip += 1


## Whether the sky shows the aurora from the dome.
func whole() -> bool:
	return _strip > STRIPS


## Back to the sky's own march.
func free_dome() -> void:
	RenderingServer.material_set_param(_sky, &"aurora_dome_on", 0.0)
	RenderingServer.material_set_param(_sky, &"aurora_dome", null)
	_Pass.release(_dome)
	_dome = {}
	_strip = 0
