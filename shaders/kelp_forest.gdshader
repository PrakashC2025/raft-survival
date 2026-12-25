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
varying flat vec3 strand_root;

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
	float stipe = 1.0 - smoothstep(0.010, 0.017, abs(x));
	// Blades as long as an arm, each on its own float: they leave the stipe
	// upward, bow over in the current and end in a ragged point.
	float grove = fract(sin(dot(strand_root.xz, vec2(3.1, 7.7))) * 43758.5);
	float side = sign(x);
	float along = abs(x) * 2.0;
	float count = 26.0 + grove * 8.0;
	float v = y * count + side * .25 - along * (1.45 - along * 1.25) + sin(TIME * .8 + y * 14.0 + side) * .10 * along;
	float id = floor(v);
	float hash = fract(sin(id * 12.9898 + side * 4.7 + grove * 91.0) * 43758.5);
	float reach = (.55 + .45 * hash) * smoothstep(1.02, .86, y);
	float l = along / max(reach, .01);
	float ruffle = sin(along * 34.0 + id * 2.0) * .035;
	float width = .40 * pow(max(sin(3.14159 * clamp(l * .93 + .06, 0.0, 1.0)), 0.0), .7);
	float off = abs(fract(v) - .5 + ruffle);
	float blade = step(off, width) * step(l, 1.0) * step(.02, along) * smoothstep(.02, .10, y);
	float bladder = 1.0 - step(.085, length(vec2((along - .07) * 1.1, (fract(v) - .5) * .20)));
	if (max(max(stipe, blade), bladder * step(.06, y)) < 0.5) { discard; }
	vec3 col = mix(blade_color, blade_tip_color, l * 0.5 + hash * 0.35 + y * 0.25);
	col *= .72 + .28 * smoothstep(0.0, .14, off) + .035 * sin(off * 47.0 + l * 9.0);
	if (bladder > .5) { col = mix(stipe_color, blade_tip_color, .7) * 1.25; }
	if (stipe > max(blade, bladder)) { col = stipe_color; }
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = col * (0.35 + 0.65 * daylight);
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
	// Light from the surface glows through thin blades.
	BACKLIGHT = col * vec3(1.0, 1.15, 0.35) * daylight;
	float thin = stipe > max(blade, bladder) ? 0.10 : (0.45 + 0.55 * smoothstep(0.02, 0.20, off));
	float against = pow(clamp(dot(-VIEW, mat3(VIEW_MATRIX) * vec3(0.18, 0.96, 0.15)) * 0.5 + 0.60, 0.0, 1.0), 4.0);
	EMISSION = col * col * vec3(3.6, 4.4, 0.9) * thin * against * (0.25 + 0.75 * y) * daylight * 0.8;
	ROUGHNESS = 0.55;
	SPECULAR = 0.38;
}
