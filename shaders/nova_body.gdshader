shader_type spatial;
#include "res://shaders/surface_kit.gdshaderinc"
// NOVA's shell. COLOR.rgb paint, UV.x how metallic, UV.y how much it glows.
uniform float glow = 1.0;
varying vec3 local_at;
void vertex() { local_at = VERTEX; }
void fragment() {
	// Fine orange peel in the lacquer and salt that dried in the lower seams.
	float fine = sin(local_at.x * 410.0) * sin(local_at.y * 380.0) * sin(local_at.z * 400.0);
	float salt = smoothstep(0.25, 0.9, sin(local_at.x * 61.0 + local_at.z * 47.0) * sin(local_at.z * 83.0 - local_at.x * 29.0)) * smoothstep(0.03, -0.09, local_at.y);
	ALBEDO = mix(COLOR.rgb, vec3(0.62, 0.64, 0.62), salt * 0.16);
	METALLIC = UV.x;
	ROUGHNESS = mix(0.30, 0.36, UV.x) + salt * 0.3;
	SPECULAR = 0.55;
	NORMAL = relief(VERTEX, NORMAL, fine, 0.00010);
	EMISSION = COLOR.rgb * UV.y * glow * (1.3 + 1.2 * night_glow) + rim_light(NORMAL, VIEW, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y, 0.35);
}
