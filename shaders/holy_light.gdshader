shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float shine = 1.0;
float hash(float n) { return fract(sin(n) * 43758.5453); }
float wave(float a) { float i = floor(a); float f = fract(a); return mix(hash(mod(i, 48.0)), hash(mod(i + 1.0, 48.0)), f * f * (3.0 - 2.0 * f)); }
void vertex() {
	// Always faces the camera.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p); float a = atan(p.y, p.x) / 6.2831853 + 0.5;
	float size = 0.34 + 0.008 * sin(TIME * 0.9);
	float band = exp(-pow((r - size) / 0.016, 2.0)) * 1.5 + exp(-pow((r - size) / 0.060, 2.0)) * 0.55;
	float inner = exp(-pow((r - size * 0.80) / 0.006, 2.0)) * 0.6;
	float rays = wave(a * 48.0 + TIME * 0.35) * wave(a * 48.0 * 2.0 - TIME * 0.22 + 7.0);
	rays *= smoothstep(size, size + 0.03, r) * exp(-(r - size) * 5.0) * 1.3;
	float heart = exp(-r * r * 26.0) * 0.75 + exp(-r * r * 5.0) * 0.20;
	float light = (band + inner + rays + heart) * smoothstep(1.0, 0.72, r);
	ALBEDO = mix(vec3(1.0, 0.60, 0.20), vec3(1.0, 0.93, 0.76), clamp(light * 0.7, 0.0, 1.0)) * light * shine;
	ALPHA = clamp(light, 0.0, 1.0) * shine;
}
