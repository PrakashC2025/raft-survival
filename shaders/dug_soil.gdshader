shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// Torn earth over the island's own ground, inside a real pit (dug_ground.gd).
// COLOR.a = how bare the ground is there.
uniform float hot : hint_range(0.0, 1.0) = 0.0;
uniform vec3 soil : source_color = vec3(0.34, 0.25, 0.17);
varying vec3 at;
float grain(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float clods(vec2 p) {
	vec2 c = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain(c), grain(c + vec2(1, 0)), f.x), mix(grain(c + vec2(0, 1)), grain(c + vec2(1, 1)), f.x), f.y);
}
void vertex() { at = VERTEX; }
void fragment() {
	float n = clods(at.xz * 6.0) * 0.6 + clods(at.xz * 19.0 + at.y * 5.0) * 0.4;
	float bare = smoothstep(0.10, 0.62, COLOR.a + (n - 0.5) * 0.5) * step(0.004, COLOR.a);
	vec3 bump = vec3(clods(at.xz * 13.0 + 7.0) - 0.5, 0.0, clods(at.xz * 13.0 + 31.0) - 0.5) * 0.8;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(bump, 0.0)).xyz);
	float damp = smoothstep(0.35, -0.05, at.y);
	ALBEDO = soil * (0.55 + 0.8 * n) * mix(1.0, 0.55, damp);
	ROUGHNESS = mix(1.0, 0.55, damp);
	SPECULAR = 0.15;
	EMISSION = vec3(1.0, 0.45, 0.14) * hot * smoothstep(0.75, 1.0, COLOR.a) * (0.3 + n) * smoothstep(0.45, 0.7, n) * 1.8;
	ALPHA = bare * 0.94;
}
