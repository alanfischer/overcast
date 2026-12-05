extends RefCounted
## A sky's thunderheads (shaders/towers.gdshaderinc), marched into an atlas a cell per storm for
## the sky to look up: marched for every pixel every frame, they would cost several times the
## rest of the sky. They are tens of kilometres off and change slowly, so the atlas is drawn
## again only when their light or weather has changed, or the wind has carried them far enough
## that drifting the old one would show, a strip a frame. Two atlases: the sky reads one while the
## other is drawn, so a change shows whole.

const _Globals = preload("res://addons/overcast/overcast_globals.gd")
const _AtlasShader = preload("res://addons/overcast/shaders/towers_atlas.gdshader")
const SIZE := Vector2i(1024, 1024)
const STRIPS := 64
## km the storms may drift before they are drawn again; till then the sky slides the old ones.
const REDRAW_DRIFT := 2.0
## How far one of _INPUTS may move before they are drawn again: about a quarter degree of sun.
const REDRAW_CHANGE := 0.004
## The sky's parameters the thunderheads are drawn from.
const _INPUTS := [&"light_dir", &"sun_dir", &"sun_color", &"cloud_color", &"zenith_color",
	&"horizon_color", &"ground_color", &"horizon_falloff", &"dusk_amount", &"night_amount",
	&"dusk_color", &"night_zenith_color", &"night_horizon_color", &"moon_color", &"moonlight",
	&"light_strength", &"storm", &"snowy", &"atmosphere", &"atmosphere_haze", &"atmosphere_sun",
	&"atmosphere_light", &"atmosphere_zenith", &"atmosphere_horizon", &"atmosphere_blend",
	&"atmosphere_lut", &"cloud_towering", &"towering_base", &"towering_wind"]

var _sky: RID
## Each {viewport, canvas, item, material}; made on the first draw.
var _atlases: Array[Dictionary] = []
## The atlas the sky reads, -1 before one is whole.
var _front := -1
## The strip of the other atlas drawn next; -1 while none is being drawn.
var _strip := -1
var _drawn: Array = []
var _drawn_carried := Vector2.INF
var _drawing: Array = []
var _drawing_carried := Vector2.ZERO


func _init(sky: RID) -> void:
	_sky = sky


## Once a frame: carries on drawing the atlas, or starts again if the storms have changed.
func tick() -> void:
	if _strip >= STRIPS:
		_swap()
	if _strip < 0:
		var inputs := _inputs()
		var carried := _carried()
		if _front >= 0 and carried.distance_to(_drawn_carried) < REDRAW_DRIFT and not _changed(inputs, _drawn):
			return
		_begin(inputs, carried)
	var rs := RenderingServer
	var back := _back()
	rs.material_set_param(back["material"], &"strip", Vector2(_strip, _strip + 1) / float(STRIPS))
	rs.viewport_set_update_mode(back["viewport"], RenderingServer.VIEWPORT_UPDATE_ONCE)
	_strip += 1


## Takes the atlas off the sky; it is drawn whole again when it next ticks.
func clear() -> void:
	RenderingServer.material_set_param(_sky, &"tower_atlas", null)
	_front = -1
	_strip = -1


func free_atlases() -> void:
	clear()
	for atlas in _atlases:
		for key in ["item", "material", "canvas", "viewport"]:
			RenderingServer.free_rid(atlas[key])
	_atlases.clear()


## How far the wind has carried the storms, km, as towers.gdshaderinc works it out.
func _carried() -> Vector2:
	var drift = _Globals.value("overcast_cloud_drift")
	var scale = _Globals.value("overcast_scale")
	var base = RenderingServer.material_get_param(_sky, &"towering_base")
	if not drift is Vector2 or not scale is float or scale <= 0.0:
		return Vector2.ZERO
	return -drift * ((base if base is float else 1500.0) * 0.001) / scale


func _inputs() -> Array:
	return _INPUTS.map(func(key: StringName) -> Variant: return RenderingServer.material_get_param(_sky, key))


func _begin(inputs: Array, carried: Vector2) -> void:
	while _atlases.size() < 2:
		_atlases.append(_make_atlas())
	var rs := RenderingServer
	var material: RID = _back()["material"]
	for u in _AtlasShader.get_shader_uniform_list():
		var v = rs.material_get_param(_sky, u["name"])
		if v != null:
			rs.material_set_param(material, u["name"], v)
	rs.material_set_param(material, &"towering_carried", carried)
	_drawing = inputs
	_drawing_carried = carried
	_strip = 0


## The atlas drawn into: the one the sky is not reading.
func _back() -> Dictionary:
	return _atlases[1 - _front] if _front >= 0 else _atlases[0]


func _swap() -> void:
	_front = 1 - _front if _front >= 0 else 0
	var rs := RenderingServer
	rs.material_set_param(_sky, &"tower_atlas", rs.viewport_get_texture(_atlases[_front]["viewport"]))
	rs.material_set_param(_sky, &"towering_carried", _drawing_carried)
	_drawn = _drawing
	_drawn_carried = _drawing_carried
	_strip = -1


static func _make_atlas() -> Dictionary:
	var rs := RenderingServer
	var viewport := rs.viewport_create()
	rs.viewport_set_size(viewport, SIZE.x, SIZE.y)
	rs.viewport_set_disable_3d(viewport, true)
	rs.viewport_set_transparent_background(viewport, true)
	# Each draw is one strip: the rest stays as the last draws left it.
	rs.viewport_set_clear_mode(viewport, RenderingServer.VIEWPORT_CLEAR_NEVER)
	rs.viewport_set_update_mode(viewport, RenderingServer.VIEWPORT_UPDATE_DISABLED)
	rs.viewport_set_active(viewport, true)
	var canvas := rs.canvas_create()
	rs.viewport_attach_canvas(viewport, canvas)
	var item := rs.canvas_item_create()
	rs.canvas_item_set_parent(item, canvas)
	rs.canvas_item_add_rect(item, Rect2(Vector2.ZERO, SIZE), Color.WHITE)
	var material := rs.material_create()
	rs.material_set_shader(material, _AtlasShader.get_rid())
	rs.canvas_item_set_material(item, material)
	return {"viewport": viewport, "canvas": canvas, "item": item, "material": material}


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
	match typeof(a):
		TYPE_FLOAT:
			return absf(a - b) > REDRAW_CHANGE
		TYPE_VECTOR2, TYPE_VECTOR3, TYPE_VECTOR4:
			return (a - b).abs()[(a - b).abs().max_axis_index()] > REDRAW_CHANGE
		TYPE_COLOR:
			var d := Vector4(a.r - b.r, a.g - b.g, a.b - b.b, a.a - b.a).abs()
			return d[d.max_axis_index()] > REDRAW_CHANGE
	return a != b
