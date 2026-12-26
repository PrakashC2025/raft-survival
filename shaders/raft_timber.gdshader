shader_type spatial;
#include "res://shaders/surface_kit.gdshaderinc"
uniform sampler2D wood_texture : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 local_pos;
varying vec3 local_normal;
varying vec3 world_at;
void vertex() { local_pos = VERTEX; local_normal = NORMAL; world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 timber = texture(wood_texture,vec2(UV.y * 0.85,0.02+UV.x * 0.21)).rgb;
	if(abs(local_normal.y) > 0.8) {
		float radius = length(local_pos.xz);
		float rings = sin(radius*320.0 + sin(atan(local_pos.z,local_pos.x)*4.0)*1.4)*0.5+0.5;
		timber = mix(vec3(0.25,0.19,0.12),vec3(0.47,0.36,0.22),rings*0.45+0.25);
	}
	float wet = clamp(max(sea_film(world_at, 0.72), rain_wet * 0.8), 0.0, 1.0);
	ALBEDO = timber*vec3(0.82,0.79,0.74)*mix(vec3(1.0),vec3(0.50,0.51,0.52),wet);
	ROUGHNESS = mix(0.92,0.34,wet);
	SPECULAR = mix(0.16,0.5,wet);
	CLEARCOAT = wet*0.9*step(0.25,visual_tier);
	CLEARCOAT_ROUGHNESS = 0.08;
	float height = dot(timber,vec3(0.30,0.59,0.11));
	NORMAL_MAP = normalize(vec3(-dFdx(height)*0.4,-dFdy(height)*0.4,1.0))*0.5+0.5;
	NORMAL_MAP_DEPTH = 0.4;
	vec3 facing = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	EMISSION = rim_light(NORMAL, VIEW, facing.y, 0.10 + wet * 0.14) + ALBEDO * sea_touch(world_at, facing);
}
