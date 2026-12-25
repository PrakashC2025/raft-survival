shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Shafts of sunlight, under water and between the trees. A fixed pool of soft
// ribbons stands in the world (each wraps round the eye when left behind) and
// leans along the light. No screen or depth reads; the ribbon's own ends fade.
global uniform vec3 sun_way;
global uniform vec3 sun_tint;
uniform vec3 box = vec3(26.0, 0.0, 26.0);   // the patch they fill round the eye
uniform float top = 0.0;                    // world height where they start
uniform float reach = 16.0;                 // length
uniform float wide = 1.1;
uniform float strength = 0.0;
uniform bool under_water = true;
uniform vec3 colour = vec3(0.30, 0.62, 0.58);
varying float seen;
varying flat vec4 luck;

void vertex() {
	luck = INSTANCE_CUSTOM;
	vec3 eye = CAMERA_POSITION_WORLD;
	// Entering the water, light bends toward straight down.
	vec3 way = under_water ? normalize(vec3(sun_way.x, max(sun_way.y, 0.05) + 1.35, sun_way.z)) : normalize(vec3(sun_way.x, max(sun_way.y, 0.16), sun_way.z));
	vec2 home = luck.xy * box.xz;
	vec2 at = eye.xz + mod(home - eye.xz, box.xz) - box.xz * 0.5;
	vec3 middle = vec3(at.x, top - way.y * reach * 0.5, at.y);
	vec3 across = normalize(cross(way, eye - middle) + vec3(0.0001));
	float girth = wide * (0.45 + luck.z * 1.3);
	float down = 0.5 - UV.y;    // +0.5 at the top
	vec3 world = middle + way * down * reach + across * VERTEX.x * girth * (1.0 + (0.5 - down) * 0.6);
	float range = distance(at, eye.xz);
	seen = smoothstep(box.x * 0.5, box.x * 0.34, range) * smoothstep(girth * 0.5, girth * 1.6 + 0.8, range);
	// Air and water scatter mostly forward: shafts show against the light.
	vec3 look = normalize(world - eye);
	float toward = max(dot(look, way), 0.0);
	seen *= under_water ? 0.45 + 0.75 * toward : 0.12 + 1.25 * pow(max(dot(look, sun_way), 0.0), 3.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float edge = pow(max(1.0 - abs(UV.x - 0.5) * 2.0, 0.0), 2.0);
	// Threads inside the shaft wander as waves and leaves move above it.
	float threads = 0.55 + 0.45 * sin(UV.x * (9.0 + luck.w * 7.0) + TIME * (0.5 + luck.w * 0.5) + luck.x * 40.0) * sin(UV.x * 21.0 - TIME * 0.7 + luck.y * 30.0);
	float pulse = 0.55 + 0.45 * sin(TIME * (0.35 + luck.z * 0.4) + luck.w * 25.0);
	float ends = smoothstep(0.0, under_water ? 0.06 : 0.22, UV.y) * (1.0 - smoothstep(under_water ? 0.25 : 0.55, 1.0, UV.y));
	ALBEDO = colour * sun_tint;
	ALPHA = clamp(edge * threads * pulse * ends * seen * strength, 0.0, 1.0);
}
