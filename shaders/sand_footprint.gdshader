shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, unshaded;
// A shoe pressed into sand: a shaded hollow with tread bars, and a thin rim of
// pushed-up grains that catches the light on one side.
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
	float inside = 1.0 - smoothstep(-0.05, 0.03, d);
	// Light from one side: the near wall of the hollow is dark, the far one lit.
	float slope = sole(p + vec2(0.05, 0.03)) - sole(p - vec2(0.05, 0.03));
	float wall = 1.0 - smoothstep(0.0, 0.13, abs(d));
	float tread = smoothstep(0.35, 0.75, abs(sin(p.y * 21.0 + abs(p.x) * 5.0))) * inside;
	float arch = smoothstep(0.10, 0.30, abs(p.y + 0.16));
	float dark = inside * (0.30 + 0.10 * tread * arch) + wall * clamp(slope * 3.2, 0.0, 0.34);
	float light = wall * clamp(-slope * 3.2, 0.0, 0.30);
	ALBEDO = mix(vec3(0.17, 0.105, 0.052), vec3(0.80, 0.66, 0.46), light / max(dark + light, 0.001));
	ALPHA = clamp(dark + light, 0.0, 0.7) * fade;
}
