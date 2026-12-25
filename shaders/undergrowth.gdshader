shader_type spatial;
#include "res://shaders/leaf_lod.gdshaderinc"
// Forest-floor plants drawn in blocks: grass blades (plain) or textured fronds.
// COLOR.r is how far along the blade a point is; it bends with the shared wind
// and leans away from the survivor's feet.
render_mode cull_disabled, diffuse_lambert_wrap, shadows_disabled;
#include "res://shaders/wind.gdshaderinc"
uniform bool frond = false;
uniform sampler2D spray : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 low_color : source_color = vec3(0.17, 0.29, 0.08);
uniform vec3 tip_color : source_color = vec3(0.52, 0.63, 0.24);
uniform float bend = 0.10;
uniform vec3 feet = vec3(0.0, -999.0, 0.0);
uniform float glow = 0.0;
varying float up_blade;
varying float step_near;
varying vec4 own;

void vertex() {
	up_blade = COLOR.r;
	own = INSTANCE_CUSTOM;
	vec3 root = MODEL_MATRIX[3].xyz;
	float strength = clamp(length(world_wind) * 0.35, 0.2, 2.2);
	float gust = wind_gust(root.xz);
	vec2 way = world_wind / max(length(world_wind), 0.001);
	float k = up_blade * up_blade;
	vec2 off = way * (gust * 0.9 + sin(TIME * (2.2 + own.x) + own.y * 6.28) * 0.35) * bend * strength;
	off += vec2(sin(TIME * 5.3 + own.z * 6.28), cos(TIME * 4.7 + own.x * 6.28)) * bend * 0.12 * strength;
	vec2 away = root.xz - feet.xz;
	float near = (1.0 - smoothstep(0.15, 0.85, length(away))) * step(abs(root.y - feet.y), 1.2);
	step_near = 1.0 - smoothstep(0.3, 2.6, length(away));
	off += normalize(away + vec2(0.001)) * near * 0.30;
	vec3 world = vec3(off.x, -near * 0.16, off.y) * k;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * world;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.6));
}

void fragment() {
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	// Both faces take the sky like the ground they stand on.
	vec3 sky = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, sky, 0.65));
	float age = 0.80 + own.w * 0.35;
	vec3 leaf;
	if (frond) {
		vec4 t = texture(spray, UV);
		if (t.a * (1.0 + max(0.0, LEAF_LOD(spray, UV)) * 0.35) < 0.45) { discard; }
		leaf = mix(low_color, tip_color, up_blade * 0.45 + t.g * 0.4) * (0.35 + t.r * 1.0);
		leaf = mix(leaf, vec3(0.12, 0.09, 0.04), t.b * 0.7);
	} else {
		leaf = mix(low_color, tip_color, up_blade * up_blade);
		leaf = mix(leaf, vec3(0.36, 0.30, 0.13), smoothstep(0.80, 0.95, own.z) * up_blade * 0.7);
	}
	ALBEDO = leaf * age * mix(0.45, 1.0, smoothstep(0.0, 0.45, up_blade));
	ROUGHNESS = 0.72; SPECULAR = 0.18;
	BACKLIGHT = leaf * vec3(0.7, 0.9, 0.35);
	if (glow > 0.0) {
		float breath = 0.55 + 0.45 * sin(TIME * 0.8 + own.y * 6.28);
		EMISSION = mix(vec3(0.05, 0.75, 0.42), vec3(0.25, 0.65, 1.0), step(0.72, own.x)) * glow * night_glow
			* up_blade * up_blade * (0.22 * breath + 1.3 * step_near);
	}
}
