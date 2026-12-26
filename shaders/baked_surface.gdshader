shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/surface_kit.gdshaderinc"
// Machines baked by tools/modelling: one colour, one packed occlusion /
// roughness / metal, one normal and one glow map per machine.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D glow_map : source_color, hint_default_black, filter_linear_mipmap;
uniform float glow_energy = 3.0;
instance uniform float hit_flash : hint_range(0.0, 1.0), instance_index(0) = 0.0;
instance uniform float power : instance_index(1) = 1.0;
// NOVA is a rebuilt scout: alpha moves the lamp colour toward this tint.
instance uniform vec4 tint : source_color, instance_index(2) = vec4(0.0);

void fragment() {
    vec3 orm = texture(orm_map, UV).rgb;
    vec3 glow = texture(glow_map, UV).rgb;
    float lamp = max(glow.r, max(glow.g, glow.b));
    ALBEDO = texture(albedo_map, UV).rgb * 1.5;
    AO = mix(0.55, 1.0, orm.r);          // the bake is dark in the folds; keep sky light on the metal
    AO_LIGHT_AFFECT = 0.25;
    ROUGHNESS = orm.g;
    METALLIC = orm.b;
    NORMAL_MAP = texture(normal_map, UV).rgb;
    EMISSION = mix(glow, tint.rgb * lamp, tint.a) * glow_energy * power
        + vec3(1.0, 0.95, 0.88) * hit_flash * hit_flash * 2.2
        + rim_light(NORMAL, VIEW, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y, 0.30);
}
