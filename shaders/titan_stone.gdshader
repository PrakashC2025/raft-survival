shader_type spatial;
render_mode diffuse_burley;
// A colossus of baked stone. The same maps serve every titan: each island
// lays its own cover (snow, moss, ash, sand) on whatever faces the sky and
// gives the cracks its own fire. A tiling rock normal keeps it sharp when the
// survivor stands on its back.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D glow_map : source_color, hint_default_black, filter_linear_mipmap;
uniform sampler2D grain : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 stone : source_color = vec3(1.0);
uniform vec3 cover : source_color = vec3(0.86, 0.90, 0.96);
uniform float cover_amount = 0.5;
uniform float cover_rough = 0.8;
uniform vec3 fire : source_color = vec3(1.0, 0.28, 0.05);
uniform float glow_energy = 5.0;
instance uniform float hit_flash : hint_range(0.0, 1.0), instance_index(0) = 0.0;
instance uniform float heat : instance_index(1) = 1.0;
varying vec3 up_view;

void vertex() { up_view = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz; }

void fragment() {
	vec3 orm = texture(orm_map, UV).rgb;
	vec3 base = texture(albedo_map, UV).rgb;
	vec3 n = texture(normal_map, UV).rgb;
	vec2 g = texture(grain, UV * 9.0).rg - 0.5;
	n.xy += g * 0.75 * (1.0 - orm.b);
	vec3 t = n * 2.0 - 1.0;
	vec3 world_n = normalize(TANGENT * t.x + BINORMAL * t.y + NORMAL * max(0.15, 1.0 - dot(t.xy, t.xy) * 0.5));
	float light = dot(base, vec3(0.333));
	float laid = smoothstep(0.02, 0.22, dot(world_n, normalize(up_view)) - (1.0 - cover_amount) + (light - 0.18) * 0.5 + g.x * 0.5) * (1.0 - orm.b) * smoothstep(0.25, 0.7, orm.r);
	float lamp = smoothstep(0.10, 0.95, texture(glow_map, UV).r);
	lamp *= mix(0.35, 1.0, smoothstep(0.35, 0.60, texture(grain, UV * 1.7).r));   // some cracks have gone cold
	laid *= 1.0 - smoothstep(0.05, 0.3, lamp);
	ALBEDO = mix(base * stone * 1.55, cover * (0.86 + g.y * 0.5), laid);
	AO = mix(0.30, 1.0, orm.r);
	AO_LIGHT_AFFECT = 0.45;
	ROUGHNESS = mix(orm.g, cover_rough, laid);
	METALLIC = orm.b * (1.0 - laid);
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = mix(1.25, 0.6, laid);
	// Hot in the middle of a crack, deep colour at its lips.
	EMISSION = (fire * lamp + vec3(1.0, 0.75, 0.45) * lamp * lamp * lamp * 0.55) * glow_energy * heat + vec3(1.0, 0.7, 0.4) * hit_flash * 0.07;
}
