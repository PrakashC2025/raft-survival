shader_type spatial;
// Temple Isle ground: wet beach, dry rippled sand, then forest soil with leaf
// litter and short turf. The court of the temple stays pure drifted sand.
#include "res://shaders/turf.gdshaderinc"
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 at;
varying vec3 facing;
void vertex() { at = VERTEX; facing = NORMAL; }
void fragment() {
	vec2 p = at.xz;
	// Two scales of the photo turned against each other hide the tiling.
	vec3 near = texture(sand_albedo, p * 0.42).rgb;
	vec3 wide = texture(sand_albedo, mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p * 0.13).rgb;
	vec3 sand = near * (0.42 + wide * 0.62) * vec3(1.0, 0.93, 0.82);
	vec2 cover = jungle_cover(p, at.y);
	float forest = cover.x;
	mat2 turn = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	vec2 turned = turn * p;
	float big = noise(p * 0.21 + 3.0);
	vec3 soil = texture(litter_albedo, p * 0.46).rgb * (0.62 + 0.75 * big);
	vec3 turf = texture(turf_albedo, turned * 0.52).rgb * (0.70 + 0.75 * noise(p * 0.37 + 9.0));
	float grown = cover.y;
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
	vec3 turf_bump = texture(turf_normal, turned * 0.52).rgb;
	turf_bump.xy = (transpose(turn) * (turf_bump.xy * 2.0 - 1.0)) * 0.5 + 0.5;
	vec3 bump = mix(texture(sand_normal, p * 0.42).rgb, mix(texture(litter_normal, p * 0.46).rgb, turf_bump, grown * 0.8), forest);
	bump.xy += vec2(0.85, 0.52) * line * 0.055 * open;
	NORMAL_MAP = bump; NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = mix(0.95, 0.30, wet);
	SPECULAR = mix(0.25, 0.5, wet);
}
