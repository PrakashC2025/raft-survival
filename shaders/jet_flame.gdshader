shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A suit jet. The mesh is a cone one metre long, UV.y running from the nozzle
// to the tip; the node's scale gives it its real length. `push` is 0 at a
// hover and 1 at full speed: the gas then runs faster, whiter and sharper.
instance uniform float push = 0.0;
instance uniform float seed = 0.0;
varying float along;
varying float facing;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 c = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(c), hash(c + vec2(1, 0)), f.x), mix(hash(c + vec2(0, 1)), hash(c + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	along = UV.y;
	float flow = TIME * mix(5.0, 17.0, push);
	float lick = noise(vec2(along * 3.0 - flow, seed)) - 0.5;
	float lick2 = noise(vec2(along * 3.0 - flow, seed + 7.0)) - 0.5;
	VERTEX.xz *= 1.0 + 0.30 * lick;
	VERTEX.xz += vec2(lick, lick2) * along * along * mix(0.20, 0.09, push);
	VERTEX.y *= 0.90 + 0.18 * noise(vec2(flow * 0.45, seed + 3.0));
}
void fragment() {
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float flow = TIME * mix(4.0, 14.0, push);
	float gas = noise(vec2(UV.x * 9.0, UV.y * 5.0 - flow)) * 0.6 + noise(vec2(UV.x * 19.0 + 4.0, UV.y * 11.0 - flow * 1.6)) * 0.4;
	float body = pow(face, 1.4) * (1.0 - smoothstep(0.15, 1.0, UV.y + (gas - 0.5) * 0.45));
	float core = pow(face, 3.0) * (1.0 - smoothstep(0.0, mix(0.35, 0.62, push), UV.y));
	// Shock diamonds stand in the jet once it is faster than sound.
	float beads = smoothstep(0.55, 1.0, sin(UV.y * 26.0) * 0.5 + 0.5) * smoothstep(0.62, 1.0, push) * (1.0 - UV.y);
	vec3 cool = mix(vec3(0.03, 0.22, 1.0), vec3(0.06, 0.38, 1.0), push);
	ALBEDO = cool * body * mix(1.0, 1.5, push) * (0.6 + 0.7 * gas) + vec3(0.80, 0.94, 1.0) * (core * mix(0.7, 1.0, push) + beads * face * 0.8);
}
