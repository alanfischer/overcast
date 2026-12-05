// The thunderheads' atlas (OvercastTowers): a cell per storm slot, each the patch of sky round
// that storm (tower_window) with the storm marched over it as towers.gdshaderinc draws it, for
// the sky to look up. Drawn a strip at a time: rows outside `strip` (0 to 1, top down) are left
// as they are.
shader_type canvas_item;
render_mode blend_disabled, unshaded;

#include "res://addons/overcast/shaders/sky.gdshaderinc"

uniform vec2 strip = vec2(0.0, 1.0);

void fragment() {
	if (UV.y < strip.x || UV.y >= strip.y) {
		discard;
	}
	vec2 cells = vec2(float(TOWER_COLUMNS), float(TOWER_ROWS));
	vec2 cell = min(floor(UV * cells), cells - 1.0);
	int slot = int(cell.y) * TOWER_COLUMNS + int(cell.x);
	vec2 uv = UV * cells - cell;
	vec4 m = vec4(0.0);
	if (slot < TOWER_SLOTS && cloud_towering > 0.0) {
		Tower s = tower_slot(slot, towering_carried);
		if (s.seen > 0.0) {
			vec4 w = tower_window(s);
			vec3 dir = tower_window_dir(w, uv);
			OvercastLight L;
			vec3 air = overcast_air(dir, L);
			float px = max(2.0 * w.y * cells.x * SCREEN_PIXEL_SIZE.x, (w.w - w.z) * cells.y * SCREEN_PIXEL_SIZE.y);
			m = tower_render(dir, s, L, air, px, overcast_jitter(FRAGCOORD.xy));
			m.rgb = m.rgb * TOWER_ATLAS_SCALE + (overcast_hash12(FRAGCOORD.xy) - 0.5) / 255.0;
		}
	}
	COLOR = m;
}
