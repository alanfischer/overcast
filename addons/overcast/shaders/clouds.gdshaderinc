#ifndef OVERCAST_CLOUDS_GDSHADERINC
#define OVERCAST_CLOUDS_GDSHADERINC
// The cloud layer, in the world: a shell overcast_height over the scene's origin. The sky traces the
// view ray to it (sky.gdshaderinc) and anything lit includes this and traces toward the sun
// (cloud_sunlight), so the cloud in front of the sun is the one whose shadow you are standing in.
// Global uniforms, one sky at a time: OvercastClouds sets them, and the plugin declares them.

// Tiling noise (OvercastClouds.noise): perlin fbm in r, worley fbm in g (distance: 0 at a cell's
// centre). One tile spans CLOUD_TILE noise units.
global uniform sampler2D overcast_noise : filter_linear_mipmap, repeat_enable;
global uniform float overcast_height;    // metres over the origin
global uniform float overcast_scale;     // noise units per overcast_height
global uniform vec2 overcast_cloud_drift;      // noise units the wind has carried the pattern
// Where the clouds are seen from, world space: the camera (OvercastClouds sets it each frame), or
// what a shader drawing them ahead of time defines OVERCAST_VIEWER as.
#ifndef OVERCAST_VIEWER
global uniform vec3 overcast_viewer;
#define OVERCAST_VIEWER overcast_viewer
#endif
global uniform float overcast_softness;
global uniform float overcast_cover;     // how much of the sky is cloud, storm included
global uniform float overcast_shadow;    // how much of the sky's share a cloud takes off; 0 for none
global uniform float overcast_veil;      // how much the higher cloud takes off it, evenly
global uniform float overcast_sheet;     // 0 heaped cumulus, 0.5 stratocumulus, 1 a stratus sheet
#ifndef OVERCAST_SUN_DIR  // snow.gdshaderinc reads it too
#define OVERCAST_SUN_DIR
global uniform vec3 overcast_sun_dir;    // unit, toward the sun
#endif
global uniform float overcast_volumetric; // 1 when the sky ray-marches its clouds
// Where the clouds really are (OvercastSky.set_cover_map): a map, red how cloudy, green how high
// the tops, blue how high a top must stand to be seen, alpha its say, of the real ground round
// the scene's origin, north up.
// frame: east's world direction (xz), the real metres the map spans, the sky's world_scale.
// place: the drift when it was laid, and its weight (0 off). _was_place: the one before, fading
// out. Both are in the one texture, the laid on the left and the one before on the right: a
// sampler apiece would put a world shader past Compatibility's sixteen.
global uniform sampler2D overcast_cover_map : filter_linear, repeat_disable;
global uniform vec4 overcast_cover_map_frame;
global uniform vec4 overcast_cover_map_place;
global uniform vec4 overcast_cover_map_was_place;
const float CLOUD_TILE = 12.0;
// Every length below is tuned at a height of 100 m and scales with it, so a higher layer looks
// the same, only bigger.
#define CLOUD_HEIGHT overcast_height
#define CLOUD_M (overcast_height / 100.0)
// The shell curves like a planet this many times its height across, so it meets the horizon at a
// finite distance instead of smearing out to infinity like a flat plane.
const float CLOUD_EARTH = 12.0;
const float CLOUD_BILLOW = 0.5;
// Clouds gather into fields with clear sky between: a slow, broad swing in density that drifts
// against the wind, so clouds grow and thin out rather than only sliding past. Fades out as a
// storm closes the sky over.
const float CLOUD_FIELDS = 0.32;
const float CLOUD_FIELD_SCALE = 0.13;

vec2 cloud_tex2(vec2 p) {
	return texture(overcast_noise, p / CLOUD_TILE).rg;
}

// As cloud_tex2 at the noise's full detail: for a ray march, where neighbouring pixels' samples
// lie apart and the mip level they would pick is noise.
vec2 cloud_tex2_sharp(vec2 p) {
	return textureLod(overcast_noise, p / CLOUD_TILE, 0.0).rg;
}

float cloud_tex(vec2 p) {
	return cloud_tex2(p).r;
}

// 1 for fair-weather cumulus, 0 once a storm has closed the sky into one flat deck.
float cloud_fair() {
	return (1.0 - smoothstep(0.7, 0.95, overcast_cover)) * (1.0 - 0.8 * overcast_sheet);
}

// How far toward stratus a layer spread `sheet` has gone: 0 up to stratocumulus, 1 at a full
// sheet. cloud_stratus is the cloud layer's own.
float cloud_stratus_of(float sheet) {
	return max(sheet * 2.0 - 1.0, 0.0);
}

float cloud_stratus() {
	return cloud_stratus_of(overcast_sheet);
}

// The layer spread out `sheet` (overcast_sheet, or cloud_low_sheet's where a cover map is laid)
// from density `n` at noise point cp: toward stratocumulus, rolls of cells packed side by side
// across the wind with thin gaps between; toward stratus, broad smooth patches that close into
// one even sheet. `sharp` as cloud_tex2_sharp.
float cloud_spread_at(vec2 cp, float n, bool sharp, float sheet) {
	if (sheet <= 0.0) {
		return n;
	}
	vec2 tp = vec2(cp.x * 0.5, cp.y * 0.9) + vec2(4.2, 1.1);
	vec2 ep = cp * 0.12 + vec2(1.3, 5.9);
	vec2 t = sharp ? cloud_tex2_sharp(tp) : cloud_tex2(tp);
	float cells = 0.85 - t.g * 0.75 + (n - 0.5) * 0.3;
	float even = 0.62 + ((sharp ? cloud_tex2_sharp(ep).r : cloud_tex(ep)) - 0.5) * 0.7 + (n - 0.5) * 0.06;
	return mix(mix(n, cells, min(sheet * 2.0, 1.0)), even, cloud_stratus_of(sheet));
}

float cloud_spread(vec2 cp, float n) {
	return cloud_spread_at(cp, n, false, overcast_sheet);
}

// Perlin swelling into round billows: worley cells push the outline out into lobes, so a cloud's
// edge is cauliflower rather than smoke.
float cloud_shape(vec2 p) {
	vec2 t = cloud_tex2(p);
	return t.r + (0.5 - t.g) * CLOUD_BILLOW * mix(0.3, 1.0, cloud_fair());
}

// Metres from `origin` along unit `dir` to the shell `height` over the origin, on the curve the
// cloud shell's planet gives it.
float cloud_distance_to(vec3 origin, vec3 dir, float height) {
	float r = CLOUD_EARTH * CLOUD_HEIGHT;
	float h = max(height - origin.y, 1.0);
	float b = r * dir.y;
	return -b + sqrt(b * b + 2.0 * r * h + h * h);
}

// Metres from `origin` along unit `dir` to the cloud shell.
float cloud_distance(vec3 origin, vec3 dir) {
	return cloud_distance_to(origin, dir, CLOUD_HEIGHT);
}

// cloud_distance_to looking at the horizon.
float cloud_horizon_at(vec3 origin, float height) {
	return cloud_distance_to(origin, vec3(1.0, 0.0, 0.0), height);
}

float cloud_horizon(vec3 origin) {
	return cloud_horizon_at(origin, CLOUD_HEIGHT);
}

// A shader drawing the clouds ahead of time (clouds_dome.gdshader) holds the wind where it drew.
#ifdef OVERCAST_HELD_DRIFT
vec2 cloud_wind() {
	return OVERCAST_HELD_DRIFT;
}
#else
vec2 cloud_wind() {
	return overcast_cloud_drift;
}
#endif

// As cloud_layer, for a shell `height` over the origin, scaled as the layer is by its own.
vec2 cloud_layer_at(vec3 origin, vec3 dir, float dist, float height) {
	return (origin.xz + dir.xz * dist) * (overcast_scale / height);
}

// Noise coordinates of where the ray meets the shell, before the wind moves the pattern.
vec2 cloud_layer(vec3 origin, vec3 dir, float dist) {
	return cloud_layer_at(origin, dir, dist, CLOUD_HEIGHT);
}

// How far the density moves per unit of amount the cover map adds: cloud_edge's slope, so the
// low layer there looks as at the amount the map sees.
const float CLOUD_MAP_FIELD = 0.73;
const float EARTH_KM = 6371.0;

// Where on a cover map a shell `height` over the origin is met w (xz) from the viewer, the map
// `carried` world units off (the wind since it was laid, and the viewer's own way from the
// origin), and how far inside the map that is (0 off it) in .z. The shell curls down to the horizon a few heights out, where the real layer
// runs on for a hundred km or more: a point is looked up where the real cloud seen at its
// elevation and bearing would be. The carrying is added after, in real metres: added to w, it
// ran the map off past the shell's horizon within a minute of wind and swept its edges across
// the sky.
vec3 cloud_map_uv(vec2 w, float height, vec2 carried) {
	float rho = length(w);
	float r = CLOUD_EARTH * CLOUD_HEIGHT;
	float y = sqrt(max((r + height) * (r + height) - rho * rho, 0.0)) - r;
	// The sine and cosine of its elevation; kilometres along the sightline to the real layer seen
	// there (the stable form), and along the ground under it. Taken along the sightline instead,
	// overhead lay the layer's height out in every bearing at once, and the map tore apart there.
	float k = inversesqrt(y * y + max(rho * rho, 1e-6));
	float s = y * k;
	float c = rho * k;
	float h = height / overcast_cover_map_frame.w * 0.001;
	float t = (2.0 * EARTH_KM * h + h * h)
		/ (sqrt(EARTH_KM * EARTH_KM * s * s + 2.0 * EARTH_KM * h + h * h) + EARTH_KM * s);
	float d = EARTH_KM * atan(t * c, EARTH_KM + t * s);
	vec2 real = (rho > 1e-3 ? w / rho * d * 1000.0 : vec2(0.0)) + carried / overcast_cover_map_frame.w;
	vec2 east = overcast_cover_map_frame.xy;
	vec2 north = vec2(east.y, -east.x);
	vec2 uv = 0.5 + vec2(dot(real, east), -dot(real, north)) / overcast_cover_map_frame.z;
	return vec3(uv, 1.0 - smoothstep(0.42, 0.5, max(abs(uv.x - 0.5), abs(uv.y - 0.5))));
}

// The cover maps' tops, real km, at green and blue 1; and the km under blue's height where a top
// starts to read as cloud at all (OvercastSatellite's).
const float COVER_TOP_KM = 16.0;
const float COVER_SEEN_KM = 7.0 / 6.5;
// How far over a layer's base a top can stand and still be that layer's cloud, real km: a deck's
// depth, thick ones included. Over more than that, over the next COVER_DEPTH_FADE_KM, it hides the
// layer, as a thunderhead's top over the cumulus at its foot does.
const float COVER_DEPTH_KM = 5.0;
const float COVER_DEPTH_FADE_KM = 1.5;

// What one cover map, laid at `place` in `half` of the texture (0 left, 1 right), sees of a layer
// `height` up at noise point q, as (cloud seen there times say, say). A top is the cloud of the
// layer it tops: from a little under the layer's base to COVER_DEPTH_KM over it. One higher than
// that hides the layer, so the map has no say over what lies under; a layer over every top is
// clear. Clear says nothing of a layer too low for a top there to be seen: a low deck as warm as
// the ground reads clear, and the layer keeps its own.

vec2 cloud_map_one(float half, vec4 place, vec2 q, float height) {
	if (place.z <= 0.0) {
		return vec2(0.0);
	}
	float to_world = CLOUD_HEIGHT / overcast_scale;
	vec2 wind = cloud_wind();
	// From the viewer: the map is laid by elevation and bearing as seen from where they stand,
	// and they stand as far from its centre as they have walked from the origin.
	vec3 at = cloud_map_uv((q - wind) * to_world - OVERCAST_VIEWER.xz, height,
		(wind - place.xy) * to_world + OVERCAST_VIEWER.xz);
	vec2 uv = clamp(at.xy, 0.0, 1.0);
	vec4 m = textureLod(overcast_cover_map, vec2((uv.x + half) * 0.5, uv.y), 0.0);
	float km = height / overcast_cover_map_frame.w * 0.001;
	float above = m.g * COVER_TOP_KM - km;
	float under = smoothstep(COVER_DEPTH_KM, COVER_DEPTH_KM + COVER_DEPTH_FADE_KM, above);
	float tops = smoothstep(-0.8, -0.3, above) * (1.0 - under);
	float seen = smoothstep(m.b * COVER_TOP_KM - COVER_SEEN_KM, m.b * COVER_TOP_KM, km);
	float say = m.a * at.z * place.z * ((1.0 - m.r) * seen + m.r * (1.0 - under));
	return vec2(m.r * tops, 1.0) * say;
}

// How much of a layer `height` up stands at noise point q (as cp: the cloud layer's, the wind
// in), `amount` of it over the whole sky: the cover maps' where they see it, the laid one and the
// one before as it fades.
float cloud_map_amount(vec2 q, float height, float amount) {
	vec2 seen = cloud_map_one(0.0, overcast_cover_map_place, q, height)
		+ cloud_map_one(1.0, overcast_cover_map_was_place, q, height);
	return mix(amount, seen.x / max(seen.y, 1e-4), min(seen.y, 1.0));
}

// A cover map's closed deck: 1 where the map has made a layer near whole, over what the sky gave
// it as `own`, however heaped that was. A forecast's overcast is spread so too.
float cloud_map_closed(float amount, float own) {
	return smoothstep(0.5, 1.0, amount) * smoothstep(0.0, 0.1, amount - own);
}

// A higher layer's kind (`sheet`, its own) where a cover map has made `amount` of what the sky
// gave as `own`: what the map adds is a sheet, as a cold shield 2 km pixels can see mostly is,
// and a deck it closes is one whole.
float cloud_map_sheet(float amount, float own, float sheet) {
	return max(mix(sheet, 1.0, clamp((amount - own) / max(amount, 1e-3), 0.0, 1.0)),
		cloud_map_closed(amount, own));
}

// Whether a cover map is laid: a layer it sees may be one the sky has none of.
bool cloud_map_laid() {
	return overcast_cover_map_place.z + overcast_cover_map_was_place.z > 0.0;
}

// How much of the cloud layer stands at noise point cp: the cover map's where it has one.
float cloud_low_amount(vec2 cp) {
	return cloud_map_laid() ? cloud_map_amount(cp, CLOUD_HEIGHT, overcast_cover) : overcast_cover;
}

// How far the cloud layer is spread where it stands at `amount`: a deck a cover map closes over
// is a sheet, as a forecast's overcast is (OvercastForecast's low_sheet), however heaped the
// sky's own scattered cloud.
float cloud_low_sheet(float amount) {
	return max(overcast_sheet, cloud_map_closed(amount, overcast_cover));
}

// The broad swing that gathers clouds into fields (CLOUD_FIELDS), at noise point cp.
float cloud_swing(vec2 cp) {
	return (cloud_tex(cp * CLOUD_FIELD_SCALE + vec2(2.1, 8.7) - cloud_wind() * 0.6) - 0.5)
		* CLOUD_FIELDS * cloud_fair();
}

// How far a cover map moves the density where it has the layer at `amount` (cloud_low_amount)
// from the sky's own. Added after the layer is spread, which keeps only a little of what it is
// given: a deck the map closes over is closed however it is spread.
float cloud_map_lift(float amount) {
	if (!cloud_map_laid()) {
		return 0.0;
	}
	// Where the map leaves none at all, none: at amount 0 the swing can still reach the edge.
	return (amount - overcast_cover) * CLOUD_MAP_FIELD - (1.0 - smoothstep(0.0, 0.05, amount));
}

// The swing and the cover map's lift together, at noise point cp.
float cloud_field(vec2 cp) {
	return cloud_swing(cp) + cloud_map_lift(cloud_low_amount(cp));
}

// Cloud density at `cp`, which comes back moved to where the shape was sampled (billows are the
// pattern pushed around by a coarser copy of itself; fine detail eats into the edges).
float cloud_density(inout vec2 cp) {
	vec2 wind = cloud_wind();
	vec2 warp = vec2(cloud_tex(cp * 0.5 + vec2(0.31, 0.17) - wind * 0.4),
		cloud_tex(cp * 0.5 + vec2(5.71, 2.53) + wind * 0.3)) - 0.5;
	cp += warp * 0.35;
	float amount = cloud_low_amount(cp);
	return cloud_spread_at(cp, cloud_shape(cp) + (0.5 - cloud_tex2(cp * 3.1 + vec2(7.3, 2.9)).g)
		* mix(0.08, 0.2, cloud_fair()) + cloud_swing(cp), false, cloud_low_sheet(amount))
		+ cloud_map_lift(amount);
}

// The density a cloud starts at. `amount` drives coverage, not opacity: at 0 the threshold sits
// above anything the noise returns, so no cloud at all.
float cloud_edge(float amount) {
	return mix(0.95, 0.22, amount);
}

// How much of the sky a cloud of density `n` covers, 0 to 1.
float cloud_coverage(float n, float amount) {
	float edge = cloud_edge(amount);
	return smoothstep(edge - overcast_softness * 0.6, edge + overcast_softness * 1.2, n);
}

// The volumetric clouds' weather map: how much cloud stands over noise point cp, with the swing,
// the cover map's lift and the spread (cloud_swing, cloud_map_lift, cloud_low_sheet) taken once
// for the ray. Smooth and broad, as the 3D noise carves the clouds themselves out of it. 0 to 1,
// and past 1 to 3 where a cover map closes the layer (`closed`, cloud_map_closed): so much that
// the noise carves no hole in it.
float cloud_weather(vec2 cp, float swing, float lift, float sheet, float closed) {
	float n = cloud_spread_at(cp, cloud_tex2_sharp(cp * 0.45).r + swing, true, sheet) + lift;
	float edge = mix(0.75, 0.25, overcast_cover);
	return smoothstep(edge - 0.15, edge + 0.25, n) * (1.0 + 2.0 * closed);
}

// Volumetric clouds (OvercastClouds.set_volumetric): a slab CLOUD_THICK deep over the
// shell, carved from 3D noise — perlin-worley in r, finer worley in g (OvercastClouds.volume).
global uniform sampler3D overcast_volume : filter_linear, repeat_enable;
#define CLOUD_THICK (60.0 * CLOUD_M)
// metres one tile of overcast_volume spans
#define VOLUME_TILE (360.0 * CLOUD_M)
#define DETAIL_TILE (70.0 * CLOUD_M)
const int LIGHT_STEPS = 5;
// per metre at full density
#define EXTINCTION (0.8 / CLOUD_M)

// How far up the slab p is, 0 at its base and 1 at its top, seen from `viewer`: on the curve
// cloud_distance_to puts the shells on, a planet under the viewer. Measured flat, a distant cloud
// would sink out of the slab.
float cloud_height_frac(vec3 p, vec3 viewer) {
	float r = CLOUD_EARTH * CLOUD_HEIGHT;
	return (length(p - viewer + vec3(0.0, r, 0.0)) - r + viewer.y - CLOUD_HEIGHT) / CLOUD_THICK;
}

// cloud_wind in metres, for the volume.
vec3 cloud_volume_wind() {
	vec2 w = cloud_wind() * (CLOUD_HEIGHT / overcast_scale);
	return vec3(w.x, 0.0, w.y);
}

// The cloud's bulk at world point p, 0 to 1, before detail erodes its edges: what the light on its
// way in is dimmed by. `weather` is cloud_weather where p's column meets the shell; `wind` and
// `fair` are cloud_volume_wind() and cloud_fair(), taken once by the caller.
float cloud_volume_bulk(vec3 p, vec3 viewer, vec3 wind, float fair, float weather) {
	float hf = cloud_height_frac(p, viewer);
	// Flat bases, domed tops that rise with the weather: big clouds tower, thin ones stay low.
	// A storm flattens them into one deck.
	float top = mix(mix(0.3, 1.0, weather), 0.8, 1.0 - fair);
	float rise = clamp(hf / top, 0.0, 1.0);
	float cov = weather * smoothstep(0.0, 0.08, hf) * (1.0 - rise * rise * mix(1.0, 0.3, 1.0 - fair));
	if (cov <= 0.0) {
		return 0.0;
	}
	float s = texture(overcast_volume, (p + wind) / VOLUME_TILE).r;
	return clamp((s - (1.0 - cov)) / max(cov, 1e-3), 0.0, 1.0);
}

// Cloud density at world point p as the eye meets it, 0 to 1: cloud_volume_bulk with its edges
// eroded, and what is left twice as dense.
float cloud_volume_density(vec3 p, vec3 viewer, vec3 wind, float fair, float weather) {
	float d = cloud_volume_bulk(p, viewer, wind, fair, weather);
	if (d <= 0.0) {
		return 0.0;
	}
	float e = texture(overcast_volume, (p + wind * 1.3) / DETAIL_TILE).g;
	// Wispy at the base, billowed higher up.
	e = mix(1.0 - e, e, clamp(cloud_height_frac(p, viewer) * 4.0, 0.0, 1.0));
	return clamp(2.0 * (d - e * 0.5) / (1.0 - e * 0.5), 0.0, 1.0);
}

// The multiplier on the sky's share of the light at world point p: 1 in sun, less under cloud.
float cloud_sunlight(vec3 p) {
	float veiled = 1.0 - overcast_veil;
	if (overcast_shadow <= 0.0) {
		return veiled;
	}
	if (overcast_volumetric > 0.5) {
		// One sample a third of the way up the slab, through the sun's slant of it.
		float dq = cloud_distance_to(p, overcast_sun_dir, CLOUD_HEIGHT + CLOUD_THICK * 0.35);
		vec2 qp = cloud_layer(p, overcast_sun_dir, dq) + cloud_wind();
		float amount = cloud_low_amount(qp);
		float d = cloud_volume_bulk(p + overcast_sun_dir * dq, p, cloud_volume_wind(), cloud_fair(),
			cloud_weather(qp, cloud_swing(qp), cloud_map_lift(amount), cloud_low_sheet(amount),
				cloud_map_closed(amount, overcast_cover)));
		float depth = d * CLOUD_THICK * 0.5 / max(overcast_sun_dir.y, 0.2) * EXTINCTION;
		return veiled * (1.0 - overcast_shadow * (1.0 - exp(-depth)));
	}
	vec2 cp = cloud_layer(p, overcast_sun_dir, cloud_distance(p, overcast_sun_dir)) + cloud_wind();
	return veiled * (1.0 - overcast_shadow * cloud_coverage(cloud_density(cp), overcast_cover));
}
#endif
