class_name OvercastSatellite
extends Node
## Where the clouds really are round a placed sky (OvercastSky.placed): geostationary infrared
## from NASA GIBS (gibs.earthdata.nasa.gov), every ten minutes, laid as the sky's cover map. Tops
## well colder than clear ground are cloud, and how cold says how high: each layer takes the cloud
## it tops and is clear where the satellite sees clear ground, whatever a forecast says.
## Under a top it has no say, so a forecast's lower layers stay there. It reads by the weather's
## `temperature`, the air at the ground. Fog and low cloud as warm as the ground are lost to it,
## so clear ground says nothing of layers too low for a top there to read as cloud: those keep
## what the forecast says, and a winter stratus deck it cannot see stays. A frame with no cloud
## anywhere in it is the exception: the forecast's scattered low cloud is not there either, and
## only a deck the forecast has stays.
## 2 km pixels: overhead that is one or two, so mostly it places the banks and gaps toward the
## horizon. GOES-East, GOES-West and Himawari see the
## Americas, the Pacific and East Asia; Europe, Africa and India are out of their sight.
##
## Off until `enabled`: turning it on sends the sky's latitude and longitude to NASA, so ask the
## player first. Imagery goes back a few months.

## A new frame was laid.
signal updated
## A fetch failed, or there is no satellite over the place; it tries again after _RETRY seconds.
signal failed(message: String)

const _WMS := "https://gibs.earthdata.nasa.gov/wms/epsg4326/best/wms.cgi"
const _Colors := preload("res://addons/overcast/overcast_satellite_colors.gd")
## Layer, and the longitude the satellite stands over.
const SATELLITES := [["GOES-East_ABI_Band13_Clean_Infrared", -75.2],
	["GOES-West_ABI_Band13_Clean_Infrared", -137.2], ["Himawari_AHI_Band13_Clean_Infrared", 140.7]]
## Degrees of longitude off a satellite past which it sees too slant to use.
const _REACH := 70.0
## Seconds between frames, how long one takes to be published, and how many to step back past a
## missing one.
const _FRAME := 600
const _LATENCY := 1800
const _STEPS_BACK := 6
## Real metres across the map, and its pixels: a little finer than the imagery's 2 km.
const SPAN := 200000.0
const _SIZE := 160
const _RETRY := 60.0
## Degrees the place moves before the frame laid is taken up as another place's.
const _MOVED := 0.05
const _METRES_PER_DEGREE := 111320.0
## °C under clear ground over which a pixel goes from clear to cloud.
const _CLOUD_COLDER := Vector2(9.0, 16.0)
## °C clear ground can lie under the air, on a still clear night.
const _GROUND_UNDER_AIR := 8.0
## °C under the coldest such ground over which a pixel is cloud whatever the frame: with less to
## spare than _CLOUD_COLDER, which allows for the frame's own ground, high and low, being the
## reference. A frame under one deck has no clear ground to go by, and its deck must still read.
const _CLOUD_UNDER_NIGHT := Vector2(4.0, 10.0)
## Share of a frame's pixels reading cloud over which it is under a deck, and fully so.
const _DECKED := Vector2(0.4, 0.6)
## °C under the air below which, under a deck, what reads clear may be cloud, and above which it
## is ground.
const _GROUND_SURE := Vector2(6.0, 1.0)
## Share of a frame's pixels reading even a little cloud (_SOME) under which it is open, all of
## it clear ground, and over which it is not: a frame that sees no cloud anywhere over 200 km
## sees none over the place either, however low, unless a forecast's deck says otherwise.
const _OPEN := Vector2(0.01, 0.05)
const _SOME := 0.25
## °C the frame's warm tenth stands over its cold tenth under which its ground reads too even to be
## ground, and over which it is: clear ground over 200 km shows its hills and valleys, the top of
## one deck over it all does not.
const _GROUND_TEXTURE := Vector2(1.5, 3.0)
## How far the forecast's low deck moves before a frame is read again under it.
const _DECK_CHANGE := 0.25
## Pixels each way a frame is softened over.
const _SOFTEN := 3
## °C the air cools per km up, and the km of a top at the map's green and blue 1 (the shader's
## too).
const _LAPSE := 6.5
const COVER_TOP_KM := 16.0
## Km under the height in blue where a top starts to read as cloud at all: _CLOUD_COLDER's spread
## by the lapse rate (the shader's COVER_SEEN_KM).
const COVER_SEEN_KM := (_CLOUD_COLDER.y - _CLOUD_COLDER.x) / _LAPSE

## Fetch and lay the satellite's clouds. Sends the sky's place to NASA.
@export var enabled := false:
	set(on):
		enabled = on
		if not on:
			_clear()
## The weather whose sky to lay it on: this node's parent when unset.
@export var weather: OvercastWeather

## Unix seconds (UTC) of the frame laid; 0 for none.
var frame := 0

var _http: HTTPRequest
var _colormap := _Colors.colormap()
var _colors := {}
var _busy := false
var _asked := []  # the place and frame last fetched for
var _at := Vector2.INF  # the place the frames are for
var _retry_at := -INF
var _deck := 0.0  # the forecast's low deck the frame laid was read under


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 30.0
	add_child(_http)


func _exit_tree() -> void:
	_clear()


func _process(_delta: float) -> void:
	var w := _target()
	var sky := w.current_sky() if w else null
	if not enabled or sky == null or not sky.placed:
		return
	var place := Vector2(sky.latitude, sky.longitude)
	if place.distance_to(_at) > _MOVED:
		# Another place's cloud is not here, nor is the frame on its way.
		_at = place
		_clear()
		_retry_at = -INF
	if _busy:
		return
	if frame != 0 and absf(_deck_of(w) - _deck) > _DECK_CHANGE:
		_asked = []  # read again: an open frame clears a low layer only where no deck is forecast
	var now := Time.get_unix_time_from_system()
	var asked := [place, frame_time(sky.unix_time, now)]
	if asked != _asked and now >= _retry_at:
		_fetch(w, asked[0], asked[1])


func _target() -> OvercastWeather:
	return weather if weather else get_parent() as OvercastWeather


## How far the weather's forecast spreads its low cloud into a deck (OvercastConditions.low_sheet);
## 0 without one.
static func _deck_of(w: OvercastWeather) -> float:
	return w.conditions.low_sheet if w.conditions else 0.0


## The frame to show at `t`: the last at or before it, and none newer than is published by `now`.
static func frame_time(t: float, now: float) -> int:
	return int(floorf(minf(t, now - _LATENCY) / _FRAME)) * _FRAME


## The layer of the satellite that sees `longitude` best, or "" for none.
static func layer_for(longitude: float) -> String:
	var best := ""
	var off := _REACH
	for s in SATELLITES:
		var d := absf(wrapf(longitude - s[1], -180.0, 180.0))
		if d < off:
			off = d
			best = s[0]
	return best


func _fetch(w: OvercastWeather, place: Vector2, want: int) -> void:
	_busy = true
	_asked = [place, want]
	var layer := layer_for(place.y)
	var error := ""
	if layer.is_empty():
		error = "no geostationary satellite over longitude %.1f" % place.y
	var map: Image
	var t := want
	if error.is_empty():
		for i in _STEPS_BACK:
			var got := await _download(_url(layer, place, t))
			if _asked != [place, want]:
				break
			if got.is_empty():
				error = "imagery request failed"
				break
			var img := Image.new()
			if img.load_png_from_buffer(got) == OK:
				# Off the main thread: a frame's colours take a good part of a frame to read.
				var out := [null]
				var air := w.temperature
				var deck := _deck_of(w)
				_deck = deck
				var task := WorkerThreadPool.add_task(func() -> void: out[0] = cover_from(img, _colormap, air, _colors, deck))
				while not WorkerThreadPool.is_task_completed(task):
					await get_tree().process_frame
				WorkerThreadPool.wait_for_task_completion(task)
				map = out[0]
				if map:
					break
			t -= _FRAME  # a frame missing from the record comes back empty
		if map == null and error.is_empty():
			error = "no frame near %s" % Time.get_datetime_string_from_unix_time(want)
	_busy = false
	if not is_inside_tree() or not enabled or _asked != [place, want]:
		return
	if map == null:
		_retry_at = Time.get_unix_time_from_system() + _RETRY
		_asked = []  # so it is asked again
		failed.emit(error)
		return
	# A sky's clock run fast asks for frame after frame: no sooner than one has faded in.
	_retry_at = Time.get_unix_time_from_system() + OvercastClouds.COVER_FADE
	frame = t
	w.set_cover_map(ImageTexture.create_from_image(map), SPAN)
	updated.emit()


func _url(layer: String, place: Vector2, t: int) -> String:
	var half_lat := SPAN * 0.5 / _METRES_PER_DEGREE
	var half_lon := half_lat / maxf(cos(deg_to_rad(place.x)), 0.05)
	return "%s?SERVICE=WMS&REQUEST=GetMap&VERSION=1.3.0&LAYERS=%s&CRS=EPSG:4326&BBOX=%.4f,%.4f,%.4f,%.4f&WIDTH=%d&HEIGHT=%d&FORMAT=image/png&TIME=%s" % [
		_WMS, layer, place.x - half_lat, place.y - half_lon, place.x + half_lat, place.y + half_lon,
		_SIZE, _SIZE, Time.get_datetime_string_from_unix_time(t) + "Z"]


## The body of a GET, empty if it failed.
func _download(url: String) -> PackedByteArray:
	if _http.request(url, OvercastForecast.request_headers()) != OK:
		return PackedByteArray()
	var res: Array = await _http.request_completed
	return res[3] if res[0] == HTTPRequest.RESULT_SUCCESS and res[1] == 200 else PackedByteArray()


func _clear() -> void:
	var w := _target() if is_inside_tree() else weather
	if w and frame != 0:
		w.set_cover_map(null, SPAN)
	frame = 0
	_asked = []


## GIBS' colour map: its colours in order of temperature, as [Vector3 rgb, °C] (each colour's
## middle).
static func parse_colormap(xml: String) -> Array:
	var out := []
	var entry := RegEx.create_from_string(
		"<ColorMapEntry rgb=\"(\\d+),(\\d+),(\\d+)\"[^>]*?value=\"[\\[(]([-\\d.]+),([-\\d.]+)[\\])]\"")
	for m in entry.search_all(xml):
		out.append([Vector3(int(m.get_string(1)), int(m.get_string(2)), int(m.get_string(3))),
			(float(m.get_string(4)) + float(m.get_string(5))) * 0.5])
	out.sort_custom(func(a, b) -> bool: return a[1] < b[1])
	return out


## The temperature a frame's colour stands for. The frames are drawn smooth, so most colours lie
## between two of the map's: each is placed on the nearest step from one to the next. Where the
## coldest tops' greys meet the ground's, the warmer reading wins. `cache` keeps what was found.
static func temperature_of(rgb: int, colormap: Array, cache: Dictionary) -> float:
	if cache.has(rgb):
		return cache[rgb]
	var c := Vector3(rgb >> 16, (rgb >> 8) & 255, rgb & 255)
	var best := INF
	var t := NAN
	for i in colormap.size() - 1:
		var p0: Vector3 = colormap[i][0]
		var d: Vector3 = colormap[i + 1][0] - p0
		var u := clampf((c - p0).dot(d) / maxf(d.length_squared(), 1e-6), 0.0, 1.0)
		var miss := (c - (p0 + d * u)).length_squared()
		if miss <= best:
			best = miss
			t = lerpf(colormap[i][1], colormap[i + 1][1], u)
	cache[rgb] = t
	return t


## `field` (w by h) averaged over a square `radius` pixels out from each.
static func _blurred(field: PackedFloat32Array, w: int, h: int, radius: int) -> PackedFloat32Array:
	var across := PackedFloat32Array()
	across.resize(field.size())
	for y in h:
		for x in w:
			var sum := 0.0
			for dx in range(-radius, radius + 1):
				sum += field[y * w + clampi(x + dx, 0, w - 1)]
			across[y * w + x] = sum
	var out := PackedFloat32Array()
	out.resize(field.size())
	for y in h:
		for x in w:
			var sum := 0.0
			for dy in range(-radius, radius + 1):
				sum += across[clampi(y + dy, 0, h - 1) * w + x]
			out[y * w + x] = sum
	return out


## The cover map from an infrared frame, with `air` the ground's air in °C: red how cloudy (a top
## well colder than clear ground, which is the frame's warm tenth or a little under the air,
## whichever is warmer; or a little colder than any clear ground could be under the air), green
## how high its top is, blue how high a top must stand to read as
## cloud here (both COVER_TOP_KM at 1, by the lapse rate from the air): what reads clear says
## nothing of layers under that. Alpha the say: none where the frame holds nothing, and little,
## in a frame mostly under cloud, where clear reads colder than the ground would. Each reading is
## softened over a few pixels round it, so a deck's gaps close softly. A frame that reads no cloud
## anywhere is open: its clear says what it says down to the ground, save under a deck the
## forecast has (`deck`, its low layer's sheet), which may be stratus as warm as the ground.
## Null if it holds next to nothing.
static func cover_from(frame_image: Image, colormap: Array, air: float, cache := {},
		deck := 0.0) -> Image:
	frame_image.convert(Image.FORMAT_RGBA8)
	var data := frame_image.get_data()
	var n := frame_image.get_width() * frame_image.get_height()
	var temps := PackedFloat32Array()
	temps.resize(n)
	var known := PackedFloat32Array()
	for i in n:
		var o := i * 4
		if data[o + 3] == 0:
			temps[i] = NAN
			continue
		var c := temperature_of((data[o] << 16) | (data[o + 1] << 8) | data[o + 2], colormap, cache)
		temps[i] = c
		known.append(c)
	if known.size() < n / 4:
		return null
	known.sort()
	var warm := known[int(known.size() * 0.9)]
	var night := air - _GROUND_UNDER_AIR
	var clear := maxf(warm, night)
	# A top lower than this is too warm to tell from the ground: clear here may be a low deck.
	var lowest := minf(_CLOUD_COLDER.y + air - clear, _CLOUD_UNDER_NIGHT.y + air - night)
	var w := frame_image.get_width()
	var h := frame_image.get_height()
	var clouds := PackedFloat32Array()
	clouds.resize(n)
	var cloudy := 0
	var some := 0
	for i in n:
		var c := temps[i]
		if is_nan(c):
			continue
		clouds[i] = maxf(smoothstep(_CLOUD_COLDER.x, _CLOUD_COLDER.y, clear - c),
			smoothstep(_CLOUD_UNDER_NIGHT.x, _CLOUD_UNDER_NIGHT.y, night - c))
		if clouds[i] >= 0.5:
			cloudy += 1
		if clouds[i] >= _SOME:
			some += 1
	# Nothing reads as cloud anywhere in a frame that shows the ground's lie: low cloud the
	# forecast scatters about is not there, though too low for a top there to read, and clear
	# says so to the ground.
	var open := (1.0 - smoothstep(_OPEN.x, _OPEN.y, float(some) / known.size())) \
		* smoothstep(_GROUND_TEXTURE.x, _GROUND_TEXTURE.y, warm - known[int(known.size() * 0.1)]) \
		* (1.0 - deck)
	var seen := int(clampf(lowest / _LAPSE / COVER_TOP_KM, 0.0, 1.0) * (1.0 - open) * 255.0)
	# In a frame mostly under cloud, what reads clear but is colder than ground under the air
	# would be may be a deck as warm as its top: it has less say, and the forecast more. Ground
	# near the air's warmth is clear ground.
	var decked := smoothstep(_DECKED.x, _DECKED.y, float(cloudy) / known.size())
	# Cloud, cloud times its top, and say, each over a few pixels round: the satellite's 2 km
	# pixels are blurred already, and a deck's edge drawn from them sharp is a cliff. `held`
	# counts the pixels the frame holds, so its edge and its gaps do not dim what it does hold.
	var amount := PackedFloat32Array()
	var lifted := PackedFloat32Array()
	var say := PackedFloat32Array()
	var held := PackedFloat32Array()
	amount.resize(n)
	lifted.resize(n)
	say.resize(n)
	held.resize(n)
	for i in n:
		var c := temps[i]
		if is_nan(c):
			continue
		var sure := smoothstep(air - _GROUND_SURE.x, air - _GROUND_SURE.y, c)
		amount[i] = clouds[i]
		lifted[i] = clouds[i] * clampf((air - c) / _LAPSE / COVER_TOP_KM, 0.0, 1.0)
		say[i] = 1.0 - decked * (1.0 - sure) * (1.0 - clouds[i])
		held[i] = 1.0
	amount = _blurred(amount, w, h, _SOFTEN)
	lifted = _blurred(lifted, w, h, _SOFTEN)
	say = _blurred(say, w, h, _SOFTEN)
	held = _blurred(held, w, h, _SOFTEN)
	var cover := PackedByteArray()
	cover.resize(n * 4)
	for i in n:
		cover[i * 4 + 2] = seen  # everywhere, so the filtering at the frame's edge keeps it
		if is_nan(temps[i]):
			continue
		var known_here := maxf(held[i], 1e-4)
		var near := amount[i] / known_here
		var own_top := clampf((air - temps[i]) / _LAPSE / COVER_TOP_KM, 0.0, 1.0)
		# Its own cloud, or the cloud round it where more: a gap closes softly, and a small cloud
		# keeps all it has.
		var cloud := maxf(clouds[i], near)
		cover[i * 4] = int(clampf(cloud, 0.0, 1.0) * 255.0)
		# A top is its own, or where the cloud round it stands when that is the more.
		var top := own_top if clouds[i] >= near else lifted[i] / maxf(amount[i], 1e-4)
		cover[i * 4 + 1] = int(top * 255.0)
		var own_say := 1.0 - decked * (1.0 - smoothstep(air - _GROUND_SURE.x, air - _GROUND_SURE.y,
			temps[i])) * (1.0 - clouds[i])
		cover[i * 4 + 3] = int(clampf(maxf(own_say, say[i] / known_here), 0.0, 1.0) * 255.0)
	return Image.create_from_data(frame_image.get_width(), frame_image.get_height(), false,
		Image.FORMAT_RGBA8, cover)
