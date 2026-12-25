shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;
// The clear dive shell NOVA closes round itself under water.
uniform float shown = 0.0;
void fragment() {
	float edge = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = vec3(0.55, 0.85, 0.95);
	ROUGHNESS = 0.05;
	SPECULAR = 0.8;
	EMISSION = vec3(0.10, 0.34, 0.44) * pow(edge, 2.5);
	ALPHA = (0.05 + 0.60 * pow(edge, 3.0)) * shown;
}
