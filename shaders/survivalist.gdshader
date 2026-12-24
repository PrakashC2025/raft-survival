shader_type spatial;
#include "res://shaders/surface_kit.gdshaderinc"
// Existing skinned normals/proportions and linear vertex colours are preserved.
// A tiny shared weave provides worn canvas/denim/leather surface detail.
uniform sampler2D weave : source_color, filter_linear_mipmap, repeat_enable;
void fragment() {
	float fabric = texture(weave, UV * 2.0).r;
	ALBEDO = COLOR.rgb * mix(0.87, 1.07, fabric);
	// Skin is warmer and brighter than any of the clothes: smoother, and thin
	// enough at the ears and fingers for the sun to glow through.
	float skin = smoothstep(0.10, 0.22, COLOR.r - COLOR.b) * smoothstep(0.30, 0.45, COLOR.r);
	ROUGHNESS = mix(0.80 + 0.12 * fabric, 0.52, skin);
	SPECULAR = mix(0.25, 0.42, skin);
	BACKLIGHT = vec3(0.34, 0.10, 0.05) * skin;
	EMISSION = rim_light(NORMAL, VIEW, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y, 0.14);
	NORMAL_MAP = normalize(vec3(-dFdx(fabric)*0.14,-dFdy(fabric)*0.14,1.0))*0.5+0.5;
	NORMAL_MAP_DEPTH = 0.16;
}
