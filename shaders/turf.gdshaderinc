// Where turf grows on the low islands and what colour it has there. The ground
// and the standing blades both ask here, so a blade always matches its soil.
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// Broken, narrow sand-to-turf edge with tongues of grass running into it.
float turf_line(vec2 p, float height, float fine) {
	float line = height + (noise(p * 0.55) - 0.5) * 0.34 + (noise(p * 2.4) - 0.5) * 0.22 + (fine - 0.5) * 0.08;
	return smoothstep(1.50, 1.64, line);
}
// Tone over metres: sun-dried drifts, darker wet hollows.
vec3 turf_tone(vec2 p, float broad, float patchy, float fine, float lush, vec3 dry_tint) {
	vec3 tone = vec3(0.78 + 0.34 * patchy + 0.20 * fine + 0.22 * broad);
	float dry = smoothstep(0.42 + lush * 0.28, 0.80 + lush * 0.16, broad * 0.65 + patchy * 0.35);
	tone *= mix(vec3(1.0), dry_tint, dry);
	return tone * mix(vec3(1.0), vec3(0.72, 0.90, 0.66), smoothstep(0.55, 0.80, noise(p * 0.16 + 23.0)) * lush);
}
// 1 where the turf is worn thin and sand shows.
float turf_thin(vec2 p, float fine, float lush) {
	return smoothstep(0.64, 0.82, noise(p * 0.85 + 7.0) * 0.7 + fine * 0.3 - lush * 0.16 + 0.04);
}
// Temple Isle: how much forest floor there is, and how much of it is grown over.
vec2 jungle_cover(vec2 p, float height) {
	float court = max(abs(p.x), abs(p.y));
	float edge = noise(p * 0.45) * 1.1 + noise(p * 1.7) * 0.45;
	float forest = smoothstep(1.55, 2.25, height + edge * 0.55 - 0.45) * smoothstep(19.5, 23.5, court + edge * 1.8);
	float path = 1.0 - smoothstep(1.0, 2.5, abs(p.x - sin(p.y * 0.12) * 2.2) + edge * 0.5);
	forest *= 1.0 - path * step(15.0, p.y) * 0.80;
	return vec2(forest, smoothstep(0.40, 0.62, noise(p * 0.55) * 0.62 + noise(p * 2.3) * 0.26 + noise(p * 9.0) * 0.12));
}
