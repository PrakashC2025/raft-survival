shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A spark: a short bright thread along its own flight, hot at the head. It
// cools white, gold, orange, red and flickers out on the way down.
varying float along;
varying float age;
varying flat float own;
void vertex() {
	along = VERTEX.y / 0.16 + 0.5;
	age = INSTANCE_CUSTOM.y;
	own = fract(INSTANCE_CUSTOM.x * 7.31 + INSTANCE_CUSTOM.z * 3.7);
	VERTEX.xz *= mix(0.25, 1.0, along);
	VERTEX.y *= mix(1.0, 0.35, age);
}
void fragment() {
	float left = clamp(1.0 - age * mix(1.0, 1.9, own), 0.0, 1.0);
	float blink = 0.75 + 0.25 * sin(age * 34.0 + own * 40.0);
	vec3 hot = mix(vec3(1.0, 0.16, 0.02), vec3(1.0, 0.62, 0.20), smoothstep(0.15, 0.6, left));
	hot = mix(hot, vec3(1.0, 0.95, 0.80), smoothstep(0.72, 1.0, left));
	ALBEDO = hot * COLOR.rgb * COLOR.a * smoothstep(0.0, 0.3, left) * blink * mix(0.35, 2.2, along);
}
