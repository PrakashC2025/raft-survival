shader_type spatial;
// Tall giant-kelp strands (owner's underwater reference): a stipe rising to the
// light with leaf blades along it, drawn in the shader on two crossed ribbons.
// The whole strand leans with a slow current, more toward the top.
render_mode cull_disabled, diffuse_burley, shadows_disabled;

uniform vec3 stipe_color : source_color = vec3(0.22, 0.20, 0.08);
uniform vec3 blade_color : source_color = vec3(0.16, 0.25, 0.07);
uniform vec3 blade_tip_color : source_color = vec3(0.34, 0.36, 0.11);
uniform float daylight = 1.0;
uniform float current = 0.55;
varying float strand_t;
varying vec3 strand_root;

void vertex() {
	strand_t = UV.y;
	strand_root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = dot(strand_root.xz, vec2(0.21, 0.17));
	float lean = sin(TIME * 0.45 + phase) * 0.6 + sin(TIME * 0.21 + phase * 1.7) * 0.4;
	float sway = lean * current * UV.y * UV.y;
	float flutter = sin(TIME * 1.7 + UV.y * 9.0 + phase) * 0.06 * UV.y;
	vec3 push = vec3(0.85, 0.0, 0.5) * (sway + flutter);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push * 2.5;
}

void fragment() {
	// x across the ribbon (0..1), y along the strand (0 root, 1 tip).
	float x = UV.x - 0.5;
	float y = UV.y;
	float stipe = 1.0 - smoothstep(0.018, 0.03, abs(x));
	// Long narrow blades stream from both sides of the stipe every few
	// centimetres, drooping a little and rippling at their edges.
	float count = 64.0;
	float id = floor(y * count);
	float side = mod(id, 2.0) * 2.0 - 1.0;
	float along = clamp(x * side * 2.0, 0.0, 1.0);
	float cell = fract(y * count) + along * 0.9;
	float ripple = sin(along * 18.0 + id) * 0.04;
	float blade_width = 0.38 * pow(sin(3.14159 * clamp(along * 0.95 + 0.05, 0.0, 1.0)), 0.6);
	float blade = (1.0 - smoothstep(blade_width * 0.7, blade_width, abs(fract(cell) - 0.5 + ripple))) * step(0.015, along);
	blade *= smoothstep(0.04, 0.14, y);
	if (max(stipe, blade) < 0.5) { discard; }
	float hash = fract(sin(id * 12.9898 + dot(strand_root.xz, vec2(3.1, 7.7))) * 43758.5);
	vec3 col = mix(blade_color, blade_tip_color, along * 0.6 + hash * 0.25 + y * 0.2);
	if (stipe > blade) { col = stipe_color; }
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = col * (0.35 + 0.65 * daylight);
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
	// Light from the surface glows through thin blades.
	BACKLIGHT = col * vec3(0.6, 0.75, 0.3) * daylight;
}
