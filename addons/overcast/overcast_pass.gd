extends RefCounted
## A shader drawn into a texture off screen, as {viewport, canvas, item, material} RIDs: the sky's
## air LUT, the thunderheads' atlas and the cloud domes. The viewport draws when its update mode
## says.

## Prefixes of the sky's parameters no pass draws from: what the passes write into the sky
## themselves, and what turns with the clock (stars, planets, lightning) and would draw a pass
## again every look.
const _NOT_INPUTS := ["cloud_dome", "aurora_dome", "tower_atlas", "towering_carried", "flash_", "star_", "body_",
	"night_stars"]


static func make(size: Vector2i, shader: Shader) -> Dictionary:
	var rs := RenderingServer
	var viewport := rs.viewport_create()
	rs.viewport_set_size(viewport, size.x, size.y)
	rs.viewport_set_disable_3d(viewport, true)
	rs.viewport_set_active(viewport, true)
	var canvas := rs.canvas_create()
	rs.viewport_attach_canvas(viewport, canvas)
	var item := rs.canvas_item_create()
	rs.canvas_item_set_parent(item, canvas)
	rs.canvas_item_add_rect(item, Rect2(Vector2.ZERO, size), Color.WHITE)
	var material := rs.material_create()
	rs.material_set_shader(material, shader.get_rid())
	rs.canvas_item_set_material(item, material)
	return {"viewport": viewport, "canvas": canvas, "item": item, "material": material}


## A pass drawn a strip at a time (draw_strip): the rest stays as the last draws left it.
static func make_strips(size: Vector2i, shader: Shader) -> Dictionary:
	var rids := make(size, shader)
	var rs := RenderingServer
	rs.viewport_set_transparent_background(rids["viewport"], true)
	rs.viewport_set_clear_mode(rids["viewport"], RenderingServer.VIEWPORT_CLEAR_NEVER)
	rs.viewport_set_update_mode(rids["viewport"], RenderingServer.VIEWPORT_UPDATE_DISABLED)
	return rids


## Draws `count` strips from strip `strip` of `strips`, top first, into a make_strips pass `size`
## big; its shader's `strip` uniform gets the rows (0 to 1) drawn.
static func draw_strip(rids: Dictionary, strip: int, strips: int, size: Vector2i, count := 1) -> void:
	var rs := RenderingServer
	var rows := Vector2(strip, strip + count) / float(strips)
	rs.material_set_param(rids["material"], &"strip", rows)
	rs.canvas_item_clear(rids["item"])
	rs.canvas_item_add_rect(rids["item"], Rect2(0.0, rows.x * size.y, size.x, (rows.y - rows.x) * size.y), Color.WHITE)
	rs.viewport_set_update_mode(rids["viewport"], RenderingServer.VIEWPORT_UPDATE_ONCE)


## The parameters of `shader` the sky sets, by name: what a pass drawing it draws from. `own` are
## prefixes of the ones the pass sets itself.
static func inputs(shader: Shader, own: Array) -> Array[StringName]:
	var skip := _NOT_INPUTS + own
	var names: Array[StringName] = []
	for u in shader.get_shader_uniform_list():
		var name: String = u["name"]
		if not skip.any(func(p: String) -> bool: return name.begins_with(p)):
			names.append(StringName(name))
	return names


## The values of `names` on `material`.
static func read(material: RID, names: Array[StringName]) -> Array:
	var values := []
	values.resize(names.size())
	for i in names.size():
		values[i] = RenderingServer.material_get_param(material, names[i])
	return values


## Sets `values` (read) of `names` on `material`, leaving the unset ones as they are.
static func write(material: RID, names: Array[StringName], values: Array) -> void:
	for i in names.size():
		if values[i] != null:
			RenderingServer.material_set_param(material, names[i], values[i])


static func release(rids: Dictionary) -> void:
	for key in ["item", "material", "canvas", "viewport"]:
		if rids.has(key):
			RenderingServer.free_rid(rids[key])
