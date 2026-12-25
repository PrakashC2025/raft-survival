shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A turned blow: a curved pane of light flares where the blade meets it, with a
// ripple running out from the point of contact. UV is centred on that point.
instance uniform float life = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.50, 0.14);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float front = 1.0 - pow(1.0 - life, 2.2);
	float ripple = exp(-pow((r - front) * 9.0, 2.0)) + 0.5 * exp(-pow((r - front * 0.6) * 14.0, 2.0));
	float turn = atan(p.y, p.x);
	float rays = pow(abs(sin(turn * 3.5 + 0.7) * sin(turn * 8.0 + 2.0)), 4.0) * exp(-r * 3.0) * (1.0 - life);
	float heart = exp(-r * r * 60.0) * (1.0 - smoothstep(0.0, 0.4, life));
	float edge = 1.0 - smoothstep(0.75, 1.0, r);
	ALBEDO = (tint * (ripple * 0.9 + rays * 2.2 + 0.10 * (1.0 - life)) + vec3(1.0, 0.9, 0.7) * (heart * 1.6 + ripple * ripple * 0.35)) * edge * (1.0 - life);
}
