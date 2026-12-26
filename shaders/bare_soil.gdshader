shader_type spatial;
// Turned earth that thins out into the ground around it. COLOR.a: 1 in the middle.
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_disabled;
varying vec3 at;
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float clod = n(at.xz * 9.0) * 0.6 + n(at.xz * 27.0) * 0.4;
	ALBEDO = mix(vec3(0.085, 0.052, 0.030), vec3(0.20, 0.130, 0.078), clod);
	ROUGHNESS = 1.0;
	ALPHA = smoothstep(0.10, 0.45, COLOR.a + (clod - 0.5) * 0.45);
}
