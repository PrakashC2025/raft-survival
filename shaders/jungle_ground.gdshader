shader_type spatial;
// Temple Isle ground: wet beach, dry rippled sand, then forest soil with leaf
// litter and short turf. The court of the temple stays pure drifted sand.
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 at;
varying vec3 facing;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() { at = VERTEX; facing = NORMAL; }
void fragment() {
	vec2 p = at.xz;
	// Two scales of the photo turned against each other hide the tiling.
	vec3 near = texture(sand_albedo, p * 0.42).rgb;
	vec3 wide = texture(sand_albedo, mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p * 0.13).rgb;
	vec3 sand = near * (0.55 + wide * 0.75);
	float court = max(abs(p.x), abs(p.y));
	float edge = noise(p * 0.45) * 1.1 + noise(p * 1.7) * 0.45;
	float forest = smoothstep(1.55, 2.25, at.y + edge * 0.55 - 0.45) * smoothstep(19.5, 23.5, court + edge * 1.8);
	float path = 1.0 - smoothstep(1.0, 2.5, abs(p.x - sin(p.y * 0.12) * 2.2) + edge * 0.5);
	forest *= 1.0 - path * step(15.0, p.y) * 0.80;
	float litter = noise(p * 5.0) * 0.6 + noise(p * 17.0) * 0.4;
	vec3 soil = mix(vec3(0.085, 0.058, 0.032), vec3(0.22, 0.145, 0.075), litter);
	vec3 turf = mix(vec3(0.055, 0.115, 0.022), vec3(0.155, 0.235, 0.055), noise(p * 11.0) * 0.6 + litter * 0.4);
	vec3 ground = mix(soil, turf, smoothstep(0.35, 0.68, noise(p * 0.8) * 0.65 + noise(p * 3.1) * 0.35));
	ALBEDO = mix(sand, ground, forest);
	float wet = 1.0 - smoothstep(0.10, 0.95, at.y + (edge - 0.7) * 0.25);
	ALBEDO *= mix(1.0, 0.46, wet);
	// Wind ripples on open dry sand.
	float open = (1.0 - forest) * (1.0 - wet);
	float line = sin(dot(p, vec2(9.0, 5.5)) + noise(p * 0.9) * 7.0);
	vec3 bump = texture(sand_normal, p * 0.42).rgb;
	bump.xy += vec2(0.85, 0.52) * line * 0.055 * open;
	NORMAL_MAP = bump; NORMAL_MAP_DEPTH = mix(1.0, 0.5, forest);
	ROUGHNESS = mix(0.95, 0.30, wet);
	SPECULAR = mix(0.25, 0.5, wet);
}
