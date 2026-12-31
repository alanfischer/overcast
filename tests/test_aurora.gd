extends "res://tests/suite.gd"
## The aurora: where the oval stands over a place, and where it is seen from there.

const SkyScript = preload("res://addons/overcast/overcast_sky.gd")


func _spearfish(hours: float) -> OvercastSky:
	var sky := SkyScript.new({"latitude": 44.49, "longitude": -103.86, "utc_offset": -7.0,
		"date": "2026-12-23", "time_of_day": hours, "placed": true})
	return sky


func test_geomagnetic_latitude_and_the_way_to_the_pole() -> void:
	assert_almost_eq(SkyScript.magnetic_latitude(44.49, -103.86), 52.1, 0.3, "Spearfish, about 52 degrees")
	assert_almost_eq(SkyScript.magnetic_latitude(64.84, -147.72), 65.7, 0.3, "Fairbanks, under the oval")
	assert_almost_eq(SkyScript.magnetic_latitude(69.65, 18.96), 67.5, 0.3, "Tromso")
	assert_lt(SkyScript.magnetic_latitude(-42.88, 147.33), -45.0, "Hobart, toward the southern oval")
	assert_almost_eq(SkyScript.magnetic_bearing(44.49, -103.86), 7.7, 0.5, "from Spearfish a little east of north")
	assert_almost_eq(SkyScript.magnetic_bearing(51.5, -0.13), 345.2, 0.5, "from London a little west of north")
	assert_almost_eq(SkyScript.magnetic_bearing(-42.88, 147.33), 189.1, 0.5, "from Hobart, south")


func test_the_oval_reaches_further_in_a_storm_and_near_midnight() -> void:
	assert_almost_eq(SkyScript.aurora_edge_at(5.0, 23.0), 58.0, 1e-4, "a minor storm's edge near midnight")
	assert_almost_eq(SkyScript.aurora_edge_at(9.0, 23.0), 50.0, 1e-4, "the greatest storm's")
	assert_gt(SkyScript.aurora_edge_at(5.0, 18.0), SkyScript.aurora_edge_at(5.0, 23.0), "nearer the pole at dusk")
	assert_gt(SkyScript.aurora_edge_at(5.0, 11.0), SkyScript.aurora_edge_at(5.0, 18.0), "and nearer still by day")


func test_magnetic_local_time_follows_the_sun() -> void:
	var night := _spearfish(23.0)
	var mlt := night.magnetic_local_time()
	assert_lt(minf(absf(mlt - 24.0), mlt), 1.5, "Spearfish's 11 pm is near magnetic midnight (%.2f)" % mlt)
	var noon := _spearfish(12.0)
	assert_almost_eq(noon.magnetic_local_time(), 12.0, 1.5, "and its noon near magnetic noon")


func test_where_the_lights_are_seen_from_spearfish() -> void:
	var sky := _spearfish(23.0)
	sky.aurora_kp = 5.0
	var low := sky.aurora_dir()
	assert_lt(low.z, 0.0, "a minor storm's, toward the north")
	assert_gt(low.x, 0.0, "a little east of it, toward the geomagnetic pole")
	assert_lt(rad_to_deg(asin(low.y)), 12.0, "and low: its curtains' feet near the horizon")
	sky.aurora_kp = 0.0
	assert_lt(sky.aurora_dir().y, 0.0, "a quiet oval's feet under the horizon, only tops if anything")
	sky.aurora_kp = 8.0
	assert_gt(sky.aurora_dir().y, 0.9, "a severe storm's nearly overhead")
	sky.aurora_kp = 9.0
	assert_gt(sky.aurora_dir().z, 0.0, "the greatest storm's reach past us: its edge to the south")


func test_off_until_turned_on() -> void:
	var sky := _spearfish(23.0)
	assert_eq(sky.aurora, 0.0, "no aurora unless asked for")
	sky.aurora = 1.0
	sky.aurora_kp = 12.0
	assert_eq(sky.aurora_kp, 9.0, "Kp stops at 9")
	sky.aurora = -1.0
	assert_eq(sky.aurora, 0.0, "and the brightness at 0")
	assert_eq(sky.aurora_light, 0.0, "nor any light from it")
	sky.aurora_light = -1.0
	assert_eq(sky.aurora_light, 0.0, "which stops at 0 too")
	assert_eq(SkyScript.new({"aurora_light": 0.5}).aurora_light, 0.5, "set as the sky is made, too")


func test_drawn_ahead_once_whole_and_only_by_night() -> void:
	var sky := _spearfish(23.0)
	assert_true(sky.aurora_ahead, "ahead of time unless told not to")
	sky.aurora = 1.0
	sky._start()
	var dome = sky._aurora_dome
	for i in dome.STRIPS:
		sky._tick_aurora_dome()
	assert_false(dome.whole(), "not looked up while a strip is missing")
	assert_eq(RenderingServer.material_get_param(sky.get_rid(), &"aurora_dome_on"), null, "nor is the sky told to")
	sky._tick_aurora_dome()
	assert_true(dome.whole(), "looked up once every strip is drawn")
	sky.time_of_day = 12.0
	sky._tick_aurora_dome()
	assert_false(dome.whole(), "let go of by day")
	sky.aurora_ahead = false
	assert_eq(sky._aurora_dome, null, "and gone when no longer asked for")
