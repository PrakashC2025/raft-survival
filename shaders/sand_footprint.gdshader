shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, specular_disabled;
// A shoe pressed into sand. It is lit like the ground around it, so it
// is soft by day and almost gone at night instead of glowing.
uniform float fade : hint_range(0.0, 1.0) = 0.0;

float ellipse_sd(vec2 p, vec2 centre, vec2 radius) {
	vec2 q = (p - centre) / radius;
	return (length(q) - 1.0) * min(radius.x, radius.y);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float sole(vec2 p) {
	float d = ellipse_sd(p, vec2(0.0, -0.56), vec2(0.30, 0.32));
	d = min(d, ellipse_sd(p, vec2(0.02, -0.10), vec2(0.25, 0.46)));
	return min(d, ellipse_sd(p, vec2(0.0, 0.40), vec2(0.38, 0.48)));
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float rough = (hash21(floor(p * 60.0)) - 0.5) * 0.035;
	float d = sole(p) + rough;
	float inside = 1.0 - smoothstep(-0.10, 0.04, d);
	float slope = sole(p + vec2(0.05, 0.03)) - sole(p - vec2(0.05, 0.03));
	float wall = 1.0 - smoothstep(0.0, 0.13, abs(d));
	float tread = smoothstep(0.35, 0.75, abs(sin(p.y * 21.0 + abs(p.x) * 5.0))) * inside;
	float arch = smoothstep(0.10, 0.30, abs(p.y + 0.16));
	float dark = inside * (0.24 + 0.10 * tread * arch) + wall * clamp(slope * 3.2, 0.0, 0.34);
	ALBEDO = vec3(0.115, 0.080, 0.050);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	ALPHA = clamp(dark, 0.0, 0.62) * fade;
}
