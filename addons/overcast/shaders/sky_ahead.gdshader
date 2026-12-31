// sky.gdshader for a slow GPU that draws a great many pixels, such as a headset's (OvercastSky's
// ahead_only): it draws only the volumetric clouds and the aurora that are drawn ahead of time, with
// no march to fall back on, and no thunderheads.
shader_type sky;

#define OVERCAST_AHEAD
#include "res://addons/overcast/shaders/sky.gdshaderinc"

void sky() {
	float storm_cover;
	float storm_body;
	vec3 col = overcast_sky(EYEDIR, POSITION, FRAGCOORD.xy, !AT_CUBEMAP_PASS, storm_cover, storm_body);
	col = overcast_sky_flash(col, EYEDIR, storm_cover, storm_body);
	COLOR = overcast_dither(col, FRAGCOORD.xy);
}
