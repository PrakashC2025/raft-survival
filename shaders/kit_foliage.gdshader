shader_type spatial;
#include "res://shaders/leaf_lod.gdshaderinc"
// Leaf cards of the island low-poly plant kit (broadleaf trees, shrubs, grass, clover).
// Replaces the kit's imported alpha-scissor StandardMaterial3D, which rendered as black
// silhouettes in the game's sky-lit Mobile scene, and adds wind: whole crowns lean in
// slow gusts while leaf tips flutter. Height-weighted so trunks and roots stay planted.
render_mode cull_disabled, diffuse_burley;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.45;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 0.96);
uniform float wind_strength = 0.06;
uniform float sway_height = 3.0;

varying float patch_tone;
varying float height_open;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	patch_tone = fract(sin(dot(floor(wp * 1.6), vec3(12.9, 78.2, 37.7))) * 4375.85);
	patch_tone = mix(fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 4375.85), patch_tone, 0.35);
	height_open = clamp(VERTEX.y / sway_height * 1.3, 0.0, 1.0);
	float h = clamp(VERTEX.y / sway_height, 0.0, 1.6);
	float phase = dot(root.xz, vec2(0.37, 0.21));
	float gust = 0.6 + 0.4 * sin(TIME * 0.41 + wp.x * 0.05 + wp.z * 0.04);
	float sway = sin(TIME * 1.15 + phase) * gust;
	float flutter = sin(TIME * 5.3 + dot(wp, vec3(2.7, 1.9, 3.3))) * 0.3;
	vec3 push = vec3(0.8, 0.0, 0.6) * (sway * h * h + flutter * h) * wind_strength;
	push.y = flutter * h * wind_strength * 0.25;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	// Smaller mips thin the leaves; give the cover back so nothing sparkles.
	float lod = max(0.0, LEAF_LOD(albedo_texture, UV));
	if (tex.a * (1.0 + lod * 0.22) < alpha_cut) {
		discard;
	}
	// Leaves are lit by the sky above as much as by the way they face.
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = normalize(mix(FRONT_FACING ? NORMAL : -NORMAL, up, 0.40));
	// No two plants, and no two leaf cards, are quite the same green.
	vec3 leaf = tex.rgb * tint * mix(vec3(0.72, 0.80, 0.62), vec3(1.05, 1.02, 0.80), patch_tone);
	// Dark low inside the plant, open to the light on top.
	ALBEDO = leaf * mix(0.80, 1.0, height_open);
	ROUGHNESS = 0.62;
	SPECULAR = 0.22;
	// Sunlight glowing through thin leaves when seen against the sun.
	BACKLIGHT = leaf * vec3(0.95, 1.15, 0.38);
}
