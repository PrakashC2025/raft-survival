shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, specular_disabled;
// The line an edge leaves. It is lit like the
// ground around it, so it looks right by day, at night and under a lamp.
uniform float fade = 1.0;
uniform float soft = 1.0;        // 1 loose ground (a furrow), 0 stone or timber (a thin scratch)
uniform vec3 tint : source_color = vec3(0.42, 0.33, 0.24);
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 c = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(c), hash(c + vec2(1, 0)), f.x), mix(hash(c + vec2(0, 1)), hash(c + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float along = UV2.x;                       // metres from the start
	float ends = smoothstep(0.0, 0.16, UV.x) * smoothstep(1.0, 0.80, UV.x);
	float n = noise(vec2(along * 16.0, UV.y * 5.0));
	float a = (UV.y * 2.0 - 1.0) + (noise(vec2(along * 9.0, 3.0)) - 0.5) * mix(0.10, 0.30, soft);
	float wide = mix(0.16, 0.34, soft) * (0.35 + 0.65 * ends);
	float cut = 1.0 - smoothstep(wide * 0.35, wide, abs(a) + (n - 0.5) * 0.18 * soft);
	// The far wall of the furrow is in shade, the near one less so.
	float wall = cut * mix(1.0, 0.72 + 0.28 * smoothstep(-wide, wide, a), soft);
	float rim = soft * smoothstep(wide * 0.9, wide * 1.3, abs(a)) * (1.0 - smoothstep(0.55, 0.95, abs(UV.y * 2.0 - 1.0))) * n;
	float strength = clamp(wall + rim * 0.34, 0.0, 1.0) * ends * fade;
	ALBEDO = mix(tint * 0.30, tint * 1.05, clamp(rim * 1.4 - wall, 0.0, 1.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	ALPHA = strength * mix(0.75, 0.85, soft);
}
