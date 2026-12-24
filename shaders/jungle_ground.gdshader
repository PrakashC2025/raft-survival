shader_type spatial;
// Temple Isle ground: wet beach, dry rippled sand, then forest soil with leaf
// litter and short turf. The court of the temple stays pure drifted sand.
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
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
	vec3 sand = near * (0.42 + wide * 0.62) * vec3(1.0, 0.93, 0.82);
	float court = max(abs(p.x), abs(p.y));
	float edge = noise(p * 0.45) * 1.1 + noise(p * 1.7) * 0.45;
	float forest = smoothstep(1.55, 2.25, at.y + edge * 0.55 - 0.45) * smoothstep(19.5, 23.5, court + edge * 1.8);
	float path = 1.0 - smoothstep(1.0, 2.5, abs(p.x - sin(p.y * 0.12) * 2.2) + edge * 0.5);
	forest *= 1.0 - path * step(15.0, p.y) * 0.80;
	vec2 turned = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p;
	float big = noise(p * 0.21 + 3.0);
	vec3 soil = texture(litter_albedo, p * 0.46).rgb * (0.62 + 0.75 * big);
	vec3 turf = texture(turf_albedo, turned * 0.52).rgb * (0.70 + 0.75 * noise(p * 0.37 + 9.0));
	float grown = smoothstep(0.40, 0.62, noise(p * 0.55) * 0.62 + noise(p * 2.3) * 0.26 + noise(p * 9.0) * 0.12);
	vec3 ground = mix(soil, turf, grown);
	ALBEDO = mix(sand, ground, forest);
	// Glossy wet sand at the water, a damp margin above it, then drift bits.
	float lap = (noise(p * 0.5) - 0.5) * 0.16 + (noise(p * 2.0) - 0.5) * 0.05;
	float wet = 1.0 - smoothstep(0.20, 0.32, at.y + lap);
	float damp = 1.0 - smoothstep(0.48, 0.60, at.y + lap * 1.4);
	ALBEDO *= mix(1.0, 0.70, damp) * mix(1.0, 0.68, wet);
	float wrack = (1.0 - smoothstep(0.02, 0.07, abs(at.y + lap * 1.6 - 0.70))) * step(0.55, noise(p * 3.3)) * step(0.45, noise(p * 9.0));
	ALBEDO = mix(ALBEDO, vec3(0.10, 0.075, 0.04), wrack * 0.75);
	// Wind ripples on open dry sand.
	float open = (1.0 - forest) * (1.0 - damp);
	float line = sin(dot(p, vec2(9.0, 5.5)) + noise(p * 0.9) * 7.0);
	vec3 bump = mix(texture(sand_normal, p * 0.42).rgb, mix(texture(litter_normal, p * 0.46).rgb, vec3(0.5, 0.5, 1.0), grown * 0.7), forest);
	bump.xy += vec2(0.85, 0.52) * line * 0.055 * open;
	NORMAL_MAP = bump; NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = mix(0.95, 0.30, wet);
	SPECULAR = mix(0.25, 0.5, wet);
}
