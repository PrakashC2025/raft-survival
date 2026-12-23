shader_type spatial;
// Leaf clusters for the planted tree species (mango, kapok, bamboo).
// Each card holds a small twig of leaves drawn in the shader, so a canopy of a
// few hundred cards reads as thousands of individual leaves without textures.
// COLOR.rgb tints each card, COLOR.a is how freely it moves in the wind.
render_mode cull_disabled, diffuse_lambert_wrap;
#include "res://shaders/wind.gdshaderinc"

uniform vec3 leaf_color : source_color = vec3(0.13, 0.30, 0.09);
uniform vec3 leaf_young_color : source_color = vec3(0.36, 0.50, 0.16);
uniform float leaf_width = 0.11;
uniform float leaf_length = 0.46;
uniform int leaves_per_card = 6;
uniform float gloss = 0.45;
uniform float wind_strength = 0.06;
uniform float tree_height = 6.0;
// A drawn spray of some thirty leaves (tools/generate_foliage_textures.py).
// Without one the shader draws its own simple leaves (bamboo).
uniform bool has_spray = false;
uniform sampler2D spray : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 flush_color : source_color = vec3(0.50, 0.24, 0.13);
// Living light: how strongly the leaves shine once it is dark.
uniform vec3 glow_color : source_color = vec3(0.0);
uniform float glow_strength = 0.0;
varying vec4 card_color;
varying float flush;
varying vec3 at_world;

void vertex() {
	card_color = COLOR;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	flush = UV2.x;
	at_world = wp;
	float phase = dot(NODE_POSITION_WORLD.xz, vec2(0.31, 0.23));
	float strength = clamp(length(world_wind) * 0.38, 0.25, 2.4);
	float gust = wind_gust(wp.xz) * strength;
	// Branches move with the gust that is over them; leaves shiver on top.
	float sway = sin(TIME * 1.3 + phase + wp.y * 0.35 + wp.x * 0.4) * (0.35 + gust);
	float flutter = sin(TIME * (5.0 + fract(phase) * 3.0) + dot(wp, vec3(3.1, 1.7, 2.3))) * (0.10 + gust * 0.45);
	float w = wind_strength * COLOR.a;
	vec3 off = vec3(world_wind.x, 0.0, world_wind.y) / max(length(world_wind), 0.001) * (sway + gust * 0.8) * w;
	off += vec3(flutter, flutter * 0.5, -flutter) * w;
	float high = max(0.0, VERTEX.y / tree_height);
	off.xz += tree_lean(NODE_POSITION_WORLD.xz) * high * high;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * off;
}

float leaf(vec2 p, vec2 base, float ang, float len, float wid, out float along) {
	vec2 d = p - base;
	float c = cos(ang);
	float s = sin(ang);
	vec2 q = vec2(c * d.x + s * d.y, -s * d.x + c * d.y);
	along = q.y / len;
	if (along < 0.0 || along > 1.0) {
		return 0.0;
	}
	float half_w = wid * pow(sin(3.14159 * pow(along, 0.75)), 0.9);
	return 1.0 - smoothstep(half_w * 0.82, half_w, abs(q.x));
}

void fragment() {
	if (has_spray) {
		vec4 leafs = texture(spray, UV);
		// Mipmaps thin the leaves out; give the lost cover back with distance.
		float lod = max(0.0, textureQueryLod(spray, UV).x);
		if (leafs.a * (1.0 + lod * 0.32) < 0.5) {
			discard;
		}
		float old = fract(card_color.r * 7.3);
		vec3 leaf = mix(leaf_color, leaf_young_color, leafs.g * 0.55 + leafs.r * 0.22 + old * 0.14) * card_color.rgb;
		leaf = mix(leaf * (0.42 + leafs.r * 0.95), vec3(0.17, 0.12, 0.07), leafs.b);
		leaf = mix(leaf, flush_color * (0.45 + leafs.r * 0.85), flush * 0.62);
		if (glow_strength > 0.0) {
			// Light travels slowly outward along the cords and leaves.
			float wave = 0.55 + 0.45 * sin(at_world.y * 2.6 + TIME * 0.9 + at_world.x * 0.7 + at_world.z * 0.5);
			float bead = smoothstep(0.35, 0.95, leafs.g + leafs.r * 0.35);
			EMISSION = glow_color * glow_strength * night_glow * wave * (0.10 + 0.90 * bead);
		}
		ALBEDO = leaf;
		// Crown normals already face outward; a back side must not turn dark.
		NORMAL = normalize(mix(NORMAL * (FRONT_FACING ? 1.0 : -1.0), vec3(0.0, 0.0, 1.0), 0.18));
		// The underside is lit by sky and ground around it, never by nothing.
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.42));
		ROUGHNESS = mix(0.62, 0.48, gloss) + leafs.b * 0.3;
		SPECULAR = 0.08;
		BACKLIGHT = leaf * vec3(1.0, 1.25, 0.45) * (1.0 - leafs.b);
	} else {
	vec2 p = vec2(UV.x, 1.0 - UV.y);
	float cover = 0.0;
	float vein = 0.0;
	float pos_along = 0.0;
	float shade = 0.0;
	int count = clamp(leaves_per_card, 1, 9);
	for (int i = 0; i < count; i++) {
		float fi = float(i);
		float t = (fi + 0.5) / float(count);
		vec2 base = vec2(0.5, 0.04 + t * 0.36);
		float side = mod(fi, 2.0) * 2.0 - 1.0;
		float ang = side * (0.55 + 0.35 * (1.0 - t)) + sin(fi * 2.7) * 0.12;
		float along;
		float m = leaf(p, base, ang, leaf_length * (0.75 + 0.35 * t), leaf_width, along);
		if (m > cover) {
			cover = m;
			pos_along = along;
			shade = fract(sin(fi * 12.9898) * 43758.5);
		}
	}
	// Tip leaf continues the twig.
	float tip_along;
	float tip = leaf(p, vec2(0.5, 0.42), 0.0, leaf_length * 1.05, leaf_width * 1.05, tip_along);
	if (tip > cover) {
		cover = tip;
		pos_along = tip_along;
		shade = 0.5;
	}
	// Twig stem.
	float stem = (1.0 - smoothstep(0.006, 0.012, abs(p.x - 0.5))) * step(p.y, 0.46);
	if (max(cover, stem) < 0.5) {
		discard;
	}
	vec3 base_col = mix(leaf_color, leaf_young_color, pos_along * 0.35 + shade * 0.25);
	base_col *= card_color.rgb;
	if (stem > cover) {
		base_col = vec3(0.24, 0.18, 0.10);
	}
	ALBEDO = base_col * (0.88 + 0.16 * shade);
	ROUGHNESS = 1.0 - gloss;
	SPECULAR = 0.35 + gloss * 0.3;
	BACKLIGHT = base_col * vec3(0.55, 0.75, 0.30);
	}
}
