shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, specular_schlick_ggx;
// The furrow a low, fast flight presses into the sea: water stands up on both
// sides, foam runs down the middle, and it falls flat again behind. One fixed
// strip; `path` holds where the suit was (x, surface height, z, strength).
const int POINTS = 14;
uniform vec4 path[14];
uniform float ages[14];          // seconds since the suit was there
uniform float light = 1.0;
varying float life;
varying float power;
varying float side;
varying vec2 place;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 c = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(c), hash(c + vec2(1, 0)), f.x), mix(hash(c + vec2(0, 1)), hash(c + vec2(1, 1)), f.x), f.y);
}
vec3 at(float s) {
	int i = int(clamp(floor(s), 0.0, float(POINTS - 2)));
	return mix(path[i].xyz, path[i + 1].xyz, clamp(s - float(i), 0.0, 1.0));
}
vec3 point(vec2 uv, out float age, out float strong) {
	float s = uv.x * float(POINTS - 1);
	int i = int(clamp(floor(s), 0.0, float(POINTS - 2)));
	float f = clamp(s - float(i), 0.0, 1.0);
	age = mix(ages[i], ages[i + 1], f);
	strong = mix(path[i].w, path[i + 1].w, f);
	vec3 here = at(s);
	vec3 way = at(min(s + 0.6, float(POINTS - 1))) - at(max(s - 0.6, 0.0));
	vec2 dir = length(way.xz) > 0.01 ? normalize(way.xz) : vec2(0.0, 1.0);
	vec2 across = vec2(dir.y, -dir.x);
	float a = uv.y * 2.0 - 1.0;
	float grow = 1.0 - exp(-age * 5.0);
	float wide = (0.35 + 1.6 * grow + age * 1.3) * (0.55 + 0.45 * strong);
	float wall = exp(-pow((abs(a) - 0.58) / 0.24, 2.0));
	// Up at once, then down under its own weight.
	float rise = grow * max(0.0, 1.0 - pow(age / 1.25, 2.0));
	float ragged = 0.55 + 0.9 * noise(here.xz * 1.7 + vec2(a * 2.0, 0.0));
	float high = strong * (1.15 * wall * ragged) * rise + 0.14;
	return vec3(here.x + across.x * a * wide, here.y + high, here.z + across.y * a * wide);
}
void vertex() {
	float age; float strong;
	vec3 p = point(UV, age, strong);
	float t0; float t1;
	vec3 du = point(UV + vec2(0.02, 0.0), t0, t1) - point(UV - vec2(0.02, 0.0), t0, t1);
	vec3 dv = point(UV + vec2(0.0, 0.03), t0, t1) - point(UV - vec2(0.0, 0.03), t0, t1);
	vec3 up = cross(dv, du);
	if (up.y < 0.0) { up = -up; }
	NORMAL = length(up) > 0.00001 ? normalize(up) : vec3(0.0, 1.0, 0.0);
	VERTEX = p;
	life = age; power = strong; side = UV.y * 2.0 - 1.0; place = p.xz;
}
void fragment() {
	float n = noise(place * 3.1) * 0.55 + noise(place * 8.3 + 3.0) * 0.45;
	float wall = exp(-pow((abs(side) - 0.58) / 0.27, 2.0));
	float middle = exp(-side * side * 7.0);
	float froth = wall * 1.05 + middle * 0.85 * (0.4 + n);
	float fade = 1.0 - smoothstep(0.55, 1.45, life);
	float foam = smoothstep(0.42, 0.95, froth * (0.45 + n)) ;
	vec3 water = mix(vec3(0.02, 0.17, 0.26), vec3(0.16, 0.52, 0.60), wall);
	ALBEDO = mix(water, vec3(0.93, 0.98, 1.0), foam);
	ROUGHNESS = mix(0.12, 0.7, foam);
	SPECULAR = 0.5;
	EMISSION = vec3(0.10, 0.16, 0.18) * foam * light;
	float edge = 1.0 - smoothstep(0.78, 1.0, abs(side));
	ALPHA = clamp((foam * 0.95 + wall * 0.55 + middle * 0.35) * fade * edge * smoothstep(0.03, 0.25, power), 0.0, 1.0);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
