shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The ball of light a plasma hit throws out: a bright rim, a hot middle at the
// start, and lightning crawling over it. `life` runs 0..1.
instance uniform float life = 0.0;
instance uniform float seed = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.34, 0.07);
varying vec3 at;
float hash(vec3 p) { p = fract(p * 0.3183 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() {
	at = VERTEX;
	VERTEX *= 0.86 + 0.30 * noise(VERTEX * 2.6 + vec3(seed)) * (0.5 + life);
}
void fragment() {
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - face, 3.2);
	vec3 p = at * 4.6 + vec3(seed, life * 2.2, seed * 0.7);
	float n = noise(p) * 0.65 + noise(p * 2.1) * 0.35;
	float arc = pow(1.0 - min(1.0, abs(n - 0.5) * 9.0), 4.0);
	float early = 1.0 - smoothstep(0.0, 0.32, life);
	float fade = 1.0 - smoothstep(0.12, 0.95, life);
	rim *= 0.35 + 0.65 * smoothstep(0.35, 0.75, n);
	// The first instant is pale-blue plasma, the rest is fire.
	vec3 thread = mix(mix(tint, vec3(1.0, 0.75, 0.4), 0.6), vec3(0.55, 0.82, 1.0), early);
	ALBEDO = (tint * (rim * 1.2 + 0.05) + thread * arc * (0.45 + 0.6 * early) + vec3(1.0, 0.92, 0.78) * pow(face, 2.5) * early * 1.1) * fade;
}
