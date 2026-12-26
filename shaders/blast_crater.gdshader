shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// A pit blown in level ground. The ground itself has no hole: inside the rim
// each pixel follows the view ray down into a bowl, so the pit has real depth
// from every side. COLOR.r = 1 inside the rim. `open` 1..0 closes it again.
uniform float open : hint_range(0.0, 1.0) = 1.0;
uniform float hot : hint_range(0.0, 1.0) = 0.0;
uniform vec3 soil : source_color = vec3(0.34, 0.25, 0.17);
const float PIT = 0.66;
// Height of the real ground round the pit, in eight directions, in pit sizes.
uniform float near[8];
uniform float far[8];
varying vec3 spot;
varying vec3 eye;

float grain(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float clods(vec2 p) {
	vec2 c = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain(c), grain(c + vec2(1, 0)), f.x), mix(grain(c + vec2(0, 1)), grain(c + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	VERTEX.y *= mix(0.12, 1.0, open);
	spot = VERTEX;
	float r = length(VERTEX.xz);
	float turn = fract(atan(VERTEX.z, VERTEX.x) / 6.2831853) * 8.0;
	int from = int(turn) % 8;
	int to = (from + 1) % 8;
	float part = fract(turn);
	float inner = mix(near[from], near[to], part);
	float outer = mix(far[from], far[to], part);
	VERTEX.y += r < 0.62 ? inner * r / 0.62 : mix(inner, outer, min((r - 0.62) / 0.38, 1.0));
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	// The same place on the screen, only a little nearer: small bumps and short
	// grass roots between the measured points cannot cover it.
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float away = length(seen.xyz);
	seen.xyz *= 1.0 - min(0.16, away * 0.2) / max(away, 0.01);
	POSITION = PROJECTION_MATRIX * seen;
}
void fragment() {
	vec2 at = spot.xz;
	float shade = 1.0;
	float heat = 0.0;
	vec3 up = vec3(0.0, 1.0, 0.0);
	float r = length(at);
	if (COLOR.r > 0.5) {
		float deep = 0.50 * open + 0.001;
		vec3 d = normalize(spot - eye);
		float a = deep * dot(d.xz, d.xz) / (PIT * PIT);
		float b = 2.0 * deep * dot(at, d.xz) / (PIT * PIT) - d.y;
		float c = deep * (min(r * r / (PIT * PIT), 1.0) - 1.0);
		float t = -2.0 * c / max(b + sqrt(max(b * b - 4.0 * a * c, 0.0)), 0.001);
		at += d.xz * t;
		float low = clamp(1.0 - dot(at, at) / (PIT * PIT), 0.0, 1.0);
		shade = mix(1.0, 0.36, low * open);
		heat = hot * smoothstep(0.35, 1.0, low);
		up = normalize(vec3(-2.0 * deep * at.x / (PIT * PIT), 1.0, -2.0 * deep * at.y / (PIT * PIT)));
	} else {
		float slope = (r < 0.78 ? -0.9 : 0.75) * open;
		up = normalize(vec3(at.x / max(r, 0.01) * slope, 1.0, at.y / max(r, 0.01) * slope));
	}
	float n = clods(at * 9.0) * 0.6 + clods(at * 27.0) * 0.4;
	up = normalize(up + vec3(clods(at * 17.0 + 7.0) - 0.5, 0.0, clods(at * 17.0 + 31.0) - 0.5) * 0.7);
	ALBEDO = soil * shade * (0.62 + 0.75 * n);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(up, 0.0)).xyz);
	EMISSION = vec3(1.0, 0.45, 0.14) * heat * (0.5 + n) * 1.6;
	float edge = 1.0 - smoothstep(0.74, 1.0, r + (n - 0.5) * 0.28);
	// Broken ground round it: cracks that run out from the rim and get thinner,
	// and earth thrown over the edge.
	float round_it = atan(spot.z, spot.x);
	float wander = (clods(spot.xz * 5.0) - 0.5) * 0.9;
	float ray = round_it * 9.0 / 6.2831853 + wander * smoothstep(0.7, 1.5, r) + 0.5;
	float line = abs(fract(ray) - 0.5);
	float reach = 1.05 + 0.5 * grain(vec2(floor(ray) + 3.0, 7.0));
	float crack = (1.0 - smoothstep(0.010, 0.035, line * r)) * smoothstep(0.80, 0.95, r) * (1.0 - smoothstep(reach - 0.35, reach, r));
	float spill = smoothstep(0.62, 0.9, n) * (1.0 - smoothstep(0.95, 1.5, r)) * smoothstep(0.8, 1.0, r) * 0.7;
	ALBEDO *= 1.0 - 0.75 * crack;
	EMISSION += vec3(1.0, 0.42, 0.10) * crack * hot * 1.4;
	ALPHA = max(edge, max(crack, spill)) * smoothstep(0.0, 0.25, open);
}
