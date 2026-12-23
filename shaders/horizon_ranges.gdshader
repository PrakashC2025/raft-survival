shader_type spatial;
// Distant mountain ranges around the horizon, drawn as layered silhouettes that
// fade into sea haze (aerial perspective), with mist at their feet. Unshaded and
// fog-free so it costs the same on phones as on desktops.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform vec3 haze_color = vec3(0.36, 0.43, 0.47);
uniform vec3 rock_color = vec3(0.13, 0.15, 0.165);
uniform float layer_haze : hint_range(0.0, 1.0) = 0.35;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float twilight_factor : hint_range(0.0, 1.0) = 0.0;
uniform float storm_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.8);

varying float height01;
varying vec3 world_pos;

void vertex() {
	height01 = UV2.y;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float relief(vec2 p) { return noise(p) * 0.62 + noise(p * vec2(2.3, 2.1) + 7.3) * 0.38; }

void fragment() {
	// Gullies and ridges: streaks down the slopes so the silhouettes read as rock.
	float a = UV.x;
	// Irregular spurs leaning down the slope, shaded from one side like real relief.
	vec2 slope = vec2(a * 420.0 + height01 * 1.6, height01 * 3.2);
	float here = relief(slope);
	float gully = clamp(0.5 + (here - relief(slope + vec2(0.55, 0.18))) * 1.5, 0.0, 1.0);
	float band = here;
	// Forest on the lower slopes, bare rock toward the crest.
	vec3 ground = mix(rock_color * vec3(0.74, 1.02, 0.80), rock_color, smoothstep(0.35, 0.85, height01 + (here - 0.5) * 0.5));
	vec3 rock = ground * (0.62 + 0.62 * gully + 0.16 * band);
	// Slopes facing the sun catch a little warm light (UV.y holds slope side: -1..1).
	vec3 to_sun = normalize(vec3(sun_dir.x, 0.0, sun_dir.z) + vec3(0.0001, 0.0, 0.0));
	vec3 outward = normalize(vec3(world_pos.x - CAMERA_POSITION_WORLD.x, 0.0, world_pos.z - CAMERA_POSITION_WORLD.z) + vec3(0.0001, 0.0, 0.0));
	float facing = clamp(-dot(outward, to_sun), 0.0, 1.0) * clamp(sun_dir.y * 3.0, 0.0, 1.0);
	rock += sun_color * 0.10 * facing * (0.4 + 0.6 * gully) * (1.0 - storm_amount);
	// Mist pools around the feet of every range; farther layers sink into haze.
	float mist = 1.0 - smoothstep(0.0, 0.42, height01);
	float haze_k = clamp(layer_haze + mist * 0.65 + storm_amount * 0.3, 0.0, 1.0);
	vec3 haze = haze_color;
	vec3 col = mix(rock, haze, haze_k);
	// Dusk warms the haze; night darkens everything toward a deep blue outline.
	// Against a sunset sky the ranges stand as dark violet silhouettes, farther layers paler.
	vec3 dusk = mix(vec3(0.018, 0.012, 0.022), vec3(0.16, 0.08, 0.07), clamp(layer_haze * 0.75 + mist * 0.3, 0.0, 1.0));
	float low_sun = smoothstep(0.32, 0.03, sun_dir.y) * (1.0 - night_factor);
	col = mix(col, dusk, clamp(max(twilight_factor, low_sun) * 1.6, 0.0, 1.0));
	col = mix(col, vec3(0.006, 0.01, 0.018) + haze * 0.03, smoothstep(0.35, 0.9, night_factor));
	ALBEDO = col;
}
