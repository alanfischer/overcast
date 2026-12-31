#ifndef OVERCAST_SKY_GDSHADERINC
#define OVERCAST_SKY_GDSHADERINC
// The sky: a gradient, a sun, stars, cirrus and the cloud layer (clouds.gdshaderinc), closing over
// into a storm deck as `storm` rises, and lit from inside by lightning. Shared by sky.gdshader (a
// Godot Sky) and any spatial shader that draws a sky on geometry: call overcast_sky, then
// overcast_sky_flash, then overcast_dither.
//
// Colours are authored in whatever space the caller's art is in: they arrive as source_color, so
// the RD renderers convert them and gl_compatibility does not.

// Before any sampler of the sky's own. Compatibility gives a shader's samplers their texture units
// in the order they are declared, and a canvas_item shader (clouds_dome.gdshader,
// towers_atlas.gdshader) has only eight or so before the ones Godot binds 2D textures of its own
// to. The clouds' overcast_volume is 3D: on one of those the draw fails, and the panorama stays
// empty.
#include "res://addons/overcast/shaders/clouds.gdshaderinc"

uniform vec3 zenith_color : source_color = vec3(0.25, 0.42, 0.70);
uniform vec3 horizon_color : source_color = vec3(0.62, 0.70, 0.82);
uniform vec3 ground_color : source_color = vec3(0.18, 0.17, 0.16);
// How fast zenith wins over horizon. Low = a broad hazy band, high = colour only at the top.
uniform float horizon_falloff : hint_range(0.2, 4.0) = 1.1;

// Direction TO the sun, world space: at noon, when OvercastSky moves it with the time of day.
uniform vec3 sun_dir = vec3(0.0, 0.6, -0.8);
// Toward what lights the sky now, sun or moon, and how strongly (OvercastSky sets both); sun_dir
// while unset.
uniform vec3 light_dir = vec3(0.0);
uniform float light_strength = 1.0;
uniform vec3 sun_color : source_color = vec3(1.0, 0.96, 0.82);
uniform float sun_size : hint_range(0.002, 0.5) = 0.012;   // angular radius, radians
uniform float sun_energy : hint_range(0.0, 8.0) = 2.2;
uniform float sun_glow_exp : hint_range(1.0, 2048.0) = 320.0;
uniform float sun_glow_energy : hint_range(0.0, 3.0) = 0.35;
// The wide whitish brightening the air puts around the sun, and along the horizon below it.
uniform float sun_halo_energy : hint_range(0.0, 2.0) = 0.25;
uniform float sun_halo_exp : hint_range(1.0, 64.0) = 6.0;

// How cloudy a fair day is; the cover actually drawn is the overcast_cover global, which a storm
// raises (OvercastSky).
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.45;
// How far the cloud layer is spread into a sheet: 0 heaped cumulus, 0.5 stratocumulus, 1 stratus
// (the overcast_sheet global, which OvercastSky sets from it).
uniform float cloud_sheet : hint_range(0.0, 1.0) = 0.0;
uniform vec3 cloud_color : source_color = vec3(1.0, 1.0, 1.0);
// A thin, streaky layer high over the main one, drifting faster.
uniform float cirrus_amount : hint_range(0.0, 1.0) = 0.5;
// A sheet of small puffs in rows (altocumulus), between the two.
uniform float mid_cloud_amount : hint_range(0.0, 1.0) = 0.0;
// How far each is spread into a smooth veil: the middle layer toward altostratus, the sun behind
// it as through frosted glass; the cirrus toward cirrostratus, milky, with a halo round the sun.
uniform float mid_cloud_sheet : hint_range(0.0, 1.0) = 0.0;
uniform float cirrus_sheet : hint_range(0.0, 1.0) = 0.0;
// Thunderheads round the horizon: towering cumulus as it rises, cumulonimbus with anvils toward 1.
uniform float cloud_towering : hint_range(0.0, 1.0) = 0.0;
// The middle layer's and the cirrus' heights, as multiples of the cloud layer's (OvercastSky).
uniform float mid_cloud_rise = 2.6667;
uniform float cirrus_rise = 6.0;

uniform float star_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 star_color : source_color = vec3(1.0, 1.0, 1.0);
// Takes a view ray back to where it looked at noon, as the stars turn with the sun (OvercastSky
// sets it).
uniform mat3 star_basis = mat3(1.0);
// The Yale Bright Star Catalogue on an octahedral map, in star_basis' frame (OvercastSky sets it).
uniform sampler2D star_catalogue : filter_nearest, repeat_disable;

// Time of day (OvercastSky.time_of_day sets the two amounts): the colours above are the day's.
// Toward dusk they warm to dusk_color, low and on the sun's side; at night they give way to these,
// the sun to a moon in its place, and stars come out.
uniform float dusk_amount : hint_range(0.0, 1.0) = 0.0;
uniform float night_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 dusk_color : source_color = vec3(1.0, 0.48, 0.24);
uniform vec3 night_zenith_color : source_color = vec3(0.02, 0.03, 0.07);
uniform vec3 night_horizon_color : source_color = vec3(0.06, 0.07, 0.12);
uniform vec3 moon_color : source_color = vec3(0.82, 0.86, 1.0);
uniform float moon_energy : hint_range(0.0, 8.0) = 1.5;
uniform float moon_size : hint_range(0.002, 0.5) = 0.03;   // angular radius, radians
// Toward the moon, the direction its face is lit from (both unit), and its light on the scene,
// 0 to 1: OvercastSky sets all three. Until it does the moon is down.
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform vec3 moon_lit_from = vec3(0.0, 1.0, 0.0);
uniform float moonlight = 1.0;
// The moon's north pole (unit, world space), which turns its face: OvercastSky sets it.
uniform vec3 moon_pole = vec3(0.0, 1.0, 0.0);
// Its face, longitude and latitude across and down, 0° in the middle: brightness (sRGB, decoded
// here: a one-channel texture is not an sRGB format to the GPU) and height (0 to 1 over moon_relief
// of its radius). OvercastSky binds NASA's LRO maps.
uniform sampler2D moon_albedo : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D moon_height : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform float moon_relief = 0.0115;
// How much steeper than they are its slopes are drawn, so what the low sun picks out reads at the
// moon's size in the sky.
uniform float moon_bump : hint_range(0.0, 20.0) = 4.0;
uniform float night_stars : hint_range(0.0, 1.0) = 0.7;
// How pale the clouds are under a full moon: the share of white in them over night_horizon_color. It
// is mixed in the renderer's own space, so the RD renderers, in linear, show the same share far
// brighter than gl_compatibility: 0.1 on the one is about what 0.35 is on the other.
uniform float night_cloud_light : hint_range(0.0, 1.0) = 0.35;
// The sun's and moon's sizes against sun_size and moon_size, by how near they are (0: no moon), and
// the planets and moons (OvercastSky._sync_bodies lays them out).
uniform float sun_scale = 1.0;
uniform float moon_scale = 1.0;
uniform sampler2D body_data : filter_nearest, repeat_disable;
uniform int body_count = 0;
#ifdef OVERCAST_AHEAD
// Toward each body, and how far from there it draws: body_data's first column, without a texture.
uniform vec4 body_at[16];
// For each of star_catalogue's texels, the brightest star in it and the eight round it.
uniform sampler2D star_near : filter_nearest, repeat_disable, hint_default_black;
#endif
// How many magnitudes fainter than the eye alone the view shows points (OvercastSky.view_angle): a
// narrow view is a telescope's, which gathers light enough to bring out Jupiter's moons, or stars
// in moonlight, and darkens the sky between them.
uniform float view_gain = 0.0;

// Rain: 0 is the sky as configured, 1 a full storm — the deck closes over, its clouds go dark and
// heavy, the sky behind them greys, and sun, moon and stars are lost. Everything is relative to
// the sky's own colours, so a storm at night stays a night sky.
uniform float storm : hint_range(0.0, 1.0) = 0.0;
// How much of the storm is snow: a snow sky is a pale, flat grey, not a dark one.
uniform float snowy : hint_range(0.0, 1.0) = 0.0;

// How far the sky's colours are the air's own (atmosphere.gdshaderinc) rather than the painted
// ones above, 0 for those alone: sunlight scattered blue overhead, reddened low, the planet's shadow rising opposite a
// set sun. The night colours still come in over it, and dusk_color is the painted sky's alone.
uniform float atmosphere : hint_range(0.0, 1.0) = 1.0;
// Dust and droplets in the air: more pales the blue and whitens the sky round the sun.
uniform float atmosphere_haze : hint_range(0.0, 10.0) = 1.0;
uniform float atmosphere_exposure : hint_range(0.0, 100.0) = 20.0;
// OvercastSky sets these, once for the whole sky: where the sun really is, below the horizon too;
// the sunlight reaching the ground against the noon sun's, as the eye takes it; the air's light
// overhead and level.
uniform vec3 atmosphere_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 atmosphere_light = vec3(1.0);
uniform vec3 atmosphere_cloud_light = vec3(1.0);   // as atmosphere_light, at the clouds' height
uniform vec3 atmosphere_mid_light = vec3(1.0);     // and at the middle layer's and the cirrus'
uniform vec3 atmosphere_high_light = vec3(1.0);
uniform vec3 atmosphere_zenith = vec3(0.0);
uniform vec3 atmosphere_horizon = vec3(0.0);
// The air's light over the sky at the steps either side of the sun's height, as
// atmosphere_lut.gdshader draws it, and how far the sun is from the lower toward the upper.
uniform sampler2D atmosphere_lut : filter_linear, repeat_disable, hint_default_black;
uniform float atmosphere_blend = 0.0;
// The volumetric clouds marched ahead of time all round (OvercastCloudDome), from the camera at
// cloud_dome_cam with the wind at cloud_dome_drift, while cloud_dome_on is 1; and the dome drawn
// before it, faded out as cloud_dome_blend runs from 0 to 1 while the next is drawn.
uniform sampler2D cloud_dome : filter_linear, repeat_enable, hint_default_transparent;
uniform vec3 cloud_dome_cam = vec3(0.0);
uniform vec2 cloud_dome_drift = vec2(0.0);
uniform sampler2D cloud_dome_was : filter_linear, repeat_enable, hint_default_transparent;
uniform vec3 cloud_dome_was_cam = vec3(0.0);
uniform vec2 cloud_dome_was_drift = vec2(0.0);
uniform float cloud_dome_blend = 1.0;
uniform float cloud_dome_on = 0.0;

#include "res://addons/overcast/shaders/flash.gdshaderinc"
#include "res://addons/overcast/shaders/noise.gdshaderinc"
#include "res://addons/overcast/shaders/atmosphere.gdshaderinc"
#include "res://addons/overcast/shaders/color_space.gdshaderinc"
#include "res://addons/overcast/shaders/aurora.gdshaderinc"

const vec3 OVERCAST_LUMA = vec3(0.299, 0.587, 0.114);

// Linear light in the space the painted colours are in on this renderer.
vec3 overcast_art(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return overcast_to_srgb(c);
#else
	return c;
#endif
}

// Bright light rolled off toward white instead of clipping there, so cloud by the sun keeps its
// shape. Below the knee a colour is untouched.
vec3 overcast_shoulder(vec3 c) {
	const float KNEE = 0.8;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	c = overcast_to_srgb(c);
#endif
	c = min(c, KNEE) + (1.0 - KNEE) * (1.0 - exp(-max(c - KNEE, 0.0) / (1.0 - KNEE)));
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	c = overcast_to_linear(c);
#endif
	return c;
}

float hg_phase(float c, float g) {
	return (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * c, 1.5);   // x4π: isotropic is 1
}

// Light in cloud. Droplets 20 µm across scatter as Jendersie and d'Eon's fit to Mie theory has it
// (2023): a narrow Henyey-Greenstein spike forward, and a Draine lobe that sends some back.
const float CLOUD_G_SPIKE = 0.9946;
const float CLOUD_G_DRAINE = 0.5938;
const float CLOUD_DRAINE_ALPHA = 27.11;
const float CLOUD_DRAINE_SHARE = 0.4982;
// Light scattered many times, as Wrenninge's octaves: each further one reaches deeper (its
// extinction times CLOUD_REACH), counts for half as much, and has forgotten more of the sun's
// direction (the phase's asymmetry halved). Their sum falls off with depth nearly as diffusion
// does, so a cloud's base is lit grey by the light that crossed it and a storm's core is dark.
const vec4 CLOUD_REACH = vec4(1.0, 0.3, 0.09, 0.027);
const float CLOUD_REACH_LAST = 0.0081;
const vec4 CLOUD_OCTAVE = vec4(1.0, 0.5, 0.25, 0.125);
const float CLOUD_OCTAVE_LAST = 0.0625;

// The droplets' phase function, x4π, its asymmetry scaled by `s` for an octave.
float cloud_phase(float c, float s) {
	float g = CLOUD_G_DRAINE * s;
	float alpha = CLOUD_DRAINE_ALPHA * s;
	float draine = hg_phase(c, g) * (1.0 + alpha * c * c) / (1.0 + alpha * (1.0 + 2.0 * g * g) / 3.0);
	// Capped: the spike is the sun's disc seen through thin cloud, a few pixels wide.
	return mix(min(hg_phase(c, CLOUD_G_SPIKE * s), 60.0), draine, CLOUD_DRAINE_SHARE);
}

// Each octave's weight times its phase at cosine `c` between the eye and the light, the fifth in
// `last`: once a ray, as c does not change along it.
vec4 cloud_octave_phases(float c, out float last) {
	last = CLOUD_OCTAVE_LAST * cloud_phase(c, 0.0625);
	return CLOUD_OCTAVE * vec4(cloud_phase(c, 1.0), cloud_phase(c, 0.5), cloud_phase(c, 0.25),
		cloud_phase(c, 0.125));
}

// The sunlight a point `od` optical depth inside sends toward the eye, per unit of sunlight.
float cloud_scatter(float od, vec4 phases, float last) {
	return dot(phases, exp(-od * CLOUD_REACH)) + last * exp(-od * CLOUD_REACH_LAST);
}

// As cloud_scatter, for light that comes from all round (the sky, the ground): 1 at the surface.
float cloud_diffuse(float od) {
	return cloud_scatter(od, CLOUD_OCTAVE, CLOUD_OCTAVE_LAST)
		/ (dot(CLOUD_OCTAVE, vec4(1.0)) + CLOUD_OCTAVE_LAST);
}

// The sky's light into cloud: down through `od_up` of it from the top, and, near the face the eye
// came in by `od_here` deep, from the sky beyond that face.
float cloud_sky_in(float od_up, float od_here) {
	return max(cloud_diffuse(od_up), 0.5 * cloud_diffuse(od_here));
}

// The light's ways in cross the cloud at its true depth, a fair cumulus twenty to sixty optical
// depths through. The eye's march keeps edges thinner, so its steps do not grain them.
const float CLOUD_LIGHT_DEPTH = 1.75;

// The sun's share against the sky's, so a cloud face lit square on lands about at its lit colour.
const float CLOUD_SUN = 1.6;

// Volumetric clouds: cloud_volume_density in clouds.gdshaderinc, marched here.
// metres of slab a ray marches at most; past it is haze
#define MARCH_MAX (900.0 * CLOUD_M)
// metres per step, wanted
#define MARCH_STEP (12.0 * CLOUD_M)
const int MARCH_STEPS_MIN = 16;
const int MARCH_STEPS_MAX = 48;
// Short strides under the weather map's cloud, per long one.
const int FINE = 4;

// Ray-march the slab along eye_dir, from `t0` metres out where it meets the shell at noise point
// `cp` (cloud_distance, cloud_layer + wind). Lit by `sun_col` from `sun`, `sky_col` from above
// and `ground_col` from below. rgb is the light the cloud sends us, alpha how much of the sky
// behind it the cloud hides.
vec4 cloud_march(vec3 cam, vec3 eye_dir, float t0, vec2 cp, vec3 sun, vec3 sun_col, vec3 sky_col,
		vec3 ground_col, vec2 frag) {
	float t1 = min(cloud_distance_to(cam, eye_dir, CLOUD_HEIGHT + CLOUD_THICK), t0 + MARCH_MAX);
	// Overhead the slab is short; toward the horizon a ray crosses a long way of it.
	int steps = clamp(int((t1 - t0) / MARCH_STEP), MARCH_STEPS_MIN, MARCH_STEPS_MAX);
	float dt = (t1 - t0) / float(steps);
	// The step pattern turns into a fine grain instead of bands.
	float jitter = overcast_jitter(frag);
	float last_phase;
	vec4 phases = cloud_octave_phases(dot(eye_dir, sun), last_phase);
	float amount = cloud_low_amount(cp);
	float swing = cloud_swing(cp);
	float lift = cloud_map_lift(amount);
	float sheet = cloud_low_sheet(amount);
	float closed = cloud_map_closed(amount, overcast_cover);
	vec3 wind = cloud_volume_wind();
	float fair = cloud_fair();
	vec2 cp_per_m = eye_dir.xz * (overcast_scale / CLOUD_HEIGHT);
	vec3 p0 = cam + eye_dir * t0;
	vec3 scattered = vec3(0.0);
	float trans = 1.0;
	float od_eye = 0.0;
	// Long strides where the weather map holds no cloud, short ones where it does, until a long
	// one's worth is clear again. One long step through a sunlit edge is all but opaque, so which
	// part of the edge it lands on would decide the pixel, a grain at every low sun. The map is
	// broad and smooth, so neighbouring pixels change stride together: changing on the cloud
	// itself left its thinnest wisps found by some pixels and not their neighbours, a sparkle.
	// Short strides are no finer than MARCH_STEP's share (overhead, dt is already short), and there
	// are enough steps to cross the whole slab in them.
	float fine = clamp(MARCH_STEP / float(FINE), dt / float(FINE), dt);
	float stride = dt;
	float t = dt * jitter;
	int clear_run = 0;
	for (int i = 0; i < steps + int(ceil((t1 - t0) / fine)); i++) {
		if (t > t1 - t0) {
			break;
		}
		vec3 p = p0 + eye_dir * t;
		float weather = cloud_weather(cp + cp_per_m * t, swing, lift, sheet, closed);
		if (weather > 0.0 && stride == dt) {
			stride = fine;
			clear_run = 0;
			if (i > 0) {
				t -= dt - stride;
				continue;
			}
		}
		clear_run = weather > 0.0 ? 0 : clear_run + 1;
		if (clear_run >= FINE) {
			stride = dt;
		}
		float d = weather > 0.0 ? cloud_volume_density(p, cam, wind, fair, weather) : 0.0;
		if (d <= 0.0) {
			t += stride;
			continue;
		}
		// The sun's way in, steps doubling outward to cross a whole cloud however the sun slants,
		// through the cloud standing where each step is: a low sun's light comes in level, from
		// beyond this cloud's column.
		float od = 0.0;
		float ls = 6.0 * CLOUD_M;
		float lt = 0.0;
		for (int j = 0; j < LIGHT_STEPS; j++) {
			vec3 lp = p + sun * (lt + ls * 0.5);
			float lw = cloud_weather(cp + (lp.xz - p0.xz) * (overcast_scale / CLOUD_HEIGHT), swing, lift, sheet, closed);
			od += cloud_volume_bulk(lp, cam, wind, fair, lw) * ls;
			lt += ls;
			ls *= 2.0;
		}
		// The sky's way in from above, and the ground's from below, to the slab's faces.
		float hf = clamp(cloud_height_frac(p, cam), 0.0, 1.0);
		float above = (1.0 - hf) * CLOUD_THICK;
		float below = hf * CLOUD_THICK;
		float od_up = (cloud_volume_bulk(p + vec3(0.0, above * 0.25, 0.0), cam, wind, fair, weather)
			+ cloud_volume_bulk(p + vec3(0.0, above * 0.7, 0.0), cam, wind, fair, weather)) * above * 0.5;
		float od_down = cloud_volume_bulk(p - vec3(0.0, below * 0.5, 0.0), cam, wind, fair, weather) * below;
		float k = EXTINCTION * CLOUD_LIGHT_DEPTH;
		float step_od = d * EXTINCTION * stride;
		float sky_in = cloud_sky_in(od_up * k, (od_eye + 0.5 * step_od) * CLOUD_LIGHT_DEPTH);
		vec3 radiance = sun_col * (CLOUD_SUN * cloud_scatter(od * k, phases, last_phase))
			+ sky_col * sky_in + ground_col * cloud_diffuse(od_down * k);
		// Under a deck a cover map closes, the light has come through it, from a sun far off
		// across the deck and the whole sky over it: grey, whatever colour a low sun is.
		radiance = mix(radiance, vec3(dot(radiance, OVERCAST_LUMA)), closed);
		float absorbed = 1.0 - exp(-step_od);
		od_eye += step_od;
		scattered += trans * radiance * absorbed;
		trans *= 1.0 - absorbed;
		if (trans < 0.02) {
			break;
		}
		t += stride;
	}
	float alpha = 1.0 - trans;
	return vec4(scattered / max(alpha, 1e-4), alpha);
}

// How thick a storm deck reads where the flat layer's density is `n`: mottled by the noise that
// shaped it, so a full deck still has bodies to it rather than one flat lid.
float storm_body_of(float n) {
	return clamp(0.55 + 0.7 * n, 0.4, 1.3);
}

// The lower half's fold of the star catalogue's octahedral map, each way (as sign(), but 0 is +).
vec2 star_fold(vec2 p) {
	return (1.0 - abs(p.yx)) * vec2(p.x >= 0.0 ? 1.0 : -1.0, p.y >= 0.0 ? 1.0 : -1.0);
}

// Where unit n lands on the star catalogue's octahedral map, 0 to 1, and back.
vec2 star_octahedral(vec3 n) {
	n /= abs(n.x) + abs(n.y) + abs(n.z);
	return (n.z < 0.0 ? star_fold(n.xy) : n.xy) * 0.5 + 0.5;
}

vec3 star_unoctahedral(vec2 uv) {
	vec2 p = uv * 2.0 - 1.0;
	vec3 n = vec3(p, 1.0 - abs(p.x) - abs(p.y));
	if (n.z < 0.0) {
		n.xy = star_fold(n.xy);
	}
	return normalize(n);
}

// Stars and the Milky Way along eye_dir, for a sky `sky_lum` bright behind them. `amount` is how
// many are out.
// How far a sky `sky_lum` bright drowns the stars, 0 to 1.
float overcast_drowned(float sky_lum) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return smoothstep(0.12, 0.45, sky_lum);
#else
	return smoothstep(0.013, 0.17, sky_lum);
#endif
}

// The faintest magnitude seen with `amount` of the stars out, in a sky `drowned` that much.
float overcast_star_limit(float amount, float drowned) {
	return mix(1.0, 6.6, min(amount * 1.2, 1.0)) - drowned * 5.0;
}

// A star's or planet's light by its magnitude, on a perceptual scale (the flux ratio to the power
// 0.75), going out as it nears the limit.
float overcast_star_bright(float mag, float limit) {
	return pow(10.0, -0.3 * (mag - 1.5)) * smoothstep(limit, limit - 0.8, mag);
}

// A ball `r` radians across round `toward`, seen along `eye` (all unit, any one frame): x and y
// across its face in its radii into `q`; the normal facing back at the eye.
vec3 overcast_ball(vec3 eye, vec3 toward, float r, out vec2 q) {
	vec3 mx = normalize(cross(toward, vec3(0.0, 1.0, 0.0)) + vec3(1e-4, 0.0, 0.0));
	vec3 my = cross(mx, toward);
	q = vec2(dot(eye, mx), dot(eye, my)) / sin(r);
	return q.x * mx + q.y * my - toward * sqrt(max(1.0 - dot(q, q), 0.0));
}

// A point on the moon (`n`, the unit normal there, world space) in its own frame: x toward us, y
// east, z north (moon_pole). The face it turns to us is longitude 0, east to the right with north
// up, as seen from the ground; it nods north and south as its orbit carries it above and below
// the ecliptic.
vec3 overcast_moon_frame(vec3 n) {
	vec3 toward_us = -moon_dir - moon_pole * dot(-moon_dir, moon_pole);
	toward_us = length(toward_us) > 1e-4 ? normalize(toward_us) : -moon_dir;
	return vec3(dot(n, toward_us), dot(n, cross(moon_pole, toward_us)), dot(n, moon_pole));
}

// The moon's ground at `n` (unit normal, world space), at `uv` on its maps: the normal tilted by
// moon_height's slopes, steepened moon_bump times. `dx` and `dy` are uv across a pixel.
vec3 overcast_moon_ground(vec3 n, vec2 uv, vec2 dx, vec2 dy) {
	vec2 texel = 1.0 / vec2(textureSize(moon_height, 0));
	float e = textureGrad(moon_height, uv + vec2(texel.x, 0.0), dx, dy).r;
	float w = textureGrad(moon_height, uv - vec2(texel.x, 0.0), dx, dy).r;
	float s = textureGrad(moon_height, uv + vec2(0.0, texel.y), dx, dy).r;
	float no = textureGrad(moon_height, uv - vec2(0.0, texel.y), dx, dy).r;
	// Rise per radian of ground, in radii: east along the parallel (shorter toward the poles),
	// north along the meridian.
	vec3 east = cross(moon_pole, n);
	float across = length(east);
	if (across < 1e-3) {
		return n;
	}
	east /= across;
	vec3 north = cross(n, east);
	float rise_east = (e - w) * moon_relief / (2.0 * texel.x * TAU * across);
	float rise_north = (no - s) * moon_relief / (2.0 * texel.y * PI);
	return normalize(n - moon_bump * (rise_east * east + rise_north * north));
}

vec3 overcast_stars(vec3 eye_dir, float amount, float sky_lum, float gain, float px) {
	// A sky still lit drowns them, the faint ones first.
	float drowned = overcast_drowned(sky_lum);
	float up = eye_dir.y;
	if (up <= 0.0 || drowned >= 1.0) {
		return vec3(0.0);
	}
	vec3 dir = star_basis * eye_dir;

	// The Milky Way: a band round the sky where the stars crowd, over their unresolved glow,
	// mottled and split by dark dust.
	const vec3 POLE = vec3(0.48, 0.36, 0.8);
	float lat = dot(dir, POLE);
	float band = 0.0;
#ifdef OVERCAST_AHEAD
	if (lat * lat < 0.2)   // past it, under a step of eight bits
#endif
	{
	vec3 bu = normalize(cross(POLE, vec3(0.0, 1.0, 0.0)));
	vec2 along = vec2(dot(dir, bu), dot(dir, cross(POLE, bu)));
	float mottle = overcast_vnoise(along * 7.0 + lat * 9.0) * 0.6 + overcast_vnoise(along * 19.0 - lat * 23.0) * 0.4;
	float dust = smoothstep(0.35, 0.7, overcast_vnoise(along * 5.0 + vec2(3.1, 9.2) + lat * 4.0));
	band = exp(-lat * lat * 22.0) * (0.35 + 0.65 * mottle) * (1.0 - 0.7 * dust * exp(-lat * lat * 160.0));
	}

	// The air dims what is low, and makes it flicker.
	float low = 1.0 - smoothstep(0.0, 0.35, up);
	float seen = smoothstep(0.0, 0.02, up) * mix(1.0, 0.35, low) * (1.0 - drowned);
	vec3 col = mix(night_horizon_color, star_color, 0.5) * band * 0.22 * min(amount * 1.5, 1.0) * seen;

	// The catalogue's stars (stars.res, tools/bake_stars.gd), down to the faintest the sky lets
	// through: a moonless dark sky shows them all, to about magnitude 6.5, as does a narrow view.
	float limit = overcast_star_limit(amount, drowned) + gain;
	ivec2 size = textureSize(star_catalogue, 0);
	vec2 at = star_octahedral(dir) * vec2(size);
	ivec2 home = ivec2(at);
#ifdef OVERCAST_AHEAD
	// Most of the sky has no star near enough to look for.
	float near = texelFetch(star_near, clamp(home, ivec2(0), size - 1), 0).r;
	if (near <= 0.0 || (1.0 - near) * 255.0 / 25.0 - 2.0 > limit) {
		return col;
	}
#endif
	vec3 lit = vec3(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 tc = clamp(home + ivec2(x, y), ivec2(0), size - 1);
			vec4 t = texelFetch(star_catalogue, tc, 0);
			float mag = (1.0 - t.b) * 255.0 / 25.0 - 2.0;
			if (t.b <= 0.0 || mag > limit) {
				continue;
			}
			vec3 sd = star_unoctahedral((vec2(tc) + (t.rg * 255.0 + 0.5) / 256.0) / vec2(size));
			float d = length(dir - sd);
			// The brightest a little larger, as glare makes them; a few pixels at most, as glare is
			// the eye's and stays its size however narrow the view.
			float r = min(mix(0.0006, 0.0022, smoothstep(5.0, -1.0, mag)), px * mix(1.5, 4.0, smoothstep(5.0, -1.0, mag)));
			float rr = max(r, px * 0.9);
			if (d >= rr) {
				continue;
			}
			// A telescope's view brightens them as it gathers their light.
			float bright = overcast_star_bright(mag - gain * 0.5, limit);
			float bv = t.a * 255.0 / 100.0 - 0.5;
			vec3 tint = mix(vec3(1.0, 0.78, 0.55), vec3(0.72, 0.84, 1.0), smoothstep(1.4, -0.1, bv));
			float h = overcast_hash12(vec2(tc));
			float twinkle = 1.0 - mix(0.15, 0.6, low) * (0.5 + 0.5 * sin(TIME * mix(1.7, 5.0, h) + h * 4217.0));
			// Spread over a pixel when smaller than one, keeping its light.
			lit += star_color * tint * smoothstep(rr, rr * 0.3, d) * bright * twinkle * sqrt(min(r / rr, 1.0)) * 4.0;
		}
	}
	return col + lit * seen;
}

// A gas giant's face at `normal` (unit, in the frame of `pole`, toward its north, and `toward`, from
// us to it), `amount` banded: the dark belts and bright zones laid out as Jupiter's are, belts
// warm brown and their edges wavy, its poles greying. Saturn's, at less, are softer.
vec3 overcast_belted(vec3 color, vec3 normal, vec3 pole, vec3 toward, float amount) {
	vec3 meridian = -toward - pole * dot(-toward, pole);
	meridian = length(meridian) > 1e-4 ? normalize(meridian) : normalize(cross(pole, vec3(1.0, 0.0, 0.0)));
	float lon = atan(dot(normal, cross(pole, meridian)), dot(normal, meridian));
	float lat = degrees(asin(clamp(dot(normal, pole), -1.0, 1.0)));
	// Wavy edges, and finer festoons.
	lat += (overcast_vnoise(vec2(lon * 3.0, lat * 0.15)) - 0.5) * 3.0 + (overcast_vnoise(vec2(lon * 11.0, lat * 0.6)) - 0.5) * 1.2;
	// Centre, half-width, darkness: the north and south equatorial belts, the temperate belts and
	// fainter ones further out.
	const vec3 BELTS[6] = vec3[6](vec3(12.5, 6.0, 1.0), vec3(-14.0, 6.5, 0.9), vec3(27.0, 3.0, 0.35),
		vec3(-29.0, 3.0, 0.3), vec3(37.0, 2.5, 0.2), vec3(-40.0, 2.5, 0.18));
	float dark = 0.0;
	for (int b = 0; b < 6; b++) {
		dark = max(dark, BELTS[b].z * smoothstep(BELTS[b].y, BELTS[b].y * 0.55, abs(lat - BELTS[b].x)));
	}
	dark = max(dark, smoothstep(42.0, 70.0, abs(lat)) * 0.45);
	dark *= 0.8 + 0.4 * overcast_vnoise(vec2(lon * 6.0, lat * 0.35));
	vec3 belt = color * vec3(0.72, 0.58, 0.46);
	vec3 polar = vec3(dot(color, vec3(0.3, 0.5, 0.2))) * 0.75;
	vec3 tone = mix(belt, polar, smoothstep(40.0, 60.0, abs(lat)));
	// The zones a little brighter than the colour given, the belts darker.
	return mix(color * (1.0 + 0.12 * amount), tone, clamp(dark * amount * 1.25, 0.0, 1.0));
}

// How opaque and how bright a ring system is `span` of the way out from its inner edge to its
// outer (0 to 1), laid out as Saturn's: the faint C ring, the bright B, the Cassini division, the A
// ring and the Encke gap in it. `blur`: a pixel's share of the span, so gaps finer than a pixel
// fill in rather than flicker.
vec2 overcast_ring_lane(float span, float blur) {
	float w = max(blur, 0.003);
	float c = smoothstep(-w, w, span) * (1.0 - smoothstep(0.282 - w, 0.282 + w, span));
	float b = smoothstep(0.282 - w, 0.282 + w, span) * (1.0 - smoothstep(0.694 - w, 0.694 + w, span));
	float cassini = smoothstep(0.694 - w, 0.694 + w, span) * (1.0 - smoothstep(0.768 - w, 0.768 + w, span));
	float a = smoothstep(0.768 - w, 0.768 + w, span) * (1.0 - smoothstep(1.0 - w, 1.0 + w, span));
	float encke = 1.0 - (1.0 - smoothstep(0.003, 0.003 + w, abs(span - 0.955))) * smoothstep(0.0, 0.02, 0.006 / w);
	// Fine ringlets, faded out where finer than a pixel.
	float ringlets = 1.0 + (overcast_vnoise(vec2(span * 140.0, 0.5)) - 0.5) * 0.3 * (1.0 - smoothstep(0.002, 0.008, w));
	float opacity = (c * mix(0.12, 0.22, span / 0.282) + b * mix(0.8, 1.0, smoothstep(0.282, 0.5, span))
		+ cassini * 0.08 + a * 0.6 * encke) * ringlets;
	float bright = c * 0.4 + b * 0.85 + cassini * 0.35 + a * 0.7;
	return vec2(clamp(opacity, 0.0, 1.0), bright);
}

// The planets and moons over `col`, before the clouds: points as bright as their magnitude where
// smaller than a pixel, lit discs, banded and ringed, where bigger. They are laid out in the stars'
// frame, so star_basis turns them with the sky. `air_col` is the sky without its stars, what a
// disc's night side shows; `amount` and `sky_lum` as overcast_stars takes them. `covered`: how
// much a disc or ring stands in front of what is behind, the sun's disc included.
vec3 overcast_bodies(vec3 eye_dir, vec3 col, vec3 air_col, float amount, float sky_lum, float gain,
		float px, out float covered) {
	float up = eye_dir.y;
	covered = 0.0;
	if (body_count == 0 || up < -0.02) {
		return col;
	}
	vec3 dir = star_basis * eye_dir;
#ifdef OVERCAST_AHEAD
	bool any_near = false;
	for (int i = 0; i < body_count; i++) {
		vec3 off = dir - body_at[i].xyz;
		float reach = max(body_at[i].w, px * 3.0);
		any_near = any_near || dot(off, off) <= reach * reach;
	}
	if (!any_near) {
		return col;
	}
#endif
	float drowned = overcast_drowned(sky_lum);
	float limit = overcast_star_limit(amount, drowned) + gain;
	float low = 1.0 - smoothstep(0.0, 0.35, up);
	float seen = smoothstep(-0.005, 0.01, up) * mix(1.0, 0.35, low);
	// A point is lost in a lit sky as a star is: Venus shows through twilight, not the blue day.
	float point_seen = seen * (1.0 - drowned);
	float lit_by = mix(0.45, moon_energy, night_amount);
	for (int i = 0; i < body_count; i++) {
		vec4 at = texelFetch(body_data, ivec2(0, i), 0);
		// By the chord rather than the angle's cosine, which a single float rounds to 1 for a
		// planet at its real size.
		if (length(dir - at.xyz) > max(at.w, px * 3.0)) {
			continue;
		}
		vec4 look = texelFetch(body_data, ivec2(1, i), 0);
		vec4 lit_from = texelFetch(body_data, ivec2(2, i), 0);
		vec4 pole = texelFetch(body_data, ivec2(3, i), 0);
		vec4 inner = texelFetch(body_data, ivec2(4, i), 0);
		float r = inner.g;
		// Smaller than a pixel: a point, as a star, but steady, its core held under white so Mars
		// stays red, in a glare as wide as it is bright.
		float disc_share = smoothstep(px * 0.6, px * 1.6, r);
		if (disc_share < 1.0 && look.a < limit) {
			float d = length(dir - at.xyz);
			float glow = smoothstep(4.0, -4.5, look.a);
			float rr = max(min(mix(0.0007, 0.0036, glow), px * mix(1.5, 6.0, glow)), px * 0.9);
			float bright = overcast_star_bright(look.a - gain * 0.5, limit);
			// Narrow enough, a point is a disc not yet a pixel wide: as bright as that disc's light
			// spread over the pixel, so it grows into the disc without a jump.
			float spread = min(r * r / (px * px), 1.0) * 0.5 * lit_by;
			vec3 core = look.rgb * max(min(bright * 2.5, 1.3), spread) * smoothstep(rr, rr * 0.3, d);
			vec3 glare = look.rgb * min(bright, 20.0) * 0.012 * exp(-d / (rr * 2.0));
			col += (core + glare) * point_seen * (1.0 - disc_share);
			// In a lit sky, only what is well over the limit stays, as a faint speck a pixel wide
			// with no glare, lifting the sky a little: Venus at its brightest, findable if looked for.
			float speck = smoothstep(0.0, 1.5, limit - look.a) * drowned * sky_lum * 0.5;
			col += look.rgb * speck * smoothstep(px * 1.2, px * 0.3, d) * seen * (1.0 - disc_share);
		}
		if (disc_share <= 0.0) {
			continue;
		}
		// Bigger: a ball lit from its sun.
		vec2 q;
		vec3 normal = overcast_ball(dir, at.xyz, r, q);
		float face = (1.0 - smoothstep(1.0 - max(px / r, 0.004), 1.0, length(q))) * disc_share * seen;
		float bands = lit_from.a;
		float cos_i = dot(normal, lit_from.xyz);
		float cos_e = sqrt(max(1.0 - dot(q, q), 0.0));
		vec3 surface = look.rgb;
		float shade;
		if (bands > 0.0) {
			// A gas giant: belts and zones along its latitudes, dark toward the limb.
			surface = overcast_belted(look.rgb, normal, pole.xyz, at.xyz, bands);
			shade = sqrt(max(cos_i, 0.0)) * (0.55 + 0.45 * sqrt(cos_e)) * 1.15;
		} else {
			// Rock or cloud tops, lit as the moon is: flat to the limb when full.
			shade = 2.0 * max(cos_i, 0.0) / (max(cos_i, 0.0) + cos_e + 1e-4);
		}
		shade *= smoothstep(-0.03, 0.12, cos_i);
		vec3 day = surface * shade * 0.5 * lit_by;
		// Rings: where the line of sight crosses the equator's plane, between their edges.
		float ring = 0.0;
		bool ring_behind = false;
		vec3 ring_col = vec3(0.0);
		if (pole.w > 0.0) {
			vec4 rings = texelFetch(body_data, ivec2(5, i), 0);
			float facing = dot(at.xyz, pole.xyz);
			vec3 across = (dir - at.xyz * dot(dir, at.xyz)) / sin(r);
			float t = -dot(across, pole.xyz) / (abs(facing) > 1e-3 ? facing : 1e-3);
			vec3 on_ring = across + t * at.xyz;
			float rho = length(on_ring);
			float edge = max(px / r, 0.003);
			float span = (rho - inner.r) / max(pole.w - inner.r, 1e-3);
			vec2 lane = overcast_ring_lane(span, max(px / r, 0.002) / max(pole.w - inner.r, 1e-3));
			ring = smoothstep(inner.r - edge, inner.r, rho) * (1.0 - smoothstep(pole.w - edge, pole.w, rho))
				* rings.a * lane.x * smoothstep(0.0, 0.03, abs(facing)) * disc_share * seen;
			ring_behind = t > 0.0;
			// Lit on the face the sun is on; seen from the other, only what comes through. Dark
			// where the planet's shadow falls across them.
			float sunward = dot(on_ring, lit_from.xyz);
			float shadowed = step(sunward, 0.0) * (1.0 - smoothstep(0.98, 1.02, length(on_ring - lit_from.xyz * sunward)));
			ring_col = rings.rgb * lane.y * mix(0.3, 1.0, step(0.0, -dot(lit_from.xyz, pole.xyz) * facing)) * lit_by
				* (1.0 - 0.95 * shadowed);
			// And the rings' shadow across the ball, where the way to the sun crosses them.
			float to_plane = dot(lit_from.xyz, pole.xyz);
			if (abs(to_plane) > 1e-3) {
				float s = -dot(normal, pole.xyz) / to_plane;
				float h = length(normal + s * lit_from.xyz);
				float h_span = (h - inner.r) / max(pole.w - inner.r, 1e-3);
				float cast = step(0.0, s) * step(inner.r, h) * step(h, pole.w)
					* overcast_ring_lane(h_span, 0.01).x * rings.a;
				day *= 1.0 - 0.85 * cast;
			}
		}
		// The rings and the night side hold back what is behind; the sky's own air is in front.
		if (ring_behind) {
			col = mix(col, air_col, ring * (1.0 - face)) + ring_col * ring * (1.0 - face);
		}
		col = mix(col, air_col + surface * 0.01, face) + day * face;
		if (!ring_behind) {
			col = mix(col, air_col, ring) + ring_col * ring;
		}
		covered = max(covered, max(face, ring));
	}
	return col;
}

// The grey a cloud out of the sun takes: lit by the sky, so the sky's colour rather than a grey.
vec3 overcast_skylit(vec3 ambient) {
	return mix(vec3(dot(ambient, OVERCAST_LUMA)), ambient, 0.6);
}

// A cloud colour as the air lights it at a layer's height (`air_light`, one of the atmosphere_*_light).
vec3 overcast_cloud_lit(vec3 cloud_col, vec3 sun_col, vec3 air_light) {
	vec3 lit = cloud_col * mix(vec3(1.0), sun_col, 0.5);
	return mix(lit, cloud_col * mix(overcast_art(air_light), mix(vec3(1.0), moon_color, 0.5), night_amount),
		atmosphere);
}

// The layers over the cloud layer, on their own shells: cirrus streaks highest, and an
// altocumulus sheet of small puffs in rows between. Colour, and how much they cover, over `col`.
vec4 overcast_higher_cloud(vec3 eye_dir, vec3 cam, vec3 sun, vec3 col, vec3 ambient, vec3 cloud_col,
		vec3 sun_col) {
	float up = eye_dir.y;
	vec3 out_col = col;
	float out_cover = 0.0;
	vec2 wind = cloud_wind();
	float clear = 1.0 - storm;
	if (cirrus_amount > 0.0 || cloud_map_laid()) {
		float h = CLOUD_HEIGHT * cirrus_rise;
		float d = cloud_distance_to(cam, eye_dir, h);
		float amount = cloud_map_amount(cloud_layer(cam, eye_dir, d) + wind, h, cirrus_amount);
		float csheet = cloud_map_sheet(amount, cirrus_amount, cirrus_sheet);
		vec2 hp = cloud_layer_at(cam, eye_dir, d, h) * 0.6;
		float far = smoothstep(1.5 * h, cloud_horizon_at(cam, h), d);
		float c = cloud_tex(vec2(hp.x * 0.25, hp.y) + wind * 2.5 + vec2(3.7, 1.3));
		float streaks = smoothstep(0.55, 0.85, c) * 0.45 * (1.0 - far);
		// Cirrostratus: a milky veil, faintly fibrous, thickening toward the horizon.
		float milky = (0.32 + 0.12 * c) * mix(1.0, 1.6, smoothstep(0.4, 0.0, up));
		float ci = mix(streaks, milky, csheet) * amount * clear * smoothstep(0.0, 0.15, up);
		vec3 lit = overcast_cloud_lit(cloud_col, sun_col, atmosphere_high_light);
		out_col = mix(out_col, mix(ambient, lit, 0.7), ci);
		// The 22° halo, from ice crystals: a sharp reddish inner edge, white and diffuse outward.
		float halo_veil = milky * amount * csheet * clear;
		float cos_ang = dot(eye_dir, sun);
		if (halo_veil > 0.0 && cos_ang > 0.8) {
			float ang = acos(min(cos_ang, 1.0));
			float inner = (ang - 0.384) / 0.008;
			float outer = (ang - 0.384) / 0.05;
			float ring = exp(-inner * inner) + 0.5 * exp(-outer * outer) * step(0.384, ang);
			vec3 tint = mix(vec3(1.0, 0.72, 0.55), vec3(0.9, 0.95, 1.0), smoothstep(0.378, 0.41, ang));
			out_col += sun_col * tint * ring * halo_veil * 0.3 * light_strength * smoothstep(-0.02, 0.05, sun.y);
		}
	}
	if (mid_cloud_amount > 0.0 || cloud_map_laid()) {
		float h = CLOUD_HEIGHT * mid_cloud_rise;
		float d = cloud_distance_to(cam, eye_dir, h);
		float amount = cloud_map_amount(cloud_layer(cam, eye_dir, d) + wind, h, mid_cloud_amount);
		float msheet = cloud_map_sheet(amount, mid_cloud_amount, mid_cloud_sheet);
		vec2 mp = cloud_layer_at(cam, eye_dir, d, h) + wind * 1.3;
		float far = smoothstep(1.5 * h, cloud_horizon_at(cam, h), d);
		// Where the sheet is: broad patches that join up as there is more of it.
		float patches = cloud_tex(mp * 0.3 + vec2(9.1, 4.4)) + (cloud_tex(mp * 0.8 + vec2(1.7, 6.3)) - 0.5) * 0.5;
		float edge = mix(0.78, 0.18, amount);
		float sheet = smoothstep(edge - 0.06, edge + 0.14, patches);
		// The puffs: worley cells drawn out across the wind into rows, their outlines broken.
		vec2 t = cloud_tex2(vec2(mp.x * 3.0, mp.y * 5.5) + vec2(2.3, 7.7));
		float cell = t.g + (t.r - 0.5) * 0.3;
		// Smaller toward a patch's edge, so a thin patch frays out rather than ending in flecks;
		// thick at a puff's core and thinning to its rim.
		float size = mix(0.1, 0.5, sheet);
		float puff = 1.0 - smoothstep(size * 0.4, size + 0.04, cell);
		// Far off, a cell is finer than a pixel: the sheet's average, banking up toward the horizon.
		puff = mix(puff, mix(0.5, 0.85, amount), far);
		// Altostratus: the patches spread smooth and grey, seen through.
		float smooth_sheet = smoothstep(edge - 0.2, edge + 0.25, patches);
		float cover = mix(puff * sheet, smooth_sheet * 0.85, msheet) * clear * smoothstep(0.0, 0.06, up)
			* smoothstep(0.0, 0.05, amount);
		float toward = clamp(dot(eye_dir, sun) * 0.5 + 0.5, 0.0, 1.0);
		// Thin: lit through, a little grey at a puff's heart, bright at its rim toward the sun.
		float heart = 1.0 - smoothstep(0.0, size, cell);
		vec3 lit = overcast_cloud_lit(cloud_col, sun_col, atmosphere_mid_light);
		// The sky lights it too, so out of the sun it is the sky's grey, not black.
		vec3 skylit = overcast_skylit(ambient) * 0.9;
		vec3 c = max(mix(lit, mix(skylit, lit, 0.55), heart * mix(0.7, 0.3, toward)), skylit * mix(1.0, 0.8, heart));
		c += sun_col * hg_phase(dot(eye_dir, sun), 0.8) / 45.0 * (1.0 - heart) * light_strength;
		vec3 grey = mix(skylit, lit, 0.45) * (0.92 + 0.16 * patches);
		c = mix(c, grey, msheet);
		vec3 through = exp(-far * vec3(0.5, 0.6, 0.8));
		c = c * through + out_col * (1.0 - through);
		out_col = mix(out_col, c, cover);
		// A thin veil leaves the sun's disc to be seen through it.
		out_cover = cover * mix(1.0, 0.55, msheet);
	}
	return vec4(out_col, out_cover);
}

// What lights the sky along a view direction, and the colours it is lit in: overcast_air works
// them out once for the sky and the thunderheads' atlas alike.
struct OvercastLight {
	vec3 sun;        // toward what lights the sky now, sun or moon
	vec2 flat_eye;
	float sun_bearing;
	float sun_side;
	vec3 zen;
	vec3 hor;
	vec3 sun_col;
	vec3 cloud_col;
	vec3 ambient;    // the sky's light on the shadowed side of a cloud
	float stars;
	float sky_lum;
	float storm_lum;
};

// The clear sky along eye_dir: the air, greyed by the storm, without stars, sun or cloud; and in
// `L` the light everything over it is lit by.
vec3 overcast_air(vec3 eye_dir, out OvercastLight L) {
	vec3 sun = length(light_dir) > 0.0 ? normalize(light_dir) : normalize(sun_dir);
	float up = eye_dir.y;
	vec2 flat_eye = normalize(eye_dir.xz + vec2(1e-5));
	vec2 flat_sun = normalize(sun.xz + vec2(1e-5));
	float sun_bearing = dot(flat_eye, flat_sun);
	float sun_side = max(sun_bearing, 0.0);
	// The day's colours at this time of day.
	float glow = dusk_amount * (0.45 + 0.55 * sun_side);
	vec3 zen = mix(zenith_color * mix(1.0, 0.6, dusk_amount), night_zenith_color, night_amount);
	vec3 hor = mix(mix(horizon_color, dusk_color, glow * 0.8), night_horizon_color, night_amount);
	vec3 gnd = ground_color * mix(1.0, 0.15, night_amount);
	vec3 sun_col = mix(mix(sun_color, dusk_color * 1.3, dusk_amount), moon_color, night_amount);
	// Cloud by night is as pale as the moon lights it.
	vec3 cloud_col = mix(cloud_color, mix(night_horizon_color, vec3(1.0), night_cloud_light) * mix(0.5, 1.0, moonlight), night_amount);
	float stars = max(star_amount, night_stars * night_amount);
	vec3 above_air = vec3(0.0);
	if (atmosphere > 0.0) {
		// Night's colours over the air's light, which is all but gone by then.
		vec3 night_zen = night_zenith_color * night_amount;
		vec3 night_hor = night_horizon_color * night_amount;
		zen = mix(zen, overcast_art(atmosphere_zenith) + night_zen, atmosphere);
		hor = mix(hor, overcast_art(atmosphere_horizon) + night_hor, atmosphere);
		vec3 lit_sun = mix(sun_color * atmosphere_light, moon_color, night_amount);
		sun_col = mix(sun_col, lit_sun, atmosphere);
		vec2 flat_air_sun = normalize(atmosphere_sun.xz + vec2(1e-5));
		float bearing = acos(clamp(dot(flat_eye, flat_air_sun), -1.0, 1.0)) / PI;
		// Kept off each half's last half-row, so the halves never filter into each other.
		float row = clamp(1.0 - sqrt(max(up, 0.0)), 0.5 / 128.0, 127.5 / 128.0) * 0.5;
		vec3 air = mix(texture(atmosphere_lut, vec2(bearing, row)).rgb,
			texture(atmosphere_lut, vec2(bearing, row + 0.5)).rgb, atmosphere_blend);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		air = overcast_to_linear(air);
#endif
		above_air = air + mix(night_hor, night_zen, pow(max(up, 0.0), horizon_falloff));
	}

	// Gradient. Above and below the horizon are the same expression mirrored, so the seam at
	// y=0 is exactly the horizon colour from both sides and never shows.
	vec3 above = mix(hor, zen, pow(clamp(up, 0.0, 1.0), horizon_falloff));
	// Below, the air's light is taken level, so it meets the ground at the horizon's colour here.
	above = mix(above, above_air, atmosphere);
	vec3 below = mix(up < 0.0 ? mix(hor, above_air, atmosphere) : hor, gnd, pow(clamp(-up, 0.0, 1.0), horizon_falloff));
	vec3 col = mix(below, above, step(0.0, up));
	// What a storm cloud is measured against: the sky it covers, not the cloud colour, which on a
	// moonlit sky is pale and would light the deck up at night.
	float sky_lum = dot(col, OVERCAST_LUMA);
	// An overcast sky is the horizon's grey, the grey rain's haze fades into, and lighter overhead
	// where the cloud is looked through at its thinnest.
	float storm_lum = mix(sky_lum, dot(hor, OVERCAST_LUMA) * (1.0 + 0.45 * smoothstep(0.0, 0.6, up)),
		smoothstep(0.0, 0.1, up));
	col = mix(col, vec3(storm_lum) * mix(0.55, 1.0, snowy), storm);

	L.sun = sun;
	L.flat_eye = flat_eye;
	L.sun_bearing = sun_bearing;
	L.sun_side = sun_side;
	L.zen = zen;
	L.hor = hor;
	L.sun_col = sun_col;
	L.cloud_col = cloud_col;
	// The sky lights the shadowed side of a cloud, so it takes the sky's colour rather than a grey.
	L.ambient = mix(zen, hor, 0.5);
	L.stars = stars;
	L.sky_lum = sky_lum;
	L.storm_lum = storm_lum;
	return col;
}

#include "res://addons/overcast/shaders/towers.gdshaderinc"

// The light the cloud `dist` along eye_dir takes from the sun, and the shade it is left in; `far`
// how far toward the horizon it is, `sunset` how much a low sun colours it.
void overcast_cloud_colours(vec3 eye_dir, vec3 cam, float dist, OvercastLight L, out vec3 lit_col,
		out vec3 shadow_col, out float far, out float sunset) {
	shadow_col = overcast_skylit(L.ambient) * 0.9;
	// Sunrise and sunset light the clouds in their full colour, and do for a while after the
	// sun is gone from the ground.
	lit_col = overcast_cloud_lit(L.cloud_col, L.sun_col, atmosphere_cloud_light);
	far = smoothstep(1.5 * CLOUD_HEIGHT, cloud_horizon(cam), dist);
	// A low sun's light reaches the cloud toward it first, still gold, and the cloud far the other
	// way last, through more air: pink and dimmer.
	sunset = (1.0 - smoothstep(0.0, 0.3, atmosphere_sun.y)) * (1.0 - night_amount) * atmosphere;
	float along = L.sun_bearing * far;
	lit_col *= mix(vec3(1.0), along > 0.0 ? vec3(1.15, 1.05, 0.8) : vec3(0.85, 0.62, 0.74), abs(along) * sunset);
	// What a low sun leaves in shade is its own light gone deep, rose rather than grey.
	shadow_col = mix(shadow_col, max(shadow_col, lit_col * vec3(0.6, 0.42, 0.55)), 0.5 * sunset);
}

// The cloud's light `lit` as it is seen from here, over the sky `col`: greyed as a sheet or a storm,
// its thin edges (`rim`) lit through, and faded by the air in front of it.
vec3 overcast_cloud_seen(vec3 eye_dir, vec3 lit, float shade, float rim, float storm_body, float low_amount,
		float far, vec3 lit_col, vec3 shadow_col, vec3 col, OvercastLight L) {
	float up = eye_dir.y;
	float toward = clamp(dot(eye_dir, L.sun) * 0.5 + 0.5, 0.0, 1.0);
	float storm_lum = L.storm_lum;
	vec3 sun = L.sun;
	vec3 sun_col = L.sun_col;
	// Stratus: one even grey, a little darker where it is thicker.
	float stratus = cloud_stratus_of(cloud_low_sheet(low_amount));
	lit = mix(lit, mix(shadow_col, lit_col, 0.6) * mix(0.7, 1.0, shade), stratus * 0.8);
	// A deck a cover map closes is lit through itself: grey, as cloud_march has it.
	lit = mix(lit, vec3(dot(lit, OVERCAST_LUMA)), cloud_map_closed(low_amount, overcast_cover));
	// Storm cloud: grey, darker than the sky it closes over.
	vec3 heavy = vec3(storm_lum) * 0.7 * mix(0.6, 1.1, toward * toward) * storm_body * mix(0.6, 1.0, shade);
	// Its thin spots are no brighter than the sky they would open onto.
	heavy = min(heavy, col * 1.1);
	heavy = mix(heavy, vec3(storm_lum) * mix(0.9, 1.1, storm_body - 0.4), snowy);
	lit = mix(lit, heavy, storm);
	// Silver lining: thin cloud near the sun scatters it forward (Henyey-Greenstein, g 0.8,
	// scaled to 1 looking straight at the sun).
	lit += sun_col * hg_phase(dot(eye_dir, sun), 0.8) / 45.0 * rim * 1.2 * (1.0 - storm) * light_strength;
	// The air in front of distant cloud takes the blue out of its light and puts the sky's own
	// in: lit faces go cream, shaded ones the sky's colour. By day: a failing light has little
	// blue to give, and dark cloud would glow with it.
	vec3 through = exp(-far * mix(vec3(0.6), vec3(0.3, 0.55, 1.1), 1.0 - max(dusk_amount, night_amount)));
	lit = lit * through + col * (1.0 - through);
	// Rain in the air hides a deck long before the horizon does.
	lit = mix(lit, col, storm * (1.0 - smoothstep(0.03, 0.3, up)));
	return lit;
}

// The volumetric clouds along eye_dir from cam, marched: their light, and in alpha how much of
// the sky they hide.
vec4 overcast_volume_clouds(vec3 eye_dir, vec3 cam, vec2 frag, OvercastLight L) {
	float dist = cloud_distance(cam, eye_dir);
	vec2 cp = cloud_layer(cam, eye_dir, dist) + cloud_wind();
	vec3 lit_col;
	vec3 shadow_col;
	float far;
	float sunset;
	overcast_cloud_colours(eye_dir, cam, dist, L, lit_col, shadow_col, far, sunset);
	// The ground under the clouds, lit by the sun where they let it through and by the sky,
	// lights their bases; ground_color stands for how much of that it gives back.
	vec3 ground_lit = ground_color * (lit_col * max(L.sun.y, 0.0) * (1.0 - 0.7 * overcast_cover) + L.ambient);
	return cloud_march(cam, eye_dir, dist, cp, L.sun, lit_col, L.ambient, ground_lit, frag);
}

// Rain falling far off: dark curtains hung under the deck round the horizon, leaning with the
// wind and drifting with the cloud, lost in the haze before they reach the ground. How much
// of the light they take, at elevation sine `up` toward `flat_eye`.
float overcast_rain_shafts(float up, vec2 flat_eye) {
	if (storm <= 0.0 || up <= 0.0 || up >= 0.3) {
		return 0.0;
	}
	vec2 round = (flat_eye + vec2(-flat_eye.y, flat_eye.x) * up * 1.2) * 1.6 + cloud_wind() * 0.5;
	float shafts = smoothstep(0.45, 0.75, cloud_tex(round) * 0.65 + cloud_tex(round * 2.7 + vec2(4.1, 1.9)) * 0.35);
	float under = smoothstep(0.0, 0.1, up) * (1.0 - smoothstep(0.12, 0.3, up));
	return 0.3 * shafts * under * storm * (1.0 - 0.6 * snowy);
}

// Whether there is cloud to draw in any layer but the thunderheads.
bool overcast_any_cloud() {
	return overcast_cover > 0.0 || cirrus_amount > 0.0 || mid_cloud_amount > 0.0 || cloud_map_laid();
}

// All the clouds' look along eye_dir, seen over the clear sky: the volumetric ones over the higher
// layers, and the rain far off under them, for a dome the sky lays straight over what is behind
// (OVERCAST_AHEAD). Their light, and in alpha how much of the sky they hide.
vec4 overcast_clouds_whole(vec3 eye_dir, vec3 cam, vec2 frag) {
	OvercastLight L;
	vec3 col = overcast_air(eye_dir, L);
	float up = eye_dir.y;
	// Premultiplied from here: what the higher layers add to a black sky, and leave of a white one.
	vec4 sum = vec4(0.0);
	if (up > 0.0 && storm < 1.0) {
		vec3 on_black = overcast_higher_cloud(eye_dir, cam, L.sun, vec3(0.0), L.ambient, L.cloud_col, L.sun_col).rgb;
		vec3 on_white = overcast_higher_cloud(eye_dir, cam, L.sun, vec3(1.0), L.ambient, L.cloud_col, L.sun_col).rgb;
		vec3 behind = clamp(on_white - on_black, 0.0, 1.0);
		float hides = 1.0 - dot(behind, OVERCAST_LUMA);
		// The air each colour loses more or less of, put back from the clear sky's.
		sum = vec4(on_black + col * (behind - (1.0 - hides)), hides);
	}
	if (overcast_cover > 0.0 || cloud_map_laid()) {
		vec4 v = overcast_volume_clouds(eye_dir, cam, frag, L);
		if (v.a > 0.0) {
			float dist = cloud_distance(cam, eye_dir);
			vec2 cp = cloud_layer(cam, eye_dir, dist) + cloud_wind();
			vec3 lit_col;
			vec3 shadow_col;
			float far;
			float sunset;
			overcast_cloud_colours(eye_dir, cam, dist, L, lit_col, shadow_col, far, sunset);
			float shade = clamp(dot(v.rgb, OVERCAST_LUMA) / max(dot(lit_col, OVERCAST_LUMA), 1e-3), 0.0, 1.0);
			float body = storm > 0.0 ? storm_body_of(cloud_density(cp)) : 1.0;
			vec3 lit = overcast_cloud_seen(eye_dir, v.rgb, shade, 0.0, body, cloud_low_amount(cp), far, lit_col,
				shadow_col, sum.rgb + col * (1.0 - sum.a), L);
			sum = vec4(lit * v.a + sum.rgb * (1.0 - v.a), 1.0 - (1.0 - sum.a) * (1.0 - v.a));
		}
	}
	float shafts = overcast_rain_shafts(up, L.flat_eye);
	sum = vec4(sum.rgb * (1.0 - shafts), 1.0 - (1.0 - sum.a) * (1.0 - shafts));
	sum = max(sum, vec4(0.0));
	return vec4(sum.a > 0.0 ? sum.rgb / sum.a : vec3(0.0), sum.a);
}

// The dome is a panorama, a column per bearing and a row per elevation from CLOUD_DOME_BELOW
// under the horizon to the zenith at the top, its rows crowded toward the horizon (by the
// square root), where clouds are seen edge on. Its light is kept as the square root of
// CLOUD_DOME_SCALE of it, so eight bits hold a night's cloud, and premultiplied, so it filters.
const float CLOUD_DOME_BELOW = 0.03;
const float CLOUD_DOME_SCALE = 0.5;

vec3 cloud_dome_dir(vec2 uv) {
	float bearing = (uv.x - 0.5) * TAU;
	float v = 1.0 - uv.y;
	float el = v * v * (PI * 0.5 + CLOUD_DOME_BELOW) - CLOUD_DOME_BELOW;
	return vec3(cos(el) * cos(bearing), sin(el), cos(el) * sin(bearing));
}

vec2 cloud_dome_uv(vec3 d) {
	float el = overcast_asin(d.y);
	float v = sqrt(clamp((el + CLOUD_DOME_BELOW) / (PI * 0.5 + CLOUD_DOME_BELOW), 0.0, 1.0));
	return vec2(overcast_atan(d.z, d.x) / TAU + 0.5, 1.0 - v);
}

vec4 cloud_dome_pack(vec4 v) {
	return vec4(sqrt(v.rgb * v.a * CLOUD_DOME_SCALE), v.a);
}

// The volumetric clouds along eye_dir from cam, as `dome` drew them from `dome_cam` with the wind
// at `dome_drift`: the wind has carried them and the camera moved since, so the dome is looked up
// where what eye_dir meets, a little up the slab, stood from where it was drawn. Premultiplied.
vec4 cloud_dome_look(sampler2D dome, vec3 dome_cam, vec2 dome_drift, vec3 eye_dir, vec3 cam) {
	float h = CLOUD_HEIGHT + CLOUD_THICK * 0.4;
	float t = cloud_distance_to(cam, eye_dir, h);
	vec2 w = cam.xz + eye_dir.xz * t - dome_cam.xz
		+ (cloud_wind() - dome_drift) * (CLOUD_HEIGHT / overcast_scale);
	// On the curve the shell had seen from there.
	float r = CLOUD_EARTH * CLOUD_HEIGHT;
	float above = max(h - dome_cam.y, 1.0);
	float y = sqrt(max((r + above) * (r + above) - dot(w, w), 0.0)) - r;
	vec2 uv = cloud_dome_uv(normalize(vec3(w.x, y, w.y) + vec3(0.0, 1e-4, 0.0)));
	float rows = float(textureSize(dome, 0).y);
	uv.y = clamp(uv.y, 0.5 / rows, 1.0 - 0.5 / rows);
	vec4 m = textureLod(dome, uv, 0.0);
	return vec4(m.rgb * m.rgb / CLOUD_DOME_SCALE, m.a);
}

// The volumetric clouds along eye_dir from cam, as the domes drew them: their light, and in alpha
// how much of the sky they hide.
vec4 overcast_cloud_dome(vec3 eye_dir, vec3 cam) {
	vec4 m = cloud_dome_look(cloud_dome, cloud_dome_cam, cloud_dome_drift, eye_dir, cam);
	if (cloud_dome_blend < 1.0) {
		m = mix(cloud_dome_look(cloud_dome_was, cloud_dome_was_cam, cloud_dome_was_drift, eye_dir, cam),
			m, cloud_dome_blend);
	}
	return vec4(m.a > 0.0 ? m.rgb / m.a : vec3(0.0), m.a);
}

// Thunderheads far off (cloud_towering, towers.gdshaderinc), marched into tower_atlas by
// OvercastTowers, a cell per storm: looked up here over `col`, the farthest first. The atlas was
// drawn with the storms where towering_carried put them; the wind and the viewer at `cam` have
// moved them since, so each is looked up slid round and grown or shrunk by how much nearer it has
// come. Colour, and how much they cover.
vec4 overcast_towers(vec3 eye_dir, vec3 cam, vec3 col) {
	if (cloud_towering <= 0.0 || storm >= 1.0 || eye_dir.y > 0.7 || eye_dir.y < -0.035) {
		return vec4(col, 0.0);
	}
	vec2 carried = tower_carried(cloud_wind(), cam);
	float az = atan(eye_dir.x, -eye_dir.z);
	float el = asin(clamp(eye_dir.y, -1.0, 1.0));
	vec2 cell_px = vec2(textureSize(tower_atlas, 0)) / vec2(float(TOWER_COLUMNS), float(TOWER_ROWS));
	float order[TOWER_SLOTS];
	vec2 at[TOWER_SLOTS];
	int hits = 0;
	for (int i = 0; i < TOWER_SLOTS; i++) {
		order[i] = -1.0;
		Tower drawn = tower_slot(i, towering_carried);
		if (drawn.seen <= 0.0) {
			continue;
		}
		vec4 w = tower_window(drawn);
		Tower now = tower_slot(i, carried);
		// Slid by how far its centre has moved across the sky since it was drawn, and grown by
		// how much nearer it is: what it spans goes as one over how far off it is.
		float moved = mod(atan(now.at.x, -now.at.y) - w.x + PI, TAU) - PI;
		float nearer = length(now.at) / max(length(drawn.at), 1e-3);
		float u = (mod(az - moved - w.x + PI, TAU) - PI) * nearer / w.y * 0.5 + 0.5;
		float v = (w.w - el * nearer) / (w.w - w.z);
		if (u <= 0.0 || u >= 1.0 || v <= 0.0 || v >= 1.0) {
			continue;
		}
		order[i] = length(now.at);
		at[i] = clamp(vec2(u, v), 0.5 / cell_px, 1.0 - 0.5 / cell_px);
		hits++;
	}
	vec3 out_col = col;
	float cover = 0.0;
	for (int k = 0; k < hits; k++) {
		int pick = -1;
		for (int i = 0; i < TOWER_SLOTS; i++) {
			if (order[i] >= 0.0 && (pick < 0 || order[i] > order[pick])) {
				pick = i;
			}
		}
		order[pick] = -1.0;
		vec2 cell = vec2(float(pick % TOWER_COLUMNS), float(pick / TOWER_COLUMNS));
		vec4 m = texture(tower_atlas, (cell + at[pick]) / vec2(float(TOWER_COLUMNS), float(TOWER_ROWS)));
		m.rgb /= TOWER_ATLAS_SCALE;
		out_col = out_col * (1.0 - m.a) + m.rgb;
		cover = 1.0 - (1.0 - cover) * (1.0 - m.a);
	}
	return vec4(out_col, cover);
}

// The sky along eye_dir (unit, world space) seen from `cam` (world space), at pixel `frag`.
// storm_cover and storm_body come back for overcast_sky_flash: where storm cloud is, and how
// thick. `clouds` false skips the cloud layer, for a cheap pass such as a radiance cubemap.
vec3 overcast_sky(vec3 eye_dir, vec3 cam, vec2 frag, bool clouds, out float storm_cover,
		out float storm_body) {
	float gain = view_gain;
	OvercastLight L;
	vec3 col = overcast_air(eye_dir, L);
	vec3 sun = L.sun;
	float up = eye_dir.y;
	vec2 flat_eye = L.flat_eye;
	float sun_side = L.sun_side;
	vec3 zen = L.zen;
	vec3 hor = L.hor;
	vec3 sun_col = L.sun_col;
	vec3 cloud_col = L.cloud_col;
	float stars = L.stars;
	float sky_lum = L.sky_lum;
	float storm_lum = L.storm_lum;

	// How wide a pixel is, so nothing far off is drawn smaller than one.
	float px = max(length(fwidth(eye_dir)), 1e-5);
	float open = 1.0;
#ifdef OVERCAST_AHEAD
	// The cloud first: what it hides is not worked out.
	vec4 ahead = vec4(0.0);
	if (clouds && up > -0.02 && cloud_dome_on > 0.5 && overcast_any_cloud()) {
		ahead = overcast_cloud_dome(eye_dir, cam);
	}
	open = 1.0 - smoothstep(0.9, 0.96, ahead.a * smoothstep(-0.02, 0.06, up));
#endif

	// The air alone, for what the moon's dark side hides the stars with.
	vec3 air_col = col;
	// Stars before clouds and sun, so both occlude them.
	if (stars > 0.0 && storm < 1.0 && open > 0.0) {
		col += overcast_stars(eye_dir, stars, sky_lum, gain, px) * (1.0 - storm) * open;
	}
	// The aurora, far above every cloud: out with the stars, and only once it is dark enough to see.
	// In the light the sky casts (clouds off) only as far as aurora_light asks, and less under the
	// cloud that pass does not draw.
	float aurora_share = clouds ? 1.0 : aurora_cast * (1.0 - 0.8 * overcast_cover);
	if (aurora_share > 0.0 && aurora_amount > 0.0 && storm < 1.0) {
		float aurora_seen = smoothstep(0.35, 0.85, night_amount) * (1.0 - 0.85 * overcast_drowned(sky_lum));
		col += overcast_aurora(eye_dir, aurora_seen * (1.0 - storm)) * aurora_share;
	}
	float body_cover = 0.0;
	// Not in the light the sky casts (clouds off): too small to light anything.
	if (clouds && storm < 1.0 && open > 0.0) {
		float bodies = (1.0 - storm) * open;
		col = mix(col, overcast_bodies(eye_dir, col, air_col, stars, sky_lum, gain, px, body_cover), bodies);
		body_cover *= bodies;
	}

	storm_cover = 0.0;
	storm_body = 0.0;
	float sun_hidden = 0.0;
	vec3 ambient = L.ambient;
#ifdef OVERCAST_AHEAD
	float cover = ahead.a * smoothstep(-0.02, 0.06, up);
	col = mix(col, ahead.rgb, cover);
	sun_hidden = max(sun_hidden, cover);
	storm_cover = cover * storm;
	storm_body = 1.0;
#else
	if (clouds && storm < 1.0) {
		if (up > 0.0) {
			vec4 higher = overcast_higher_cloud(eye_dir, cam, sun, col, ambient, cloud_col, sun_col);
			col = higher.rgb;
			sun_hidden = higher.a;
		}
		// Their feet run a little under the horizon, where a level's own ground edge often is.
		vec4 towers = overcast_towers(eye_dir, cam, col);
		col = towers.rgb;
		sun_hidden = max(sun_hidden, towers.a);
	}
	float amount = overcast_cover;
	if (clouds && (amount > 0.0 || cloud_map_laid())) {
		float dist = cloud_distance(cam, eye_dir);
		vec2 wind = cloud_wind();
		vec2 layer = cloud_layer(cam, eye_dir, dist);
		vec2 cp = layer + wind;
		float low_amount = cloud_low_amount(cp);
		float toward = clamp(dot(eye_dir, sun) * 0.5 + 0.5, 0.0, 1.0);
		vec3 lit_col;
		vec3 shadow_col;
		float far;
		float sunset;
		overcast_cloud_colours(eye_dir, cam, dist, L, lit_col, shadow_col, far, sunset);

		// Each path gives the tail what it uses: the cloud's colour and cover, its body for a storm
		// deck's mottling, how lit it is, and how much silver lining it still needs.
		vec3 lit;
		float cover;
		float shade;
		float rim;
		if (overcast_volumetric > 0.5) {
			vec4 v = vec4(0.0);
			if (up > -0.02) {   // below the horizon it would be marched and thrown away
				v = cloud_dome_on > 0.5 ? overcast_cloud_dome(eye_dir, cam) : overcast_volume_clouds(eye_dir, cam, frag, L);
			}
			lit = v.rgb;
			cover = v.a * smoothstep(-0.02, 0.06, up);
			// A closed deck is all but one density to the march: its bellies come from the flat
			// layer's pattern.
			storm_body = storm > 0.0 && v.a > 0.0 ? storm_body_of(cloud_density(cp)) : 1.0;
			shade = clamp(dot(lit, OVERCAST_LUMA) / max(dot(lit_col, OVERCAST_LUMA), 1e-3), 0.0, 1.0);
			rim = 0.0;   // the march's phase lights thin edges itself
		} else {
			float n = cloud_density(cp);
			float edge = cloud_edge(amount);
			// Far off, the noise blurs toward its mean, which sits under the edge: thresholded as
			// it is overhead, the distant clouds would all vanish. Widened with the distance, a
			// blurred patch covers about what its clouds would have. And toward the horizon a line
			// of sight crosses more of the layer, so they bank up there rather than thin out.
			float spread = overcast_softness + far * 0.35;
			cover = smoothstep(edge - spread * 0.6 - far * 0.15, edge + spread * 1.2, n);
			cover = mix(cover, 1.0 - (1.0 - cover) * (1.0 - cover), far * 0.6);
			// A deck a cover map closes is closed, wherever the noise would thin it.
			cover = max(cover, cloud_map_closed(low_amount, overcast_cover));
			cover *= smoothstep(-0.01, 0.05, up);
			// Light from the sun loses itself in the cloud it crosses on the way (Beer's law: two
			// steps sunward through the layer) and in the cloud above us, so thick bases go grey.
			vec2 sun_step = normalize(sun.xz + vec2(1e-4));
			float thick = max(n - edge, 0.0);
			vec2 s1 = cp + sun_step * 0.25;
			vec2 s2 = cp + sun_step * 0.6;
			float sunward = max(cloud_spread(s1, cloud_shape(s1)) - edge, 0.0)
				+ max(cloud_spread(s2, cloud_shape(s2)) - edge, 0.0);
			// A low sun shines in under the layer, so the cloud overhead is not in its way.
			shade = exp(-(sunward * mix(2.5, 1.2, sunset) + thick * mix(2.2, 0.5, sunset)));
			// Powder: a thin edge has had little chance to scatter light toward us, so with the sun
			// behind us a cloud's rim reads darker than its body.
			shade *= mix(1.0 - exp(-thick * 12.0 - 0.15), 1.0, toward);
			shade *= mix(0.6, 1.0, toward);
			// A flat layer only has undersides; low in the sky, though, a cloud is seen from the
			// side. Its face toward the sun is lit however deep it is: bright with the sun behind
			// us, grey into it. Its top (the far edge, seen this low) catches more than its base.
			float side = (1.0 - smoothstep(0.08, 0.5, up)) * smoothstep(-0.1, 0.15, sun.y);
			float top = clamp((n - cloud_shape(cp + flat_eye * 0.2)) * 3.0, -1.0, 1.0);
			float face = clamp(mix(1.0, 0.45, toward) + top * 0.3, 0.0, 1.0);
			shade = mix(shade, max(shade, face), side);
			lit = mix(shadow_col, lit_col, shade);
			storm_body = storm_body_of(n);
			rim = exp(-thick * 10.0);
		}
		lit = overcast_cloud_seen(eye_dir, lit, shade, rim, storm_body, low_amount, far, lit_col, shadow_col, col, L);
		storm_cover = cover * storm;
		col = mix(col, lit, cover);
		sun_hidden = max(sun_hidden, cover);
	}
#endif

#ifndef OVERCAST_AHEAD
	if (clouds) {
		col *= 1.0 - overcast_rain_shafts(up, flat_eye);
	}
#endif

	// Sun last. Thin cloud dims it and thick cloud hides the disc; the glow leaks through.
	float sd = dot(eye_dir, sun);
	// The ground hides a sun or moon below the horizon.
	float sun_through = (1.0 - 0.95 * storm) * smoothstep(-0.02, 0.01, up);
	float unclouded = 1.0 - smoothstep(0.15, 0.75, sun_hidden);
	// The moon: a ball lit from one side, its face mapped. Its dark side is the sky's colour with
	// the stars put out: just seen by night, lost by day. Where it would fall is worked out for
	// every pixel, so the map's level of detail follows how big a pixel is on it, edges included.
	float moon_r = moon_size * moon_scale;
#ifdef OVERCAST_AHEAD
	// Whole quads round it, so the slopes hold at its edge.
	if (moon_scale > 0.0 && dot(eye_dir, moon_dir) > cos(moon_r * 1.1 + px * 4.0))
#endif
	{
	vec2 moon_q;
	vec3 moon_normal = overcast_ball(eye_dir, moon_dir, moon_r, moon_q);
	vec3 moon_at = overcast_moon_frame(moon_normal);
	vec2 moon_uv = vec2(atan(moon_at.y, moon_at.x) / TAU + 0.5, 0.5 - asin(clamp(moon_at.z, -1.0, 1.0)) / PI);
	vec2 moon_dx = dFdx(moon_uv);
	vec2 moon_dy = dFdy(moon_uv);
	if (moon_scale > 0.0 && dot(eye_dir, moon_dir) > cos(moon_r * 1.1)) {
		// Its rim a pixel soft at any size.
		float edge = clamp(length(fwidth(eye_dir)) / sin(moon_r) * 1.5, 0.002, 0.08);
		float face = (1.0 - smoothstep(1.0 - edge, 1.0, length(moon_q))) * sun_through * unclouded;
		vec3 ball = moon_color * pow(textureGrad(moon_albedo, moon_uv, moon_dx, moon_dy).r, 2.2);
		vec3 ground = overcast_moon_ground(moon_normal, moon_uv, moon_dx, moon_dy);
		// Lommel-Seeliger, as its dust scatters: a full moon as bright at its rim as in the middle,
		// darkening toward the terminator, where the slopes facing the sun catch it.
		float sunward = max(dot(ground, moon_lit_from), 0.0);
		float toward_eye = max(dot(moon_normal, -eye_dir), 0.02);
		float lit = 2.0 * sunward / (sunward + toward_eye)
			* smoothstep(-0.03, 0.01, dot(moon_normal, moon_lit_from));
		col = mix(col, air_col + ball * 0.04, face);
		col += ball * lit * face * mix(0.45, moon_energy, night_amount);
	}
	}
	// The sun's disc; past half night light_dir is the moon, drawn above. A low sun is dim enough
	// to look at: its own colour, not burnt white by the shoulder.
	float low_sun = 1.0 - smoothstep(0.0, 0.2, sun.y);
	float sun_peak = max(max(sun_col.r, sun_col.g), max(sun_col.b, 1e-3));
	float disc_energy = mix(sun_energy, min(sun_energy, 1.2 / sun_peak), low_sun);
	float sun_r = sun_size * sun_scale;
	float disc = smoothstep(cos(sun_r * 1.4), cos(sun_r), sd) * (1.0 - step(0.5, night_amount));
	// A planet or moon in front of it eclipses it.
	col += sun_col * disc * disc_energy * light_strength * sun_through * unclouded * (1.0 - body_cover);
	col += sun_col * pow(max(sd, 0.0), sun_glow_exp) * sun_glow_energy * light_strength * sun_through
		* (1.0 - 0.6 * sun_hidden);
	// The halo is the air between us and the cloud, so it sits over cloud and sky alike. A moon
	// lights little of it.
	float horizon_band = pow(1.0 - abs(up), 8.0) * pow(sun_side, 3.0);
	vec3 halo_color = mix(sun_col, vec3(1.0), 0.4 * (1.0 - low_sun));
	col += halo_color * sun_halo_energy * mix(1.0, 0.25, night_amount) * light_strength * sun_through
		* (pow(max(sd, 0.0), sun_halo_exp) + 0.35 * horizon_band)
		// The air's own light already brightens round the sun, and takes most of this one's place.
		* (1.0 - 0.6 * atmosphere * (1.0 - night_amount));
	return overcast_shoulder(col);
}

// Lightning over `col` (overcast_flash), and over a dark storm deck, which a multiply cannot lift,
// its shape added outright.
vec3 overcast_sky_flash(vec3 col, vec3 eye_dir, float storm_cover, float storm_body) {
	if (flash_color == vec3(0.0)) {
		return col;
	}
	float toward = max(dot(eye_dir, normalize(flash_dir)), 0.0);
	return overcast_flash(col, eye_dir) + flash_color * storm_cover * storm_body * (0.25 + 0.9 * pow(toward, 2.0));
}

// A step of dither, so the wide smooth gradients do not band in 8 bits.
vec3 overcast_dither(vec3 col, vec2 frag) {
	return col + (overcast_hash12(frag) - 0.5) / 255.0;
}
#endif
