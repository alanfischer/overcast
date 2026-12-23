extends "res://tests/suite.gd"

const Satellite = preload("res://addons/overcast/overcast_satellite.gd")
const SkyScript = preload("res://addons/overcast/overcast_sky.gd")
const Clouds = preload("res://addons/overcast/overcast_clouds.gd")
const Globals = preload("res://addons/overcast/overcast_globals.gd")
const Weather = preload("res://addons/overcast/overcast_weather.gd")


## Asks nothing of NASA: notes where it would have.
class AskingSatellite extends Satellite:
	var asked := []

	func _fetch(_w: OvercastWeather, place: Vector2, want: int) -> void:
		_asked = [place, want]
		asked.append(place)

## A colour map as GIBS writes one: white for the coldest, a colour, then a grey ramp.
const XML := """<ColorMaps><ColorMap><Entries>
<ColorMapEntry rgb="255,255,255" transparent="false" sourceValue="(-92.1,-91.1]" value="(-92.1,-91.1]" ref="0"/>
<ColorMapEntry rgb="0,200,0" transparent="false" sourceValue="(-41.1,-40.1]" value="(-41.1,-40.1]" ref="1"/>
<ColorMapEntry rgb="200,200,200" transparent="false" sourceValue="(-20.25,-19.75]" value="(-20.25,-19.75]" ref="2"/>
<ColorMapEntry rgb="100,100,100" transparent="false" sourceValue="(19.75,20.25]" value="(19.75,20.25]" ref="3"/>
<ColorMapEntry rgb="0,0,0" transparent="true" nodata="true" ref="4"/>
</Entries></ColorMap></ColorMaps>"""


func test_the_colour_map_reads_back_to_temperatures() -> void:
	var map := Satellite.parse_colormap(XML)
	assert_eq(map.size(), 4, "every coloured entry, not the no-data one")
	var cache := {}
	assert_almost_eq(Satellite.temperature_of(0x646464, map, cache), 20.0, 1e-3, "an entry's colour, its middle")
	assert_almost_eq(Satellite.temperature_of(0x969696, map, cache), 0.0, 1e-3, "a grey between two, between them")
	assert_almost_eq(Satellite.temperature_of(0x64C864, map, cache), -30.0, 1.0,
		"a colour off the map, by the nearest step")
	assert_true(cache.has(0x969696), "kept for the next frame")


func test_it_carries_nasa_colour_map_and_asks_only_for_frames() -> void:
	var map: Array = preload("res://addons/overcast/overcast_satellite_colors.gd").colormap()
	assert_eq(map.size(), 237, "every coloured entry of GIBS' map, not the open-ended last")
	for i in map.size() - 1:
		assert_true(map[i][1] < map[i + 1][1], "coldest first")
	var cache := {}
	assert_almost_eq(Satellite.temperature_of(0xC5C5C5, map, cache), -18.85, 1e-3, "the grey ramp's top")
	assert_almost_eq(Satellite.temperature_of(0x949494, map, cache), 0.15, 1e-3, "freezing")
	assert_almost_eq(Satellite.temperature_of(0x00FFFF, map, cache), -19.35, 1e-3, "the last blue")
	assert_almost_eq(Satellite.temperature_of(0xFFFF00, map, cache), -50.6, 1e-3, "the yellow")
	var sat: Node = _keep(Satellite.new())
	assert_eq(sat._colormap.size(), 237, "ready without asking NASA for it")
	var source := FileAccess.get_file_as_string("res://addons/overcast/overcast_satellite.gd")
	assert_false(source.contains("colormaps/"), "nor fetching it")


func test_a_deck_does_not_open_into_hard_holes() -> void:
	var map: Array = preload("res://addons/overcast/overcast_satellite_colors.gd").colormap()
	var frame := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	frame.fill(Color8(189, 189, 189))  # a -16 C deck
	for y in range(6, 14):
		for x in range(6, 14):
			frame.set_pixel(x, y, Color8(156, 156, 156))  # a -3 C gap in it, 5.5 C air
	frame.set_pixel(19, 0, Color8(134, 134, 134))  # 5.6 C: ground at the air's warmth
	var cover := Satellite.cover_from(frame, map, 5.5)
	assert_eq(cover.get_pixel(3, 3).r, 1.0, "the deck is cloud")
	assert_gt(cover.get_pixel(6, 10).r, 0.3, "the gap's edge closes softly")
	assert_lt(cover.get_pixel(8, 10).r, cover.get_pixel(6, 10).r, "less so further in")
	assert_lt(cover.get_pixel(10, 10).a, 0.5, "a gap colder than the ground under a deck has little say")
	var clear := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	clear.fill(Color8(156, 156, 156))
	clear.set_pixel(5, 5, Color8(189, 189, 189))
	var fair := Satellite.cover_from(clear, map, 5.5)
	assert_eq(fair.get_pixel(12, 12).a, 1.0, "under a clear frame, clear keeps all its say")
	assert_eq(fair.get_pixel(5, 5).r, 1.0, "and a small cloud all it has")


func test_tops_colder_than_clear_ground_are_cloud_and_say_how_high() -> void:
	var map := Satellite.parse_colormap(XML)
	var frame := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	frame.fill(Color8(100, 100, 100))
	for y in 8:
		frame.set_pixel(0, y, Color8(200, 200, 200))
	var cover := Satellite.cover_from(frame, map, 20.0)
	assert_eq(cover.get_format(), Image.FORMAT_RGBA8, "cloud, top and say")
	assert_eq(cover.get_pixel(0, 1).r, 1.0, "a -20 C top over 20 C ground is cloud")
	assert_almost_eq(cover.get_pixel(0, 1).g * Satellite.COVER_TOP_KM, 40.0 / 6.5, 0.1,
		"its top by the lapse rate")
	assert_eq(cover.get_pixel(5, 1).r, 0.0, "the ground clear")
	assert_eq(cover.get_pixel(5, 1).a, 1.0, "and sure of it")
	frame.fill(Color8(100, 100, 100))
	frame.set_pixel(0, 0, Color8(110, 110, 110))
	var flat := Satellite.cover_from(frame, map, 26.0)
	assert_eq(flat.get_pixel(3, 3).r, 0.0, "a clear night: ground under the air is still clear")
	assert_eq(flat.get_pixel(3, 3).a, 1.0, "and says so")
	frame.fill(Color8(200, 200, 200))
	assert_eq(Satellite.cover_from(frame, map, 20.0).get_pixel(3, 3).r, 1.0,
		"a frame cloudy all over is cloud, by the air")
	frame.fill(Color(0, 0, 0, 0))
	assert_eq(Satellite.cover_from(frame, map, 20.0), null, "an empty frame is none")


func test_clear_says_nothing_of_a_deck_too_low_to_see() -> void:
	var map := Satellite.parse_colormap(XML)
	var frame := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	# A winter morning: a stratus deck over the whole frame, its top at 0 C under 4 C air.
	frame.fill(Color8(150, 150, 150))
	frame.set_pixel(0, 0, Color(0, 0, 0, 0))
	var cover := Satellite.cover_from(frame, map, 4.0)
	assert_eq(cover.get_pixel(3, 3).r, 0.0, "the deck is as warm as clear ground, so it reads clear")
	var seen := cover.get_pixel(3, 3).b * Satellite.COVER_TOP_KM
	assert_almost_eq(seen, 18.0 / 6.5, 0.1, "a top must reach 10 C under the coldest clear night, by the lapse rate")
	assert_gt(seen - Satellite.COVER_SEEN_KM, 1.5,
		"so a low layer at 1.5 km is under what it can see, and keeps the forecast's cloud")
	assert_lt(seen, 4.0, "while a mid layer at 4 km is clear where it is")
	assert_eq(cover.get_pixel(0, 0).b, cover.get_pixel(3, 3).b, "kept where the frame holds nothing")
	assert_eq(cover.get_pixel(0, 0).a, 0.0, "which still has no say")
	frame.fill(Color8(100, 100, 100))
	var night := Satellite.cover_from(frame, map, 28.0)
	assert_almost_eq(night.get_pixel(3, 3).b * Satellite.COVER_TOP_KM, 18.0 / 6.5, 0.1,
		"ground well under the air: no higher than the coldest clear night asks")
	frame.fill(Color8(100, 100, 100))
	assert_almost_eq(Satellite.cover_from(frame, map, 20.0).get_pixel(3, 3).b * Satellite.COVER_TOP_KM,
		16.0 / 6.5, 0.1, "clear ground as warm as the air: 16 C under it")


func test_a_frame_clear_all_over_clears_low_cloud_unless_a_deck_is_forecast() -> void:
	var map: Array = preload("res://addons/overcast/overcast_satellite_colors.gd").colormap()
	# A clear evening over Spearfish: no cloud anywhere in the frame, the ground's hills and
	# valleys a few degrees apart.
	var frame := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	for y in 20:
		for x in 20:
			frame.set_pixel(x, y, Color8(150, 150, 150) if (x + y) % 2 == 0 else Color8(160, 160, 160))
	var open := Satellite.cover_from(frame, map, 2.0)
	assert_eq(open.get_pixel(5, 5).r, 0.0, "clear")
	assert_eq(open.get_pixel(5, 5).b, 0.0, "and sure of it down to the ground: the forecast's scattered low cloud goes")
	var under := Satellite.cover_from(frame, map, 2.0, {}, 1.0)
	assert_almost_eq(under.get_pixel(5, 5).b * Satellite.COVER_TOP_KM, 18.0 / 6.5, 0.1,
		"under a forecast deck, which may be stratus as warm as the ground, no lower than a top can read")
	for y in 4:
		for x in 20:
			frame.set_pixel(x, y, Color8(197, 197, 197))  # a -19 C bank over a fifth of it
	var banked := Satellite.cover_from(frame, map, 2.0)
	assert_eq(banked.get_pixel(5, 15).b, under.get_pixel(5, 5).b,
		"a frame with cloud in it says nothing of layers too low to read, as before")


func test_a_deck_over_the_whole_frame_is_cloud() -> void:
	var map := Satellite.parse_colormap(XML)
	var frame := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	# This morning over Spearfish: a deck's -18 C top over every pixel, under 1.7 C air.
	frame.fill(Color8(195, 195, 195))
	var cover := Satellite.cover_from(frame, map, 1.7)
	assert_almost_eq(cover.get_pixel(3, 3).r, 1.0, 0.01,
		"colder than any clear ground under the air could be: cloud, with nothing clear to go by")
	assert_almost_eq(cover.get_pixel(3, 3).g * Satellite.COVER_TOP_KM, 19.7 / 6.5, 0.1, "topped near 3 km")
	# A still clear night: the ground 8 C under the air, and higher ground a little colder still.
	frame.fill(Color8(140, 140, 140))
	frame.set_pixel(0, 0, Color8(147, 147, 147))
	var hills := Satellite.cover_from(frame, map, 12.0)
	assert_eq(hills.get_pixel(3, 3).r, 0.0, "the ground clear")
	assert_eq(hills.get_pixel(0, 0).r, 0.0, "and the hills too")


func test_frames_and_satellites() -> void:
	var now := 1794960000.0
	assert_eq(Satellite.frame_time(now - 7200.0 + 450.0, now), int(now - 7200.0), "the last frame at or before")
	assert_lt(Satellite.frame_time(now, now), int(now - 1700.0), "none newer than is out yet")
	assert_eq(Satellite.layer_for(-103.9), "GOES-East_ABI_Band13_Clean_Infrared", "the Black Hills: GOES-East")
	assert_eq(Satellite.layer_for(-150.0), "GOES-West_ABI_Band13_Clean_Infrared", "Hawaii: GOES-West")
	assert_eq(Satellite.layer_for(151.2), "Himawari_AHI_Band13_Clean_Infrared", "Sydney: Himawari")
	assert_eq(Satellite.layer_for(2.35), "", "Paris: out of their sight")


func test_a_cover_map_is_laid_and_taken_up() -> void:
	var sky := SkyScript.new({"north": 90.0})
	sky.drawing = true
	sky._start()
	var white := Image.create(4, 4, false, Image.FORMAT_L8)
	white.fill(Color.WHITE)
	var map := ImageTexture.create_from_image(white)
	sky.set_cover_map(map, 200000.0)
	var laid: Image = Globals.value("overcast_cover_map").get_image()
	assert_eq(laid.get_size(), Vector2i(8, 4), "laid, beside room for the one before")
	assert_eq(laid.get_pixel(1, 1), Color.WHITE, "on the left")
	var frame: Vector4 = Globals.value("overcast_cover_map_frame")
	assert_vec2_almost_eq(Vector2(frame.x, frame.y), Vector2(0.0, 1.0), 1e-5,
		"east turned with the world's north: north at +X puts east at +Z")
	assert_eq(frame.z, 200000.0, "its span")
	assert_almost_eq(frame.w, sky.world_scale, 1e-6, "and the world's scale")
	assert_eq(Globals.value("overcast_cover_map_place").z, 1.0, "with full say")
	var next := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_L8))
	sky.set_cover_map(next, 200000.0)
	laid = Globals.value("overcast_cover_map").get_image()
	assert_eq(laid.get_pixel(1, 1), Color.BLACK, "the next frame laid")
	assert_eq(laid.get_pixel(5, 1), Color.WHITE, "beside the one before, in the one texture")
	assert_eq(Globals.value("overcast_cover_map_place").z, 0.0, "fading in from nothing")
	assert_eq(Globals.value("overcast_cover_map_was_place").z, 1.0, "the old one whole")
	Clouds._fade_cover_maps(Clouds.COVER_FADE * 0.5)
	assert_almost_eq(Globals.value("overcast_cover_map_place").z, 0.5, 1e-6, "halfway")
	assert_almost_eq(Globals.value("overcast_cover_map_was_place").z, 0.5, 1e-6, "both")
	Clouds._fade_cover_maps(Clouds.COVER_FADE)
	assert_eq(Globals.value("overcast_cover_map_place").z, 1.0, "then the new one alone")
	assert_eq(Globals.value("overcast_cover_map_was_place").z, 0.0, "the old one gone")
	sky.set_cover_map(null, 200000.0)
	assert_eq(Globals.value("overcast_cover_map_place").z, 0.0, "taken up")
	sky.set_cover_map(map, 200000.0)
	sky.drawing = false
	assert_eq(Globals.value("overcast_cover_map_place").z, 0.0, "gone with the sky that laid it")


func test_a_move_takes_up_the_last_places_frame() -> void:
	var w: Weather = _keep(Weather.new())
	var sky := SkyScript.new()
	sky.latitude = 10.0
	sky.longitude = -100.0
	sky.placed = true
	w.sky = sky
	var s: AskingSatellite = _keep(AskingSatellite.new())
	s.weather = w
	s.enabled = true
	s._process(0.0)
	assert_eq(s.asked, [Vector2(10.0, -100.0)], "asked for the place")
	s.frame = 1
	w.set_cover_map(ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_L8)), Satellite.SPAN)
	s._retry_at = Time.get_unix_time_from_system() + 60.0
	sky.longitude = -90.0
	s._process(0.0)
	assert_eq(w._cover_map, null, "moved, the frame laid was another place's")
	assert_eq(s.frame, 0, "and is gone")
	assert_eq(s.asked, [Vector2(10.0, -100.0), Vector2(10.0, -90.0)], "the new place asked for at once")
