shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/surface_kit.gdshaderinc"
// A colossal machine: baked paint, metal and wear. A tiling grain keeps it
// sharp when the survivor stands on its back, dust or snow settles on whatever
// faces the sky, and its lamps carry the machine's own colour. `heat` is the
// power in its lamps: above 1 it is charging, 0 is a dead machine.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D glow_map : source_color, hint_default_black, filter_linear_mipmap;
uniform sampler2D grain : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform vec3 cover : source_color = vec3(0.45, 0.40, 0.32);
uniform float cover_amount = 0.2;
uniform vec3 fire : source_color = vec3(1.0, 0.28, 0.05);
uniform float glow_energy = 4.0;
instance uniform float hit_flash : hint_range(0.0, 1.0), instance_index(0) = 0.0;
instance uniform float heat : instance_index(1) = 1.0;
// The guardian's sword is all lamp: a bright core with a coloured edge.
instance uniform float blade : instance_index(2) = 0.0;
varying vec3 up_view;

void vertex() { up_view = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz; }

void fragment() {
	vec3 orm = texture(orm_map, UV).rgb;
	vec3 base = texture(albedo_map, UV).rgb;
	float fine = texture(grain, UV * 26.0).g - 0.5;
	float broad = texture(grain, UV * 5.0).g - 0.5;
	float laid = smoothstep(0.35, 0.95, dot(normalize(NORMAL), normalize(up_view)) + broad * 0.9) * cover_amount * smoothstep(0.35, 0.8, orm.r);
	float lamp = smoothstep(0.10, 0.80, texture(glow_map, UV).r);
	laid *= 1.0 - lamp;
	base *= 1.0 + broad * 0.22 + fine * 0.16;
	ALBEDO = mix(mix(base, cover * (0.9 + fine * 0.4), laid), vec3(0.02), lamp);
	AO = mix(0.30, 1.0, orm.r);
	AO_LIGHT_AFFECT = 0.45;
	ROUGHNESS = clamp(mix(orm.g + fine * 0.18 + broad * 0.12, 0.88, laid), 0.08, 1.0);
	METALLIC = orm.b * (1.0 - laid);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = mix(1.15, 0.7, laid);
	// The middle of a lamp burns nearly white, its rim keeps the full colour.
	vec3 light = fire * lamp + mix(fire, vec3(1.0), 0.65) * lamp * lamp * 0.35;
	float middle = pow(clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 6.0);
	light = mix(light, fire * 0.42 + vec3(1.0, 0.85, 0.7) * middle * 0.10, blade);
	EMISSION = light * glow_energy * heat + vec3(1.0, 0.75, 0.5) * hit_flash * 0.09
		+ rim_light(NORMAL, VIEW, dot(NORMAL, normalize(up_view)), 0.30);
}
