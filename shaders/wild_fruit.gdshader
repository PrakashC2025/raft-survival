shader_type spatial;
// Fruit skin: painted colour, fine pores, a soft waxy shine and light that
// glows through the flesh from behind.
render_mode diffuse_burley;
varying vec3 at;
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
void vertex() { at = VERTEX; }
void fragment() {
	float pore = hash(floor(at * 900.0));
	float blotch = sin(at.x * 160.0) * sin(at.y * 130.0) * sin(at.z * 150.0);
	vec3 skin = pow(COLOR.rgb, vec3(2.2));       // painted in sRGB
	ALBEDO = skin * (0.86 + 0.14 * step(0.90, pore) + 0.12 * blotch);
	ROUGHNESS = 0.38 + 0.12 * pore;
	SPECULAR = 0.45;
}
