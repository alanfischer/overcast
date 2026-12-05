extends RefCounted
## A shader drawn into a texture off screen, as {viewport, canvas, item, material} RIDs: the sky's
## air LUT and the thunderheads' atlas. The viewport draws when its update mode says.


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


static func release(rids: Dictionary) -> void:
	for key in ["item", "material", "canvas", "viewport"]:
		if rids.has(key):
			RenderingServer.free_rid(rids[key])
