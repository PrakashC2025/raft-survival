shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The pressure wave of a strong shot: a thin glassy ball that runs outwards.
instance uniform float life : hint_range(0.0, 1.0) = 0.0;
instance uniform vec3 tint : source_color = vec3(0.35, 0.85, 1.0);
void fragment() {
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - face, 3.0);
	float cell = 0.75 + 0.25 * sin(UV.x * 90.0) * sin(UV.y * 46.0);
	ALBEDO = tint * (rim * 1.1 + 0.05 * cell) * (1.0 - life) * (1.0 - life);
}
