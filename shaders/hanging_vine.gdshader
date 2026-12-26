shader_type spatial;
// A vine is a pendulum: still where it holds on, freest at its end. UV.y runs
// from the branch (0) to the tip (1); INSTANCE_CUSTOM.x is a private phase.
render_mode cull_disabled, diffuse_burley;
#include "res://shaders/wind.gdshaderinc"
uniform vec3 stem_color : source_color = vec3(0.38, 0.31, 0.19);
uniform vec3 leaf_color : source_color = vec3(0.22, 0.44, 0.13);
varying float leafy;
varying float tone;

void vertex() {
	leafy = COLOR.g; tone = COLOR.r;
	float drop = UV2.y;
	float size = length(MODEL_MATRIX[1].xyz);
	vec2 root = MODEL_MATRIX[3].xz;
	float phase = INSTANCE_CUSTOM.x * 6.2831853;
	float own = 2.2 / sqrt(max(size, 0.4));                  // long vines swing slower
	float strength = length(world_wind);
	float gust = wind_gust(root);
	vec2 way = world_wind / max(strength, 0.001);
	float reach = size * min(0.02 + strength * 0.022 * (0.3 + gust), 0.45);
	float swing = sin(TIME * own + phase - drop * 0.9) + 0.35 * sin(TIME * own * 1.62 + phase * 2.3);
	vec2 off = way * reach * (0.7 + swing * 0.55) + vec2(-way.y, way.x) * reach * 0.45 * sin(TIME * own * 0.83 + phase * 1.9);
	vec3 world = vec3(off.x, 0.0, off.y) * drop * drop;
	world.y = dot(world.xz, world.xz) * 0.5 / max(size, 0.4);
	world += vec3(sin(TIME * 7.0 + drop * 40.0 + phase), 0.0, cos(TIME * 6.1 + drop * 33.0)) * 0.012 * leafy * (0.3 + gust);
	world *= 1.0 - step(0.5, INSTANCE_CUSTOM.z);              // lying on the ground: still
	VERTEX += inverse(mat3(MODEL_MATRIX)) * world;
}

void fragment() {
	if (leafy > 0.5) {
		vec2 p = UV * 2.0 - 1.0;
		// Heart-shaped leaf with a pale midrib.
		float edge = abs(p.x) - (1.0 - p.y * p.y) * (0.72 - 0.35 * p.y);
		if (edge > 0.0) { discard; }
		float rib = 1.0 - smoothstep(0.0, 0.07, abs(p.x)) ;
		float side = smoothstep(0.75, 1.0, sin((p.y + abs(p.x) * 0.8) * 16.0));
		ALBEDO = leaf_color * (0.7 + tone * 0.7) * (1.0 + rib * 0.5 + side * 0.14);
		BACKLIGHT = leaf_color * vec3(0.9, 1.3, 0.4);
		ROUGHNESS = 0.42; SPECULAR = 0.45;
	} else {
		float twist = sin(UV.x * 12.0 + UV2.y * 90.0);
		ALBEDO = stem_color * (0.8 + 0.25 * twist);
		ROUGHNESS = 0.9;
	}
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
