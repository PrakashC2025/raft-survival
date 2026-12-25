shader_type spatial;
// Burnt root: char spreads from where the plasma struck, embers glow in the
// splits of the bark and die down. Living roots close again in green.
render_mode blend_mix, depth_draw_never, shadows_disabled;
uniform vec3 hit = vec3(0.0);
uniform float spread = 0.6;
uniform float heat = 0.0;
uniform float burnt = 0.0;
uniform float healing = 0.0;
varying vec3 place;
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() {
	VERTEX += NORMAL * 0.004;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float rough = noise(place * vec3(14.0, 5.0, 14.0));
	float fine = noise(place * vec3(46.0, 17.0, 46.0));
	float near = 1.0 - smoothstep(spread * 0.35, spread, distance(place, hit) + (rough - 0.5) * 0.35);
	// Thin glowing splits in the black bark, hottest at the middle of the burn.
	float split = 1.0 - smoothstep(0.0, 0.11, abs(rough - 0.5) + (fine - 0.5) * 0.06);
	float core = smoothstep(0.72, 1.0, near) * (0.35 + 0.65 * fine);
	float flicker = 0.82 + 0.18 * sin(TIME * 9.0 + rough * 30.0);
	float glow = (split * near + core * 0.6) * heat * flicker;
	ALBEDO = mix(vec3(0.028, 0.022, 0.018), vec3(0.09, 0.085, 0.08), smoothstep(0.62, 0.85, fine) * 0.6);
	EMISSION = mix(vec3(0.75, 0.075, 0.008), vec3(1.0, 0.42, 0.10), clamp(glow, 0.0, 1.0)) * glow * 2.4 + vec3(0.10, 0.75, 0.16) * split * near * healing;
	ALPHA = clamp(near * burnt * (0.78 + 0.3 * rough) + glow * 0.5 + split * near * healing * 0.7, 0.0, 0.96);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
