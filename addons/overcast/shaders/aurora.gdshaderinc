#ifndef OVERCAST_AURORA_GDSHADERINC
#define OVERCAST_AURORA_GDSHADERINC
// The aurora: the northern (or southern) lights, as the oval of them round the geomagnetic pole
// stands over the ground, seen from where the sky is. Off at aurora_amount 0. OvercastSky sets
// these from its aurora and aurora_kp, the place and the time.
//
// Its light comes from 90 to 400 km up, far above any cloud, so the cloud is drawn over it. The
// oval is a few curtains, thin sheets that run east and west along the geomagnetic parallels and
// hang down the field lines, folding as they drift, with a fainter glow round them. Their light
// is the air's own: green oxygen (557.7 nm) low down, from a sharp foot near 100 km; red oxygen
// (630 nm) above 200 km, all that shows of a far storm from low latitudes; and in a strong one, a
// violet-pink nitrogen fringe at the foot. Each curtain is a sheet a ray crosses once: found
// between the steps of a short march up through the layer, so a thin curtain stays sharp at any
// distance, and seen edge on it is as bright as the length of it the eye looks along.
//
// Distances in this file are kilometres.

#include "res://addons/overcast/shaders/noise.gdshaderinc"
#include "res://addons/overcast/shaders/angles.gdshaderinc"

// How bright the aurora is, 0 for none; the night and the clouds do the rest.
uniform float aurora_amount : hint_range(0.0, 4.0) = 0.0;
// How much of its light it casts on the scene (the sky's radiance), 0 none to 1 as much as is drawn.
uniform float aurora_cast : hint_range(0.0, 4.0) = 0.0;
// The world's way toward the geomagnetic pole of this hemisphere, level.
uniform vec3 aurora_north = vec3(0.0, 0.0, -1.0);
// Geomagnetic latitude here, degrees from the equator toward that pole.
uniform float aurora_lat = 53.0;
// Where the oval's equatorward edge is, in the same degrees: lower, the storm reaches further.
uniform float aurora_edge = 58.0;
// How strong the storm is, 0 quiet to 1 the greatest (Kp 9): the red and the violet with it.
uniform float aurora_storm : hint_range(0.0, 1.0) = 0.5;

// All of it, marched ahead of time (OvercastAuroraDome) for the sky to look up while aurora_dome_on
// is 1.
uniform sampler2D aurora_dome : filter_linear, repeat_enable, hint_default_black;
uniform float aurora_dome_on = 0.0;

const float AURORA_EARTH = 6371.0;
const float AURORA_FOOT = 92.0;
const float AURORA_TOP = 420.0;
const int AURORA_STEPS = 12;
const int AURORA_ARCS = 3;
// How thick a curtain is, geomagnetic degrees (about 15 km), and how much brighter one seen edge on
// is than one seen face on, at most: past that it is the eye's own glare.
const float AURORA_SHEET = 0.14;
const float AURORA_EDGE_ON = 4.0;

// How far along a ray `up` (its elevation's sine) climbs to `h` above the ground.
float aurora_reach(float up, float h) {
	return -AURORA_EARTH * up + sqrt(AURORA_EARTH * AURORA_EARTH * up * up + h * (2.0 * AURORA_EARTH + h));
}

// Light that comes from height `h` of a curtain, its rays reaching `tall` km up through the green.
vec3 aurora_glow(float h, float tall, float strong) {
	float green = smoothstep(AURORA_FOOT, 104.0, h) * exp(-max(h - 106.0, 0.0) / tall);
	float red = smoothstep(150.0, 235.0, h) * exp(-max(h - 235.0, 0.0) / 95.0);
	float violet = exp(-(h - 97.0) * (h - 97.0) / 30.0);
	return vec3(0.22, 1.0, 0.42) * green * 1.6
		+ vec3(1.0, 0.10, 0.24) * red * mix(0.06, 0.4, strong)
		+ vec3(0.62, 0.22, 1.0) * violet * 0.5 * smoothstep(0.5, 1.0, strong);
}

// Where along geomagnetic latitude curtain `k` hangs, degrees poleward of the edge, given the two
// slow folds `fold` and `kink` (0 to 1) at that point along it: each curtain bends with them its
// own way, so the three neither keep step nor cross much.
float aurora_arc(int k, float fold, float kink) {
	float fk = float(k);
	float sway = k == 1 ? 1.0 - fold : fold;
	return 0.35 + fk * 1.35 + (sway - 0.5) * mix(1.6, 1.1, fk * 0.5) + (kink - 0.5) * (k == 2 ? -0.5 : 0.35);
}

// How lit curtain `k` is at `x` km east, where its slow fold is `fold`: patchy along its length,
// and in rays across it, gathered in bundles, which flicker and drift. `tall` comes back for how
// far up its rays reach.
float aurora_rays(int k, float x, float fold, float t, out float tall) {
	float fk = float(k);
	float patch = smoothstep(0.15, 0.75, k == 1 ? 1.0 - fold : fold);
	float fine = overcast_vnoise(vec2(x / 2.6 + t * 0.35, fk * 13.0 + t * 0.07));
	float coarse = overcast_vnoise(vec2(x / 11.0 - t * 0.12, fk * 5.0 + 1.7));
	float bundle = overcast_vnoise(vec2(x / 48.0 + t * 0.05, fk * 9.0 + 4.4));
	float rays = 0.3 + 0.7 * smoothstep(0.15, 0.95, 0.35 * fine + 0.65 * coarse);
	tall = mix(25.0, 85.0, coarse * bundle);
	return patch * rays * mix(0.35, 1.35, bundle * bundle) * mix(1.0, 0.55, fk / float(AURORA_ARCS - 1));
}

// erf, close enough for a slab's soft edge.
float aurora_erf(float x) {
	return tanh(x * (1.1283792 + 0.1009 * x * x));
}

// atan(y / x) for x > 0 and a ratio under about a half, as the oval is seen: cheaper than atan.
float aurora_angle(float y, float x) {
	float z = y / x;
	float zz = z * z;
	return z * (1.0 - zz * (0.33333 - zz * 0.2));
}

// The dome is a panorama, laid out as the clouds' is (cloud_dome_dir): a column per bearing, and a
// row per elevation from AURORA_DOME_BELOW under the horizon to the zenith at the top, crowded
// toward the horizon. Its light is kept as the square root of AURORA_DOME_SCALE of it.
const float AURORA_DOME_BELOW = 0.01;
const float AURORA_DOME_SCALE = 0.25;

vec3 aurora_dome_dir(vec2 uv) {
	float bearing = (uv.x - 0.5) * TAU;
	float v = 1.0 - uv.y;
	float el = v * v * (PI * 0.5 + AURORA_DOME_BELOW) - AURORA_DOME_BELOW;
	return vec3(cos(el) * cos(bearing), sin(el), cos(el) * sin(bearing));
}

vec2 aurora_dome_uv(vec3 d) {
	float el = overcast_asin(d.y);
	float v = sqrt(clamp((el + AURORA_DOME_BELOW) / (PI * 0.5 + AURORA_DOME_BELOW), 0.0, 1.0));
	return vec2(overcast_atan(d.z, d.x) / TAU + 0.5, 1.0 - v);
}

vec3 aurora_dome_pack(vec3 lit) {
	return sqrt(lit * AURORA_DOME_SCALE);
}

// The aurora's light along eye_dir (unit, world space), through the air but for how much of it the
// sky lets show.
vec3 overcast_aurora_march(vec3 eye_dir) {
	float up = eye_dir.y;
	if (aurora_amount <= 0.0 || up <= -0.005) {
		return vec3(0.0);
	}
	vec3 north = normalize(aurora_north);
	vec3 east = cross(north, vec3(0.0, 1.0, 0.0));
	float dn = dot(eye_dir, north);
	float de = dot(eye_dir, east);
	float m0 = radians(clamp(aurora_lat, 1.0, 89.0));
	float tan_m0 = tan(m0);
	// The field's dip, taken as it is here: across the few degrees the oval is seen over, close.
	float tan_dip = 2.0 * tan_m0;
	float lean = 1.0 / (AURORA_EARTH * tan_dip);
	float t = TIME;
	float strong = aurora_storm;

	// Where along the ray it is, and what of the oval is there: the geomagnetic latitude of the
	// curtain's foot whose field line runs through it, in degrees poleward of the edge; how far
	// east; how high. A field line leans poleward as it comes down (its dip, from the dipole's
	// tan I = 2 tan latitude), so a curtain's top stands a little equatorward of its foot, and its
	// rays meet overhead at the magnetic zenith.
	float t0 = aurora_reach(up, AURORA_FOOT);
	float t1 = aurora_reach(up, AURORA_TOP);
	float dt = (t1 - t0) / float(AURORA_STEPS);

	// The ray misses the oval altogether: on the far side of the edge from it all the way up.
	float u_lo = degrees(atan(dn * t0, AURORA_EARTH + up * t0)) + aurora_lat - aurora_edge;
	float u_hi = degrees(atan(dn * t1, AURORA_EARTH + up * t1)) + aurora_lat - aurora_edge;
	if (max(u_lo, u_hi) < -3.0 || min(u_lo, u_hi) > 14.0) {
		return vec3(0.0);
	}

	vec3 lit = vec3(0.0);
	// Each curtain is a slab AURORA_SHEET thick, its light falling off as a Gaussian across it: on
	// each step, where the ray's distance from it changes about evenly, the length of it the ray
	// runs through has a closed form (by erf). That holds a curtain the ray crosses in one step as
	// well as one it runs up inside, along its field lines, toward the magnetic zenith. What each
	// gathers, and where on average, is kept and lit after the march, so the march itself stays the
	// same few steps for every pixel.
	float was_u[AURORA_ARCS];
	float was_erf[AURORA_ARCS];
	float met[AURORA_ARCS] = {0.0, 0.0, 0.0};
	float met_x[AURORA_ARCS] = {0.0, 0.0, 0.0};
	float met_h[AURORA_ARCS] = {0.0, 0.0, 0.0};
	float met_fold[AURORA_ARCS] = {0.0, 0.0, 0.0};
	float was_h = 0.0;
	float was_x = 0.0;
	float was_fold = 0.0;
	for (int i = 0; i <= AURORA_STEPS; i++) {
		float s = t0 + dt * float(i);
		float level = AURORA_EARTH + up * s;
		float a_n = aurora_angle(dn * s, level);
		float a_e = aurora_angle(de * s, level);
		float h = length(vec3(dn * s, level, de * s)) - AURORA_EARTH;
		float lat = m0 + a_n - 0.5 * a_e * a_e * tan_m0;
		float foot = degrees(lat + (h - 100.0) * lean) - aurora_edge;
		float x = a_e * AURORA_EARTH;

		// The folds of the curtains here, which drift and change slowly.
		float fold = overcast_vnoise(vec2(x / 380.0 + t * 0.011, t * 0.004));
		float kink = 0.5 + 0.5 * sin(x / 110.0 - t * 0.03 + fold * 7.0);

		// The diffuse glow over the oval's edge, red-topped in a storm.
		float band = smoothstep(-0.9, 0.5, foot) * exp(-max(foot, 0.0) / 4.5) * (0.5 + 0.5 * fold);
		if (i > 0 && band > 0.002) {
			vec3 haze = vec3(0.22, 1.0, 0.42) * 0.4 * smoothstep(AURORA_FOOT, 104.0, h) * exp(-max(h - 106.0, 0.0) / 40.0)
				+ vec3(1.0, 0.10, 0.24) * smoothstep(160.0, 260.0, h) * exp(-max(h - 260.0, 0.0) / 110.0)
				* mix(0.05, 0.26, strong);
			lit += haze * band * dt / 200.0;
		}

		for (int k = 0; k < AURORA_ARCS; k++) {
			float u = (foot - aurora_arc(k, fold, kink)) / AURORA_SHEET;
			float e = aurora_erf(u);
			if (i > 0) {
				float du = u - was_u[k];
				// The ray's length inside the slab over this step, in slab widths, km per degree:
				// face on, a crossing comes to one.
				float inside = abs(du) > 1e-3 ? (e - was_erf[k]) / du
					: exp(-u * u) * 1.1283792;
				inside = abs(inside) * 0.5 * dt / (AURORA_SHEET * 111.2);
				if (inside > 1e-4) {
					// Where it gathers its light: the Gaussian's centroid over the step, which moves
					// smoothly as the ray does, so no step's edge shows.
					float de_ = e - was_erf[k];
					float uc = abs(de_) > 1e-5 ? (exp(-was_u[k] * was_u[k]) - exp(-u * u)) / (1.7724539 * de_) : 0.0;
					float f = abs(du) > 1e-3 && abs(de_) > 1e-5 ? clamp((uc - was_u[k]) / du, 0.0, 1.0) : 0.5;
					met[k] += inside;
					met_x[k] += inside * mix(was_x, x, f);
					met_h[k] += inside * mix(was_h, h, f);
					met_fold[k] += inside * mix(was_fold, fold, f);
				}
			}
			was_u[k] = u;
			was_erf[k] = e;
		}
		was_h = h;
		was_x = x;
		was_fold = fold;
	}
	for (int k = 0; k < AURORA_ARCS; k++) {
		if (met[k] > 1e-4) {
			float tall;
			float b = aurora_rays(k, met_x[k] / met[k], met_fold[k] / met[k], t, tall);
			// Seen edge on, it is that much brighter; past a few times, the eye's own glare.
			float edge_on = AURORA_EDGE_ON * (1.0 - exp(-met[k] * 0.32 / AURORA_EDGE_ON));
			lit += aurora_glow(met_h[k] / met[k], tall, strong) * b * edge_on;
		}
	}
	// The air between dims what is low, the blue the most; under the horizon the ground hides it.
	float airmass = 1.0 / (max(up, 0.0) + 0.03);
	vec3 through = exp(-vec3(0.06, 0.09, 0.15) * airmass) * smoothstep(-0.005, 0.01, up);
	return lit * through * aurora_amount;
}

// The aurora's light along eye_dir (unit, world space), added to the sky; `seen` how much of it the
// sky lets show (night, and the storm cloud).
vec3 overcast_aurora(vec3 eye_dir, float seen) {
	if (aurora_amount <= 0.0 || seen <= 0.0 || eye_dir.y <= -0.005) {
		return vec3(0.0);
	}
	if (aurora_dome_on > 0.5) {
		vec2 uv = aurora_dome_uv(eye_dir);
		float rows = float(textureSize(aurora_dome, 0).y);
		uv.y = clamp(uv.y, 0.5 / rows, 1.0 - 0.5 / rows);
		vec3 kept = textureLod(aurora_dome, uv, 0.0).rgb;
		return kept * kept / AURORA_DOME_SCALE * seen;
	}
#ifdef OVERCAST_AHEAD
	return vec3(0.0);
#else
	return overcast_aurora_march(eye_dir) * seen;
#endif
}
#endif
