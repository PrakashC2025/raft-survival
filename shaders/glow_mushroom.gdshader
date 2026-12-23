shader_type spatial;
// Small bell mushrooms that shine green, 520-530 nm like real foxfire, once it
// is dark. They swell a little brighter when the survivor walks past.
render_mode diffuse_lambert_wrap;
#include "res://shaders/wind.gdshaderinc"
varying vec4 own;
varying vec3 at_world;
void vertex() { own = INSTANCE_CUSTOM; at_world = MODEL_MATRIX[3].xyz; }
void fragment() {
	float cap = smoothstep(0.12, 0.6, UV.y);
	float gills = 0.75 + 0.25 * sin(UV.x * 6.28318 * 22.0);
	vec3 skin = mix(vec3(0.42, 0.38, 0.30), mix(vec3(0.46, 0.40, 0.30), vec3(0.30, 0.36, 0.30), own.x), cap);
	ALBEDO = skin * gills;
	ROUGHNESS = 0.35;
	BACKLIGHT = vec3(0.3, 0.35, 0.25);
	float breath = 0.7 + 0.3 * sin(TIME * 0.7 + own.y * 6.28);
	float near = 1.0 - smoothstep(0.5, 4.0, distance(at_world.xz, CAMERA_POSITION_WORLD.xz));
	vec3 light = mix(vec3(0.16, 1.0, 0.38), vec3(0.20, 0.78, 1.0), step(0.80, own.z));
	EMISSION = light * night_glow * breath * (0.25 + 1.15 * cap) * gills * (0.8 + near * 0.9);
}
