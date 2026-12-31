@tool
class_name OvercastSky
extends ShaderMaterial
## The Overcast sky, as a material: put it on a Sky in a WorldEnvironment (New OvercastSky), and
## give it a shader built on sky.gdshaderinc to draw it on something else. Its look is the
## shader's parameters, as they are by day; time_of_day takes them through dusk to night. The
## cloud layer's settings are the properties below, and its globals follow whichever sky last
## started drawing. Storm and lightning come in from an OvercastWeather (set_weather, set_flash).
##
##     var sky := OvercastSky.new({"cloud_amount": 0.4, "sun_dir": OvercastSky.sun_dir_of($Sun)})
##     $WorldEnvironment.environment = sky.make_environment()

const _Clouds = preload("res://addons/overcast/overcast_clouds.gd")
const _Ephemeris = preload("res://addons/overcast/overcast_ephemeris.gd")
const _System = preload("res://addons/overcast/overcast_system.gd")
const _SOLAR_SYSTEM := "res://addons/overcast/solar_system.tres"
## NASA's maps of the moon's face (MOON.md).
const _MOON_ALBEDO := "res://addons/overcast/moon_albedo.png"
const _MOON_HEIGHT := "res://addons/overcast/moon_height.png"
## The most planets and moons drawn at once: the nearest and brightest.
const MAX_BODIES := 16
const _SkyShader = preload("res://addons/overcast/shaders/sky.gdshader")
const _SkyAheadShader = preload("res://addons/overcast/shaders/sky_ahead.gdshader")
const _LutShader = preload("res://addons/overcast/shaders/atmosphere_lut.gdshader")
const _Towers = preload("res://addons/overcast/overcast_towers.gd")
const _Dome = preload("res://addons/overcast/overcast_cloud_dome.gd")
const _AuroraDome = preload("res://addons/overcast/overcast_aurora_dome.gd")
const _Pass = preload("res://addons/overcast/overcast_pass.gd")
## The air's light, drawn into a texture this size whenever the sun or the air changes: the step
## below the sun in the top half, the step above in the bottom.
const _LUT_SIZE := Vector2i(256, 256)
## The steps in the sun's height (the sine of it) the air's light is summed at; the sky blends the
## two either side of the sun.
const _AIR_SUN_STEP := 0.002

## Cloud cover once a storm has closed the sky over.
const _STORM_COVER := 0.97
## Shader parameters the cloud layer follows.
## Shader parameters the ground's light follows: the cover, shadows and veil.
const _COVER_UNIFORMS := [&"cloud_amount", &"cloud_sheet", &"mid_cloud_amount", &"mid_cloud_sheet",
	&"cirrus_amount", &"cirrus_sheet"]
## What set_clouds takes from an OvercastConditions: this sky's name, then the conditions'.
const _CLOUD_FIELDS := [[&"cloud_amount", &"low_cover"], [&"cloud_height", &"low_base"],
	[&"cloud_sheet", &"low_sheet"], [&"cloud_towering", &"towering"],
	[&"mid_cloud_amount", &"mid_cover"], [&"mid_cloud_height", &"mid_base"],
	[&"mid_cloud_sheet", &"mid_sheet"], [&"cirrus_amount", &"high_cover"],
	[&"cirrus_height", &"high_base"], [&"cirrus_sheet", &"high_sheet"]]
## How much of the sun's light a full middle layer takes off the ground, evenly, as altocumulus
## and as altostratus; and a full cirrostratus. Too high and broken for their shadows to show.
const _MID_VEIL := Vector2(0.45, 0.7)
const _HIGH_VEIL := 0.12
## Shader parameters the air's light, taken once here for the whole sky, follows.
## The air's light on the low, mid and high cloud.
const _LAYER_LIGHTS := [&"atmosphere_cloud_light", &"atmosphere_mid_light", &"atmosphere_high_light"]
const _AIR_UNIFORMS := [&"atmosphere", &"atmosphere_haze", &"atmosphere_exposure"]
## Set by the weather, straight on the RenderingServer, so a storm previewed in the editor is never
## saved with the sky.
const _TRANSIENT := [&"storm", &"snowy", &"flash_color", &"flash_dir"]
## What a new sky starts with where the shader's own default is not the one wanted, or where the
## code reads the value back.
const DEFAULTS := {
	"sun_dir": Vector3(0.45, 0.55, -0.70),
	"cloud_amount": 0.45,
	"horizon_color": Color(0.62, 0.70, 0.82),
	"dusk_color": Color(1.0, 0.48, 0.24),
	"night_horizon_color": Color(0.06, 0.07, 0.12),
	"atmosphere": 1.0,
	"atmosphere_haze": 1.0,
	"atmosphere_exposure": 20.0,
}
## The light the sky puts on a scene (scene_light) at the height of dusk and at full night, as a
## linear multiplier on daylight.
const DUSK_LIGHT := Color(0.95, 0.55, 0.32)
const MOON_LIGHT := Color(0.12, 0.14, 0.24)
## A moonless night's light, as a share of moon_light.
const STARLIGHT := 0.55
## The noon sun's height (sine) the hour-keyed rules for night, dusk and moonlight were tuned
## under: a placed sky takes the sun's and moon's real heights as shares of it.
const _NOON_HEIGHT := 0.55
## The Milky Way's pole as the sky shader draws it, where a placed sky turns the galaxy's.
const _STAR_POLE := Vector3(0.48, 0.36, 0.8)

## Whether this sky draws the cloud layer, and so shades the ground under its clouds. Only one sky
## does at a time: turning one on takes the layer, turning the owner off clears the shadows.
@export var drawing := true:
	set(on):
		drawing = on
		_started = true
		_sync_layer()
		_sync_towers()
		_sync_dome()
		_sync_aurora_dome()
## Hours, 0 to 24: noon is the day as the shader parameters have it, the sun sets at 18 and rises
## at 6, and night is full from 20 to 4.
@export_range(0.0, 24.0, 0.05, "suffix:h") var time_of_day := 12.0:
	set(hours):
		time_of_day = fposmod(hours, 24.0) if hours != 24.0 else 24.0
		_moved()
## The sun crosses the sky with the time: up at 6, at sun_dir at noon, down at 18, and the moon
## along the same arc behind it (moon_phase). Off, both stay at sun_dir, for a sun baked into the
## lighting. OvercastWeather turns its `sun` light to follow.
@export var sun_follows_time := true:
	set(on):
		sun_follows_time = on
		_moved()
## Where the moon is in its month: new at 0, in the sky with the sun and dark; full at 0.5, up all
## night; a waxing crescent and half before that, waning after. It follows the sun across the sky by
## this share of a day, lit from the sun's side, and its light on the scene goes by how much of it
## is lit and how high it stands.
@export_range(0.0, 1.0, 0.01) var moon_phase := 0.5:
	set(v):
		moon_phase = v
		_moved()
@export_group("Place")
## On, the sun, moon and stars stand where they do from `latitude` and `longitude` on `date` at
## time_of_day, local time `utc_offset` hours ahead of UTC, and the moon's phase is the date's:
## sun_dir, sun_follows_time and moon_phase go unused. Off, the sun keeps its arc through sun_dir.
@export var placed := false:
	set(on):
		placed = on
		_moved()
## Degrees, north positive.
@export_range(-90.0, 90.0, 0.001, "suffix:°") var latitude := 51.48:
	set(v):
		latitude = v
		_moved()
## Degrees, east positive.
@export_range(-180.0, 180.0, 0.001, "suffix:°") var longitude := 0.0:
	set(v):
		longitude = v
		_moved()
## YYYY-MM-DD. time_of_day does not roll it over: for a clock that runs past midnight, set
## unix_time.
@export var date := "2026-06-21":
	set(v):
		date = v
		_moved()
@export_range(-12.0, 14.0, 0.25, "suffix:h") var utc_offset := 0.0:
	set(v):
		utc_offset = v
		_moved()
## Degrees the world's north is turned from -Z, clockwise seen from above.
@export_range(-180.0, 180.0, 0.1, "suffix:°") var north := 0.0:
	set(v):
		north = v
		_moved()
## The star, planets and moons, and which world the sky is seen from: the solar system from Earth
## when none is given. Its planets are drawn placed or not; placed, its home world's day, seasons
## and moon are the sky's.
@export var system: _System:
	set(v):
		if v and v.find(v.home) == null:
			push_error("OvercastSky: the system has no body called '%s'; drawing the solar system" % v.home)
		system = v
		_bodies_for = []
		_moved()
## How many times their real size the planets and their moons are drawn: 1 as they are, so that it
## takes a telescope's narrow view to see them as discs, and Jupiter's moons stand clear of it; 0
## as much larger than they are as the moon is drawn (moon_size), so a giant neighbour looms as
## the moon does.
@export_range(0.0, 20.0, 0.1, "or_greater") var planet_size := 0.0:
	set(v):
		planet_size = v
		_bodies_for = []
		_moved()
## How tall the camera's view is, degrees. Narrower than 40, it is a telescope's, which shows
## fainter points than the eye alone: Jupiter's moons, and stars in moonlight or twilight. Set it as
## the camera zooms; the sky cannot see the camera itself.
@export_range(0.01, 179.0, 0.01) var view_angle := 70.0:
	set(v):
		view_angle = v
		RenderingServer.material_set_param(get_rid(), &"view_gain",
			clampf(2.0 * log(40.0 / maxf(v, 0.01)) / log(10.0), 0.0, 5.0))
@export_group("Aurora")
## How bright the northern lights (the southern, south of the equator) are: 0 none, 1 a strong
## display as the eye sees it, more as a camera's long exposure does. They are drawn at night only,
## behind every cloud, where the auroral oval stands over the place (latitude, longitude) for a
## storm as strong as aurora_kp: no forecast can say when they will come, so it is for the game or
## the page to turn them on.
@export_range(0.0, 4.0, 0.01, "or_greater") var aurora := 0.0:
	set(v):
		aurora = maxf(v, 0.0)
		_sync_aurora()
## How strong the geomagnetic storm is, as its planetary K index: 0 quiet, the oval round the pole
## and the lights seen only in the far north; 5 a minor storm, low in the north from the northern
## United States; 9 the greatest, overhead there and seen low in the north from the subtropics.
## The stronger the storm, the more of its red and violet.
@export_range(0.0, 9.0, 0.1) var aurora_kp := 5.0:
	set(v):
		aurora_kp = clampf(v, 0.0, 9.0)
		_sync_aurora()
## How much of their light the northern lights cast on the scene, through the sky's radiance (its
## ambient light and reflections): 0 none, 1 as much as is drawn. A strong display does light the
## ground, faintly; it costs drawing them into the radiance cubemap too.
@export_range(0.0, 4.0, 0.01, "or_greater") var aurora_light := 0.0:
	set(v):
		aurora_light = maxf(v, 0.0)
		_sync_aurora()
## Draws the northern lights ahead of time, a part a frame, into a panorama the sky looks them up
## in, rather than at every pixel: a touch softer, and much cheaper, the more so where there are many
## pixels to a slow GPU, as in a headset. Off, it is marched at every pixel.
@export var aurora_ahead := true:
	set(on):
		aurora_ahead = on
		_sync_aurora_dome()
@export_group("Scene light")
## The light this sky puts on a scene (scene_light) at the height of dusk and at full night.
@export var dusk_light := DUSK_LIGHT
@export var moon_light := MOON_LIGHT
@export_group("Cloud layer")
## The cloud's base, real metres: drawn world_scale times this over the scene's origin.
@export_range(100.0, 15000.0, 10.0, "or_greater", "suffix:m") var cloud_height := 1500.0:
	set(v):
		cloud_height = v
		_sync_heights()
		_sync_layer()
## World metres per real metre, for the clouds, their shadows and the lightning: 1 for a world
## at real size. The default puts the clouds 100 m up, for levels a few dozen metres across,
## where real ones would shade the whole level at once.
@export_range(0.001, 1.0, 0.001, "or_greater") var world_scale := 1.0 / 15.0:
	set(v):
		world_scale = v
		_sync_layer()
		_sync_heights()
## Noise units per cloud height: bigger is smaller clouds.
@export_range(0.25, 8.0, 0.01) var cloud_scale := 2.2:
	set(v):
		cloud_scale = v
		_sync_layer()
## The wind the clouds ride, m/s at their real height (y is ignored), while no weather says
## otherwise (set_wind).
@export var wind_aloft := Vector3(-10.0, 0.0, -3.5):
	set(v):
		wind_aloft = v
		_sync_drift()
## How many times faster than life the clouds go: 1 is real, which in a game can look still.
@export_range(0.0, 20.0, 0.1, "or_greater") var cloud_speedup := 1.0:
	set(v):
		cloud_speedup = v
		_sync_drift()
## How finely the volumetric clouds are drawn, each way, against the best: at 0.5 they are a little
## softer for a quarter of the work, which is most while the camera moves.
@export_range(0.25, 1.0, 0.05) var cloud_detail := 1.0:
	set(v):
		cloud_detail = clampf(v, 0.25, 1.0)
		if _dome:
			_dome.set_detail(cloud_detail)
## For a slow GPU that draws a great many pixels, such as a headset's: the sky draws only the
## volumetric clouds and the aurora that are drawn ahead of time, so it needs
## OvercastClouds.set_volumetric and aurora_ahead, and it has no thunderheads. It looks the same but
## for those. After a teleport the clouds are gone for a few frames, until they are drawn again.
@export var ahead_only := false:
	set(v):
		if v == ahead_only:
			return
		ahead_only = v
		shader = _SkyAheadShader if v else _SkyShader
		if _dome:
			_dome.free_domes()
			_dome = null
		_sync_dome()
		_sync_towers()
@export_range(0.0, 0.5, 0.01) var cloud_softness := 0.1:
	set(v):
		cloud_softness = v
		_sync_layer()
## How much of the sun's share of the light a cloud overhead takes off the ground, in fair weather
## and under a full storm's deck.
@export_range(0.0, 1.0, 0.01) var cloud_shadow := 0.65:
	set(v):
		cloud_shadow = v
		_push_weather()
@export_range(0.0, 1.0, 0.01) var storm_shadow := 0.88:
	set(v):
		storm_shadow = v
		_push_weather()
@export_group("Higher cloud")
## The middle layer's base, real metres: altocumulus, a sheet of small puffs in rows. How much of
## it there is is mid_cloud_amount.
@export_range(2000.0, 8000.0, 10.0, "or_greater", "suffix:m") var mid_cloud_height := 4000.0:
	set(v):
		mid_cloud_height = v
		_sync_heights()
## The cirrus' base, real metres. How much of it there is is the shader's cirrus_amount.
@export_range(5000.0, 15000.0, 10.0, "or_greater", "suffix:m") var cirrus_height := 9000.0:
	set(v):
		cirrus_height = v
		_sync_heights()

## 0 by day to 1 at full night, at time_of_day.
var night: float:
	get:
		return _night_of(_now["sun_height"])
## How far into the warm light of a sunset or sunrise, 0 to 1, at time_of_day.
var dusk: float:
	get:
		return _dusk_of(_now["sun_height"])
## The moment a placed sky shows, Unix seconds (UTC): its date and time_of_day. Setting it sets
## both.
var unix_time: float:
	get:
		return Time.get_unix_time_from_datetime_string(date) + (time_of_day - utc_offset) * 3600.0
	set(t):
		var local := t + utc_offset * 3600.0
		var day := floorf(local / 86400.0) * 86400.0
		date = Time.get_date_string_from_unix_time(int(day))
		time_of_day = (local - day) / 3600.0
## Whether the sun and moon move with the time: placed, or following it.
var sun_moves: bool:
	get:
		return _now["moves"]
## How far the sky has closed over for rain, 0 to 1 (set_weather).
var storm: float:
	get:
		return _storm
## How much of the storm is snow, 0 to 1: a pale sky rather than a dark one (set_weather).
var snowy: float:
	get:
		return _snowy
## Direction toward the sun, world space: where it is at noon when it follows the time. Set it here
## or through the inspector, not with set_shader_parameter, or the clouds' shadows will not follow.
var sun_dir: Vector3:
	get:
		return get_shader_parameter("sun_dir")
	set(v):
		set("shader_parameter/sun_dir", v)
## How cloudy a fair day is. As sun_dir, set it here or through the inspector.
var cloud_amount: float:
	get:
		return get_shader_parameter("cloud_amount")
	set(v):
		set("shader_parameter/cloud_amount", v)
## How far the cloud layer is spread into a sheet: 0 heaped cumulus, 0.5 stratocumulus, 1 stratus.
## As cloud_amount, set it here or through the inspector: the ground's shadows follow it.
var cloud_sheet: float:
	get:
		return _float_param(&"cloud_sheet")
	set(v):
		set("shader_parameter/cloud_sheet", v)
## How much of the middle layer there is, 0 to 1. As cloud_amount, set it here or through the
## inspector: the ground's light follows it.
var mid_cloud_amount: float:
	get:
		return _float_param(&"mid_cloud_amount")
	set(v):
		set("shader_parameter/mid_cloud_amount", v)
## How far the middle layer is spread into altostratus, 0 to 1.
var mid_cloud_sheet: float:
	get:
		return _float_param(&"mid_cloud_sheet")
	set(v):
		set("shader_parameter/mid_cloud_sheet", v)
## How much cirrus there is, and how far it is spread into cirrostratus, 0 to 1 each.
var cirrus_amount: float:
	get:
		return _float_param(&"cirrus_amount")
	set(v):
		set("shader_parameter/cirrus_amount", v)
var cirrus_sheet: float:
	get:
		return _float_param(&"cirrus_sheet")
	set(v):
		set("shader_parameter/cirrus_sheet", v)
## Thunderheads round the horizon: towering cumulus as it rises, cumulonimbus with anvils toward
## 1. Overhead, a thunderstorm is the storm deck (set_weather).
var cloud_towering: float:
	get:
		return _float_param(&"cloud_towering")
	set(v):
		set("shader_parameter/cloud_towering", v)
		_sync_towers()
## How much of the sun's light the cloud over the low layer, and fog under it, take off the
## ground, evenly, 0 to 1.
var veil: float:
	get:
		var mid := mid_cloud_amount * lerpf(_MID_VEIL.x, _MID_VEIL.y, mid_cloud_sheet)
		var high := cirrus_amount * cirrus_sheet * _HIGH_VEIL
		var above := (1.0 - (1.0 - mid) * (1.0 - high)) * (1.0 - storm)
		# Fog fills the air to the cloud's base: the sun comes through that much of it, slanting.
		var fog := 1.0 - exp(-_mist * cloud_height * world_scale / maxf(light_dir().y, 0.1))
		return 1.0 - (1.0 - above) * (1.0 - fog)

## Kept for releasing the cloud layer as the sky is freed, when `self` is no longer to hand.
var _id := get_instance_id()
var _started := false
var _told_wind := Vector3.INF
var _cover_map: Texture2D
var _cover_span := 1.0
var _stars_bound := false
var _moon_bound := false
## The planets and moons for the shader, a row of texels each (_sync_bodies).
var _body_texture: ImageTexture
## What the planets were last worked out for (_sync_bodies), them, and an unplaced sky's sun and
## moon sizes then.
var _bodies_for := []
var _bodies: Array = []
var _unplaced_scales := {}
var _storm := 0.0
var _snowy := 0.0
var _mist := 0.0
## The air's light level across the sun's bearing, linear, as _sync_air last took it.
var _air_horizon := Color.BLACK
## The viewport atmosphere_lut.gdshader draws in, and what it holds; none until the air lights a sky.
var _lut := {}
## Draws the thunderheads into the atlas the sky looks them up in, while there are any.
var _towers: _Towers
## Draws the volumetric clouds into the panorama the sky looks them up in.
var _dome: _Dome
## Draws the aurora into its own, while aurora_ahead.
var _aurora_dome: _AuroraDome
var _air_inputs := []
## air_at for the steps either side of the sun's height.
var _air_steps := []
## Where the sun and moon stand now and what follows from it (_sky_now).
var _now := {}
## The air's light on each cloud layer, as _sync_air last took it, and what it went by.
var _layer_inputs := []
## Each layer's light at the steps either side of the sun's height.
var _layer_steps := []
## What set_clouds last set, so a sky followed every frame is only set on a change.
var _clouds := {}
## The noon sky's zenith, by haze: what the eye adapts against.
static var _air_noon_zenith := {}
## The noon sun on the ground, by haze: what the air's light on the scene is measured against.
static var _air_noon_light := {}
static var _catalogue: Texture2D
static var _near: Texture2D
static var _moon_maps: Array[Texture2D] = []
static var _solar: _System
## Turns the galaxy's real pole to where the sky shader draws the Milky Way.
static var _galaxy_turn := Basis(Quaternion(
	_Ephemeris.radec(_Ephemeris.GALACTIC_POLE.x, _Ephemeris.GALACTIC_POLE.y), _STAR_POLE.normalized()))


## `params` are shader parameters or properties by name (see apply); `sky_shader` for a sky drawn
## on something other than a Godot Sky.
func _init(params: Dictionary = {}, sky_shader: Shader = null) -> void:
	# Loading sets the shader and its parameters before the script, whose attaching runs this:
	# what is there already was saved, and stays.
	if sky_shader:
		shader = sky_shader
	elif shader == null:
		shader = _SkyShader
	for key in DEFAULTS:
		if get_shader_parameter(key) == null:
			set("shader_parameter/" + key, DEFAULTS[key])
	for key in _TRANSIENT:  # saved by an older version
		if get_shader_parameter(key) != null:
			set_shader_parameter(key, null)
	time_of_day = time_of_day
	_sync_heights()
	apply(params)
	# A loaded sky has its settings only once loading is done; one made in code may be turned off
	# before it ever draws.
	_start.call_deferred()


func _start() -> void:
	_started = true
	_sync_light()
	_sync_towers()
	_sync_dome()
	_sync_aurora_dome()


## The Yale Bright Star Catalogue, as tools/bake_stars.gd lays it out: made once.
static func _star_catalogue() -> Texture2D:
	if _catalogue == null:
		_catalogue = ImageTexture.create_from_image(
			ResourceLoader.load("res://addons/overcast/stars.res", "", ResourceLoader.CACHE_MODE_IGNORE))
	return _catalogue


## The brightest star in or beside each of the catalogue's texels, as tools/bake_stars.gd lays it out.
static func _star_near() -> Texture2D:
	if _near == null:
		_near = ImageTexture.create_from_image(
			ResourceLoader.load("res://addons/overcast/stars_near.res", "", ResourceLoader.CACHE_MODE_IGNORE))
	return _near


## A sky must let go of the cloud layer it holds, or its clouds' shadows outlive it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_Clouds._release(_id)
		_Pass.release(_lut)  # static: a RefCounted's own methods are out of reach by now
		if _towers:
			_towers.free_atlases()
		if _dome:
			_dome.free_domes()
		if _aurora_dome:
			_aurora_dome.free_dome()


## Shader parameters and properties by name, at once. An unknown name is an error rather than a
## setting that silently does nothing.
func apply(params: Dictionary) -> void:
	var uniforms := {}
	for u in shader.get_shader_uniform_list():
		uniforms[StringName(u["name"])] = true
	for key in params:
		if uniforms.has(StringName(key)):
			set("shader_parameter/" + key, params[key])
		elif key in self:
			set(key, params[key])
		else:
			push_error("OvercastSky has no '%s'" % key)


## The inspector and set() come through here: the layer follows the parameters it reads.
func _set(property: StringName, value: Variant) -> bool:
	if not String(property).begins_with("shader_parameter/"):
		return false
	var key := StringName(String(property).trim_prefix("shader_parameter/"))
	if key in _AIR_UNIFORMS:
		set_shader_parameter(key, value)
		_sync_air()
		return true
	if key == &"sun_dir":
		set_shader_parameter(key, (value as Vector3).normalized())
		_moved()
		return true
	if key in _COVER_UNIFORMS:
		set_shader_parameter(key, value)
		_push_weather()
		return true
	return false


func _float_param(key: StringName) -> float:
	var v = param(key)
	return v if v is float else 0.0


## A shader parameter, or the shader's own default for one never set.
func param(key: StringName) -> Variant:
	var v = get_shader_parameter(key)
	if v == null and shader:
		v = RenderingServer.shader_get_parameter_default(shader.get_rid(), key)
	return v


## How high the sun would be at `hours`, -1 at midnight to 1 at noon.
static func _elevation(hours: float) -> float:
	return -cos(TAU * hours / 24.0)


static func night_at(hours: float) -> float:
	return _night_of(_elevation(hours))


static func dusk_at(hours: float) -> float:
	return _dusk_of(_elevation(hours))


## By the sun's height as a share of noon's, below the horizon too.
static func _night_of(height: float) -> float:
	return 1.0 - smoothstep(-0.45, 0.05, height)


static func _dusk_of(height: float) -> float:
	return 1.0 - smoothstep(0.0, 0.35, absf(height + 0.05))


## Where the sun and moon stand now: from the place, along the day's arc, or fixed at sun_dir.
## sun_height and moon_height are shares of the noon height night, dusk and moonlight go by.
func _sky_now() -> Dictionary:
	var noon: Vector3 = (param(&"sun_dir") as Vector3).normalized()
	_sync_bodies()
	if placed:
		var at := _system().sky_at(unix_time, latitude, longitude, north)
		at["moves"] = true
		at["sun_height"] = at["sun"].y / _NOON_HEIGHT
		at["moon_height"] = at["moon"].y / _NOON_HEIGHT
		at["stars"] = _galaxy_turn * at["stars"]
		return at
	var hours := time_of_day
	var now: Dictionary
	if sun_follows_time:
		var sun := sun_at(noon, hours)
		var moon := moon_at(noon, hours, moon_phase)
		# The stars turn with the sun: back to where they stood at noon.
		now = {"sun": sun, "moon": moon, "lit_from": _lit_from(moon, sun, moon_phase),
			"phase": moon_phase, "moves": true, "sun_height": _elevation(hours),
			"moon_height": _elevation(hours - 24.0 * moon_phase),
			"stars": Basis(_arc_axis(noon), -_arc_turn(hours)), "moon_pole": -_arc_axis(noon)}
	else:
		now = {"sun": noon, "moon": noon, "lit_from": _lit_from(noon, noon, moon_phase),
			"phase": moon_phase, "moves": false, "sun_height": _elevation(hours), "moon_height": 1.0,
			"stars": Basis.IDENTITY, "moon_pole": -_arc_axis(noon)}
	# Unplaced, the sun and moon are as big as they are on the date.
	now.merge(_unplaced_scales)
	return now


## The system the sky is drawn from: its own, or the solar system.
func _system() -> _System:
	if system and system.find(system.home):
		return system
	if _solar == null:
		_solar = load(_SOLAR_SYSTEM)
	return _solar


## The time, date, place or way of keeping time has changed: the sun and moon go with it.
func _moved() -> void:
	_now = _sky_now()
	set_shader_parameter("dusk_amount", dusk)
	set_shader_parameter("night_amount", night)
	_sync_light()


## The light the sky puts on a scene now, as a linear multiplier on daylight: white by day, warm
## at dusk, moonlight at night. For a sun's light_color, a lightmap's sky share, the weather's
## sky_light.
func scene_light() -> Color:
	return _scene_light_of(dusk, night, _moonlight(), dusk_light, moon_light)


## `moon` is a night under a full moon high up; with less of one, down to STARLIGHT of it.
static func scene_light_at(hours: float, phase := 0.5, dusk_tint := DUSK_LIGHT, moon := MOON_LIGHT) -> Color:
	return _scene_light_of(dusk_at(hours), night_at(hours), moonlight_at(hours, phase), dusk_tint, moon)


static func _scene_light_of(dusk_amount: float, night_amount: float, moonlight: float, dusk_tint: Color, moon: Color) -> Color:
	var night_light := moon * lerpf(STARLIGHT, 1.0, moonlight)
	return Color.WHITE.lerp(dusk_tint, dusk_amount).lerp(Color(night_light, 1.0), night_amount)


## Sun direction (unit, toward the sun) for a DirectionalLight3D, which shines along its -Z.
static func sun_dir_of(light: DirectionalLight3D) -> Vector3:
	return light.global_basis.z.normalized()


## An Environment that draws this sky as its background, lighting the scene with it.
func make_environment() -> Environment:
	var sky := Sky.new()
	sky.sky_material = self
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	drawing = true
	return env


## Where the sun is at `hours`, on an arc through `noon` (unit, toward it) that meets the horizon
## at 6 and 18: it turns about the level line toward noon's sun, as on an equinox.
static func sun_at(noon: Vector3, hours: float) -> Vector3:
	return noon.normalized().rotated(_arc_axis(noon), _arc_turn(hours))


## The level line the sky turns about, and how far it has turned from noon at `hours`.
static func _arc_axis(noon: Vector3) -> Vector3:
	var flat := Vector3(noon.x, 0.0, noon.z)
	return flat.normalized() if flat.length() > 1e-4 else Vector3.RIGHT


static func _arc_turn(hours: float) -> float:
	return TAU * (hours - 12.0) / 24.0


## Where the moon is at `hours`, `phase` through its month: on the sun's arc, that share of a day
## behind it.
static func moon_at(noon: Vector3, hours: float, phase: float) -> Vector3:
	return sun_at(noon, hours - 24.0 * phase)


## How much of the moon's face is lit at `phase`, 0 new to 1 full.
static func moon_lit(phase: float) -> float:
	return 0.5 - 0.5 * cos(TAU * phase)


## The moon's light on the scene at `hours`, 0 to 1 for a full moon well up: by how much of it is
## lit, and nothing from one below the horizon.
static func moonlight_at(hours: float, phase: float) -> float:
	return _moonlight_of(phase, _elevation(hours - 24.0 * phase))


## By the moon's height as a share of the noon sun's.
static func _moonlight_of(phase: float, height: float) -> float:
	return moon_lit(phase) * smoothstep(-0.05, 0.25, height)


func _moonlight() -> float:
	return _moonlight_of(_now["phase"], _now["moon_height"]) if _now["moon_scale"] > 0.0 else 0.0


## Where the moon is in its month now: moon_phase, or the date's when placed.
func phase() -> float:
	return _now["phase"]


## Toward the moon now. At sun_dir when the sun does not follow the time.
func moon_dir() -> Vector3:
	return _now["moon"]


## Toward the sun now, set or not (sun_dir is its noon). At sun_dir when it does not follow the time.
func sun_dir_now() -> Vector3:
	return _now["sun"]


## Toward what lights the sky now: the sun by day and the moon by night, even one that has set.
## Both at sun_dir when the sun does not follow the time.
func light_dir() -> Vector3:
	return _now["sun"] if night <= 0.5 else _now["moon"]


## How strongly what light_dir points at shines, 0 to 1.
func light_strength() -> float:
	return _strength_of(night, _moonlight()) if _now["moves"] else 1.0


## Toward what lights the scene at `hours`: the sun, or once night is half in, the moon.
static func light_dir_at(noon: Vector3, hours: float, phase: float) -> Vector3:
	return sun_at(noon, hours) if night_at(hours) <= 0.5 else moon_at(noon, hours, phase)


## How strongly light_dir_at's light shines, 0 to 1. The moon takes over with night half in, from
## nothing rather than switching on, and shines by its moonlight_at.
static func light_strength_at(hours: float, phase: float) -> float:
	return _strength_of(night_at(hours), moonlight_at(hours, phase))


static func _strength_of(night_amount: float, moonlight: float) -> float:
	return 1.0 if night_amount <= 0.5 else smoothstep(0.5, 0.8, night_amount) * moonlight


## The direction the moon's face is lit from: round from the moon toward the sun by its phase, so
## the bright limb points at the sun whatever arc the two are on.
static func _lit_from(moon: Vector3, sun: Vector3, phase: float) -> Vector3:
	var across := moon.cross(sun)
	if across.length() < 1e-3:
		across = moon.cross(Vector3.UP if absf(moon.y) < 0.99 else Vector3.RIGHT)
	return moon.rotated(across.normalized(), PI * (1.0 - absf(2.0 * phase - 1.0)))


func _sync_light() -> void:
	set_shader_parameter("light_dir", light_dir())
	set_shader_parameter("light_strength", light_strength())
	set_shader_parameter("moon_dir", moon_dir())
	set_shader_parameter("moon_lit_from", _now["lit_from"])
	set_shader_parameter("moon_pole", _now["moon_pole"])
	set_shader_parameter("moonlight", _moonlight())
	set_shader_parameter("star_basis", _now["stars"])
	RenderingServer.material_set_param(get_rid(), &"sun_scale", _now["sun_scale"])
	RenderingServer.material_set_param(get_rid(), &"moon_scale", _now["moon_scale"])
	# The catalogue only once there are stars to draw, and not at all where nothing is drawn.
	# Straight on the RenderingServer, as the weather's are: never saved with the sky.
	if not _stars_bound and (night > 0.0 or _float_param(&"star_amount") > 0.0) \
			and DisplayServer.get_name() != "headless":
		_stars_bound = true
		RenderingServer.material_set_param(get_rid(), &"star_catalogue", _star_catalogue().get_rid())
		RenderingServer.material_set_param(get_rid(), &"star_near", _star_near().get_rid())
	# The moon's maps once it is up to be drawn, the same way.
	if not _moon_bound and _now["moon_scale"] > 0.0 and DisplayServer.get_name() != "headless":
		_moon_bound = true
		if _moon_maps.is_empty():  # held, or the textures go and their RIDs with them
			_moon_maps = [load(_MOON_ALBEDO), load(_MOON_HEIGHT)]
		RenderingServer.material_set_param(get_rid(), &"moon_albedo", _moon_maps[0].get_rid())
		RenderingServer.material_set_param(get_rid(), &"moon_height", _moon_maps[1].get_rid())
	_sync_air()
	_sync_layer()
	_sync_aurora()


## The geomagnetic north pole, the centred dipole's (IGRF, 2025): latitude and longitude, degrees.
## The auroral ovals ring it and its antipode.
const MAGNETIC_POLE := Vector2(80.8, -72.7)
## Earth's radius, and the height of a curtain's foot, km: for where it is seen.
const _EARTH_KM := 6371.0
const _AURORA_FOOT_KM := 100.0


## Geomagnetic latitude at a place (degrees, north and east positive), the dipole's: negative
## nearer the southern oval.
static func magnetic_latitude(lat: float, lon: float) -> float:
	var p := deg_to_rad(MAGNETIC_POLE.x)
	var a := deg_to_rad(lat)
	return rad_to_deg(asin(clampf(sin(a) * sin(p) + cos(a) * cos(p) * cos(deg_to_rad(lon - MAGNETIC_POLE.y)), -1.0, 1.0)))


## The compass bearing (degrees clockwise from true north) from a place toward the geomagnetic pole
## of its own hemisphere: the way its aurora lies.
static func magnetic_bearing(lat: float, lon: float) -> float:
	var south := magnetic_latitude(lat, lon) < 0.0
	var p := deg_to_rad(-MAGNETIC_POLE.x if south else MAGNETIC_POLE.x)
	var pl := deg_to_rad(MAGNETIC_POLE.y + 180.0 if south else MAGNETIC_POLE.y)
	var a := deg_to_rad(lat)
	var dl := pl - deg_to_rad(lon)
	return fposmod(rad_to_deg(atan2(sin(dl) * cos(p), cos(a) * sin(p) - sin(a) * cos(p) * cos(dl))), 360.0)


## The auroral oval's equatorward edge, geomagnetic degrees, in a storm of planetary K index `kp`
## at magnetic local time `mlt` (hours): furthest from the pole just before magnetic midnight,
## a few degrees nearer it toward dusk and dawn, nearer still by day (Feldstein's oval, roughly).
static func aurora_edge_at(kp: float, mlt: float) -> float:
	return 68.0 - 2.0 * kp + 2.5 * (1.0 - cos(TAU * (mlt - 23.0) / 24.0))


## Magnetic local time here, hours: the sun's hour angle about the geomagnetic axis, midnight
## when the place is on the far side of that axis from the sun.
func magnetic_local_time() -> float:
	var m := magnetic_latitude(latitude, longitude)
	var b := magnetic_bearing(latitude, longitude)
	if m < 0.0:  # toward the south pole's antipode, the north one is the other way
		b += 180.0
	var axis := (_Ephemeris.bearing(b, north) * cos(deg_to_rad(m)) + Vector3.UP * sin(deg_to_rad(m))).normalized()
	var s := sun_dir_now()
	var sp := s - axis * axis.dot(s)
	var vp := Vector3.UP - axis * axis.dot(Vector3.UP)
	if sp.length() < 1e-4 or vp.length() < 1e-4:
		return 0.0
	return fposmod(12.0 + rad_to_deg(atan2(axis.dot(sp.cross(vp)), sp.dot(vp))) / 15.0, 24.0)


## Where the nearest curtain's foot is seen from here (world space, unit): low toward the pole when
## the storm stays poleward, overhead under it, toward the equator past it.
func aurora_dir() -> Vector3:
	var m := absf(magnetic_latitude(latitude, longitude))
	var toward := _Ephemeris.bearing(magnetic_bearing(latitude, longitude), north)
	var d := deg_to_rad(aurora_edge_at(aurora_kp, magnetic_local_time()) + 0.35 - m)
	var r := _EARTH_KM + _AURORA_FOOT_KM
	return (toward * r * sin(d) + Vector3.UP * (r * cos(d) - _EARTH_KM)).normalized()


func _sync_aurora() -> void:
	if _now.is_empty():
		return
	var m := magnetic_latitude(latitude, longitude)
	RenderingServer.material_set_param(get_rid(), &"aurora_amount", aurora * lerpf(0.5, 1.0, smoothstep(2.0, 9.0, aurora_kp)))
	RenderingServer.material_set_param(get_rid(), &"aurora_cast", aurora_light)
	if aurora <= 0.0:
		return
	RenderingServer.material_set_param(get_rid(), &"aurora_north",
		_Ephemeris.bearing(magnetic_bearing(latitude, longitude), north))
	RenderingServer.material_set_param(get_rid(), &"aurora_lat", absf(m))
	RenderingServer.material_set_param(get_rid(), &"aurora_edge", aurora_edge_at(aurora_kp, magnetic_local_time()))
	RenderingServer.material_set_param(get_rid(), &"aurora_storm", aurora_kp / 9.0)


## Turns world space to the stars' frame (J2000 equatorial, the star catalogue's) now: where the
## sky has turned to.
func star_basis() -> Basis:
	return _now["stars"]


## The planets and moons, where they stand now, world space: each {body, dir, size (angular
## radius, radians), distance (km), magnitude, lit_from, pole}, the farthest first.
func bodies() -> Array:
	var to_world := (_now["stars"] as Basis).transposed()
	return _bodies.map(func(b: Dictionary) -> Dictionary:
		var w := b.duplicate()
		for key in ["dir", "lit_from", "pole"]:
			w[key] = to_world * b[key]
		return w)


## Works out the planets and moons when the system, the place, or the date (placed, ten seconds of
## the sky's time) has moved on: they stand among the stars, so in between the sky's turn carries
## them. For the shader a row of six texels a body, straight on the RenderingServer, never saved:
## toward it in the stars' frame and how far its drawing reaches; its colour and magnitude; toward
## its sun and its bands; its pole and its rings' outer edge, and their inner edge and its angular
## radius; their colour and opacity.
func _sync_bodies() -> void:
	var sys := _system()
	var unix := unix_time
	var key := [sys, placed, floorf(unix / 10.0) if placed else date, latitude, longitude,
		_float_param(&"moon_size"), planet_size]
	if key == _bodies_for:
		return
	_bodies_for = key
	if not placed:
		var noon := Time.get_unix_time_from_datetime_string(date) + 43200.0
		var at := sys.sky_at(noon, 0.0, 0.0)
		_unplaced_scales = {"sun_scale": at.get("sun_scale", 1.0), "moon_scale": at.get("moon_scale", 1.0)}
		unix = noon
	# Drawn as the moon is, so a moon as big as Earth's looks it, or planet_size times as they are;
	# what can never show, too faint and too small even a tenth of a degree across, is dropped.
	var scale := planet_size if planet_size > 0.0 \
		else _float_param(&"moon_size") / (_System.MOON_RADIUS / _System.MOON_DISTANCE)
	_bodies = sys.bodies_at(unix, latitude if placed else 0.0, longitude if placed else 0.0).filter(
		func(b: Dictionary) -> bool: return b["magnitude"] < 7.0 or b["size"] * scale > 2e-6)
	for b in _bodies:
		for k in ["dir", "lit_from", "pole"]:
			b[k] = _galaxy_turn * b[k]
	if _bodies.size() > MAX_BODIES:
		# Discs before points, then the brighter first.
		_bodies.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return (100.0 if a["size"] * scale > 0.001 else 0.0) - a["magnitude"] \
				> (100.0 if b["size"] * scale > 0.001 else 0.0) - b["magnitude"])
		_bodies.resize(MAX_BODIES)
	# The farthest first, so a moon passes in front of its planet, or behind it.
	_bodies.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["distance"] > b["distance"])
	if DisplayServer.get_name() == "headless":
		return
	var data := PackedFloat32Array()
	data.resize(6 * 4 * MAX_BODIES)
	for i in _bodies.size():
		var b: Dictionary = _bodies[i]
		var body: Resource = b["body"]
		var r: float = b["size"] * scale
		var outer: float = body.rings_outer / body.radius
		var c: Color = body.color
		var ring: Color = body.rings_color
		var row := [b["dir"], r * maxf(1.1, outer * 1.05), c.r, c.g, c.b, b["magnitude"],
			b["lit_from"], body.bands, b["pole"], outer,
			body.rings_inner / body.radius, r, 0.0, 0.0, ring.r, ring.g, ring.b, ring.a]
		var o := i * 24
		for v in row:
			if v is Vector3:
				data[o] = v.x
				data[o + 1] = v.y
				data[o + 2] = v.z
				o += 3
			else:
				data[o] = v
				o += 1
	var image := Image.create_from_data(6, MAX_BODIES, false, Image.FORMAT_RGBAF, data.to_byte_array())
	var rs := RenderingServer
	if _body_texture == null:
		_body_texture = ImageTexture.create_from_image(image)
		rs.material_set_param(get_rid(), &"body_data", _body_texture.get_rid())
	else:
		_body_texture.update(image)
	rs.material_set_param(get_rid(), &"body_count", _bodies.size())
	var at := PackedVector4Array()
	at.resize(MAX_BODIES)
	for i in MAX_BODIES:
		at[i] = Vector4(data[i * 24], data[i * 24 + 1], data[i * 24 + 2], data[i * 24 + 3])
	rs.material_set_param(get_rid(), &"body_at", at)


## How far the sky is the air's light: none from a sky shader without the uniform.
func _air() -> float:
	return _float_param(&"atmosphere")


## Where the sun really is now, below the horizon too: what lights the air.
func _air_sun() -> Vector3:
	return _now["sun"]


func _sync_air() -> void:
	var haze = param("atmosphere_haze")
	var exposure = param("atmosphere_exposure")
	# DEFAULTS go in one at a time: the rest may not be there yet.
	if _air() <= 0.0 or not haze is float or not exposure is float:
		return
	var rs := RenderingServer
	var sun := _air_sun()
	rs.material_set_param(get_rid(), &"atmosphere_sun", sun)
	# Summed only at steps in the sun's height, the sun's bearing aside: a few thousand steps, and
	# the texture a few million. Blended between the two either side, so the sky never jumps.
	var below := floorf(sun.y / _AIR_SUN_STEP) * _AIR_SUN_STEP
	var blend := (sun.y - below) / _AIR_SUN_STEP
	var suns := [_sun_at_height(sun, below), _sun_at_height(sun, below + _AIR_SUN_STEP)]
	var heights := [cloud_height, mid_cloud_height, cirrus_height]
	var layers := [below, haze] + heights
	if layers != _layer_inputs:
		_layer_inputs = layers
		_layer_steps = suns.map(func(s: Vector3) -> Array:
			return heights.map(func(h: float) -> Vector3: return cloud_light_at(s, haze, h)))
	for i in _LAYER_LIGHTS.size():
		rs.material_set_param(get_rid(), _LAYER_LIGHTS[i], lerp(_layer_steps[0][i], _layer_steps[1][i], blend))
	var inputs := [below, haze, exposure]
	if inputs != _air_inputs:
		_air_inputs = inputs
		_air_steps = suns.map(func(s: Vector3) -> Dictionary: return air_at(s, haze, exposure))
		_draw_lut(Vector2(suns[0].y, suns[1].y), haze,
			Vector2(_air_steps[0][&"atmosphere_gain"], _air_steps[1][&"atmosphere_gain"]),
			Vector2(_air_steps[0][&"atmosphere_dark"], _air_steps[1][&"atmosphere_dark"]))
	_air_horizon = lerp(_air_steps[0][&"atmosphere_horizon"], _air_steps[1][&"atmosphere_horizon"], blend)
	for key in [&"atmosphere_zenith", &"atmosphere_horizon", &"atmosphere_light"]:
		rs.material_set_param(get_rid(), key, lerp(_air_steps[0][key], _air_steps[1][key], blend))
	rs.material_set_param(get_rid(), &"atmosphere_blend", blend)


## `sun` raised or lowered to `height` (a sine), its bearing kept.
static func _sun_at_height(sun: Vector3, height: float) -> Vector3:
	height = clampf(height, -1.0, 1.0)
	var level := Vector2(sun.x, sun.z)
	level = level.normalized() if level.length() > 1e-4 else Vector2.RIGHT
	level *= sqrt(1.0 - height * height)
	return Vector3(level.x, height, level.y)


## The sky samples the air's light rather than summing it per pixel: on sky brushes that cost
## more than the rest of the frame.
func _draw_lut(sun_height: Vector2, haze: float, gain: Vector2, dark: Vector2) -> void:
	var rs := RenderingServer
	if _lut.is_empty():
		_lut = _Pass.make(_LUT_SIZE, _LutShader)
		rs.material_set_param(get_rid(), &"atmosphere_lut", rs.viewport_get_texture(_lut["viewport"]))
	var material: RID = _lut["material"]
	rs.material_set_param(material, &"sun_height", sun_height)
	rs.material_set_param(material, &"haze", haze)
	rs.material_set_param(material, &"gain", gain)
	rs.material_set_param(material, &"dark", dark)
	rs.viewport_set_update_mode(_lut["viewport"], RenderingServer.VIEWPORT_UPDATE_ONCE)


## The air's light the whole sky shares, by the shader parameter it goes to, for a sun at `sun`
## (unit, below the horizon too).
static func air_at(sun: Vector3, haze: float, exposure: float) -> Dictionary:
	var level := Vector3(sun.x, 0.0, sun.z)
	level = level.normalized().rotated(Vector3.UP, PI * 0.5) if level.length() > 1e-4 else Vector3.RIGHT
	# The eye opens up as the light fails, so dusk has colour rather than black; up to a point.
	var zenith := _air_sky(Vector3.UP, sun, haze)
	if not _air_noon_zenith.has(haze):
		_air_noon_zenith[haze] = _air_sky(Vector3.UP, Vector3(0.0, 0.7, 0.7), haze)
	var noon_zenith: Color = _air_noon_zenith[haze]
	var adapt := clampf(sqrt(_luma(noon_zenith) / maxf(_luma(zenith), 1e-9)), 1.0, _AIR_ADAPT)
	var gain := exposure * adapt
	var dark := clampf(log(adapt) / log(_AIR_ADAPT), 0.0, 1.0) * 0.6
	# Level and across the sun's bearing: between the glow under it and the shadow opposite.
	var horizon := _air_sky(level, sun, haze)
	var ground := Vector3(0.0, _AIR_GROUND + _AIR_VIEWER, 0.0)
	return {
		&"atmosphere_sun": sun,
		&"atmosphere_gain": gain,
		&"atmosphere_dark": dark,
		&"atmosphere_zenith": _air_seen(zenith, gain, dark),
		&"atmosphere_horizon": _air_seen(horizon, gain, dark),
		&"atmosphere_light": _air_toward_eye(_air_sunlight(ground, sun, haze) / _noon_light(haze)),
	}


## The sun's light on cloud `height` real metres up, for a sun at `sun` (unit, below the horizon
## too), as the noon sun's on the ground: a sunset's colours, and the earth's shadow after it.
static func cloud_light_at(sun: Vector3, haze: float, height: float) -> Vector3:
	var p := Vector3(0.0, _AIR_GROUND + height, 0.0)
	return _air_toward_eye(_air_sunlight(p, sun, haze) / _noon_light(haze))


static func _noon_light(haze: float) -> Vector3:
	if not _air_noon_light.has(haze):
		_air_noon_light[haze] = _air_sunlight(Vector3(0.0, _AIR_GROUND + _AIR_VIEWER, 0.0), Vector3.UP, haze)
	return _air_noon_light[haze]


# atmosphere.gdshaderinc's sums, for the few directions the whole sky shares.
const _AIR_GROUND := 6360e3
const _AIR_TOP := 6460e3
const _AIR_VIEWER := 200.0
const _AIR_RAYLEIGH := Vector3(5.802e-6, 13.558e-6, 33.1e-6)
const _AIR_MIE := 3.996e-6
const _AIR_MIE_G := 0.8
const _AIR_OZONE := Vector3(0.650e-6, 1.881e-6, 0.085e-6)
const _AIR_VIEW_STEPS := 48
const _AIR_MULTI := 0.6
const _AIR_MULTI_TINT := Vector3(0.42, 0.64, 1.0)
## How far the eye opens up for a failing light.
const _AIR_ADAPT := 40.0
const _AIR_MULTI_UP := 6000.0
const _AIR_MULTI_HIGH := 30e3
const _AIR_MULTI_FILL := 0.1


## A low sun's light keeps most of its colour but not all its dimming: the eye makes up some of it.
static func _air_toward_eye(light: Vector3) -> Vector3:
	var luma := _luma709(light)
	return light.lerp(Vector3.ONE * luma, 0.2) / sqrt(maxf(luma, 1e-6))


static func _air_seen(light: Color, gain: float, dark: float) -> Color:
	var x := Vector3(light.r, light.g, light.b) * gain
	var c := Color(1.0 - exp(-x.x), 1.0 - exp(-x.y), 1.0 - exp(-x.z))
	var peak := maxf(maxf(x.x, x.y), maxf(x.z, 1e-6))
	var kept := x * (1.0 - exp(-peak)) / peak
	c = c.lerp(Color(kept.x, kept.y, kept.z), smoothstep(0.45, 0.85, 1.0 - x.z / maxf(x.x, 1e-6)))
	var luma := _luma709(Vector3(c.r, c.g, c.b))
	return c.lerp(Color(0.6, 0.8, 1.35) * luma, dark)


## Luma by Rec. 709, as atmosphere.gdshaderinc weighs the air's light.
static func _luma709(c: Vector3) -> float:
	return c.dot(Vector3(0.2126, 0.7152, 0.0722))


static func _air_density(h: float) -> Vector3:
	return Vector3(exp(-h / 8000.0), exp(-h / 1200.0), maxf(0.0, 1.0 - absf(h - 25e3) / 15e3))


static func _air_extinction(dens: Vector3, haze: float) -> Vector3:
	return _AIR_RAYLEIGH * dens.x + Vector3.ONE * (_AIR_MIE * 1.11 * haze * dens.y) + _AIR_OZONE * dens.z


static func _air_exit(o: Vector3, d: Vector3, r: float) -> float:
	var b := o.dot(d)
	return -b + sqrt(maxf(b * b - o.dot(o) + r * r, 0.0))


static func _vexp(v: Vector3) -> Vector3:
	return Vector3(exp(v.x), exp(v.y), exp(v.z))


static func _air_chapman(x: float, h: float, mu: float) -> float:
	var c := sqrt(x + h)
	if mu >= 0.0:
		return c / (c * mu + 1.0) * exp(-h)
	var x0 := sqrt(1.0 - mu * mu) * (x + h)
	return 2.0 * sqrt(x0) * exp(x - x0) - c / (1.0 - c * mu) * exp(-h)


static func _air_sunlight(p: Vector3, sun: Vector3, haze: float) -> Vector3:
	var r := p.length()
	var mu := p.dot(sun) / r
	if mu < 0.0 and r * r * (1.0 - mu * mu) < _AIR_GROUND * _AIR_GROUND:
		return Vector3.ZERO
	var h := r - _AIR_GROUND
	var depth := _AIR_RAYLEIGH * (8000.0 * _air_chapman(_AIR_GROUND / 8000.0, h / 8000.0, mu)) \
		+ Vector3.ONE * (_AIR_MIE * 1.11 * haze * 1200.0 * _air_chapman(_AIR_GROUND / 1200.0, h / 1200.0, mu))
	var r_oz := _AIR_GROUND + 25e3
	var s2 := (1.0 - mu * mu) * r * r / (r_oz * r_oz)
	var slant := 1.0 / maxf(sqrt(1.0 - s2), 0.04) if s2 < 1.0 else 0.0
	slant *= 1.0 if r < r_oz else (2.0 if mu < 0.0 else 0.0)
	depth += _AIR_OZONE * 15e3 * slant
	return _vexp(-depth)


static func _air_sky(dir: Vector3, sun: Vector3, haze: float) -> Color:
	var o := Vector3(0.0, _AIR_GROUND + _AIR_VIEWER, 0.0)
	var length := _air_exit(o, dir, _AIR_TOP)
	var trans := Vector3.ONE
	var ray := Vector3.ZERO
	var mie := Vector3.ZERO
	var multi := Vector3.ZERO
	var multi_grey := Vector3.ZERO
	var prev := 0.0
	for i in _AIR_VIEW_STEPS:
		var f := (i + 1.0) / _AIR_VIEW_STEPS
		var t := length * f * f
		var dt := t - prev
		var p := o + dir * (t - dt * 0.5)
		prev = t
		var dens := _air_density(p.length() - _AIR_GROUND)
		var step_trans := _vexp(-_air_extinction(dens, haze) * dt)
		var half := Vector3(sqrt(step_trans.x), sqrt(step_trans.y), sqrt(step_trans.z))
		var seen := trans * half * dt
		var lit := seen * _air_sunlight(p, sun, haze)
		var low := _air_sunlight(p * (1.0 + _AIR_MULTI_UP / p.length()), sun, haze)
		var high := _luma709(_air_sunlight(p * (1.0 + _AIR_MULTI_HIGH / p.length()), sun, haze))
		var scatter := seen * (_AIR_RAYLEIGH * dens.x + Vector3.ONE * (_AIR_MIE * haze * dens.y))
		ray += lit * dens.x
		mie += lit * dens.y
		multi += scatter * low
		multi_grey += scatter * maxf(_luma709(low), _AIR_MULTI_FILL * high)
		trans *= step_trans
	var c := dir.dot(sun)
	multi = multi_grey.lerp(multi, 0.25 * (1.0 + c) * (1.0 + c))
	var g := _AIR_MIE_G
	var rayleigh_phase := 3.0 / (16.0 * PI) * (1.0 + c * c)
	var mie_phase := 3.0 / (8.0 * PI) * (1.0 - g * g) / (2.0 + g * g) * (1.0 + c * c) \
		/ pow(1.0 + g * g - 2.0 * g * c, 1.5)
	var v := ray * _AIR_RAYLEIGH * rayleigh_phase + mie * (_AIR_MIE * haze * mie_phase) \
		+ multi * _AIR_MULTI_TINT * (_AIR_MULTI / (4.0 * PI))
	return Color(v.x, v.y, v.z)


## The higher layers ride at their share of the low one's height, as the shader draws them all
## off it; the air lights each at its real height.
func _sync_heights() -> void:
	RenderingServer.material_set_param(get_rid(), &"mid_cloud_rise", mid_cloud_height / cloud_height)
	RenderingServer.material_set_param(get_rid(), &"cirrus_rise", cirrus_height / cloud_height)
	RenderingServer.material_set_param(get_rid(), &"towering_base", cloud_height)
	RenderingServer.material_set_param(get_rid(), &"towering_km", 0.001 / world_scale)
	_sync_air()


## Thunderheads are drawn into their atlas while a drawing sky has any.
func _sync_towers() -> void:
	var on := _started and drawing and not ahead_only and _float_param(&"cloud_towering") > 0.0
	var tree := Engine.get_main_loop() as SceneTree
	if on:
		_Clouds._want_volume()
		if _towers == null:
			_towers = _Towers.new(get_rid())
		if tree and not tree.process_frame.is_connected(_tick_towers):
			tree.process_frame.connect(_tick_towers)
	else:
		if tree and tree.process_frame.is_connected(_tick_towers):
			tree.process_frame.disconnect(_tick_towers)
		if _towers:
			_towers.free_atlases()
			_towers = null


## The volumetric clouds are drawn ahead of time while a drawing sky has them.
func _sync_dome() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if _started and drawing:
		if _dome == null:
			_dome = _Dome.new(get_rid(), cloud_detail, ahead_only)
		if tree and not tree.process_frame.is_connected(_tick_dome):
			tree.process_frame.connect(_tick_dome)
	else:
		if tree and tree.process_frame.is_connected(_tick_dome):
			tree.process_frame.disconnect(_tick_dome)
		if _dome:
			_dome.free_domes()
			_dome = null


func _tick_dome() -> void:
	_dome.tick()


## The aurora is drawn ahead of time while a drawing sky has that on.
func _sync_aurora_dome() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if _started and drawing and aurora_ahead:
		if _aurora_dome == null:
			_aurora_dome = _AuroraDome.new(get_rid())
		if tree and not tree.process_frame.is_connected(_tick_aurora_dome):
			tree.process_frame.connect(_tick_aurora_dome)
	else:
		if tree and tree.process_frame.is_connected(_tick_aurora_dome):
			tree.process_frame.disconnect(_tick_aurora_dome)
		if _aurora_dome:
			_aurora_dome.free_dome()
			_aurora_dome = null


func _tick_aurora_dome() -> void:
	_aurora_dome.tick(_aurora_seen())


## Whether the sky draws an aurora now: there is one, and it is dark enough (sky.gdshaderinc).
func _aurora_seen() -> bool:
	return aurora > 0.0 and night > 0.35


## Whether all the sky draws ahead of time is drawn for how it is now: the thunderheads' atlas
## takes a second or so after they or their light change, the clouds' dome half a second. For
## tools shooting it.
func settled() -> bool:
	return (_towers == null or _towers.whole()) and (_dome == null or _dome.whole()) \
		and (_aurora_dome == null or not _aurora_seen() or _aurora_dome.whole())


func _tick_towers() -> void:
	_towers.tick()


## The cloud as `conditions` give it: each layer's cover, base and kind, and the thunderheads.
## Cheap to call every frame: only what changed since the last call is set.
func set_clouds(conditions: OvercastConditions) -> void:
	for field in _CLOUD_FIELDS:
		var v = conditions.get(field[1])
		if _clouds.get(field[0]) != v:
			_clouds[field[0]] = v
			set(field[0], v)


func _sync_layer() -> void:
	if not _started:
		return
	if drawing:
		_Clouds._claim(_id, light_dir(), cloud_height * world_scale, cloud_scale, _drift(), cloud_softness)
		_sync_cover_map()
		_push_weather()
	else:
		_Clouds._release(_id)


## The weather's say over the sky: OvercastWeather calls these, and a sky with no weather can be
## told by hand. How far it has closed over for rain (`storm`), and how much of that is snow
## (`snowy`, a pale sky rather than a dark one), 0 to 1 each; and fog under the cloud, per metre
## (OvercastWeather.mist), which veils the sun.
func set_weather(storm_amount: float, snowy_amount: float, mist := 0.0) -> void:
	_storm = storm_amount
	_snowy = snowy_amount
	_mist = mist
	RenderingServer.material_set_param(get_rid(), &"storm", storm_amount)
	RenderingServer.material_set_param(get_rid(), &"snowy", snowy_amount)
	_push_weather()


## The wind the clouds ride, m/s at their height, over wind_aloft: OvercastWeather's say.
## Vector3.INF hands them back to wind_aloft.
func set_wind(aloft: Vector3) -> void:
	_told_wind = aloft
	_sync_drift()


## Where the cloud really is round the place: `map` red how cloudy, green how high the tops are,
## blue how high a top must stand to be seen (both OvercastSatellite.COVER_TOP_KM at 1; 0 sees
## all the way down), alpha how sure, north up, centred on the scene's origin and `span` real
## metres across. Where it is sure, a layer a top stands over takes its cloud, and one closed
## over is a sheet; one with no top near it is clear, if it is high enough for a top there to be
## seen; well under a top, or too low, it keeps its own. From here on it rides the wind, and a new one fades in over it. Null takes it
## away. OvercastSatellite lays NASA's.
func set_cover_map(map: Texture2D, span: float) -> void:
	_cover_map = map
	_cover_span = span
	_sync_cover_map()


func _sync_cover_map() -> void:
	if _started and drawing:
		var east := _Ephemeris.bearing(90.0, north)
		_Clouds._set_cover_map(_id, _cover_map, Vector2(east.x, east.z), _cover_span, world_scale)


## Noise units per second the wind carries the pattern; it moves against the noise coordinates.
func _drift() -> Vector2:
	var w := _wind()
	return -Vector2(w.x, w.z) * cloud_scale / cloud_height * cloud_speedup


## The wind aloft the clouds ride: the weather's, or wind_aloft with none.
func _wind() -> Vector3:
	return _told_wind if _told_wind.is_finite() else wind_aloft


func _sync_drift() -> void:
	var w := _wind()
	RenderingServer.material_set_param(get_rid(), &"towering_wind", Vector2(w.x, w.z))
	if _started and drawing:
		_Clouds._set_drift(_id, _drift())


## Lightning: light the sky from within, brightest toward `dir` (world space); black puts it out.
func set_flash(color: Color, dir: Vector3) -> void:
	RenderingServer.material_set_param(get_rid(), &"flash_color", Vector3(color.r, color.g, color.b))
	RenderingServer.material_set_param(get_rid(), &"flash_dir", dir)


func _push_weather() -> void:
	if not _started or not drawing:
		return
	var amount: float = cloud_amount
	var casting := maxf(amount, storm) > 0.0
	_Clouds._set_weather(_id, lerpf(amount, _STORM_COVER, storm),
		lerpf(cloud_shadow, storm_shadow, storm) if casting else 0.0, veil, cloud_sheet)


## The colour the sky draws at the horizon right now, linear, flash aside: what rain haze fades
## into. Follows the shader's storm greying, in the space that shader works in on this renderer.
func horizon_now() -> Color:
	var linear := _renderer_is_linear()
	var h := _shader_space(param("horizon_color"), linear)
	# As the shader's, at a glow halfway round from the sun.
	h = h.lerp(_shader_space(param("dusk_color"), linear), dusk * 0.725 * 0.8)
	var night_horizon := _shader_space(param("night_horizon_color"), linear)
	h = h.lerp(night_horizon, night)
	var air := _air()
	if air > 0.0:
		var horizon: Color = _air_horizon if linear else _air_horizon.linear_to_srgb()
		h = h.lerp(horizon + night_horizon * night, air)
	var grey := _luma(h) * lerpf(0.55, 1.0, snowy)
	var col := h.lerp(Color(grey, grey, grey), storm)
	return col if linear else col.srgb_to_linear()


## A source_color as the shader sees it on this renderer.
static func _shader_space(c: Color, linear: bool) -> Color:
	return c.srgb_to_linear() if linear else c


static func _luma(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114


static var _linear := -1


## gl_compatibility shades in the colours' own space; the RD renderers in linear. Fixed at startup.
static func _renderer_is_linear() -> bool:
	if _linear < 0:
		_linear = 1 if RenderingServer.get_current_rendering_method() != "gl_compatibility" else 0
	return _linear == 1
