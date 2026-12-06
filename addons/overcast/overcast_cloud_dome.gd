extends RefCounted
## A sky's volumetric clouds (OvercastClouds.set_volumetric), marched ahead of time all round into
## a panorama (shaders/clouds_dome.gdshader) for the sky to look up: marched per pixel they cost
## the most of anything in the sky, and more the bigger the screen. A strip a frame, so the cost is
## fixed and small, into one panorama while the sky reads the two drawn before it. The sky slides
## each by how far the wind and the camera have moved since it was drawn, and fades from the older
## to the newer as the next is drawn: the wind reshapes the clouds as it carries them, which no
## slide follows, and a dome swapped in whole would jump.

const _Globals = preload("res://addons/overcast/overcast_globals.gd")
const _Pass = preload("res://addons/overcast/overcast_pass.gd")
const _Clouds = preload("res://addons/overcast/overcast_clouds.gd")
const _Towers = preload("res://addons/overcast/overcast_towers.gd")
const _DomeShader = preload("res://addons/overcast/shaders/clouds_dome.gdshader")
const SIZE := Vector2i(4096, 1024)
const STRIPS := 32
## How far the camera may have come from where the domes were drawn, against the cloud's height,
## before sliding them would show the slab's depth wrong: past it (a teleport, a respawn) the sky
## marches the clouds itself until a dome is drawn from the new place.
const JUMP := 0.25
## Seconds between looks for a change, while the wind and the camera stand still.
const CHECK_EVERY := 0.25

## The dome shader's parameters the sky sets, by name: what a dome is drawn from.
static var _inputs: Array[StringName] = []

var _sky: RID
## The newest dome drawn whole, the one before it, and the one being drawn: each a _Pass with the
## "inputs", "cam" and "drift" it was drawn from. Made on the first draw.
var _domes: Array[Dictionary] = []
## How many of the first two are drawn whole.
var _whole := 0
## The strip of the third drawn next; -1 while none is being drawn.
var _strip := -1
var _next_check := 0


func _init(sky: RID) -> void:
	_sky = sky


## Once a frame: carries on drawing, while the clouds are volumetric and there are any.
func tick() -> void:
	if not _Clouds._volumetric or not _has_cloud():
		if _whole > 0 or _strip >= 0:
			free_domes()
		return
	if _whole > 0 and _jumped():
		_restart()
	if _strip >= STRIPS:
		_swap()
	if _strip < 0:
		if _whole > 0 and not _stale():
			return
		_begin()
	if _whole > 1:
		RenderingServer.material_set_param(_sky, &"cloud_dome_blend", float(_strip) / STRIPS)
	_Pass.draw_strip(_domes[2], _strip, STRIPS, SIZE)
	_strip += 1


## Whether the sky shows the clouds from a dome drawn whole in the light and weather there are
## now; it slides that dome for the wind and the camera.
func whole() -> bool:
	return not _Clouds._volumetric or not _has_cloud() or (_whole > 0 and _domes[0]["inputs"] == _read_inputs())


func free_domes() -> void:
	_restart()
	RenderingServer.material_set_param(_sky, &"cloud_dome", null)
	RenderingServer.material_set_param(_sky, &"cloud_dome_was", null)
	for dome in _domes:
		_Pass.release(dome)
	_domes.clear()


func _jumped() -> bool:
	var height = _Globals.value("overcast_height")
	return height is float and _Towers.cam_position().distance_to(_oldest()["cam"]) > JUMP * height


## The dome the sky fades from: the one before the newest, while there is one.
func _oldest() -> Dictionary:
	return _domes[1 if _whole > 1 else 0]


## Back to the sky's own march, and a dome begun afresh from here.
func _restart() -> void:
	RenderingServer.material_set_param(_sky, &"cloud_dome_on", 0.0)
	_whole = 0
	_strip = -1


func _has_cloud() -> bool:
	var cover = _Globals.value("overcast_cover")
	var place = _Globals.value("overcast_cover_map_place")
	return (cover is float and cover > 0.0) or (place is Vector4 and place.z > 0.0)


## Whether anything the newest dome was drawn from has moved: the wind, the camera, the light.
func _stale() -> bool:
	var front := _domes[0]
	if _drift() != front["drift"] or _Towers.cam_position() != front["cam"]:
		return true
	if Time.get_ticks_msec() < _next_check:
		return false
	_next_check = Time.get_ticks_msec() + int(CHECK_EVERY * 1000.0)
	return _read_inputs() != front["inputs"]


static func _drift() -> Vector2:
	var drift = _Globals.value("overcast_cloud_drift")
	return drift if drift is Vector2 else Vector2.ZERO


func _read_inputs() -> Array:
	if _inputs.is_empty():
		_inputs = _Pass.inputs(_DomeShader, ["strip", "drawn_"])
	return _Pass.read(_sky, _inputs)


func _begin() -> void:
	while _domes.size() < 3:
		_domes.append(_Pass.make_strips(SIZE, _DomeShader))
	var back := _domes[2]
	back["inputs"] = _read_inputs()
	back["cam"] = _Towers.cam_position()
	back["drift"] = _drift()
	_Pass.write(back["material"], _inputs, back["inputs"])
	RenderingServer.material_set_param(back["material"], &"drawn_cam", back["cam"])
	RenderingServer.material_set_param(back["material"], &"drawn_drift", back["drift"])
	_strip = 0


## The dome just drawn becomes the newest; the oldest is drawn into next.
func _swap() -> void:
	_domes.push_front(_domes.pop_back())
	_whole = mini(_whole + 1, 2)
	_show(_domes[0], &"cloud_dome")
	_show(_oldest(), &"cloud_dome_was")
	RenderingServer.material_set_param(_sky, &"cloud_dome_blend", 1.0)
	RenderingServer.material_set_param(_sky, &"cloud_dome_on", 1.0)
	_strip = -1


func _show(dome: Dictionary, as_name: StringName) -> void:
	var rs := RenderingServer
	rs.material_set_param(_sky, as_name, rs.viewport_get_texture(dome["viewport"]))
	rs.material_set_param(_sky, StringName(as_name + "_cam"), dome["cam"])
	rs.material_set_param(_sky, StringName(as_name + "_drift"), dome["drift"])
