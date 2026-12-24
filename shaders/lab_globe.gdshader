shader_type spatial;
render_mode unshaded, shadows_disabled, blend_add, cull_disabled, depth_draw_never;
// A holographic globe: latitude lines and the few islands left, slowly turning.
varying vec3 spot;
float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { spot = normalize(VERTEX); }
void fragment() {
	float a = TIME * 0.22;
	vec3 p = vec3(spot.x * cos(a) - spot.z * sin(a), spot.y, spot.x * sin(a) + spot.z * cos(a));
	float lon = atan(p.z, p.x) * 12.0 / 3.14159;
	float lat = asin(clamp(p.y, -1.0, 1.0)) * 10.0 / 3.14159;
	float lines = max(1.0 - smoothstep(0.02, 0.07, abs(fract(lon) - 0.5)), 1.0 - smoothstep(0.02, 0.07, abs(fract(lat) - 0.5)));
	float land = smoothstep(0.66, 0.70, noise(p * 4.0) * 0.7 + noise(p * 11.0) * 0.3);
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	float scan = 0.85 + 0.15 * sin(spot.y * 60.0 - TIME * 4.0);
	ALBEDO = (vec3(0.03, 0.2, 0.3) + vec3(0.1, 0.55, 0.7) * lines + vec3(0.25, 0.9, 0.65) * land + vec3(0.2, 0.7, 0.9) * rim) * scan;
}
