shader_type spatial;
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

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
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
	if (tex.a < alpha_cut) {
		discard;
	}
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = tex.rgb * tint;
	ROUGHNESS = 0.82;
	SPECULAR = 0.3;
	// Sunlight glowing through thin leaves when seen against the sun.
	BACKLIGHT = tex.rgb * vec3(0.45, 0.62, 0.26);
}
