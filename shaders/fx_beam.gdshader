shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The keel beam: a white thread, pale blue round it and knots of plasma that
// run out along it. The mesh is a unit tube; `far` is its length in metres.
instance uniform float far = 10.0;
uniform vec3 tint : source_color = vec3(0.16, 0.50, 1.0);
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 c = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(c), hash(c + vec2(1, 0)), f.x), mix(hash(c + vec2(0, 1)), hash(c + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float run = UV.y * 2.0 * far;      // a tube uses only the upper half of the picture
	float knots = noise(vec2(UV.x * 5.0 + run * 0.7, run * 1.6 + TIME * 26.0));
	float core = smoothstep(0.90, 1.0, face);
	float sheath = pow(face, 2.2) * (0.35 + 0.9 * smoothstep(0.35, 0.85, knots));
	float ends = smoothstep(0.0, 0.35, run) * smoothstep(0.0, 0.5, far - run);
	ALBEDO = tint * sheath * 0.9 + vec3(0.75, 0.90, 1.0) * core * (0.9 + 0.5 * knots);
	ALBEDO *= ends;
}
