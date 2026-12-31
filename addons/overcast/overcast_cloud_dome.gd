extends RefCounted
## A sky's volumetric clouds (OvercastClouds.set_volumetric), marched ahead of time all round into
## a panorama (shaders/clouds_dome.gdshader) for the sky to look up: marched per pixel they cost
## the most of anything in the sky, and more the bigger the screen. A strip a frame, so the cost is
## fixed and small, into one panorama while the sky reads the two drawn before it (more strips a
## frame while the camera moves, so the domes keep near it). The sky slides
## each by how far the wind and the camera have moved since it was drawn, and fades from the older
## to the newer as the next is drawn: the wind reshapes the clouds as it carries them, which no
## slide follows, and a dome swapped in whole would jump.

const _Globals = preload("res://addons/overcast/overcast_globals.gd")
const _Pass = preload("res://addons/overcast/overcast_pass.gd")
const _Clouds = preload("res://addons/overcast/overcast_clouds.gd")
const _Towers = preload("res://addons/overcast/overcast_towers.gd")
const _DomeShader = preload("res://addons/overcast/shaders/clouds_dome.gdshader")
## The panorama at full detail.
const SIZE := Vector2i(4096, 1024)
const STRIPS := 32
## How far the camera may move in one frame, against the cloud's height, before the domes are
## dropped: past it (a teleport, a respawn) sliding them would show the slab's depth wrong, and the
## sky marches the clouds itself until a dome is drawn from the new place. Moving steadily, however
## fast and at however few frames a second, keeps sliding them while new ones are drawn: dropping
## them then would pop the clouds twice each time, to the march and back.
const JUMP := 0.25
## How far behind the camera, against the cloud's height, the oldest dome the sky reads may fall
## while it moves: the slide puts the whole slab at one depth, so past a small part of the height it
## smears the clouds into streaks fanning from over where the dome was drawn. A moving camera has
## the next dome drawn in more strips a frame, up to MOST_STRIPS, to keep within it.
const LAG := 0.08
const MOST_STRIPS := 8
## Seconds between looks for a change, while the wind and the camera stand still.
const CHECK_EVERY := 0.25

## The dome shader's parameters the sky sets, by name: what a dome is drawn from.
static var _inputs: Array[StringName] = []

var _sky: RID
## The sky has only these to draw its clouds by (OvercastSky.ahead_only): they hold the clouds'
## whole look, and the first is drawn as fast as they go.
var _only := false
## How big the domes are drawn (OvercastSky.cloud_detail).
var _size := SIZE
## The newest dome drawn whole, the one before it, and the one being drawn: each a _Pass with the
## "inputs", "cam" and "drift" it was drawn from. Made on the first draw.
var _domes: Array[Dictionary] = []
## How many of the first two are drawn whole.
var _whole := 0
## The strip of the third drawn next; -1 while none is being drawn.
var _strip := -1
var _next_check := 0
## Where the camera was last frame, and how far it has come since (_jumped).
var _last_cam := Vector3.ZERO
var _moved := 0.0


func _init(sky: RID, detail := 1.0, only := false) -> void:
	_sky = sky
	_only = only
	set_detail(detail)


## Draws the domes `detail` as wide and high as SIZE from here on, in whole rows to a strip.
func set_detail(detail: float) -> void:
	var size := Vector2i(roundi(SIZE.x * detail), maxi(roundi(SIZE.y * detail / STRIPS), 1) * STRIPS)
	if size != _size:
		free_domes()
		_size = size


## Once a frame: carries on drawing, while the clouds are volumetric and there are any.
func tick() -> void:
	if not _Clouds._volumetric or not _has_cloud():
		if _whole > 0 or _strip >= 0:
			free_domes()
		return
	if _jumped() and _whole > 0:
		_restart()
	if _strip >= STRIPS:
		_swap()
	if _strip < 0:
		if _whole > 0 and not _stale():
			return
		_begin()
	if _whole > 1:
		RenderingServer.material_set_param(_sky, &"cloud_dome_blend", float(_strip) / STRIPS)
	var count := mini(_strips_now(), STRIPS - _strip)
	_Pass.draw_strip(_domes[2], _strip, STRIPS, _size, count)
	_strip += count


## Strips to draw this frame: one standing still; moving, enough that the oldest dome read, about
## three domes' drawing behind, stays within LAG of the cloud's height.
func _strips_now() -> int:
	var height = _Globals.value("overcast_height")
	if _only and _whole == 0:
		return MOST_STRIPS
	if not height is float or _moved <= 0.0:
		return 1
	return clampi(ceili(3.0 * STRIPS * _moved / (LAG * height)), 1, MOST_STRIPS)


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
	var cam := _Towers.cam_position()
	_moved = cam.distance_to(_last_cam)
	_last_cam = cam
	return height is float and _moved > JUMP * height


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
	return (cover is float and cover > 0.0) or (place is Vector4 and place.z > 0.0) \
		or (_only and (_sky_has(&"cirrus_amount") or _sky_has(&"mid_cloud_amount")))


func _sky_has(layer: StringName) -> bool:
	var amount = RenderingServer.material_get_param(_sky, layer)
	return amount is float and amount > 0.0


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
		_domes.append(_Pass.make_strips(_size, _DomeShader))
	var back := _domes[2]
	back["inputs"] = _read_inputs()
	back["cam"] = _Towers.cam_position()
	back["drift"] = _drift()
	_Pass.write(back["material"], _inputs, back["inputs"])
	RenderingServer.material_set_param(back["material"], &"drawn_cam", back["cam"])
	RenderingServer.material_set_param(back["material"], &"drawn_drift", back["drift"])
	RenderingServer.material_set_param(back["material"], &"drawn_whole", _only)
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
