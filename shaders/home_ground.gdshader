shader_type spatial;
#include "res://shaders/surface_kit.gdshaderinc"
#include "res://shaders/turf.gdshaderinc"
// Low island ground: a damp band at the waterline, dry rippled sand, then short
// turf that changes tone over metres and centimetres. Bare soil only shows under
// trees and along the trodden path (the `worn` mask).
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// R = soil and leaf litter under trees, G = the path. Covers the 84 m square.
uniform sampler2D worn : hint_default_black, filter_linear, repeat_disable;
uniform vec3 sand_tint = vec3(1.0, 0.93, 0.82);
uniform vec3 turf_tint = vec3(1.0);
uniform vec3 dry_tint = vec3(1.3, 1.1, 0.7);
uniform float lush : hint_range(0.0, 1.0) = 0.7;
uniform float flowers : hint_range(0.0, 1.0) = 0.3;
uniform float shells : hint_range(0.0, 1.0) = 0.2;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	vec2 p = at.xz;
	mat2 turn = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	// Two scales of the photo turned against each other hide the tiling.
	vec3 near = texture(sand_albedo, p * 0.42).rgb;
	vec3 wide = texture(sand_albedo, turn * p * 0.11).rgb;
	vec3 sand = near * (0.42 + wide * 0.62) * sand_tint;
	float broad = noise(p * 0.07 + 11.0);
	float patchy = noise(p * 0.33 + 4.0);
	float fine = noise(p * 1.9);
	vec4 wear = texture(worn, p / 84.0 + 0.5);
	float turfed = turf_line(p, at.y, fine);
	// The wide sample, turned and faint, breaks the repeat you see from a hill.
	vec2 lawn = turn * p * 0.52;
	vec3 turf = texture(turf_albedo, lawn).rgb * turf_tint;
	turf *= 0.62 + 2.6 * texture(turf_albedo, p * 0.093).g;
	turf *= turf_tone(p, broad, patchy, fine, lush, dry_tint);
	// Thin turf lets sand show through.
	float thin = turf_thin(p, fine, lush);
	turf = mix(turf, sand * 0.82, thin * 0.75);
	// Small flower heads in drifts.
	vec2 cell = floor(p * 6.0);
	float bloom = step(1.0 - 0.10 * flowers, hash(cell)) * smoothstep(0.52, 0.70, noise(p * 0.24 + 31.0));
	bloom *= 1.0 - smoothstep(0.10, 0.26, length(fract(p * 6.0) - 0.5));
	vec3 petal = hash(cell + 3.0) > 0.45 ? vec3(0.82, 0.78, 0.62) : (hash(cell + 9.0) > 0.5 ? vec3(0.80, 0.52, 0.06) : vec3(0.55, 0.20, 0.42));
	turf = mix(turf, petal, bloom);
	// Soil and fallen leaves, soft-edged and ragged.
	vec3 soil = texture(litter_albedo, p * 0.46).rgb * (0.75 + 0.35 * patchy);
	float under = smoothstep(0.12, 0.75, wear.r + (fine - 0.5) * 0.55);
	turf = mix(turf, soil, under * 0.82);
	float path = smoothstep(0.10, 0.80, wear.g + (fine - 0.5) * 0.45);
	turf = mix(turf, mix(sand * 0.80, soil, 0.30), path * 0.85);
	vec3 ground = mix(sand, turf, turfed);
	// Shell grit and pebbles on the open beach.
	float grit = step(1.0 - 0.045 * shells, hash(floor(p * 19.0))) * (1.0 - turfed);
	grit *= 1.0 - smoothstep(0.14, 0.34, length(fract(p * 19.0) - 0.5));
	ground = mix(ground, hash(floor(p * 19.0) + 5.0) > 0.45 ? sand * 1.45 : sand * 0.35, grit);
	// Water line: glossy wet sand, a damp margin above it, then a line of drift bits.
	float lap = (noise(p * 0.5) - 0.5) * 0.16 + (noise(p * 2.0) - 0.5) * 0.05;
	float wet = 1.0 - smoothstep(0.20, 0.32, at.y + lap);
	float damp = 1.0 - smoothstep(0.48, 0.60, at.y + lap * 1.4);
	ground *= mix(1.0, 0.70, damp) * mix(1.0, 0.68, wet);
	float wrack = (1.0 - smoothstep(0.02, 0.07, abs(at.y + lap * 1.6 - 0.70))) * smoothstep(0.46, 0.72, noise(p * 3.3)) * smoothstep(0.40, 0.70, noise(p * 17.0) * 0.6 + noise(p * 41.0) * 0.4);
	ground = mix(ground, vec3(0.10, 0.075, 0.04), wrack * 0.9);
	ALBEDO = ground;
	// Wind ripples on open dry sand.
	float open = (1.0 - turfed) * (1.0 - damp);
	float ripple = sin(dot(p, vec2(9.0, 5.5)) + noise(p * 0.9) * 7.0);
	// The lawn picture is turned on the ground, so its slopes are turned back.
	vec3 turf_bump = texture(turf_normal, lawn).rgb;
	turf_bump.xy = (transpose(turn) * (turf_bump.xy * 2.0 - 1.0)) * 0.5 + 0.5;
	vec3 bump = mix(texture(sand_normal, p * 0.42).rgb, mix(texture(litter_normal, p * 0.46).rgb, turf_bump, 1.0 - max(under, path)), turfed);
	bump.xy += vec2(0.85, 0.52) * ripple * 0.05 * open;
	NORMAL_MAP = bump; NORMAL_MAP_DEPTH = mix(0.8, 1.0, turfed);
	ROUGHNESS = mix(mix(0.95, 0.70, damp), 0.28, wet);
	SPECULAR = mix(0.2, 0.5, wet);
	float sunk = 1.0 - smoothstep(-0.35, 0.05, at.y);
	float net = sunk > 0.01 ? caustic_web(at.xz * 0.16, TIME * 0.5) * sunk * (1.0 - night_glow) : 0.0;
	EMISSION = ALBEDO * net * 1.4;
}
