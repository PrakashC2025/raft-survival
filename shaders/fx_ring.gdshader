shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Shock front: a thin bright line on the ground with fire licking up from it.
// The mesh is a flat band (UV2.x 0) and a low wall (UV2.x 1) of radius one.
instance uniform vec4 tint : source_color = vec4(1.0, 0.5, 0.15, 0.8);
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 c = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(c), hash(c + vec2(1, 0)), f.x), mix(hash(c + vec2(0, 1)), hash(c + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float lick = noise(vec2(UV.x * 90.0, UV.y * 2.0 - TIME * 5.0));
	float wall = pow(1.0 - UV.y, 2.5) * smoothstep(UV.y * 0.9, UV.y * 0.9 + 0.35, lick + 0.12);
	float band = pow(UV.y, 5.0) * (0.65 + 0.35 * lick);
	float line = mix(smoothstep(0.90, 1.0, UV.y), smoothstep(0.10, 0.0, UV.y), UV2.x);
	float body = mix(band * 0.9, wall * 0.8, UV2.x);
	ALBEDO = (tint.rgb * (body + line) + vec3(1.0, 0.85, 0.6) * line * 0.7 * tint.a) * tint.a;
}
