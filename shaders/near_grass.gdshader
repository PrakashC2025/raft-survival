shader_type spatial;
// Short living turf round the survivor (near_grass.gd). Solid blades, no cut-out
// texture: cheap to fill on a phone. Colour comes from the soil it stands on.
render_mode cull_disabled, skip_vertex_transform;
#include "res://shaders/wind.gdshaderinc"
#include "res://shaders/turf.gdshaderinc"
uniform vec3 island = vec3(0.0);
uniform vec3 feet = vec3(0.0, -100.0, 0.0);   // where the survivor stands
uniform float reach = 9.0;
uniform bool jungle = false;
uniform vec3 turf_tint = vec3(1.0);
uniform vec3 dry_tint = vec3(1.3, 1.1, 0.7);
uniform float lush : hint_range(0.0, 1.0) = 0.7;
uniform sampler2D worn : hint_default_black, filter_linear, repeat_disable;
uniform bool use_clearance_mask = false;
uniform sampler2D clearance_mask : filter_nearest, repeat_disable, hint_default_black;
uniform vec4 clearance_bounds = vec4(0.0, 0.0, 16.0, 16.0);
varying vec3 tone;
varying float up_blade;
void vertex() {
	// COLOR.r: 0 at the root, 1 at the tip. CUSTOM: phase, size, colour, bend.
	up_blade = COLOR.r;
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 p = root.xz - island.xz;
	float height = root.y - island.y;
	float fine = noise(p * 1.9);
	float patchy = noise(p * 0.33 + 4.0);
	float grown;
	if (jungle) {
		vec2 cover = jungle_cover(p, height);
		grown = cover.x * cover.y;
		tone = vec3(0.70 + 0.75 * noise(p * 0.37 + 9.0));
	} else {
		vec4 wear = textureLod(worn, p / 84.0 + 0.5, 0.0);
		grown = turf_line(p, height, fine) * (1.0 - turf_thin(p, fine, lush) * 0.85);
		grown *= 1.0 - smoothstep(0.15, 0.65, max(wear.r, wear.g) + (fine - 0.5) * 0.45);
		tone = turf_tone(p, noise(p * 0.07 + 11.0), patchy, fine, lush, dry_tint) * turf_tint;
	}
	if (use_clearance_mask) {
		vec2 cut = (root.xz - clearance_bounds.xy) / (clearance_bounds.zw * 2.0) + 0.5;
		if (all(greaterThanEqual(cut, vec2(0.0))) && all(lessThanEqual(cut, vec2(1.0)))) grown *= 1.0 - step(0.5, textureLod(clearance_mask, cut, 0.0).r) * 0.85;
	}
	// It sinks into the painted lawn towards the edge instead of ending in a ring.
	float far = distance(root.xz, feet.xz);
	float size = smoothstep(0.06, 0.55, grown) * (1.0 - smoothstep(reach * 0.55, reach, far));
	size *= mix(0.62, 1.30, INSTANCE_CUSTOM.y) * mix(0.70, 1.30, patchy);
	vec3 at = (MODEL_MATRIX * vec4(VERTEX * vec3(sqrt(size), size, sqrt(size)), 1.0)).xyz;
	// Gusts run over the lawn as moving waves; every blade shivers on its own.
	float tall = VERTEX.y * size;
	float bend = up_blade * up_blade;
	vec2 way = normalize(world_wind + vec2(0.0001, 0.0));
	float strength = clamp(length(world_wind) * 0.30, 0.35, 2.2);
	float gust = wind_gust(root.xz * 2.2);
	float ripple = sin(dot(root.xz, way) * 2.6 - TIME * 3.4 + INSTANCE_CUSTOM.x * 1.6);
	float shiver = sin(TIME * (5.0 + INSTANCE_CUSTOM.x * 4.0) + INSTANCE_CUSTOM.x * 40.0);
	float lean = (0.20 + gust * 0.55 + ripple * 0.20) * strength;
	at.xz += (way * lean + vec2(-way.y, way.x) * shiver * 0.10 * strength) * tall * bend * 1.1;
	at.y -= lean * lean * tall * bend * 0.28;
	// Feet press it down and aside.
	vec2 away = root.xz - feet.xz;
	float press = (1.0 - smoothstep(0.16, 0.55, length(away))) * (1.0 - smoothstep(0.5, 1.1, abs(root.y - feet.y)));
	at.xz += normalize(away + vec2(0.001)) * press * tall * up_blade * 0.9;
	at.y -= press * tall * 0.72;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	// Lit mostly like the ground it covers, with a little of its own side.
	vec3 own = (MODEL_NORMAL_MATRIX * NORMAL);
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(mix(own, vec3(0.0, 1.0, 0.0), 0.72)));
	vec3 straw = vec3(1.75, 1.35, 1.9);
	tone *= mix(vec3(0.86, 0.96, 0.85), vec3(1.14, 1.08, 1.0), INSTANCE_CUSTOM.z);
	tone *= mix(vec3(1.0), straw, step(0.90, fract(INSTANCE_CUSTOM.z * 7.31)));
	tone *= 1.0 + gust * bend * 0.22;
}
void fragment() {
	vec3 root_colour = vec3(0.060, 0.080, 0.017);
	vec3 tip_colour = vec3(0.128, 0.156, 0.040);
	ALBEDO = mix(root_colour * 0.85, tip_colour, smoothstep(0.0, 0.95, up_blade)) * tone;
	// The engine turns the normal over on a back face; a blade is lit from the sky either way.
	NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	ROUGHNESS = 0.62;
	SPECULAR = 0.22 * up_blade;
	BACKLIGHT = ALBEDO * 0.55 * up_blade;
}
