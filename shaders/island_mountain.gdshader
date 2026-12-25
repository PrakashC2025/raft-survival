shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/surface_kit.gdshaderinc"

// Shared 1K CC0 scan, projected in world space without stretched cliff UVs.
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_arm : filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_height : filter_linear_mipmap, repeat_enable;
uniform float texture_scale = 0.48;
varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 wn = normalize(world_normal);
	vec3 weights = pow(abs(wn), vec3(4.0));
	weights /= max(weights.x + weights.y + weights.z, 0.001);
	vec3 p = world_pos * texture_scale;
	// Relief walked on the face the rock mostly shows.
	float walk = relief_share(distance(CAMERA_POSITION_WORLD, world_pos), 12.0);
	float hollow = 1.0;
	if (walk > 0.01) {
		vec3 to_eye = normalize(CAMERA_POSITION_WORLD - world_pos);
		float lod = log2(max(distance(CAMERA_POSITION_WORLD, world_pos) * 0.45, 1.0));
		float deep = 0.055 * texture_scale * walk;
		vec2 at;
		if (weights.y > max(weights.x, weights.z)) { at = parallax_walk(rock_height, p.xz, vec3(to_eye.x, to_eye.z, abs(to_eye.y)), deep, lod); p.xz = at; }
		else if (weights.x > weights.z) { at = parallax_walk(rock_height, p.zy, vec3(to_eye.z, to_eye.y, abs(to_eye.x)), deep, lod); p.zy = at; }
		else { at = parallax_walk(rock_height, p.xy, vec3(to_eye.x, to_eye.y, abs(to_eye.z)), deep, lod); p.xy = at; }
		hollow = mix(1.0, smoothstep(-0.15, 0.55, texture(rock_height, at).r), walk);
	}
	vec3 colour = texture(rock_albedo, p.zy).rgb * weights.x
		+ texture(rock_albedo, p.xz).rgb * weights.y
		+ texture(rock_albedo, p.xy).rgb * weights.z;
	vec3 arm = texture(rock_arm, p.zy).rgb * weights.x
		+ texture(rock_arm, p.xz).rgb * weights.y
		+ texture(rock_arm, p.xy).rgb * weights.z;
	vec3 nx = texture(rock_normal, p.zy).xyz * 2.0 - 1.0;
	vec3 ny = texture(rock_normal, p.xz).xyz * 2.0 - 1.0;
	vec3 nz = texture(rock_normal, p.xy).xyz * 2.0 - 1.0;
	vec3 detail = normalize(vec3(nx.z * sign(wn.x), nx.y, nx.x) * weights.x
		+ vec3(ny.x, ny.z * sign(wn.y), ny.y) * weights.y
		+ vec3(nz.x, nz.y, nz.z * sign(wn.z)) * weights.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(wn, detail, 0.48)), 0.0)).xyz);
	// Sculpted rocks (models/rocks) carry openness, worn edges and cracks in COLOR;
	// a second, larger reading of the scan hides its repeat.
	vec3 far_read = texture(rock_albedo, (weights.y > 0.5 ? p.xz : (weights.x > weights.z ? p.zy : p.xy)) * 0.23 + 0.37).rgb;
	colour *= 0.55 + far_read * 1.15;
	float worn = 1.0 - COLOR.g;
	float crack = 1.0 - COLOR.b;
	// Weathered brown cliff rock (owner's reference): keep the mineral colour,
	// darken it, and let ledges and tops carry dense green growth.
	float grey = dot(colour, vec3(0.3, 0.59, 0.11));
	colour = mix(vec3(grey) * vec3(0.92, 0.88, 0.82), colour, 0.6) * vec3(0.56, 0.50, 0.44);
	colour = mix(colour, colour * 1.55 + 0.035, worn * 0.75) * (1.0 - crack * 0.62);
	float streak = 0.5 + 0.5 * sin(world_pos.y * 3.1 + sin(world_pos.x * 0.7 + world_pos.z * 0.5) * 2.0);
	colour *= 0.86 + 0.18 * streak * (1.0 - weights.y);
	float growth_noise = sin(world_pos.x * 0.8 + sin(world_pos.z * 1.1)) * 0.5 + 0.5;
	float moss = smoothstep(0.45, 0.82, wn.y) * smoothstep(0.05, 0.6, growth_noise + (wn.y - 0.6));
	moss *= smoothstep(0.6, 1.8, world_pos.y); // the splash zone stays bare rock
	vec3 forest = vec3(0.075, 0.13, 0.055) * (0.8 + 0.4 * growth_noise);
	// Soaked stone: water fills the pores (darker, richer colour) and lies over
	// them as a smooth clear coat that mirrors sky and sun.
	float wet = clamp(max(sea_film(world_pos, 1.35), rain_wet * smoothstep(0.1, 0.8, wn.y) * 0.9), 0.0, 1.0);
	float pool = wet * smoothstep(0.35, 0.9, 1.0 - COLOR.b + (1.0 - COLOR.r) * 0.6);
	ALBEDO = mix(colour, forest, moss * 0.85) * mix(vec3(0.92), vec3(0.42, 0.44, 0.45), wet);
	ALBEDO *= mix(0.42, 1.0, COLOR.r) * mix(0.45, 1.0, hollow);
	AO = mix(0.65, 1.0, arm.r) * COLOR.r;
	ROUGHNESS = mix(clamp(arm.g, 0.72, 0.98), 0.30, wet);
	SPECULAR = mix(0.25, 0.5, wet);
	CLEARCOAT = wet * (0.55 + 0.45 * pool) * step(0.25, visual_tier);
	CLEARCOAT_ROUGHNESS = mix(0.16, 0.04, pool);
	if (world_pos.y < -0.05 && world_pos.y > -20.0) {
		CLEARCOAT = 0.0;
		EMISSION = ALBEDO * caustic_light(world_pos, TIME * 0.45) * smoothstep(-0.05, -0.35, world_pos.y) * (0.25 + 0.75 * smoothstep(-0.1, 0.7, wn.y)) * exp(world_pos.y * 0.05) * (1.0 - night_glow) * 2.2;
	}
}