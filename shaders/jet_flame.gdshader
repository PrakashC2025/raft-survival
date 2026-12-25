shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A suit jet. The mesh is a cone one metre long, `down` running from the nozzle
// to the tip; the node's scale gives it its real length. `push` is 0 at a
// hover and 1 at full speed: the gas then runs faster, whiter and sharper.
// Short blue root, white-hot heart, gold, then ragged orange and dark red.
instance uniform float push = 0.0;
instance uniform float seed = 0.0;
varying float down;      // 0 at the nozzle, 1 at the tip
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 c = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(c), hash(c + vec2(1, 0)), f.x), mix(hash(c + vec2(0, 1)), hash(c + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	float along = 0.5 - VERTEX.y;
	down = along;
	float flow = TIME * mix(5.0, 17.0, push);
	float lick = noise(vec2(along * 3.0 - flow, seed)) - 0.5;
	float lick2 = noise(vec2(along * 3.0 - flow, seed + 7.0)) - 0.5;
	// Narrow at the nozzle, fullest a fifth of the way out, then a long taper.
	VERTEX.xz *= mix(0.62, 1.0, smoothstep(0.0, 0.20, along)) * (1.0 + 0.30 * lick);
	VERTEX.xz += vec2(lick, lick2) * along * along * mix(0.55, 0.22, push);
	VERTEX.y *= 0.90 + 0.18 * noise(vec2(flow * 0.45, seed + 3.0));
}
void fragment() {
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float flow = TIME * mix(4.0, 14.0, push);
	// The angle runs round without a seam because both noises repeat on it.
	vec2 round_ = vec2(cos(UV.x * TAU), sin(UV.x * TAU));
	float gas = noise(vec2(round_.x * 2.2 + seed, down * 5.0 - flow)) * 0.55 + noise(vec2(round_.y * 4.1 + seed, down * 11.0 - flow * 1.6)) * 0.45;
	float heat = pow(face, 1.3) * (1.0 - smoothstep(0.10, 1.0, down + (gas - 0.5) * 0.65)) * (0.65 + 0.7 * gas);
	float core = pow(face, 3.0) * (1.0 - smoothstep(0.0, mix(0.40, 0.66, push), down));
	float root = pow(face, 0.8) * (1.0 - smoothstep(0.0, 0.10, down));
	// Shock diamonds stand in the jet once it is faster than sound.
	float beads = smoothstep(0.55, 1.0, sin(down * 26.0) * 0.5 + 0.5) * smoothstep(0.62, 1.0, push) * (1.0 - down);
	ALBEDO = vec3(1.0, 0.15, 0.012) * smoothstep(0.03, 0.40, heat)
		+ vec3(0.15, 0.17, 0.01) * smoothstep(0.30, 0.85, heat)
		+ vec3(0.35, 0.50, 0.38) * core * core * core * mix(0.75, 1.1, push)
		+ vec3(0.06, 0.22, 0.9) * root * 0.55
		+ vec3(1.0, 0.8, 0.5) * beads * face * 0.45;
}
