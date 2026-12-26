shader_type spatial;
render_mode cull_back;
#include "res://shaders/surface_kit.gdshaderinc"
// Painted, caulked clinker timber for the rowboat. One material for every part.
// COLOR.r = surface (0 bare plank, .25 painted hull, .5 painted rail, .75 oiled oak, 1 rope)
// COLOR.g = plank seed, COLOR.b = shade (bilge and corners)
// UV = metres (along the grain, across it); UV2.x = plank count across (seams at whole numbers)
uniform sampler2D timber : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain_rough : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 boat_pos;
varying vec3 boat_world;

void vertex() { boat_pos = VERTEX; boat_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

vec3 strip(float band, vec2 metres, float seed) {
	float across = abs(mod(metres.y * 3.0 + seed * 2.0, 2.0) - 1.0);
	return texture(timber, vec2(metres.x * 0.75 + seed * 3.7, band * 0.25 + 0.012 + across * 0.226)).rgb;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void fragment() {
	int kind = int(COLOR.r * 4.0 + 0.5);
	float seed = COLOR.g;
	float seam_at = fract(UV2.x);
	float edge = min(seam_at, 1.0 - seam_at);
	float planked = step(0.001, UV2.x);
	float seam = (1.0 - smoothstep(0.035, 0.085, edge)) * planked;
	vec3 albedo;
	float rough = 0.82;
	if (kind == 4) {
		albedo = strip(3.0, UV, seed) * vec3(1.05, 1.0, 0.92);
		rough = 0.95;
	} else {
		float band = kind == 3 ? 2.0 : (seed > 0.55 ? 1.0 : 0.0);
		vec3 wood = strip(band, UV, seed);
		float lum = dot(wood, vec3(0.3, 0.55, 0.15));
		albedo = wood * (0.86 + 0.28 * fract(seed * 7.3));
		if (kind == 3) {
			albedo = wood * 1.55 + vec3(0.02, 0.008, 0.0);
			rough = 0.55;
		}
		if (kind == 0) { albedo *= vec3(1.12, 1.08, 1.0); }
		if (kind == 1 || kind == 2) {
			float y = boat_pos.y;
			vec3 paint = vec3(0.028, 0.145, 0.165);                     // weathered sea green
			if (y > 0.29) { paint = vec3(0.55, 0.47, 0.30); }           // cream sheer strake
			if (y < 0.045) { paint = vec3(0.17, 0.035, 0.022); }        // red bottom paint
			if (kind == 2) { paint = vec3(0.27, 0.055, 0.030); }        // red rail
			// Paint follows the grain and wears through at seams and high spots.
			float wear = noise(UV * vec2(7.0, 19.0) + seed * 40.0) * 0.6 + noise(UV * vec2(2.0, 5.0) + seed * 11.0) * 0.4;
			float chip = smoothstep(0.71, 0.79, wear + (1.0 - smoothstep(0.07, 0.2, edge)) * 0.13 * planked);
			albedo = mix(paint * (0.62 + lum * 1.9), wood * 0.95, chip);
			rough = mix(0.62, 0.9, chip);
			if (kind == 1) {
				// Waterline: a dark wet line, green weed stain and faint salt above it.
				float ragged = (noise(vec2(boat_pos.z * 11.0, 0.5)) - 0.5) * 0.035;
				float wet = 1.0 - smoothstep(0.03, 0.075, y + ragged);
				float line = 1.0 - smoothstep(0.008, 0.03, abs(y - 0.045 + ragged));
				albedo = mix(albedo, vec3(0.035, 0.050, 0.020), line * 0.75);
				albedo += vec3(0.11) * (1.0 - smoothstep(0.004, 0.022, abs(y - 0.092 + ragged))) * noise(UV * 26.0);
				albedo *= 1.0 - wet * 0.22;
				rough = mix(rough, 0.28, wet);
			}
		}
	}
	// Black caulk in the joints and a rubbed highlight just inside each edge.
	albedo = mix(albedo, vec3(0.012, 0.010, 0.008), seam * 0.88);
	albedo *= 1.0 + 0.22 * planked * smoothstep(0.085, 0.11, edge) * (1.0 - smoothstep(0.12, 0.19, edge));
	// Spray keeps the planking wet: dark timber under a clear, dripping coat.
	float wet = clamp(max(sea_film(boat_world, 0.62) * (kind == 4 ? 0.4 : 1.0), rain_wet * 0.85), 0.0, 1.0);
	float drops = smoothstep(0.72, 0.80, noise(UV * vec2(38.0, 30.0) + seed * 9.0)) * (1.0 - wet) * smoothstep(1.3, 0.4, boat_world.y);
	albedo *= mix(vec3(1.0), vec3(0.56, 0.58, 0.60), max(wet, drops * 0.6));
	rough = mix(rough, 0.26, max(wet, drops));
	CLEARCOAT = max(kind == 3 || kind == 2 ? 0.45 : (kind == 1 ? 0.25 : 0.0), max(wet, drops)) * step(0.25, visual_tier);
	CLEARCOAT_ROUGHNESS = mix(0.22, 0.05, max(wet, drops));
	ALBEDO = albedo * COLOR.b;
	vec3 n = texture(grain_normal, UV * vec2(1.3, 1.3) + seed).rgb;
	// Grooved seams: the plank face rolls off into the joint.
	float roll = planked * (1.0 - smoothstep(0.03, 0.16, edge)) * (seam_at < 0.5 ? -1.0 : 1.0);
	n.g = clamp(n.g + roll * 0.3, 0.0, 1.0);
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 1.6;
	ROUGHNESS = clamp(rough * (0.55 + 0.5 * texture(grain_rough, UV * 1.3 + seed).r), 0.12, 1.0);
	SPECULAR = mix(0.35, 0.5, wet);
	vec3 facing = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	EMISSION = rim_light(NORMAL, VIEW, facing.y, 0.12 + wet * 0.14) + ALBEDO * sea_touch(boat_world, facing);
}
