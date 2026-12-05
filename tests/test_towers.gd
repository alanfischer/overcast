extends "res://tests/suite.gd"
## The thunderheads' atlas: drawn while a drawing sky has any, and drawn again only when they
## have changed enough to show.

const SkyScript = preload("res://addons/overcast/overcast_sky.gd")
const Towers = preload("res://addons/overcast/overcast_towers.gd")


func test_an_atlas_only_while_a_drawing_sky_has_towers() -> void:
	var sky := SkyScript.new()
	sky.drawing = true
	assert_eq(sky._towers, null, "no thunderheads, no atlas")
	sky.cloud_towering = 0.6
	assert_ne(sky._towers, null, "made once there are some")
	sky.drawing = false
	assert_eq(sky._towers, null, "freed when the sky stops drawing")
	sky.drawing = true
	assert_ne(sky._towers, null, "and made again when it starts")
	assert_false(sky.settled(), "not settled till the atlas is drawn")
	sky.cloud_towering = 0.0
	assert_eq(sky._towers, null, "freed when they clear")
	assert_true(sky.settled(), "nothing left to draw")
	sky.drawing = false


func test_small_changes_do_not_redraw() -> void:
	var base := [0.5, Vector3(0.0, 1.0, 0.0), Color(1, 0.9, 0.8), Vector2(-10, -3.5)]
	assert_false(Towers._changed(base, base.duplicate()), "the same")
	assert_false(Towers._changed(base, [0.501, Vector3(0.0, 1.0, 0.002), Color(1, 0.902, 0.8), Vector2(-10, -3.5)]),
		"under a quarter degree of sun")
	assert_true(Towers._changed(base, [0.51, base[1], base[2], base[3]]), "a float moved")
	assert_true(Towers._changed(base, [base[0], Vector3(0.0, 0.99, 0.1), base[2], base[3]]), "the sun moved")
	assert_true(Towers._changed(base, [base[0], base[1], Color(1, 0.8, 0.8), base[3]]), "a colour changed")
	assert_true(Towers._changed(base, [base[0], base[1], base[2]]), "one went missing")
	assert_true(Towers._changed([null], [0.0]), "one was set")


func test_the_viewer_travels_at_world_scale() -> void:
	var sky := SkyScript.new()
	assert_almost_eq(sky.get("shader_parameter/towering_km"), 0.001 / sky.world_scale, 1e-9,
		"a world unit is 1/world_scale real metres")
	sky.world_scale = 1.0
	assert_almost_eq(sky.get("shader_parameter/towering_km"), 0.001, 1e-9, "a world at real size")
