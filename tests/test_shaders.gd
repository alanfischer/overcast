extends "res://tests/suite.gd"
## Every shader compiles against the declared globals: a shader that fails to compile draws grey
## or nothing, and says so only in the log.

const SHADERS := {
	"res://addons/overcast/shaders/sky.gdshader": ["zenith_color", "storm", "snowy", "flash_color", "cloud_amount", "night_cloud_light",
		"aurora_amount", "aurora_north", "aurora_lat", "aurora_edge", "aurora_storm", "aurora_cast", "aurora_dome", "aurora_dome_on"],
	"res://addons/overcast/shaders/sky_ahead.gdshader": ["zenith_color", "cloud_dome", "aurora_dome", "body_at", "star_near"],
	"res://addons/overcast/shaders/clouds_dome.gdshader": ["strip", "drawn_cam", "drawn_drift", "drawn_whole", "zenith_color"],
	"res://addons/overcast/shaders/aurora_dome.gdshader": ["strip", "aurora_amount", "aurora_north", "aurora_lat", "aurora_edge", "aurora_storm"],
	"res://addons/overcast/shaders/rain.gdshader": ["color", "box", "fall_speed", "fallen", "wind", "drift", "haze_density"],
	"res://addons/overcast/shaders/snow.gdshader": ["color", "box", "fallen", "drift", "haze_density", "flake_size", "opacity", "flash"],
	"res://addons/overcast/shaders/rain_haze.gdshader": ["density", "haze_color", "gust_noise", "linear_output", "streak_gap", "slant", "fallen", "carried"],
	"res://addons/overcast/shaders/drift.gdshader": ["contours", "contour"],
	"res://addons/overcast/shaders/splash.gdshader": ["color", "box", "haze_density", "opacity", "flash", "puddle_scale"],
	"res://addons/overcast/shaders/dust.gdshader": ["color", "box", "drift", "haze_density", "amount", "motes", "wind", "opacity", "flash"],
	"res://addons/overcast/shaders/towers_atlas.gdshader": ["strip", "towering_carried", "cloud_towering", "towering_wind", "light_dir"],
	"res://addons/overcast/shaders/dust_cone.gdshader": ["color", "cone_xform", "cone_length", "start_radius", "end_radius", "speed", "twist", "wisps", "flowed", "front", "tail", "reach", "haze_density"],
}


func test_shaders_declare_what_the_scripts_set() -> void:
	for path in SHADERS:
		var shader: Shader = load(path)
		assert_ne(shader, null, "%s loads" % path)
		if shader == null:
			continue
		var declared := {}
		for u in shader.get_shader_uniform_list():
			declared[u["name"]] = true
		for name in SHADERS[path]:
			assert_true(declared.has(name), "%s declares %s" % [path.get_file(), name])


## Compatibility hands out texture units in the order samplers are declared, and a canvas_item pass
## has few before Godot's own 2D ones: the clouds' 3D noise has to come before the sky's samplers, or
## the cloud panorama draws nothing there. A headless run draws nothing to see it by.
func test_the_sky_declares_the_clouds_samplers_first() -> void:
	var code := FileAccess.get_file_as_string("res://addons/overcast/shaders/sky.gdshaderinc")
	var clouds := code.find("shaders/clouds.gdshaderinc")
	assert_true(clouds >= 0 and clouds < code.find("uniform sampler2D"), "clouds.gdshaderinc before the sky's samplers")


## The includes, as a game's own shader would take them.
func test_includes_compile_into_a_surface_shader() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
#include "res://addons/overcast/shaders/clouds.gdshaderinc"
#include "res://addons/overcast/shaders/wet.gdshaderinc"
#include "res://addons/overcast/shaders/snow.gdshaderinc"
#include "res://addons/overcast/shaders/drift.gdshaderinc"
varying vec3 world_pos;
void vertex() {
	overcast_drift(VERTEX, NORMAL, UV, CUSTOM0, UV2.x);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 lit = vec3(0.5) * cloud_sunlight(world_pos);
	vec3 albedo = vec3(0.5);
	overcast_wet(lit, albedo, vec3(1.0), world_pos, vec3(0.0, 1.0, 0.0), NORMAL, VIEW);
	float roughness = 0.8;
	float specular = 0.5;
	vec2 wet = overcast_wet_pbr(albedo, roughness, specular, world_pos, vec3(0.0, 1.0, 0.0));
	NORMAL = overcast_wet_normal(NORMAL, mat3(VIEW_MATRIX), world_pos, wet);
	overcast_snow(lit, albedo, vec3(1.0), 1.0, world_pos, vec3(0.0, 1.0, 0.0), NORMAL, VIEW);
	float snow = overcast_snow_pbr(albedo, roughness, specular, world_pos, vec3(0.0, 1.0, 0.0));
	NORMAL = overcast_snow_normal(NORMAL, vec3(0.0, 1.0, 0.0), snow);
	float glint = overcast_snow_glint(world_pos, snow, overcast_snow_footprint(world_pos), NORMAL, VIEW, NORMAL);
	ALBEDO += vec3(glint);
	ALBEDO = lit + albedo * wet.x;
	ROUGHNESS = roughness;
}
"""
	var names := _uniform_names(shader)
	assert_eq(names, ["puddle_scale", "snow_scale"],
		"it compiles, and all it takes of its own is how readily it pools and holds snow")
