shader_type spatial;
#include "res://shaders/surface_kit.gdshaderinc"
// Thousand-year-old granite that was under sand and sea: three-way projected
// rock photo, warm lichen, black rain streaks, moss where it stays damp, and
// sand lying on every ledge and drifting up the walls near the ground.
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_map : filter_linear, repeat_enable;
uniform float ground = 3.4;        // world height of the sand around the walls
uniform float baked_ao = 1.0;
varying vec3 at;
varying vec3 facing;

// Smooth value noise read from a small ready-made picture (32 cells across):
// one cheap lookup in place of four sines, which phones pay for on every pixel.
float noise(vec2 p) { return textureLod(noise_map, p * 0.03125, 0.0).r; }

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 w = pow(abs(facing), vec3(6.0)); w /= w.x + w.y + w.z;
	vec3 p = at * 0.42;
	vec3 rock = texture(rock_albedo, p.zy).rgb * w.x + texture(rock_albedo, p.xz).rgb * w.y + texture(rock_albedo, p.xy).rgb * w.z;
	float tone = dot(rock, vec3(0.30, 0.55, 0.15));
	vec3 fine = at * 1.9;
	float detail = dot(texture(rock_albedo, w.y > 0.5 ? fine.xz : (w.x > w.z ? fine.zy : fine.xy)).rgb, vec3(0.34));
	float big = noise(at.xz * 0.35 + at.y * 0.5);
	vec3 granite = mix(vec3(0.190, 0.145, 0.100), vec3(0.310, 0.245, 0.170), big) * (0.25 + tone * 1.0 + detail * 0.85);
	// Rain has run down the vertical faces for centuries.
	float along = facing.x * at.z - facing.z * at.x + at.x * 0.3;
	float streak = noise(vec2(along * 3.1, at.y * 0.22)) * noise(vec2(along * 9.0, at.y * 0.5));
	granite *= mix(1.0, 0.42, smoothstep(0.22, 0.55, streak) * (1.0 - w.y));
	float lichen = smoothstep(0.62, 0.80, noise(at.xy * 2.3 + at.z * 1.7) * 0.7 + noise(at.zy * 7.0) * 0.3);
	granite = mix(granite, vec3(0.46, 0.44, 0.28), lichen * 0.45);
	float ao = mix(1.0, COLOR.r, baked_ao);
	float moss = smoothstep(0.45, 0.75, noise(at.xz * 1.1 + at.y) + (1.0 - ao) * 0.55) * (1.0 - smoothstep(4.0, 14.0, at.y - ground));
	granite = mix(granite, vec3(0.060, 0.085, 0.026) * (0.5 + tone + detail), moss * 0.55);
	vec3 sand = texture(sand_albedo, at.xz * 0.33).rgb * vec3(0.70, 0.64, 0.56);
	float ledge = smoothstep(0.55, 0.90, facing.y) * (0.35 + 0.65 * smoothstep(0.35, 0.65, noise(at.xz * 1.9)));
	ledge *= 1.0 - smoothstep(5.0, 15.0, at.y - ground) * 0.75;
	float drift = 1.0 - smoothstep(0.05, 0.75, at.y - ground - noise(at.xz * 1.3) * 0.65 - noise(at.xz * 6.0) * 0.12);
	float dry = max(ledge, drift);
	ALBEDO = mix(granite, sand, dry);
	vec3 bump = texture(rock_normal, w.y > 0.5 ? p.xz : (w.x > w.z ? p.zy : p.xy)).rgb;
	NORMAL_MAP = bump; NORMAL_MAP_DEPTH = mix(1.1, 0.25, dry);
	ROUGHNESS = mix(0.80 - moss * 0.1, 0.95, dry);
	SPECULAR = 0.32;
	EMISSION = rim_light(NORMAL, VIEW, facing.y, 0.10) * ao;
	AO = ao; AO_LIGHT_AFFECT = 0.35;
}
