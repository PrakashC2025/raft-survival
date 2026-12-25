shader_type spatial;
#include "res://shaders/leaf_lod.gdshaderinc"
// Coconut crowns grown by tools/modelling/build_palm_crowns.py, the banana and
// shore tree leaves of coastal_tree_visual.gd, and the seedling fronds.
// grown: COLOR r brightness, g dryness, b open sky, a looseness;
//        UV2 x place along the frond, y the frond's own wind phase.
// card:  the distant crown, a picture baked from the same fronds.
render_mode cull_disabled, diffuse_burley;
#include "res://shaders/wind.gdshaderinc"

uniform vec3 leaf_color : source_color = vec3(0.20, 0.34, 0.12);
uniform vec3 leaf_tip_color : source_color = vec3(0.30, 0.40, 0.17);
uniform bool use_albedo_texture = false;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D card_texture : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.26;
uniform float leaf_radius = 0.52;
uniform float wind_strength = 0.035;
// Held in a hand or lying as a plate: no wind.
uniform bool still = false;
uniform bool grown = false;
uniform bool card = false;
varying float leaf_tip;
varying vec4 leaf_data;
varying vec3 leaf_place;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = dot(NODE_POSITION_WORLD.xz, vec2(0.37, 0.19));
	float strength = clamp(length(world_wind) * 0.38, 0.3, 2.6);
	vec3 way = vec3(world_wind.x, 0.0, world_wind.y) / max(length(world_wind), 0.001);
	leaf_data = COLOR;
	if (grown) {
		// The whole crown leans with the gust, every frond nods on its own long
		// stalk, and the leaflets shiver. Nothing moves where a frond is rooted.
		float along = UV2.x;
		float own = UV2.y * 6.2832 + phase;
		float gust = (0.30 + 0.95 * wind_gust(wp.xz)) * strength;
		float reach = along * along;
		float nod = sin(TIME * (1.05 + UV2.y * 0.5) + own) + 0.35 * sin(TIME * 2.3 + own * 1.7);
		vec3 off = way * (0.75 + 0.45 * nod) * 0.16 * gust * reach;
		off.y += (nod * 0.11 - 0.05 * gust) * gust * reach;
		float shiver = sin(TIME * (5.5 + UV2.y * 3.0) + own * 9.0 + along * 14.0);
		off += vec3(0.5, 1.0, -0.4) * shiver * 0.022 * gust * COLOR.a * (0.3 + along);
		VERTEX += inverse(mat3(MODEL_MATRIX)) * off;
		leaf_tip = along;
		leaf_place = wp;
	} else if (still) {
		leaf_tip = smoothstep(0.03, leaf_radius, length(VERTEX.xz));
		leaf_place = VERTEX;
	} else {
		leaf_tip = smoothstep(0.03, leaf_radius, length(VERTEX.xz));
		leaf_place = VERTEX;
		float gust = (0.35 + 0.9 * wind_gust(wp.xz)) * strength;
		float bend = sin(TIME * 1.45 + phase + length(VERTEX.xz) * 5.0);
		vec3 off = (way * (bend + 0.7) + vec3(0.0, 0.2 * bend, 0.0)) * wind_strength * gust * leaf_tip * leaf_tip;
		VERTEX += inverse(mat3(MODEL_MATRIX)) * off;
		VERTEX.y += sin(TIME * 3.1 + phase + VERTEX.x * 12.0) * 0.009 * leaf_tip;
	}
}

void fragment() {
	vec3 sky_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	if (grown) {
		float bright = leaf_data.r * 1.6;
		float dry = leaf_data.g;
		float open = leaf_data.b;
		float fold = 1.0;
		float stalk = step(1.5, UV.y);
		float tip = UV.x;
		if (card) {
			vec4 pic = texture(card_texture, UV, -0.6);
			// Smaller mips thin the leaflets out; ease the cut a little,
			// but keep the fringe open or a far frond turns into a paddle.
			float lod = max(0.0, LEAF_LOD(card_texture, UV) - 0.6);
			if (pic.a < 0.60 - min(lod, 4.0) * 0.015) {
				discard;
			}
			fold = 0.45 + pic.r * 0.62;
			stalk = pic.g;
			dry = max(dry, pic.b);
			tip = 0.5;
		} else {
			// Pale midrib in the fold, fine ribs along the blade.
			float rib = 1.0 - smoothstep(0.0, 0.10, UV.y);
			fold = 0.90 + 0.10 * sin(UV.y * 34.0) * (1.0 - stalk) + rib * 0.30;
		}
		// Deep green blade, yellower at the tip and on young fronds.
		vec3 green = mix(vec3(0.050, 0.120, 0.018), vec3(0.130, 0.205, 0.030), clamp((bright - 0.72) * 1.1 + tip * 0.22, 0.0, 1.0));
		vec3 straw = mix(vec3(0.190, 0.165, 0.050), vec3(0.150, 0.098, 0.052), smoothstep(0.45, 0.95, dry));
		vec3 blade = mix(green, straw, smoothstep(0.08, 0.62, dry)) * bright * fold;
		vec3 rachis = mix(vec3(0.200, 0.215, 0.055), vec3(0.200, 0.125, 0.060), smoothstep(0.15, 0.8, dry)) * (0.55 + 0.45 * bright);
		vec3 col = mix(blade, rachis, stalk);
		// Deep in the crown little sky reaches the leaves.
		float shade = mix(0.46, 1.0, open);
		ALBEDO = col * shade;
		AO = mix(0.60, 1.0, open);
		AO_LIGHT_AFFECT = 0.30;
		vec3 n = normalize(NORMAL) * (FRONT_FACING ? 1.0 : -1.0);
		NORMAL = normalize(mix(n, sky_up, 0.22));
		// A waxy cuticle: the upper face glints, the pale underside does not.
		ROUGHNESS = mix(FRONT_FACING ? 0.42 : 0.72, 0.88, dry);
		SPECULAR = mix(0.42, 0.10, dry);
		// Sun through the thin blade: clear yellow green, never through a stalk.
		BACKLIGHT = mix(green * vec3(2.2, 2.4, 0.9), straw * 0.7, dry) * bright * shade * (1.0 - stalk);
	} else {
		float radius = length(leaf_place.xz);
		float veins = sin(radius * 165.0 + leaf_place.y * 22.0);
		if (use_albedo_texture) {
			vec4 tex = texture(albedo_texture, UV);
			if (tex.a < alpha_scissor_threshold) {
				discard;
			}
			ALBEDO = tex.rgb * vec3(0.55, 0.70, 0.42);
		} else {
			ALBEDO = mix(leaf_color, leaf_tip_color, leaf_tip * 0.45) * (0.94 + 0.04 * veins);
		}
		vec3 vein_normal = vec3(veins * 0.02, 0.25, 0.0);
		NORMAL = FRONT_FACING ? normalize(NORMAL + vein_normal) : -NORMAL;
		NORMAL = normalize(mix(NORMAL, sky_up, 0.25));
		ROUGHNESS = mix(0.50, 0.72, leaf_tip * 0.7);
		SPECULAR = 0.30;
		BACKLIGHT = ALBEDO * vec3(0.95, 1.20, 0.35);
	}
}
