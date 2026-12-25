shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Shock wave running out over the surface that was hit.
instance uniform float life = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.40, 0.09);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float front = 1.0 - pow(1.0 - life, 2.6);
	float ring = smoothstep(front - 0.16, front - 0.02, r) * (1.0 - smoothstep(front - 0.02, front + 0.015, r));
	float turn = atan(p.y, p.x);
	float ray = 0.65 + 0.35 * sin(turn * 17.0 + sin(turn * 5.0) * 3.0);
	float glow = (1.0 - smoothstep(0.0, 0.55, r)) * (1.0 - smoothstep(0.0, 0.45, life));
	ALBEDO = ((tint * pow(ring, 2.0) * 0.55 + vec3(0.6, 0.35, 0.12) * pow(ring, 9.0)) * ray + vec3(1.0, 0.62, 0.28) * glow * 0.35) * (1.0 - life) * (1.0 - smoothstep(0.92, 1.0, r));
}
