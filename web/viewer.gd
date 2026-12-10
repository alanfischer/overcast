extends Node
## The sky over a real place, in a browser: the demo's field under the weather Open-Meteo and NASA
## have for it, driven by the page around it (web/shell.html). The page calls window.overcastSky's
## place, time, look, live and save; the sky answers through window.overcastStatus.

const Demo = preload("res://demo/demo.tscn")
const STAND := Vector3(0, 1.7, 8)
## Seconds between reports to the page.
const _REPORT := 0.25
## A moment further ahead than this has no satellite frame yet.
const _FUTURE := 600.0

var demo: Node3D
var sky: OvercastSky
var weather: OvercastWeather
var _now := true  # the clock follows the real time
var _live := true
var _notes := {}
var _page: JavaScriptObject
var _callbacks := []  # the page's handles on us live as long as these
var _since := 0.0
var _touches := {}  # finger index: where it is
var _pinch := 0.0  # the fingers' span at the last touch event
var _pinching := false


func _ready() -> void:
	demo = Demo.instantiate()
	demo.buildings = false
	add_child(demo)
	demo.get_node("UI").visible = false
	demo.camera.position = STAND
	sky = demo.sky
	weather = demo.weather
	OvercastClouds.set_volumetric(true)
	if not OS.has_feature("web"):
		return
	_page = JavaScriptBridge.get_interface("window")
	var api: JavaScriptObject = JavaScriptBridge.create_object("Object")
	for call in [["place", _place], ["time", _time], ["look", _look], ["live", _set_live], ["save", _save]]:
		var cb := JavaScriptBridge.create_callback(call[1])
		_callbacks.append(cb)
		api[call[0]] = cb
	_page.overcastReady(api)


## [latitude, longitude, hours ahead of UTC]
func _place(args: Array) -> void:
	var t := sky.unix_time
	sky.latitude = args[0]
	sky.longitude = args[1]
	sky.utc_offset = args[2]
	sky.placed = true
	sky.unix_time = t
	_notes.clear()
	_feeds()


## [Unix seconds], or [0] for now.
func _time(args: Array) -> void:
	_now = float(args[0]) <= 0.0
	sky.unix_time = Time.get_unix_time_from_system() if _now else float(args[0])
	_feeds()


## [compass bearing, pitch, field of view], degrees.
func _look(args: Array) -> void:
	demo._yaw = deg_to_rad(-float(args[0]))
	demo._pitch = clampf(deg_to_rad(float(args[1])), -1.4, 1.4)
	demo.camera.fov = clampf(float(args[2]), 5.0, 120.0)


## [on]: the real weather, or a clear sky.
func _set_live(args: Array) -> void:
	_live = bool(args[0])
	_feeds()
	if not _live:
		weather.conditions = null
		weather.rain = 0.0
		weather.visibility = OvercastWeather.CLEAR_VISIBILITY
		for key in [&"cloud_amount", &"mid_cloud_amount", &"cirrus_amount", &"cloud_towering"]:
			sky.set(key, 0.0)


func _save(_args: Array) -> void:
	var png := get_viewport().get_texture().get_image().save_png_to_buffer()
	JavaScriptBridge.download_buffer(png, "sky.png", "image/png")


## The forecast whenever the weather is live, and the satellite while the moment is not ahead.
func _feeds() -> void:
	_feed(OvercastForecast, "Forecast", _live and sky.placed)
	_feed(OvercastSatellite, "Satellite",
		_live and sky.placed and sky.unix_time <= Time.get_unix_time_from_system() + _FUTURE)


func _feed(kind: GDScript, label: String, on: bool) -> void:
	var feed := weather.get_node_or_null(label)
	if feed and not on:
		weather.remove_child(feed)
		feed.queue_free()
		_notes.erase(label)
	elif feed == null and on:
		feed = kind.new()
		feed.name = label
		feed.enabled = true
		feed.failed.connect(func(m: String) -> void: _notes[label] = m)
		feed.updated.connect(func() -> void: _notes.erase(label))
		weather.add_child(feed)


func _process(delta: float) -> void:
	if _now and sky.placed:
		sky.unix_time = Time.get_unix_time_from_system()
	_since += delta
	if _page == null or _since < _REPORT:
		return
	_since = 0.0
	_page.overcastStatus(JSON.stringify(_status()))


## Two fingers on a touch screen zoom: the browser sends no magnify gesture, only the touches, so the
## pinch is read from how far apart they are. While one is under way, and until every finger is
## lifted, the first finger's drag does not turn the view.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		_pinch = _span()
		if _touches.size() >= 2:
			_pinching = true
		elif _touches.is_empty():
			_pinching = false
	elif event is InputEventScreenDrag and _touches.has(event.index):
		_touches[event.index] = event.position
		var span := _span()
		if _pinch > 0.0 and span > 0.0:
			demo.camera.fov = clampf(demo.camera.fov * _pinch / span, 5.0, 120.0)
		_pinch = span
	elif event is InputEventMouseMotion and _pinching:
		get_viewport().set_input_as_handled()


## How far apart the first two fingers are, or 0 with fewer down.
func _span() -> float:
	if _touches.size() < 2:
		return 0.0
	var at: Array = _touches.values()
	return (at[0] as Vector2).distance_to(at[1])


func _unhandled_input(event: InputEvent) -> void:
	var zoom := 0.0
	if event is InputEventMouseButton and event.pressed:
		zoom = {MOUSE_BUTTON_WHEEL_UP: 1.0 / 1.1, MOUSE_BUTTON_WHEEL_DOWN: 1.1}.get(event.button_index, 0.0)
	elif event is InputEventMagnifyGesture:
		zoom = 1.0 / event.factor
	if zoom > 0.0:
		demo.camera.fov = clampf(demo.camera.fov * zoom, 5.0, 120.0)


func _status() -> Dictionary:
	var s := {"bearing": fposmod(-rad_to_deg(demo._yaw), 360.0), "pitch": rad_to_deg(demo._pitch),
		"fov": demo.camera.fov, "placed": sky.placed, "lat": sky.latitude, "lon": sky.longitude, "unix": sky.unix_time, "live": _live,
		"sun": _sighting(sky.sun_dir_now()), "moon": _sighting(sky.moon_dir()),
		"phase": sky.phase(), "notes": _notes.values()}
	var bodies := []
	for b in sky.bodies():
		var d := _sighting(b["dir"])
		d["name"] = b["body"].name
		d["magnitude"] = b["magnitude"]
		bodies.append(d)
	s["bodies"] = bodies
	var forecast: OvercastForecast = weather.get_node_or_null("Forecast")
	var c := forecast.conditions_at(sky.unix_time) if forecast else null
	if c:
		s["weather"] = {"low": c.low_cover, "mid": c.mid_cover, "high": c.high_cover,
			"base": c.low_base, "temperature": c.temperature, "rain": c.rain,
			"visibility": c.visibility, "wind": Vector2(c.wind.x, c.wind.z).length()}
	var satellite: OvercastSatellite = weather.get_node_or_null("Satellite")
	if satellite and satellite.frame > 0:
		s["satellite"] = satellite.frame
	return s


## Altitude and compass bearing of a world direction (north is -Z), degrees.
func _sighting(d: Vector3) -> Dictionary:
	return {"alt": rad_to_deg(asin(clampf(d.y, -1.0, 1.0))),
		"az": fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0)}
