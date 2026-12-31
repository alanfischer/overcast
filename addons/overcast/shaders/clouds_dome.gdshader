// The volumetric clouds all round, marched ahead of time into a panorama for the sky to look up
// (OvercastCloudDome; cloud_dome_dir in sky.gdshaderinc lays it out), from the camera at
// drawn_cam with the wind held at drawn_drift. Drawn a strip at a time: the rect drawn covers
// rows `strip` (0 to 1, top down) of it.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

uniform vec3 drawn_cam = vec3(0.0);
uniform vec2 drawn_drift = vec2(0.0);
uniform vec2 strip = vec2(0.0, 1.0);
// Drawn as they are seen (overcast_clouds_whole), for a sky that only lays them on.
uniform bool drawn_whole = false;

#define OVERCAST_HELD_DRIFT drawn_drift
#define OVERCAST_VIEWER drawn_cam
#include "res://addons/overcast/shaders/sky.gdshaderinc"

void fragment() {
	vec3 dir = cloud_dome_dir(vec2(UV.x, mix(strip.x, strip.y, UV.y)));
	vec4 v = vec4(0.0);
	if (drawn_whole) {
		v = overcast_clouds_whole(dir, drawn_cam, FRAGCOORD.xy);
	} else if (overcast_cover > 0.0 || cloud_map_laid()) {
		OvercastLight L;
		overcast_air(dir, L);
		v = overcast_volume_clouds(dir, drawn_cam, FRAGCOORD.xy, L);
	}
	v = cloud_dome_pack(v);
	COLOR = vec4(v.a > 0.0 ? overcast_dither(v.rgb, FRAGCOORD.xy) : vec3(0.0), v.a);
}
