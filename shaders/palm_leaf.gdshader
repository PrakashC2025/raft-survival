shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://shaders/wind.gdshaderinc"

uniform vec3 leaf_color : source_color = vec3(0.20, 0.34, 0.12);
uniform vec3 leaf_tip_color : source_color = vec3(0.30, 0.40, 0.17);
uniform bool use_albedo_texture = false;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.26;
uniform float leaf_radius = 0.52;
uniform float wind_strength = 0.035;
// The coconut palm model: fronds leave its crown near (-0.12, 1.15, 0).
uniform bool coconut_crown = false;
varying vec3 leaf_position;
varying float leaf_tip;
varying vec3 crown_seed;

void vertex() {
	leaf_position = VERTEX;
	crown_seed = NODE_POSITION_WORLD * 0.05;
	leaf_tip = smoothstep(0.03, leaf_radius, length(VERTEX.xz));
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = dot(NODE_POSITION_WORLD.xz, vec2(0.37, 0.19));
	float gust = (0.35 + 0.9 * wind_gust(wp.xz)) * clamp(length(world_wind) * 0.38, 0.3, 2.6);
	float bend = sin(TIME * 1.45 + phase + length(VERTEX.xz) * 5.0);
	vec3 way = vec3(world_wind.x, 0.0, world_wind.y) / max(length(world_wind), 0.001);
	vec3 off = (way * (bend + 0.7) + vec3(0.0, 0.2 * bend, 0.0)) * wind_strength * gust * leaf_tip * leaf_tip;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * off;
	VERTEX.y += sin(TIME * 3.1 + phase + VERTEX.x * 12.0) * 0.009 * leaf_tip;
}

void fragment() {
	// Fine cross-veins, waxy cuticle sheen, and rich sunlight transmission through frond surfaces.
	float radius = length(leaf_position.xz);
	float veins = sin(radius * 165.0 + leaf_position.y * 22.0);
	float mottling = sin(leaf_position.x * 19.0) * sin(leaf_position.z * 25.0);
	if (use_albedo_texture) {
		vec4 tex = texture(albedo_texture, UV);
		if (tex.a < alpha_scissor_threshold) {
			discard;
		}
		// Deep waxy green; the raw photograph reads pale under the open sky.
		ALBEDO = tex.rgb * vec3(0.55, 0.70, 0.42);
		if (coconut_crown) {
			// Young upright fronds are lighter; a few low hanging ones have dried.
			vec2 out_from = leaf_position.xz - vec2(-0.12, 0.0);
			float frond = floor((atan(out_from.y, out_from.x) + 3.14159) * 1.75);
			float dead = step(0.76, fract(sin(frond * 91.7 + crown_seed.x * 3.1) * 43758.5453));
			float young = smoothstep(1.16, 1.34, leaf_position.y);
			ALBEDO = mix(ALBEDO, tex.rgb * vec3(0.96, 1.02, 0.46), young);
			float low = 1.0 - smoothstep(0.78, 1.02, leaf_position.y);
			float brown = max(low * dead, (1.0 - smoothstep(0.55, 0.75, leaf_position.y)) * 0.7);
			ALBEDO = mix(ALBEDO, vec3(0.20, 0.12, 0.045) * (0.6 + tex.g), brown);
		}
	} else {
		ALBEDO = mix(leaf_color, leaf_tip_color, leaf_tip * 0.45);
		ALBEDO *= 0.94 + 0.04 * veins + 0.03 * mottling;
	}
	// Micro-grooved leaf veins catching sunlight
	vec3 vein_normal = vec3(veins * 0.08, 1.0, mottling * 0.06);
	NORMAL = FRONT_FACING ? normalize(NORMAL + vein_normal * 0.25) : -NORMAL;
	// Waxy tropical leaf sheen with higher specular glint on sunlit angles
	ROUGHNESS = mix(0.62, 0.80, leaf_tip * 0.7);
	SPECULAR = 0.22;
	// Radiant subsurface chlorophyll transmission when backlit by the sky/sun
	BACKLIGHT = ALBEDO * vec3(0.55, 0.70, 0.22);
}
