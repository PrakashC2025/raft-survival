shader_type spatial;
// Bark for the planted tree species. UV.x runs around the stem, UV.y along it
// in metres. ring_count > 0 draws bamboo nodes instead of furrowed bark.
render_mode diffuse_burley;
#include "res://shaders/wind.gdshaderinc"

uniform vec3 bark_color : source_color = vec3(0.33, 0.26, 0.19);
uniform vec3 bark_dark : source_color = vec3(0.17, 0.13, 0.10);
uniform float furrows = 14.0;
uniform float ring_spacing = 0.0;
uniform float gloss = 0.0;
uniform float tree_height = 6.0;
uniform float lichen_amount = 0.40;
uniform vec3 glow_color : source_color = vec3(0.0);
uniform sampler2D bark_tone : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

void vertex() {
	// The same lean as the leaves, so branches and crown stay together.
	float high = max(0.0, VERTEX.y / tree_height);
	vec2 lean = tree_lean(NODE_POSITION_WORLD.xz) * high * high;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(lean.x, 0.0, lean.y);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec3 col = bark_color * COLOR.rgb;
	if (ring_spacing > 0.0) {
		float r = fract(UV.y / ring_spacing);
		float node = 1.0 - smoothstep(0.0, 0.045, min(r, 1.0 - r));
		float streak = noise(vec2(UV.x * 40.0, UV.y * 2.0));
		col *= 0.92 + 0.12 * streak;
		col = mix(col, col * vec3(0.78, 0.72, 0.5), node);
		ROUGHNESS = 0.45 - gloss * 0.2;
	} else {
		vec2 p = vec2(UV.x * max(1.0, floor(furrows / 7.0)), UV.y * 0.62);
		float tone = texture(bark_tone, p).r;
		float broad = noise(vec2(UV.x * 5.0, UV.y * 0.9));
		col = mix(bark_dark * 0.55, col, tone) * COLOR.rgb * (0.78 + 0.35 * broad);
		float lichen = smoothstep(0.60, 0.85, noise(vec2(UV.x * 6.0 + 9.0, UV.y * 1.3)) * 0.75 + tone * 0.25);
		col = mix(col, vec3(0.30, 0.33, 0.21), lichen * lichen_amount);
		// Damp green at the foot of the trunk.
		col = mix(col, vec3(0.075, 0.105, 0.035) * (0.5 + tone), (1.0 - smoothstep(0.1, 1.5, UV.y)) * smoothstep(0.35, 0.7, broad) * 0.65);
		NORMAL_MAP = texture(bark_normal, p).rgb;
		NORMAL_MAP_DEPTH = 1.5;
		ROUGHNESS = 0.92;
		if (glow_color.g > 0.01) {
			// Foxfire in the cracks: pulses climb from the roots to the crown.
			float pulse = pow(0.5 + 0.5 * sin(UV.y * 2.2 - TIME * 1.1), 3.0);
			EMISSION = glow_color * night_glow * (1.0 - smoothstep(0.10, 0.34, tone)) * (0.35 + 1.5 * pulse);
		}
	}
	ALBEDO = col;
}
