extends RefCounted
## A sky's thunderheads (shaders/towers.gdshaderinc), marched into an atlas a cell per storm for
## the sky to look up: marched for every pixel every frame, they would cost several times the
## rest of the sky. They are tens of kilometres off and change slowly, so the atlas is drawn
## again only when their light or weather has changed, or the wind has carried them far enough
## that drifting the old one would show, a strip a frame. Two atlases: the sky reads one while the
## other is drawn, so a change shows whole.

const _Globals = preload("res://addons/overcast/overcast_globals.gd")
const _Pass = preload("res://addons/overcast/overcast_pass.gd")
const _AtlasShader = preload("res://addons/overcast/shaders/towers_atlas.gdshader")
const SIZE := Vector2i(1024, 1024)
const STRIPS := 64
## km the storms may move, with the wind or the viewer, before they are drawn again; till then the
## sky slides and scales the old ones.
const REDRAW_DRIFT := 2.0
## How far one of the sky's parameters may move before they are drawn again: about a quarter
## degree of sun.
const REDRAW_CHANGE := 0.004
## Seconds between looks for a change, while the atlas stands.
const CHECK_EVERY := 0.25
## The atlas shader's parameters that are not the sky's, or that do not change what it draws:
## the stars and planets turn with the clock and would draw it again every look.
const _NOT_INPUTS := [&"strip", &"towering_carried", &"tower_atlas", &"flash_color", &"flash_dir"]
const _NOT_INPUT_PREFIXES := ["star_", "body_", "night_stars"]

## The atlas shader's parameters the sky sets, by name: what the atlas is drawn from.
static var _inputs: Array[StringName] = []

var _sky: RID
## Each a _Pass, with the "inputs" and "carried" it was last drawn from; made on the first draw.
var _atlases: Array[Dictionary] = []
## The atlas the sky reads, -1 before one is whole.
var _front := -1
## The strip of the other atlas drawn next; -1 while none is being drawn.
var _strip := -1
var _next_check := 0


func _init(sky: RID) -> void:
	_sky = sky


## Once a frame: carries on drawing the atlas, or starts again if the storms have changed.
func tick() -> void:
	if _strip >= STRIPS:
		_swap()
	if _strip < 0:
		if Time.get_ticks_msec() < _next_check:
			return
		_next_check = Time.get_ticks_msec() + int(CHECK_EVERY * 1000.0)
		if not _stale():
			return
		_begin()
	var rs := RenderingServer
	var back := _back()
	var rows := Vector2(_strip, _strip + 1) / float(STRIPS)
	rs.material_set_param(back["material"], &"strip", rows)
	rs.canvas_item_clear(back["item"])
	rs.canvas_item_add_rect(back["item"], Rect2(0.0, rows.x * SIZE.y, SIZE.x, SIZE.y / float(STRIPS)), Color.WHITE)
	rs.viewport_set_update_mode(back["viewport"], RenderingServer.VIEWPORT_UPDATE_ONCE)
	_strip += 1


## Whether the sky shows the storms as they are now, drawn whole.
func whole() -> bool:
	return _strip < 0 and not _stale()


func free_atlases() -> void:
	RenderingServer.material_set_param(_sky, &"tower_atlas", null)
	_front = -1
	_strip = -1
	for atlas in _atlases:
		_Pass.release(atlas)
	_atlases.clear()


## Whether the storms have changed enough since the atlas the sky reads was drawn to draw again.
func _stale() -> bool:
	if _front < 0:
		return true
	var front := _atlases[_front]
	return _carried().distance_to(front["carried"]) >= REDRAW_DRIFT or _changed(_read_inputs(), front["inputs"])


## How far the storms stand moved, km, for the current camera: tower_carried in
## towers.gdshaderinc.
func _carried() -> Vector2:
	var drift = _Globals.value("overcast_cloud_drift")
	var scale = _Globals.value("overcast_scale")
	var base = RenderingServer.material_get_param(_sky, &"towering_base")
	var km = RenderingServer.material_get_param(_sky, &"towering_km")
	if not drift is Vector2 or not scale is float or scale <= 0.0 or not base is float or not km is float:
		return Vector2.ZERO
	var tree := Engine.get_main_loop() as SceneTree
	var camera := tree.root.get_camera_3d() if tree else null
	var cam := camera.global_position if camera else Vector3.ZERO
	return -drift * (base * 0.001) / scale - Vector2(cam.x, cam.z) * km


func _read_inputs() -> Array:
	if _inputs.is_empty():
		for u in _AtlasShader.get_shader_uniform_list():
			var name: String = u["name"]
			if not name in _NOT_INPUTS and not _NOT_INPUT_PREFIXES.any(func(p: String) -> bool: return name.begins_with(p)):
				_inputs.append(name)
	var values := []
	values.resize(_inputs.size())
	for i in _inputs.size():
		values[i] = RenderingServer.material_get_param(_sky, _inputs[i])
	return values


func _begin() -> void:
	while _atlases.size() < 2:
		_atlases.append(_make_atlas())
	var rs := RenderingServer
	var back := _back()
	back["inputs"] = _read_inputs()
	back["carried"] = _carried()
	for i in _inputs.size():
		if back["inputs"][i] != null:
			rs.material_set_param(back["material"], _inputs[i], back["inputs"][i])
	rs.material_set_param(back["material"], &"towering_carried", back["carried"])
	_strip = 0


## The atlas drawn into: the one the sky is not reading.
func _back() -> Dictionary:
	return _atlases[1 - _front] if _front >= 0 else _atlases[0]


func _swap() -> void:
	_front = 1 - _front if _front >= 0 else 0
	var rs := RenderingServer
	var front := _atlases[_front]
	rs.material_set_param(_sky, &"tower_atlas", rs.viewport_get_texture(front["viewport"]))
	rs.material_set_param(_sky, &"towering_carried", front["carried"])
	_strip = -1


static func _make_atlas() -> Dictionary:
	var atlas := _Pass.make(SIZE, _AtlasShader)
	var rs := RenderingServer
	rs.viewport_set_transparent_background(atlas["viewport"], true)
	# Each draw is one strip: the rest stays as the last draws left it.
	rs.viewport_set_clear_mode(atlas["viewport"], RenderingServer.VIEWPORT_CLEAR_NEVER)
	rs.viewport_set_update_mode(atlas["viewport"], RenderingServer.VIEWPORT_UPDATE_DISABLED)
	return atlas


static func _changed(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return true
	for i in a.size():
		if _differs(a[i], b[i]):
			return true
	return false


static func _differs(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return true
	if a is float:
		return absf(a - b) > REDRAW_CHANGE
	if a is Color:
		a = Vector4(a.r, a.g, a.b, a.a)
		b = Vector4(b.r, b.g, b.b, b.a)
	if a is Vector2 or a is Vector3 or a is Vector4:
		var d = (a - b).abs()
		return d[d.max_axis_index()] > REDRAW_CHANGE
	return a != b
