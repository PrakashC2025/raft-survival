shader_type spatial;
render_mode diffuse_burley;
// What bursts out of the ground under a titan: broken rock, ice, or root.
// Hot rock glows in its cracks, most where it is still in the ground.
uniform sampler2D stone_map : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.5);
uniform vec3 glow : source_color = vec3(0.0);
uniform float rough = 0.9;
varying vec3 at;
varying float up;

float chip(vec3 p) { return fract(sin(dot(floor(p * 7.0), vec3(12.99, 78.23, 37.72))) * 43758.5); }

void vertex() {
	up = clamp(VERTEX.y / 2.2 + 0.5, 0.0, 1.0);
	// Break the straight cone into ledges, never moving its tip.
	float edge = chip(VERTEX + NODE_POSITION_WORLD * 0.01) - 0.5;
	VERTEX.xz *= 1.0 + edge * 0.55;
	VERTEX.xz += vec2(sin(up * 5.0), cos(up * 4.0)) * 0.06 * up;
	at = VERTEX;
}

void fragment() {
	NORMAL = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));   // flat, freshly broken faces
	if (dot(NORMAL, VIEW) < 0.0) NORMAL = -NORMAL;
	vec3 rock = texture(stone_map, vec2(at.x + at.z, at.y) * 0.9).rgb;
	float light = dot(rock, vec3(0.333));
	ALBEDO = rock * tint * 1.9;
	ROUGHNESS = rough;
	float vein = 1.0 - smoothstep(0.01, 0.055, abs(light - 0.24));
	EMISSION = glow * (vein * 1.5 * (1.0 - up * 0.8) + pow(1.0 - up, 9.0) * 1.1);
}
