shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Warm light lying on the ground under a fire. It stands in for a real lamp.
instance uniform float power = 1.0;
uniform vec3 tint : source_color = vec3(1.0, 0.36, 0.08);
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float soft = pow(max(0.0, 1.0 - r), 2.2);
	ALBEDO = tint * soft * power * (0.9 + 0.1 * sin(TIME * 17.0 + UV.x));
}
