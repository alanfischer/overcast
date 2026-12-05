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
const _DomeShader = preload("res://addons/overcast/shaders/clouds_dome.gdshader")
const SIZE := Vector2i(4096, 1024)
const STRIPS := 32
## How far the camera may have come from where the domes were drawn, against the cloud's height,
## before sliding them would show the slab's depth wrong: past it (a teleport, a respawn) the sky
## marches the clouds itself until a dome is drawn from the new place.
const JUMP := 0.25
## The dome shader's parameters that are not the sky's, or that do not change what it draws.
const _NOT_INPUTS := [&"strip", &"drawn_cam", &"drawn_drift", &"cloud_dome", &"cloud_dome_cam",
	&"cloud_dome_drift", &"cloud_dome_was", &"cloud_dome_was_cam", &"cloud_dome_was_drift",
	&"cloud_dome_blend", &"cloud_dome_on", &"tower_atlas", &"towering_carried", &"flash_color",
	&"flash_dir"]
const _NOT_INPUT_PREFIXES := ["star_", "body_", "night_stars"]

static var _inputs: Array[StringName] = []

var _sky: RID
## Each a _Pass, with the "cam" and "drift" it was drawn from; made on the first draw.
var _domes: Array[Dictionary] = []
## The newest dome drawn whole, -1 before one is, and the one before it, which the sky fades out.
var _front := -1
var _was := -1
## The strip of the other dome drawn next; -1 while none is being drawn.
var _strip := -1


func _init(sky: RID) -> void:
	_sky = sky


## Once a frame: carries on drawing, while the clouds are volumetric and there are any.
func tick() -> void:
	if not _Clouds._volumetric or not _has_cloud():
		if _front >= 0 or _strip >= 0:
			free_domes()
		return
	if _front >= 0 and _jumped():
		_restart()
	if _strip >= STRIPS:
		_swap()
	if _strip < 0:
		if _front >= 0 and not _stale():
			RenderingServer.material_set_param(_sky, &"cloud_dome_blend", 1.0)
			return
		_begin()
	var rs := RenderingServer
	rs.material_set_param(_sky, &"cloud_dome_blend", float(_strip) / STRIPS if _was >= 0 else 1.0)
	var back := _back()
	var rows := Vector2(_strip, _strip + 1) / float(STRIPS)
	rs.material_set_param(back["material"], &"strip", rows)
	rs.canvas_item_clear(back["item"])
	rs.canvas_item_add_rect(back["item"], Rect2(0.0, rows.x * SIZE.y, SIZE.x, SIZE.y / float(STRIPS)), Color.WHITE)
	rs.viewport_set_update_mode(back["viewport"], RenderingServer.VIEWPORT_UPDATE_ONCE)
	_strip += 1


## Whether the sky shows the clouds from a dome drawn whole in the light and weather there are
## now: the wind and the camera it follows.
func whole() -> bool:
	return not _Clouds._volumetric or not _has_cloud() or (_front >= 0 and _domes[_front]["inputs"] == _read_inputs())


func free_domes() -> void:
	RenderingServer.material_set_param(_sky, &"cloud_dome_on", 0.0)
	RenderingServer.material_set_param(_sky, &"cloud_dome", null)
	RenderingServer.material_set_param(_sky, &"cloud_dome_was", null)
	_front = -1
	_was = -1
	_strip = -1
	for dome in _domes:
		_Pass.release(dome)
	_domes.clear()


func _jumped() -> bool:
	var height = _Globals.value("overcast_height")
	var oldest: Vector3 = _domes[_was if _was >= 0 else _front]["cam"]
	return height is float and _cam().distance_to(oldest) > JUMP * height


## Back to the sky's own march, and a dome begun afresh from here.
func _restart() -> void:
	RenderingServer.material_set_param(_sky, &"cloud_dome_on", 0.0)
	_front = -1
	_was = -1
	_strip = -1


func _has_cloud() -> bool:
	var cover = _Globals.value("overcast_cover")
	var place = _Globals.value("overcast_cover_map_place")
	return (cover is float and cover > 0.0) or (place is Vector4 and place.z > 0.0)


## Whether anything the front dome was drawn from has moved: the wind, the camera, the light.
func _stale() -> bool:
	var front := _domes[_front]
	return _drift() != front["drift"] or _cam() != front["cam"] or _read_inputs() != front["inputs"]


static func _drift() -> Vector2:
	var drift = _Globals.value("overcast_cloud_drift")
	return drift if drift is Vector2 else Vector2.ZERO


static func _cam() -> Vector3:
	var tree := Engine.get_main_loop() as SceneTree
	var camera := tree.root.get_camera_3d() if tree else null
	return camera.global_position if camera else Vector3.ZERO


func _read_inputs() -> Array:
	if _inputs.is_empty():
		for u in _DomeShader.get_shader_uniform_list():
			var name: String = u["name"]
			if not name in _NOT_INPUTS and not _NOT_INPUT_PREFIXES.any(func(p: String) -> bool: return name.begins_with(p)):
				_inputs.append(name)
	var values := []
	values.resize(_inputs.size())
	for i in _inputs.size():
		values[i] = RenderingServer.material_get_param(_sky, _inputs[i])
	return values


func _begin() -> void:
	while _domes.size() < 3:
		_domes.append(_make_dome())
	var rs := RenderingServer
	var back := _back()
	back["inputs"] = _read_inputs()
	back["cam"] = _cam()
	back["drift"] = _drift()
	for i in _inputs.size():
		if back["inputs"][i] != null:
			rs.material_set_param(back["material"], _inputs[i], back["inputs"][i])
	rs.material_set_param(back["material"], &"drawn_cam", back["cam"])
	rs.material_set_param(back["material"], &"drawn_drift", back["drift"])
	_strip = 0


## The dome drawn into: the one the sky is not reading.
func _back() -> Dictionary:
	return _domes[_back_index()]


func _back_index() -> int:
	for i in _domes.size():
		if i != _front and i != _was:
			return i
	return 0


func _swap() -> void:
	var drawn := _back_index()
	_was = _front
	_front = drawn
	var rs := RenderingServer
	_show(_domes[_front], &"cloud_dome")
	_show(_domes[_was if _was >= 0 else _front], &"cloud_dome_was")
	rs.material_set_param(_sky, &"cloud_dome_blend", 0.0 if _was >= 0 else 1.0)
	rs.material_set_param(_sky, &"cloud_dome_on", 1.0)
	_strip = -1


func _show(dome: Dictionary, as_name: StringName) -> void:
	var rs := RenderingServer
	rs.material_set_param(_sky, as_name, rs.viewport_get_texture(dome["viewport"]))
	rs.material_set_param(_sky, StringName(as_name + "_cam"), dome["cam"])
	rs.material_set_param(_sky, StringName(as_name + "_drift"), dome["drift"])


static func _make_dome() -> Dictionary:
	var dome := _Pass.make(SIZE, _DomeShader)
	var rs := RenderingServer
	rs.viewport_set_transparent_background(dome["viewport"], true)
	# Each draw is one strip: the rest stays as the last draws left it.
	rs.viewport_set_clear_mode(dome["viewport"], RenderingServer.VIEWPORT_CLEAR_NEVER)
	rs.viewport_set_update_mode(dome["viewport"], RenderingServer.VIEWPORT_UPDATE_DISABLED)
	return dome
