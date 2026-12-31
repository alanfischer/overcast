// The aurora all round, marched ahead of time into a panorama for the sky to look up
// (OvercastAuroraDome; aurora_dome_dir in aurora.gdshaderinc lays it out). Drawn a strip at a time:
// the rect drawn covers rows `strip` (0 to 1, top down) of it.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

uniform vec2 strip = vec2(0.0, 1.0);

#include "res://addons/overcast/shaders/aurora.gdshaderinc"

void fragment() {
	vec3 lit = overcast_aurora_march(aurora_dome_dir(vec2(UV.x, mix(strip.x, strip.y, UV.y))));
	// A step of dither, or its faint edges would band in 8 bits.
	COLOR = vec4(aurora_dome_pack(lit) + (overcast_hash12(FRAGCOORD.xy) - 0.5) / 255.0, 1.0);
}
