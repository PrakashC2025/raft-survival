shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A cut of light: hair-thin white-gold edge, orange behind it, breaking up into
// threads as it dies. UV.x runs from the tail (0) to the head (1), UV.y from the
// edge (0) inward. COLOR.a is the freshness of that part of the cut.
instance uniform float life = 0.0;
instance uniform vec3 tint : source_color = vec3(1.0, 0.46, 0.10);
uniform float both_ends = 0.0;       // 1: a loose streak, thin at both ends
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 c = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(c), hash(c + vec2(1, 0)), f.x), mix(hash(c + vec2(0, 1)), hash(c + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float fresh = COLOR.a * (1.0 - life);
	float along = mix(smoothstep(0.0, 0.55, UV.x), smoothstep(0.0, 0.45, UV.x) * smoothstep(1.0, 0.72, UV.x), both_ends);
	float across = mix(UV.y, abs(UV.y - 0.5) * 2.0, both_ends);
	float threads = noise(vec2(UV.x * 5.0, across * 13.0)) * 0.6 + noise(vec2(UV.x * 11.0 + 3.0, across * 31.0)) * 0.4;
	float bite = smoothstep(1.0 - fresh - 0.25, 1.0 - fresh + 0.35, threads + 0.15);
	float line = exp(-across * across * mix(900.0, 90.0, both_ends) / max(along, 0.05));
	float skirt = pow(1.0 - clamp(across, 0.0, 1.0), 3.0) * bite;
	ALBEDO = (tint * (skirt * 1.0 + line * 1.8) + vec3(1.0, 0.86, 0.52) * line * line * 1.7) * along * smoothstep(0.0, 0.35, fresh);
}
