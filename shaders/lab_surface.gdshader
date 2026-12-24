shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/surface_kit.gdshaderinc"
// The whole AEON lab in one material. COLOR.rgb is the paint, COLOR.a picks the
// finish: 0.1 white wall panel, 0.3 brushed metal, 0.5 floor grating,
// 0.7 matte (rubber, plastic, snow), 0.9 polished floor tile. All lines are
// drawn from the surface position, so no textures are loaded.
varying vec3 spot;
varying vec3 face;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float seam(float v, float size, float wide) {
	float d = abs(fract(v / size + 0.5) - 0.5) * size;
	float aa = max(fwidth(v), 0.0005);
	return 1.0 - smoothstep(wide, wide + aa * 1.5, d);
}
void vertex() {
	spot = VERTEX;
	face = abs(NORMAL);
}
void fragment() {
	vec2 uv = face.y > 0.6 ? spot.xz : (face.x > 0.6 ? spot.zy : spot.xy);
	float kind = COLOR.a;
	vec3 tone = COLOR.rgb;
	float rough = 0.6;
	float metal = 0.0;
	float bump = 0.0;
	if (kind < 0.2) {
		float line = max(seam(uv.x, 1.2, 0.006), seam(uv.y - 0.95, 1.5, 0.006));
		tone *= 0.97 + 0.05 * hash(floor(vec2(uv.x / 1.2 + 0.5, (uv.y - 0.95) / 1.5 + 0.5)));
		tone *= 1.0 - 0.45 * line;
		bump = -line;
		rough = 0.45;
	} else if (kind < 0.4) {
		float streak = hash(vec2(floor(uv.y * 260.0), floor(uv.x * 3.0)));
		tone *= 0.92 + 0.14 * streak;
		rough = 0.34 + 0.12 * streak;
		metal = 0.55;
		bump = streak * 0.08;
	} else if (kind < 0.6) {
		float wide = fwidth(uv.x) + fwidth(uv.y);
		float bar = max(seam(uv.x, 0.09, 0.016), seam(uv.y, 0.36, 0.03));
		bar = mix(bar, 0.55, smoothstep(0.02, 0.08, wide)); // far off it is one tone, not a shimmer
		float frame = max(seam(uv.x, 1.0, 0.025), seam(uv.y, 1.0, 0.025));
		tone = mix(tone * 0.18, tone, max(bar, frame));
		bump = max(bar, frame);
		rough = 0.42;
		metal = 0.45 * max(bar, frame);
	} else if (kind < 0.8) {
		tone *= 0.97 + 0.05 * hash(floor(uv * 90.0)) * (1.0 - smoothstep(0.004, 0.02, fwidth(uv.x)));
		rough = 0.8;
	} else {
		tone *= 0.95 + 0.08 * hash(floor(uv + 0.5));
		tone *= 1.0 - 0.4 * seam(uv.x + 0.5, 1.0, 0.005);
		tone *= 1.0 - 0.4 * seam(uv.y + 0.5, 1.0, 0.005);
		rough = 0.2;
		metal = 0.25;
	}
	ALBEDO = tone;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.5;
	NORMAL = relief(VERTEX, NORMAL, bump, 0.004);
}
