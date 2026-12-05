#ifndef OVERCAST_TOWERS_GDSHADERINC
#define OVERCAST_TOWERS_GDSHADERINC
// Thunderheads far off (cloud_towering): towering cumulus that grow into cumulonimbus, each a storm
// cell tens of kilometres away on the curved Earth, ray-marched through the volume noise. A core of
// heaped turrets on a flat base, an anvil spread downwind along the tropopause with the overshooting
// top over it, and rain hanging under the base. Each point is lit by the sun through the air at its
// own place and height, so tops stay pink after the bases have gone grey, and the air between hazes
// them. Lengths are real kilometres. Needs sky.gdshaderinc's uniforms and atmosphere.gdshaderinc.

// The low cloud's base, real metres (OvercastSky.cloud_height): the storms' bases.
uniform float towering_base = 1500.0;
// The wind, m/s, world xz: the storms ride it and their anvils stream down it.
uniform vec2 towering_wind = vec2(-10.0, -3.5);
// Real km per world unit (OvercastSky.world_scale): how far the viewer has come from the scene's
// origin, toward the storms or away.
uniform float towering_km = 0.015;
// The storms marched into an atlas, a cell per slot (OvercastTowers), and where they stood from
// the viewer when it was drawn: how far the wind had carried them less how far the viewer had
// come, km (tower_carried). Colour is stored over TOWER_ATLAS_SCALE.
uniform sampler2D tower_atlas : filter_linear, repeat_disable, hint_default_transparent;
uniform vec2 towering_carried = vec2(0.0);
const int TOWER_COLUMNS = 2;
const int TOWER_ROWS = 4;
const float TOWER_ATLAS_SCALE = 0.8;

const int TOWER_SLOTS = 7;
// They drift with the wind and wrap round in a tile this wide, past TOWER_FAR where none is seen.
const float TOWER_TILE = 300.0;
// Nearer, a storm would be overhead: that is the storm deck's.
const float TOWER_NEAR = 24.0;
const float TOWER_FAR = 145.0;
const float TOWER_TROPOPAUSE = 12.0;
// tower_kept's: km from the viewer, and the cosine of the bearing off the storm's centre.
const float TOWER_KEEP = 24.0;
const float TOWER_KEEP_SIDE = 0.35;
// Extinction per km at full density: a cumulonimbus' water core, its anvil's ice, its rain.
const float TOWER_SIGMA = 10.0;
const float TOWER_SIGMA_ANVIL = 4.0;
const float TOWER_SIGMA_RAIN = 0.55;
// km of volume noise per tile, for the anvil's ice; a tower's billows scale with the tower.
const float TOWER_NOISE = 6.5;
const float TOWER_DETAIL = 1.4;
const float TOWER_BILLOW = 2.4;   // radii per tile: four lobes across it
const float TOWER_BILLOW_DETAIL = 0.6;
// How far, in radii, the lobes stand out of a tower's shape, and how deep its surface is, km.
const float TOWER_LOBES = 0.5;
const float TOWER_SKIN = 0.1;
// The anvil's root's lobes against the tower's.
const float TOWER_HEAP = 0.8;
// The sun's share against the sky's, so a sunlit face lands just under white.
const float TOWER_SUN = 0.75;
const int TOWER_STEPS = 128;
const int TOWER_LIGHT_STEPS = 6;

struct Tower {
	vec2 at;       // km from the viewer, world xz
	vec2 down;     // unit, world xz: downwind
	vec2 across;   // unit, world xz: down rotated a quarter turn
	float half_w;  // the storm's box (tower_box): half as wide, km
	float back;    // how far it runs upwind of the storm, km
	vec2 flank;    // unit, in the storm's frame: where the line of newer towers runs
	float base;    // km up
	float top;     // the main tower's top: the anvil's roof once it has one
	float radius;  // the main tower's
	float anvil;   // 0 a growing tower to 1 a full cumulonimbus
	float reach;   // how far downwind the anvil runs, km
	float lean;    // km the tower leans downwind per km up
	float flankers;
	float rain;
	float seed;
	float seen;    // faded out near and far
};

// How far the storms stand moved from where they started, km, world xz, for a viewer at `cam`
// (world units): carried by the wind (cloud_wind, noise units), less however far the viewer has
// come. OvercastTowers._carried works out the same.
vec2 tower_carried(vec2 wind, vec3 cam) {
	return -wind * (towering_base * 0.001) / overcast_scale - cam.xz * towering_km;
}

// The storm in slot i, carried `carried` km (tower_carried).
Tower tower_slot(int i, vec2 carried) {
	Tower s;
	float fi = float(i);
	float h1 = overcast_hash12(vec2(fi, 3.1));
	float h2 = overcast_hash12(vec2(fi, 8.7));
	float h3 = overcast_hash12(vec2(fi, 1.9));
	float h4 = overcast_hash12(vec2(fi, 6.3));
	float h5 = overcast_hash12(vec2(fi, 4.4));
	s.seed = fi * 17.3;
	// Spread round the compass, one per slot, so a few are not all to one side.
	float bearing = (mod(fi * 3.0, float(TOWER_SLOTS)) + h1 * 0.8) / float(TOWER_SLOTS) * TAU;
	vec2 home = vec2(cos(bearing), sin(bearing)) * mix(38.0, 125.0, h2);
	s.at = mod(home + carried + TOWER_TILE * 0.5, TOWER_TILE) - TOWER_TILE * 0.5;
	float d = length(s.at);
	s.seen = smoothstep(TOWER_NEAR, TOWER_NEAR + 12.0, d) * (1.0 - smoothstep(TOWER_FAR - 25.0, TOWER_FAR, d));
	// More of them as it rises, and each further along: towering cumulus, then cumulonimbus.
	float grow = clamp(cloud_towering * mix(0.7, 1.3, h3) + (h4 - 0.5) * 0.25, 0.0, 1.0);
	float active = smoothstep(0.0, 0.08, cloud_towering * 1.6 - (fi + 0.5) / float(TOWER_SLOTS) * 0.9);
	s.seen *= active * (1.0 - storm);
	s.base = clamp(towering_base * 0.001, 0.5, 3.5);
	float tropopause = TOWER_TROPOPAUSE + (h1 - 0.5) * 2.0;
	// The anvil spreads only once the top has reached the tropopause.
	s.top = s.base + (tropopause - s.base) * mix(0.25, 1.0, smoothstep(0.0, 0.62, grow));
	s.anvil = smoothstep(0.6, 0.9, grow);
	s.radius = mix(1.4, 5.5, smoothstep(0.0, 1.0, grow)) * mix(0.85, 1.15, h2);
	s.reach = s.anvil * mix(25.0, 55.0, h4) + s.radius;
	float wind = length(towering_wind);
	s.down = wind > 1e-3 ? towering_wind / wind : vec2(1.0, 0.0);
	s.across = vec2(-s.down.y, s.down.x);
	// The flanking line reaches about four radii out, the anvil a third of its reach to each side.
	s.back = s.radius * 4.5;
	s.half_w = max(s.back, s.radius * 1.3 + s.anvil * s.reach * 0.33);
	// New towers build on the side the warm air comes in from: back from the wind, off to a side.
	float fa = PI * mix(0.55, 0.85, h5) * (h3 > 0.5 ? 1.0 : -1.0);
	s.flank = vec2(cos(fa), sin(fa));
	s.flankers = floor(mix(1.0, 3.99, h4)) * smoothstep(0.15, 0.4, grow);
	s.lean = 0.05 + 0.08 * h3;
	s.rain = smoothstep(0.35, 0.8, grow);
	return s;
}

float overcast_smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

// The lobes heaped on the anvil's root (tower_density) stand out of it by at most this, km.
float tower_heap_relief(Tower s) {
	return s.radius * TOWER_LOBES * TOWER_HEAP * 0.3 * 1.25;
}

// A convective tower: flat base, a body widening a little with height, a dome on top, at `at` in
// the storm's frame, `r` across at its foot. km signed.
float tower_column(vec3 q, vec2 at, float base, float top, float r, float lean) {
	vec2 off = q.xz - at - vec2(lean * max(q.y - base, 0.0), 0.0);
	float rad = r * (0.85 + 0.25 * clamp((q.y - base) / (top - base), 0.0, 1.0));
	float len = length(off);
	float above = q.y - (top - rad);
	float body = above > 0.0 ? length(vec2(len, above)) - rad : len - rad;
	return max(body, base - q.y);
}

// Thermal bubbles heaped on a tower's sides and top, each smoothed into it: n of them.
float tower_turrets(vec3 q, float sdf, vec2 at, float base, float top, float r, float lean, float seed, int n) {
	for (int j = 0; j < n; j++) {
		float fj = float(j) + seed;
		float a = overcast_hash12(vec2(fj, 1.3)) * TAU;
		float up = mix(0.4, 1.0, overcast_hash12(vec2(fj, 5.7)));
		float h = base + (top - base - r * 0.6) * up;
		float out_by = r * mix(0.45, 0.75, overcast_hash12(vec2(fj, 2.9))) * (1.0 - 0.5 * up * up);
		float br = r * mix(0.35, 0.55, overcast_hash12(vec2(fj, 9.1)));
		vec3 c = vec3(at.x + cos(a) * out_by + lean * (h - base), h, at.y + sin(a) * out_by);
		sdf = overcast_smin(sdf, length(q - c) - br, r * 0.22);
	}
	return sdf;
}

// The storm's towers, km signed: the main one and the line of younger ones building beside it.
float tower_core(vec3 q, Tower s) {
	float sdf = tower_column(q, vec2(0.0), s.base, s.top, s.radius, s.lean);
	sdf = tower_turrets(q, sdf, vec2(0.0), s.base, s.top, s.radius, s.lean, s.seed, 5);
	for (int k = 0; k < 3; k++) {
		float fk = float(k);
		if (fk >= s.flankers) {
			break;
		}
		float r = s.radius * 0.62 * pow(0.78, fk) * mix(0.85, 1.15, overcast_hash12(vec2(s.seed, fk + 3.0)));
		vec2 at = s.flank * s.radius * (1.25 + 1.05 * fk);
		float top = max(s.base + (s.top - s.base) * 0.62 * pow(0.68, fk) * mix(0.85, 1.15, overcast_hash12(vec2(s.seed, fk + 7.0))),
			s.base + r * 1.2);
		float f = tower_column(q, at, s.base, top, r, s.lean);
		f = tower_turrets(q, f, at, s.base, top, r, s.lean, s.seed + fk * 7.0 + 30.0, 2);
		sdf = overcast_smin(sdf, f, r * 0.4);
	}
	return sdf;
}

// The anvil, km signed: flat along the tropopause and spreading downwind, the overshooting top
// domed over the updraft, pouches of mammatus hanging under it near the storm. `along` comes back
// as how far downwind q is, 0 at the storm to 1 at the anvil's end.
float tower_anvil(vec3 q, Tower s, out float along) {
	along = clamp(q.x / s.reach, 0.0, 1.0);
	if (s.anvil <= 0.0) {
		return 1e3;
	}
	vec2 off = vec2(q.x - s.lean * (s.top - s.base), q.z);
	float r2 = dot(off, off) / (s.radius * s.radius);
	float roof = s.top + 1.4 * s.anvil * exp(-r2 * 1.5);
	float thick = (q.x > 0.0 ? mix(2.4, 0.5, sqrt(along)) : 2.0 * (1.0 + q.x / (s.radius * 2.0))) * s.anvil;
	float floor_y = s.top - thick;
	float dx = max(q.x - s.reach, -(q.x + s.radius * 2.0));
	float taper = sqrt(max(1.0 - pow(along, 6.0), 0.0));
	float spread = q.x > 0.0
		? (s.radius * 1.2 + s.reach * 0.3 * along) * taper
		: s.radius * 1.2 * sqrt(max(1.0 - pow(q.x / (s.radius * 2.0), 2.0), 0.0));
	// Well clear of it, what the noise below could add, or tower_density's lobes take off, does
	// not matter: no lookups.
	float bound = max(max(abs(q.z) - spread * 1.6, dx), max(q.y - roof, floor_y - 0.45 - q.y));
	if (bound > 0.5 + tower_heap_relief(s)) {
		return bound;
	}
	// Mammatus: the noise's worley cells are about 2 km across at this scale.
	if (q.y < floor_y + 0.5) {
		float pouch = 1.0 - smoothstep(0.0, 0.45, textureLod(overcast_noise, q.xz / 48.0 + s.seed, 0.0).g);
		floor_y -= 0.45 * s.anvil * pouch * smoothstep(0.0, 0.1, along) * (1.0 - smoothstep(0.25, 0.6, along));
	}
	// Its outline wanders, the wind aloft never quite even, and frays into streamers along it.
	float wander = textureLod(overcast_noise, q.xz / 120.0 + s.seed * 0.37, 0.0).r;
	float streamers = textureLod(overcast_noise, vec2(q.x / 250.0, q.z / 25.0) + s.seed * 0.13, 0.0).r;
	float half_w = q.x > 0.0
		? (s.radius * 1.2 + s.reach * 0.3 * along * mix(0.7, 1.3, wander)) * taper
		: spread;
	float dz = abs(q.z) - half_w * mix(0.8, 1.2, streamers);
	float dy = max(q.y - roof, floor_y - q.y);
	return max(max(dz, dx), dy);
}

// Where the rain falls from the base, at q: its shaft's axis carried downwind as it falls.
vec2 tower_rain_axis(vec3 q, Tower s) {
	return vec2(s.radius * 0.3 + max(s.base - q.y, 0.0) * 0.25, 0.0);
}

// km from q to the nearest of anything the storm holds, at least; 0 or less where it may be.
float tower_clear(vec3 q, Tower s) {
	float along;
	float clear = min(tower_core(q, s) - s.radius * TOWER_LOBES * 0.6,
		tower_anvil(q, s, along) - max(s.radius * TOWER_LOBES * 0.6 * (1.0 - smoothstep(0.05, 0.35, along)), 0.1));
	if (s.rain > 0.0) {
		clear = min(clear, max(length(q.xz - tower_rain_axis(q, s)) - s.radius, q.y - s.base - 0.3));
	}
	return clear;
}

// Extinction per km at q, cloud in x and rain in y. `detail` 0 skips the fine erosion, for the
// light's way in. `anvil` comes back as how much of the cloud there is the anvil's ice, 0 to 1.
vec2 tower_density(vec3 q, Tower s, float detail, out float anvil) {
	vec3 nq = q + vec3(s.seed * 3.1, 0.0, s.seed * 1.7);
	float core = 0.0;
	float shape = tower_core(q, s);
	float lobes = s.radius * TOWER_LOBES;
	float along;
	float slab = tower_anvil(q, s, along);
	// By the storm the anvil is still heaped cloud, lobed and sharp-edged like the tower; it
	// smooths out into ice downwind.
	float heaped = 1.0 - smoothstep(0.05, 0.35, along);
	float heap = s.radius * TOWER_LOBES * TOWER_HEAP * heaped;
	bool heaping = heap > 0.01 && slab < heap;
	vec4 cells = shape < lobes || heaping ? texture(overcast_volume, nq / (s.radius * TOWER_BILLOW)) : vec4(0.0);
	if (shape < lobes) {
		// Cauliflower: each worley cell a bubble of rising air, domed (the distance squared)
		// with a crease where it meets the next; big ones, smaller ones on them, and the finest
		// only for the eye. The light sees the big ones alone, so the shading stays smooth.
		shape += (cells.b * cells.b - 0.3) * lobes;
		if (detail > 0.0) {
			shape += (cells.a * cells.a - 0.3) * lobes * 0.22 * detail;
			float fine = texture(overcast_volume, nq / (s.radius * TOWER_BILLOW_DETAIL)).g;
			shape += (fine - 0.4) * lobes * 0.07 * detail;
		}
		// The base stays flat: the height the rising air cools to its dew point.
		shape = max(shape, s.base - q.y);
		core = clamp(-shape / TOWER_SKIN, 0.0, 1.0);
	}
	float ice = 0.0;
	if (heaping) {
		slab += (cells.b * cells.b - 0.3) * heap + (cells.a * cells.a - 0.3) * heap * 0.25 * detail;
	}
	// Thin toward its edges, so they are seen through.
	float acov = mix(smoothstep(0.1, -1.2, slab), clamp(-slab / TOWER_SKIN, 0.0, 1.0), heaped);
	if (acov > 0.0) {
		// Ice in fibres drawn out down the wind, thinning toward the anvil's end.
		float n = texture(overcast_volume, nq * vec3(0.08, 0.5, 0.4) / TOWER_NOISE).r;
		float fray = smoothstep(0.25, 1.0, along);
		ice = acov * mix(mix(0.45, 1.0, n), 1.0, heaped) * mix(1.0, 0.3, fray);
		if (detail > 0.0 && ice > 0.0) {
			float e = texture(overcast_volume, nq * vec3(0.15, 1.0, 0.5) / TOWER_DETAIL).g;
			ice *= mix(1.0, e, 0.5 * detail * (1.0 - heaped));
		}
	}
	float sigma_ice = mix(TOWER_SIGMA_ANVIL, TOWER_SIGMA, heaped);
	float cloud = max(core * TOWER_SIGMA, ice * sigma_ice);
	anvil = core * TOWER_SIGMA >= ice * sigma_ice ? 0.0 : 1.0;
	float rain = 0.0;
	if (s.rain > 0.0 && q.y < s.base + 0.3) {
		float r = length(q.xz - tower_rain_axis(q, s));
		float shaft = smoothstep(s.radius, s.radius * 0.3, r) * smoothstep(s.base + 0.3, s.base - 0.2, q.y);
		if (shaft > 0.0) {
			// Streaks hung from the base, slanting with the wind.
			vec3 sq = vec3(q.x - max(s.base - q.y, 0.0) * 0.25, q.y * 0.06, q.z) + s.seed;
			float streaks = texture(overcast_volume, sq / 2.5).r;
			rain = TOWER_SIGMA_RAIN * s.rain * shaft * smoothstep(0.3, 0.6, streaks);
		}
	}
	return vec2(cloud, rain);
}

// How much of the storm at `p` (km, world xz from the viewer) is drawn: none within TOWER_KEEP of
// the viewer or swung round beside them, as an anvil streaming overhead would be. Overhead
// cloud is the storm deck's and the layers'; and so each storm stays inside its window.
float tower_kept(vec2 p, Tower s) {
	float d = length(p);
	float side = dot(p, s.at) / max(d * length(s.at), 1e-3);
	return smoothstep(TOWER_KEEP - 6.0, TOWER_KEEP, d) * smoothstep(TOWER_KEEP_SIDE, TOWER_KEEP_SIDE + 0.25, side);
}

// The patch of sky the storm can fill, as (bearing of its centre, half its width in bearing,
// lowest and highest elevation), radians: its box, less what tower_kept leaves out.
vec4 tower_window(Tower s) {
	float centre = atan(s.at.x, -s.at.y);
	float spread = 0.0;
	float nearest = length(s.at);
	for (int k = 0; k < 4; k++) {
		vec2 corner = s.at + s.down * (k < 2 ? -s.back : s.reach + 1.0)
			+ s.across * (k % 2 == 0 ? -s.half_w : s.half_w);
		spread = max(spread, abs(mod(atan(corner.x, -corner.y) - centre + PI, TAU) - PI));
		nearest = min(nearest, length(corner));
	}
	float kept = acos(TOWER_KEEP_SIDE);
	spread = min(spread, kept) + 0.02;
	float top = s.top + 1.5 * s.anvil + 1.0;
	return vec4(centre, spread, -0.035, min(atan(top, max(nearest, TOWER_KEEP - 6.0)) + 0.02, 0.7));
}

// The view direction at `uv` (0 to 1 each way, v down from the top) across window `w`.
vec3 tower_window_dir(vec4 w, vec2 uv) {
	float az = w.x + (uv.x * 2.0 - 1.0) * w.y;
	float el = mix(w.w, w.z, uv.y);
	return vec3(sin(az) * cos(el), sin(el), -cos(az) * cos(el));
}

// The ray's planet-centred point, metres, t km along `dir` from the viewer.
vec3 tower_planet(vec3 dir, float t) {
	return vec3(0.0, ATMO_GROUND + ATMO_VIEWER, 0.0) + dir * (t * 1000.0);
}

// How high a point is over the curved ground, km, from its planet-centred metres.
float tower_altitude(vec3 p) {
	return (length(p) - ATMO_GROUND) * 0.001;
}

// The sun's light reaching `alt` km over the ground at `at` km from the viewer, as the cloud layers'
// atmosphere_*_light give it: reddened, and gone in the earth's shadow.
vec3 tower_air_light(vec2 at, float alt, vec3 noon) {
	vec3 up = normalize(vec3(at.x * 1000.0, ATMO_GROUND + ATMO_VIEWER, at.y * 1000.0));
	vec3 l = atmo_sunlight(up * (ATMO_GROUND + alt * 1000.0), atmosphere_sun, atmosphere_haze) / noon;
	float luma = dot(l, ATMO_LUMA);
	return mix(l, vec3(luma), 0.2) / sqrt(max(luma, 1e-6));
}

// The air's optical depth from the viewer out of the top of it along `dir`, by colour.
vec3 tower_air_depth_out(vec3 dir) {
	return atmo_depth(ATMO_VIEWER, dir.y, atmosphere_haze);
}

// The air's optical depth from the viewer t km along `dir`, by colour.
vec3 tower_air_depth(vec3 dir, float t) {
	vec3 o = tower_planet(dir, 0.0);
	vec3 p = tower_planet(dir, t);
	// All the air out along the ray from the viewer, less what lies beyond p.
	vec3 beyond = atmo_depth(max(length(p) - ATMO_GROUND, 0.0), dot(normalize(p), dir), atmosphere_haze);
	return max(tower_air_depth_out(dir) - beyond, vec3(0.0));
}

// Where along `dir` the ray is inside the storm's box, km, as (near, far); near > far for a miss.
vec2 tower_box(vec3 dir, Tower s, float top) {
	vec2 o = -s.at;
	vec3 ro = vec3(dot(o, s.down), 0.0, dot(o, s.across));
	vec3 rd = vec3(dot(dir.xz, s.down), dir.y, dot(dir.xz, s.across));
	// The ground falls away under the storm: d^2/2R lower at its near and far sides.
	float d = length(s.at);
	float near_d = max(d - s.reach - s.back, 0.0);
	float far_d = d + s.reach + s.back;
	float drop_lo = near_d * near_d / (2.0 * ATMO_GROUND * 0.001);
	float drop_hi = far_d * far_d / (2.0 * ATMO_GROUND * 0.001);
	vec3 lo = vec3(-s.back, -drop_hi - ATMO_VIEWER * 0.001, -s.half_w);
	vec3 hi = vec3(s.reach + 1.0, top + 1.5 - drop_lo, s.half_w);
	vec3 inv = 1.0 / max(abs(rd), vec3(1e-6)) * sign(rd + vec3(1e-9));
	vec3 t0 = (lo - ro) * inv;
	vec3 t1 = (hi - ro) * inv;
	vec3 tmin = min(t0, t1);
	vec3 tmax = max(t0, t1);
	return vec2(max(max(tmin.x, tmin.y), max(tmin.z, 0.0)), min(min(tmax.x, tmax.y), tmax.z));
}

// One storm along `dir` between t0 and t1 km: the light it sends us (premultiplied), and in alpha
// how much it hides; `depth` comes back as how far off that light mostly is.
vec4 tower_march(vec3 dir, vec2 span, Tower s, vec3 sun, vec3 cloud_col, vec3 sun_col, vec3 skylit,
		float px, float jitter, out float depth) {
	vec3 sun_q = vec3(dot(sun.xz, s.down), sun.y, dot(sun.xz, s.across));
	float c = dot(dir, sun);
	vec3 noon = atmo_sunlight(vec3(0.0, ATMO_GROUND + ATMO_VIEWER, 0.0), vec3(0.0, 1.0, 0.0), atmosphere_haze);
	// The sun's light at the base, halfway and the top, here: interpolated by height.
	vec3 light_base = overcast_cloud_lit(cloud_col, sun_col, tower_air_light(s.at, s.base, noon));
	vec3 light_mid = overcast_cloud_lit(cloud_col, sun_col, tower_air_light(s.at, (s.base + s.top) * 0.5, noon));
	vec3 light_top = overcast_cloud_lit(cloud_col, sun_col, tower_air_light(s.at, s.top + 1.0, noon));
	// The ground under the storm, lit or in the storm's own shadow, lights its base a little.
	vec3 bounce = light_base * 0.08 * max(sun.y, 0.0);
	vec3 scattered = vec3(0.0);
	float trans = 1.0;
	float depth_sum = 0.0;
	float weight = 0.0;
	float t = span.x;
	float detail = 1.0 - smoothstep(0.08, 0.25, px * t);
	bool first = true;
	for (int i = 0; i < TOWER_STEPS; i++) {
		if (t > span.y || trans < 0.01) {
			break;
		}
		vec3 p = tower_planet(dir, t);
		float alt = tower_altitude(p);
		// Past the curve of the ground: the storm's feet are below the horizon.
		if (alt < 0.0) {
			break;
		}
		vec3 flat_p = dir * t;
		vec2 rel = flat_p.xz - s.at;
		vec3 q = vec3(dot(rel, s.down), alt, dot(rel, s.across));
		// Far outside: skip toward the shape, as far as it is sure to be clear.
		float fine = clamp(px * t * 0.75, 0.025, 0.2);
		float clear = tower_clear(q, s);
		if (clear > 0.0) {
			t += max(clear * 0.7, fine);
			continue;
		}
		if (first) {
			// The step pattern dithered to grain, once the shape is reached.
			t += fine * jitter;
			first = false;
			continue;
		}
		float anvil;
		vec2 sigma = tower_density(q, s, detail, anvil) * tower_kept(flat_p.xz, s);
		float total = sigma.x + sigma.y;
		if (total > 1e-4) {
			// The sun's way in: steps growing outward through the bulk.
			float od = 0.0;
			// Out to about seven km, across a whole tower.
			float ls = 0.06;
			float lt = 0.0;
			for (int j = 0; j < TOWER_LIGHT_STEPS; j++) {
				float l_anvil;
				vec2 ld = tower_density(q + sun_q * (lt + ls * 0.5), s, 0.0, l_anvil);
				od += (ld.x + ld.y) * ls;
				lt += ls;
				ls *= 2.3;
			}
			float yn = clamp((q.y - s.base) / (s.top - s.base), 0.0, 1.0);
			vec3 lit = yn < 0.5 ? mix(light_base, light_mid, yn * 2.0) : mix(light_mid, light_top, yn * 2.0 - 1.0);
			lit = mix(lit, light_top, anvil);
			// Light scattered once keeps the sun's direction, sharply forward off droplets: the
			// silver lining. Each further scattering reaches deeper and forgets the direction more.
			// Rain's big drops throw their light on in a narrower cone, less of it to the side.
			float cloud_share = sigma.x / total;
			float ms = 0.0;
			float a = 1.0;
			float b = 1.0;
			float g = mix(0.55, 1.0, cloud_share);
			for (int k = 0; k < 4; k++) {
				float phase = mix(hg_phase(c, 0.8 * g), hg_phase(c, -0.2 * g), 0.3);
				ms += b * phase * exp(-od * a);
				a *= 0.25;
				b *= 0.6;
				g *= 0.5;
			}
			float powder = mix(1.0 - exp(-sigma.x * 0.25), 1.0, 0.5 + 0.5 * c);
			// The sky's light comes down through the cloud over q, scattered on as it goes; from
			// the side a little reaches anywhere. The ground lights the bases.
			float up_anvil;
			float od_up = dot(tower_density(q + vec3(0.0, 0.8, 0.0), s, 0.0, up_anvil), vec2(1.8));
			vec3 sky = skylit * mix(0.25, 0.55, exp(-od_up * 0.3)) + bounce * (1.0 - yn);
			vec3 radiance = lit * ms * TOWER_SUN * mix(0.6, 1.0, powder) * mix(0.6, 1.0, cloud_share) * light_strength + sky;
			float absorbed = 1.0 - exp(-total * fine);
			scattered += trans * radiance * absorbed;
			depth_sum += trans * absorbed * t;
			weight += trans * absorbed;
			trans *= 1.0 - absorbed;
		}
		t += fine;
	}
	depth = weight > 0.0 ? depth_sum / weight : span.x;
	return vec4(scattered, 1.0 - trans);
}
// One storm along `dir`, over the sky behind it: its light and the air's between, premultiplied,
// and in alpha how much of the sky it hides. `air` is the clear sky along `dir`, what the air in
// front adds at most; `px` radians a pixel spans.
vec4 tower_render(vec3 dir, Tower s, OvercastLight L, vec3 air, float px, float jitter) {
	vec2 span = tower_box(dir, s, s.top + 1.5 * s.anvil);
	if (span.x >= span.y) {
		return vec4(0.0);
	}
	float depth;
	vec4 m = tower_march(dir, span, s, L.sun, L.cloud_col, L.sun_col, overcast_skylit(L.ambient), px,
		jitter, depth) * s.seen;
	if (m.a <= 0.0) {
		return vec4(0.0);
	}
	vec3 through = exp(-tower_air_depth(dir, depth));
	// By night the eye sees too little colour to make out the air reddening them.
	through = mix(through, vec3(dot(through, ATMO_LUMA)), night_amount);
	vec3 added = min(air * (1.0 - through) / max(1.0 - exp(-tower_air_depth_out(dir)), vec3(1e-3)), air);
	return vec4(added * m.a + m.rgb * through, m.a);
}
#endif
