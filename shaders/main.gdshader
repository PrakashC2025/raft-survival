shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://shaders/surface_kit.gdshaderinc"

// ============================================================
// OCEAN — time-of-day responsive water (deep open ocean look)
// Driven per-frame by ocean.gd (uniforms below are pushed from
// the Sky3D sun/moon state). The wave VERTEX formula below is
// mirrored EXACTLY by Ocean.get_height() so the raft/debris/
// player buoyancy rides the same visible waves.
//
// Palette note: uniforms are NOT source_color — ocean.gd pushes
// TRUE LINEAR HDR values (source_color would silently convert
// them sRGB->linear). The scene uses ACES tonemapping (mode 3,
// tonemap_white 6.0). Values were calibrated by rendering the
// real pipeline and reading back displayed colors, targeting
// the reference: medium cobalt at the horizon, deep navy in the
// foreground/troughs, blue-cyan lit crests and white foam.
// ============================================================

// --- time-of-day state (ocean.gd) ---
uniform vec3 water_day_color = vec3(0.035, 0.28, 0.58);
uniform vec3 water_twilight_color = vec3(0.035, 0.16, 0.33);
uniform vec3 water_night_color = vec3(0.022, 0.078, 0.17);
uniform vec3 water_deep_color = vec3(0.012, 0.10, 0.22);
uniform vec3 water_horizon_color = vec3(0.04, 0.45, 0.72);
uniform vec3 water_crest_color = vec3(0.10, 0.38, 0.54);
uniform vec3 water_foam_color = vec3(1.0, 1.12, 1.32);
uniform vec3 water_haze_color = vec3(0.5, 0.66, 0.82);
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float twilight_factor : hint_range(0.0, 1.0) = 0.0;
uniform float moon_factor : hint_range(0.0, 1.0) = 0.0;
uniform float storm_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, -0.5, -0.8);
uniform vec3 sun_glint_color = vec3(1.0, 0.95, 0.85);
uniform vec3 moon_glint_color = vec3(0.72, 0.82, 1.0);
uniform float sparkle_strength : hint_range(0.0, 4.0) = 0.35;
uniform float surface_detail : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D wave_normals : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 dry_pits[8];
uniform int dry_count = 0;
uniform vec4 island_shores[8];
// What the sea mirrors besides the sky: x, z, radius and height of the nearest
// island and of the raft. A phone cannot draw the scene twice for real mirrors.
uniform vec4 mirror_isle = vec4(0.0);
uniform vec4 mirror_raft = vec4(0.0);
uniform vec4 mirror_boat = vec4(0.0);
// High quality: the real mirrored picture of raft, boat and island (sea_mirror.gd).
uniform sampler2D mirror_image : source_color, hint_default_transparent, filter_linear, repeat_disable;
uniform mat4 mirror_view;
uniform float mirror_on = 0.0;
uniform sampler2D shore_height_0 : filter_linear, repeat_disable;
uniform sampler2D shore_height_1 : filter_linear, repeat_disable;
uniform sampler2D shore_height_2 : filter_linear, repeat_disable;
uniform sampler2D shore_height_3 : filter_linear, repeat_disable;
uniform sampler2D shore_height_4 : filter_linear, repeat_disable;
uniform sampler2D shore_height_5 : filter_linear, repeat_disable;
uniform sampler2D shore_height_6 : filter_linear, repeat_disable;
uniform sampler2D shore_height_7 : filter_linear, repeat_disable;

float coastal_depth(vec3 position_value) {
	for (int index = 0; index < 8; index++) {
		vec4 zone = island_shores[index];
		if (zone.z < 1.0) { continue; }
		vec2 uv = (position_value.xz - zone.xy) / (zone.zw * 2.0) + 0.5;
		if (uv.x <= 0.0 || uv.y <= 0.0 || uv.x >= 1.0 || uv.y >= 1.0) { continue; }
		float ground = -20.0;
		if (index == 0) { ground = texture(shore_height_0, uv).r; }
		else if (index == 1) { ground = texture(shore_height_1, uv).r; }
		else if (index == 2) { ground = texture(shore_height_2, uv).r; }
		else if (index == 3) { ground = texture(shore_height_3, uv).r; }
		else if (index == 4) { ground = texture(shore_height_4, uv).r; }
		else if (index == 5) { ground = texture(shore_height_5, uv).r; }
		else if (index == 6) { ground = texture(shore_height_6, uv).r; }
		else { ground = texture(shore_height_7, uv).r; }
		// Fade the shallows out in a ragged circle, never along the square
		// edge of the height map (that drew a visible turquoise square).
		vec2 from_centre = (uv - 0.5) * 2.0;
		float ragged = 1.0 + 0.07 * sin(atan(from_centre.y, from_centre.x) * 5.0 + zone.x * 0.1)
			+ 0.04 * sin(position_value.x * 0.23 + position_value.z * 0.19);
		float radial = length(from_centre) * ragged;
		float padding_depth = smoothstep(0.80, 1.0, radial) * 12.0;
		return position_value.y - ground + padding_depth;
	}
	return 20.0;
}

// --- waves (geometry shared with Ocean.get_height()) ---
uniform float wave_height = 0.68;
// The sky dome's own photographic panoramas (pushed by ocean.gd) so the sea
// mirrors the real clouds and sunset instead of a flat analytic gradient.
uniform sampler2D sky_day_pano : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sky_morning_pano : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sky_evening_pano : source_color, filter_linear_mipmap, repeat_enable;
uniform float pano_day_blend = 0.0;
uniform float pano_morning_blend = 0.0;
uniform float pano_evening_blend = 0.0;
uniform vec4 pano_drift = vec4(0.0); // the sky photographs turn: day, morning, evening
uniform float wave_speed = 0.52;
uniform float wave_time = 0.0;
uniform bool raft_displacement = false;
uniform mat4 world_to_raft;
uniform sampler2D raft_deck : filter_nearest, repeat_disable;
// Rowboat: the sea is cut away inside the hull and foams where it meets it.
uniform bool hull_cut = false;
uniform mat4 world_to_hull;
uniform float hull_speed = 0.0;   // 0 at rest, 1 at full rowing speed

// Wave crest level (-1 trough .. +1 crest) interpolated to the fragment
// so the surface can shade rolling wave bands + crest foam.
varying float wave_crest;
varying vec3 world_pos;
varying vec3 wnormal;  // world-space wave normal (cheaper than INV_VIEW_MATRIX per fragment)

// Wave-field constants (keep in sync with ocean.gd _WAVES + raft_foam.gdshader).
// Tuned for a SMOOTH, realistic sea: two long rolling swells dominate and the
// fine chop is kept tiny, so the surface breathes instead of jittering.
//   dir, freq, amp, time_speed
const vec2 L1_DIR = vec2(1.0, 0.15);
const vec2 L2_DIR = vec2(-0.4, 0.92);
const vec2 L3_DIR = vec2(0.8, -0.5);
const vec2 L4_DIR = vec2(-0.75, -0.65);
const float L1_F = 0.18;
const float L2_F = 0.33;
const float L3_F = 0.59;
const float L4_F = 0.95;
const float L1_A = 1.0;
const float L2_A = 0.75;
const float L3_A = 0.55;
const float L4_A = 0.28;
const float L1_S = 0.80;
const float L2_S = 1.10;
const float L3_S = 1.55;
const float L4_S = 1.90;
const float WAVE_SUM = 2.58;

// Organic-field constants: a slow 2D "meander" that warps the wave sampling
// position (bending/breaking every crest line so no straight parallel rows
// exist) and a slow "swell envelope" that makes wave sets arrive unevenly
// (bigger swells followed by calmer patches — real open ocean, never a
// repeating pattern). Mirrored exactly in Ocean.get_height().
const vec2 M1_DIR = vec2(0.21, 0.98);
const vec2 M2_DIR = vec2(0.85, -0.53);
const float M1_F = 0.020;
const float M2_F = 0.048;
const float M1_S = 0.10;
const float M2_S = 0.16;
const float M_AMP = 6.0;
const float M_AMP2 = 3.2;
const vec2 E1_DIR = vec2(-0.31, 0.95);
const vec2 E2_DIR = vec2(0.90, -0.44);
const float E1_F = 0.011;
const float E2_F = 0.026;
const float E1_S = 0.06;
const float E2_S = 0.10;

// Things that hit the water (surface_impacts.gd): each entry is one ring that
// spreads at the real group speed for its wavelength.
uniform int impact_count = 0;
uniform vec4 impact_a[8];   // x, z, age, wave height
uniform vec4 impact_b[8];   // wavelength, crest speed, body radius, life

// xy = surface slope, z = churned foam at the point of entry
vec3 impact_rings(vec2 at) {
	vec3 total = vec3(0.0);
	for (int i = 0; i < impact_count; i++) {
		vec2 off = at - impact_a[i].xy;
		float d = length(off);
		float age = impact_a[i].z;
		float len = impact_b[i].x;
		float front = impact_b[i].z + impact_b[i].y * 0.5 * age;
		if (d > front + len * 3.0) { continue; }
		float k = 6.2831853 / len;
		// Energy spreads round a growing circle, so height falls with sqrt(radius).
		float high = impact_a[i].w * sqrt(impact_b[i].z / max(d, impact_b[i].z));
		float packet = (d - front) / (len * (0.9 + age * 0.35));
		float env = exp(-packet * packet);
		total.xy += off / max(d, 0.02) * (-high * k * sin(k * (d - impact_b[i].y * age))) * env;
		float patch_size = impact_b[i].z * (1.6 + age * 0.9);
		total.z += exp(-d * d / (patch_size * patch_size)) * exp(-age * 1.5);
	}
	return total;
}

// The trail of the thing that moves through the water (sea_wakes.gd).
uniform int wake_count = 0;
uniform vec3 wake_zone = vec3(0.0);
uniform vec4 wake_mark[14];   // x, z, age, half width of the body
uniform vec4 wake_more[14];   // pace

// xy = surface slope, z = foam
vec3 wake_trail(vec2 at) {
	vec3 total = vec3(0.0);
	if (wake_count < 2 || distance(at, wake_zone.xy) > wake_zone.z) { return total; }
	for (int i = 0; i < wake_count - 1; i++) {
		vec2 a = wake_mark[i].xy, way = wake_mark[i + 1].xy - a;
		float t = clamp(dot(at - a, way) / max(dot(way, way), 0.0001), 0.0, 1.0);
		vec2 off = at - a - way * t;
		float d = length(off);
		if (d > 6.0) { continue; }
		float age = mix(wake_mark[i].z, wake_mark[i + 1].z, t);
		float pace = mix(wake_more[i].x, wake_more[i + 1].x, t);
		float body = wake_mark[i].w;
		float old = exp(-age * 0.42) * pace;
		// Churn in the middle: thick at first, then it spreads and thins.
		float wide = body * (0.75 + age * 0.22);
		total.z = max(total.z, exp(-d * d / (wide * wide)) * old);
		// The two arms leave sideways; small waves ride behind their crests.
		float arm = d - body - age * 0.52 * (0.5 + pace * 0.5);
		float crest = exp(-arm * arm / (0.03 + age * 0.05));
		total.z = max(total.z, crest * old * 0.55 * smoothstep(0.0, 0.25, age));
		total.xy += off / max(d, 0.05) * sin(arm * 8.5) * exp(-arm * arm * 1.6) * old * 0.20;
	}
	return total;
}

// Small rings that keep leaving anything that floats or stands in the water.
vec2 lapping(vec4 thing, vec2 at) {
	if (thing.z < 0.1) { return vec2(0.0); }
	vec2 off = at - thing.xy;
	float d = length(off), away = d - thing.z;
	if (away < -0.4 || away > 3.5) { return vec2(0.0); }
	return off / max(d, 0.05) * sin(away * 9.0 - wave_time * 3.4 + sin(atan(off.y, off.x) * 3.0) * 0.8) * exp(-max(away, 0.0) * 1.15) * 0.075;
}

varying vec2 v_warp;  // meander offset, shared by the fragment fine-detail layers

float water_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Value noise plus its analytic gradient: no extra texture/pass or expensive
// finite-difference samples. Irregular slopes break up the old sine-wave grid.
vec3 water_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = water_hash(cell);
	float b = water_hash(cell + vec2(1.0, 0.0));
	float c = water_hash(cell + vec2(0.0, 1.0));
	float d = water_hash(cell + vec2(1.0, 1.0));
	float k = a - b - c + d;
	return vec3(a + (b-a)*u.x + (c-a)*u.y + k*u.x*u.y,
		du.x * (b-a+k*u.y), du.y * (c-a+k*u.x));
}

// Peaked crests and long flat troughs (Stokes' second-order wave), its slope,
// and the lee of an island: waves lose height over the shallows, so beaches,
// camps and landings stay calm. All three are mirrored in ocean.gd.
float peaked(float phase) { float s = sin(phase); return s + 0.32 * s * s - 0.16; }
float peaked_slope(float phase) { return cos(phase) * (1.0 + 0.64 * sin(phase)); }
float shelter(vec2 at) {
	float open_sea = 1.0;
	for (int i = 0; i < 8; i++) {
		if (island_shores[i].z < 1.0) { continue; }
		open_sea = min(open_sea, 0.26 + 0.74 * smoothstep(0.60, 1.60, distance(at, island_shores[i].xy) / island_shores[i].z));
	}
	return open_sea;
}

// How much of the mirrored view a round thing covers: the reflected ray passes
// `thing` at some height; below its (ragged) skyline it is hit.
float mirrored(vec4 thing, vec2 from, vec3 ray, out float share) {
	share = 0.0;
	if (thing.z < 0.1) { return 0.0; }
	vec2 way = normalize(ray.xz + vec2(0.0001));
	vec2 to = thing.xy - from;
	float ahead = dot(to, way);
	float gone = max(length(to), 0.1);
	if (ahead < 0.0 || gone < thing.z * 0.9) { return 0.0; }
	float aside = abs(to.x * way.y - to.y * way.x) / thing.z;
	float lift = max(ray.y, 0.0) / max(length(ray.xz), 0.05) * ahead;
	float top = thing.w * (1.0 - aside * aside) * (0.75 + 0.25 * sin(aside * 17.0 + thing.x));
	share = clamp(lift / max(thing.w, 0.1), 0.0, 1.0);
	// Only water in front of the thing mirrors it: beside and behind it there is
	// no body between the point and the sky.
	float gap = (ahead - thing.z * sqrt(max(1.0 - aside * aside, 0.0))) / thing.z;
	return smoothstep(-0.05, 0.25, gap) * (1.0 - smoothstep(top * 0.6, top * 1.15 + 0.05, lift)) * (1.0 - smoothstep(0.80, 1.0, aside));
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_pos = wp;
	vec2 p = wp.xz;
	float t = wave_time * wave_speed;
	vec2 warp = vec2(
		M_AMP * sin(dot(M1_DIR, p) * M1_F + t * M1_S) + M_AMP2 * sin(dot(M2_DIR, p) * M2_F + t * M2_S),
		M_AMP * sin(dot(M1_DIR, p) * M1_F + t * M1_S + 2.1) + M_AMP2 * sin(dot(M2_DIR, p) * M2_F + t * M2_S + 4.2));
	v_warp = warp;
	vec2 pw = p + warp;
	float env = 0.75 + 0.25 * sin(dot(E1_DIR, pw) * E1_F + t * E1_S)
		* sin(dot(E2_DIR, pw) * E2_F + t * E2_S);
	env *= shelter(p);
	float h = env * (L1_A * peaked(dot(L1_DIR, pw) * L1_F + t * L1_S)
		+ L2_A * peaked(dot(L2_DIR, pw) * L2_F + t * L2_S)
		+ L3_A * peaked(dot(L3_DIR, pw) * L3_F + t * L3_S)
		+ L4_A * peaked(dot(L4_DIR, pw) * L4_F + t * L4_S));
	VERTEX.y += h * wave_height * 0.33;
	world_pos.y += h * wave_height * 0.33;
	wave_crest = clamp(h / (WAVE_SUM * max(env, 0.2)), -1.0, 1.0);
	// Per-vertex wave normal from the analytic slope of the same formula so
	// glints follow the wave shapes (never a flat dark plane). The envelope
	// and meander vary far more slowly than the waves, so the slope keeps the
	// plain plane-wave derivative evaluated at the warped position.
	float amp = wave_height * 0.33;
	float dhdx = amp * env * (L1_A * L1_F * L1_DIR.x * peaked_slope(dot(L1_DIR, pw) * L1_F + t * L1_S)
		+ L2_A * L2_F * L2_DIR.x * peaked_slope(dot(L2_DIR, pw) * L2_F + t * L2_S)
		+ L3_A * L3_F * L3_DIR.x * peaked_slope(dot(L3_DIR, pw) * L3_F + t * L3_S)
		+ L4_A * L4_F * L4_DIR.x * peaked_slope(dot(L4_DIR, pw) * L4_F + t * L4_S));
	float dhdz = amp * env * (L1_A * L1_F * L1_DIR.y * peaked_slope(dot(L1_DIR, pw) * L1_F + t * L1_S)
		+ L2_A * L2_F * L2_DIR.y * peaked_slope(dot(L2_DIR, pw) * L2_F + t * L2_S)
		+ L3_A * L3_F * L3_DIR.y * peaked_slope(dot(L3_DIR, pw) * L3_F + t * L3_S)
		+ L4_A * L4_F * L4_DIR.y * peaked_slope(dot(L4_DIR, pw) * L4_F + t * L4_S));
	vec3 local_n = normalize(vec3(-dhdx, 1.0, -dhdz));
	NORMAL = local_n;
	wnormal = normalize((MODEL_MATRIX * vec4(local_n, 0.0)).xyz);
}

void fragment() {
	// The open boat holds air. Cut the sea inside its planking, following the
	// boat's own heave, pitch and roll. Same curve as rowboat_visual.gd
	// hull_half_width(); the cut edge stays inside the plank thickness.
	float boat_foam = 0.0;
	if (hull_cut) {
		vec3 q = (world_to_hull * vec4(world_pos, 1.0)).xyz;
		if (abs(q.x) < 3.0 && q.z > -2.6 && q.z < 8.0 && abs(q.y) < 1.2) {
			float t = clamp((q.z + 1.8) / 3.6, 0.0, 1.0);
			float lift = pow(abs(t - 0.5) * 2.0, 3.0) * 0.14;
			float h = (q.y + 0.23 - lift) / 0.66;
			float beam = max(0.025, pow(max(sin(t * 3.14159265), 0.0), 0.65) * 0.74);
			float half_width = beam * mix(0.45, 1.0, pow(clamp(h, 0.0, 1.0), 0.75));
			bool along = abs(q.z) < 1.8;
			// Water standing well over the gunwale is left alone: cutting it would
			// open a window into the sea beside the boat.
			if (along && h > 0.0 && h < 1.25 && abs(q.x) < half_width - 0.012) { discard; }
			vec2 drift = vec2(0.0, -wave_time * (0.6 + hull_speed * 5.0));
			float churn = water_noise(q.xz * vec2(19.0, 11.0) + drift * 2.6).x * 0.6 + water_noise(q.xz * vec2(6.0, 3.0) + drift).x * 0.4;
			float side = abs(q.x) - half_width;
			// A thin lapping line round the hull, swelling into a bow wave.
			if (q.z > -1.95 && q.z < 1.95) {
				float bow = 1.0 - smoothstep(-1.5, 0.2, q.z);
				float reach = 0.07 + hull_speed * (0.06 + bow * 0.22);
				boat_foam = (1.0 - smoothstep(0.02, reach, side)) * step(-0.05, side) * (0.22 + hull_speed * (0.3 + bow * 0.55));
			}
			// Short wake: churned water astern and two spreading crests.
			float aft = q.z - 1.6;
			if (aft > 0.0) {
				float fade = (1.0 - smoothstep(1.0, 6.0, aft)) * smoothstep(0.0, 0.3, aft);
				float arm = abs(q.x) - (0.28 + aft * 0.34);
				float crests = 1.0 - smoothstep(0.01, 0.07 + aft * 0.03, abs(arm));
				float middle = (1.0 - smoothstep(0.08, 0.42 + aft * 0.08, abs(q.x))) * (1.0 - smoothstep(0.5, 3.5, aft));
				boat_foam += (crests * 0.55 + middle * 0.45) * fade * hull_speed;
			}
			boat_foam *= smoothstep(0.42, 0.78, churn);
		}
	}
	// A fresh pit on the beach is dry until the water has seeped in.
	for (int i = 0; i < dry_count; i++) { if (distance(world_pos.xz, dry_pits[i].xy) < dry_pits[i].z) { discard; } }
	// Solid deck volume displaces water; crests cannot flood through timber.
	// This single compact mask also follows expansions, removal and raft yaw.
	if (raft_displacement) {
		vec3 raft_local = (world_to_raft*vec4(world_pos,1.0)).xyz;
		vec2 cell = floor((raft_local.xz+vec2(1.0))/2.0)+vec2(64.0);
		if (raft_local.y > 0.02 && all(greaterThanEqual(cell,vec2(0.0))) && all(lessThan(cell,vec2(128.0)))
			&& texture(raft_deck,(cell+vec2(0.5))/128.0).r>0.5) discard;
	}
	// ---- Underside (swimming below the surface) ----
	// With cull_disabled the plane renders from both sides. From below, shade
	// the surface as a dim water ceiling that glows toward the sun/moon, so
	// the player never sees through the ocean into the sky while swimming.
	// Camera height is consistent across drivers; face winding can differ for
	// the two-sided displaced ocean on the Compatibility path.
	if (CAMERA_POSITION_WORLD.y < world_pos.y - 0.04) {
		float under_time = wave_time * wave_speed;
		vec2 ripple_u = texture(wave_normals,world_pos.xz*.042+vec2(under_time*.003,-under_time*.002)).xy*2.0-1.0;
		vec2 ripple_v = texture(wave_normals,world_pos.zx*.081-vec2(under_time*.005,under_time*.003)).xy*2.0-1.0;
		// Seen from below, daylight fills the surface with bright teal (owner's
		// underwater reference), independent of the darker open-sea palette.
		float look_up = clamp(-normalize(CAMERA_POSITION_WORLD - world_pos).y, 0.0, 1.0);
		vec3 under_base = mix(vec3(0.05, 0.22, 0.26), vec3(0.15, 0.44, 0.47), look_up);
		under_base = mix(under_base, water_night_color, night_factor);
		under_base = mix(under_base, water_twilight_color, twilight_factor * 0.5);
		// Sun/moon light filtering down through the surface: a soft bright patch
		// in the direction of the light, dimmed at night.
		vec3 to_cam_u = normalize(CAMERA_POSITION_WORLD - world_pos);
		vec3 ripple_view = normalize(-to_cam_u+vec3(ripple_u.x+ripple_v.x,0.0,ripple_u.y+ripple_v.y)*.12);
		float sun_through = pow(max(dot(ripple_view, normalize(sun_dir)), 0.0), 6.0);
		float moon_through = pow(max(dot(-to_cam_u, normalize(moon_dir)), 0.0), 8.0);
		under_base += sun_through * sun_glint_color * 0.22 * (1.0 - night_factor);
		under_base += vec3(.045,.14,.15)*(1.0-night_factor)*(1.0+dot(ripple_u,ripple_v)*.35);
		under_base += moon_through * moon_glint_color * 0.12 * moon_factor;
		// Grazing angles (looking sideways along the surface) darken with depth
		// fog so the underside never reads as a thin bright film.
		float grazu = 1.0 - clamp(-to_cam_u.y, 0.0, 1.0);
		under_base *= 1.0 - grazu * 0.45;
		ALBEDO = clamp(under_base, vec3(0.012, 0.03, 0.09), vec3(1.0));
		EMISSION = under_base*(1.4-.9*night_factor)+sun_through*vec3(.40,.50,.46)*(1.0-night_factor);
		// This unshaded palette is linear. Compatibility writes display-space
		// colour directly, while Mobile performs the linear output conversion.
		if (OUTPUT_IS_SRGB) { ALBEDO = pow(ALBEDO,vec3(1.0/2.2)); }
	} else {
	// Everything below is computed in WORLD space (wave normal passed from the
	// vertex stage; the view vector is built from world positions) so fresnel,
	// face lighting and glitter track the true sun/moon directions regardless
	// of camera pitch.
	vec3 n = normalize(wnormal);
	vec3 tocam = normalize(CAMERA_POSITION_WORLD - world_pos);
	float ndv = max(dot(n, tocam), 0.0);  // 1 = looking straight down, 0 = grazing
	vec2 p = world_pos.xz + v_warp;  // warped like the vertex waves: fine detail bends with the swells
	float t = wave_time * wave_speed;

	// Fragment-scale micro ripples (finer than the mesh can displace): three
	// incommensurate directional lobes so the near field reads as irregular
	// moving chop rather than a repeating pattern. Fades out with distance so
	// distant water smooths into atmospheric cobalt.
	float dist = distance(world_pos, CAMERA_POSITION_WORLD);
	float fine = 1.0 - smoothstep(35.0, 170.0, dist);
	// Coarse horizon triangles must not interpolate large near-wave normals
	// into kilometre-long reflection bands. Near waves/CPU buoyancy are intact.
	n=normalize(mix(n,vec3(0.0,1.0,0.0),smoothstep(180.0,600.0,dist)));
	// Filtered moving normals replace the three regular crossed sine bands.
	// Their screen footprint suppresses distant glitter without extra passes.
	float detail_lod = 1.0-smoothstep(0.06,0.45,length(fwidth(p*0.8)));
	vec3 ripple = water_noise(p * 1.7 + vec2(t * 0.24, -t * 0.18));
	// Wind sea in three sizes: metre-long wavelets carry most of the slope, so
	// the mirror breaks into short dashes instead of large camouflage patches.
	vec2 normal_a = texture(wave_normals, p * 0.071 + vec2(t * 0.011,-t * 0.008)).xy * 2.0 - 1.0;
	vec2 normal_b = texture(wave_normals, vec2(p.y,-p.x) * 0.193 + vec2(-t * 0.026,t * 0.021)).xy * 2.0 - 1.0;
	vec2 normal_c = texture(wave_normals, vec2(p.x + p.y,p.y - p.x) * 0.37 + vec2(t * 0.05,t * 0.037)).xy * 2.0 - 1.0;
	vec2 ripple_slope = normal_a * 0.10 + normal_b * 0.13 + normal_c * 0.10 * detail_lod;
	// Broader, irregular wave faces survive farther into the sea. Pixel-footprint
	// filtering removes distant glitter aliasing without flattening nearby swells.
	vec2 swell_uv = p*0.19+vec2(-t*0.10,t*0.07);
	vec3 surface_swell = water_noise(swell_uv);
	float swell_lod = 1.0-smoothstep(0.04,0.7,length(fwidth(swell_uv)));
	ripple_slope += surface_swell.yz*0.065*swell_lod;
	if (surface_detail > 0.6) {
		vec3 small_ripple = water_noise(p * 4.3 + vec2(-t * 0.35, t * 0.29));
		ripple_slope += small_ripple.yz * 0.018 * detail_lod;
	}
	// Realism pass 3: livelier near-field chop so the surface never reads as a
	// glossy plane; still fades with pixel footprint and distance.
	vec3 impact = vec3(0.0);
	if (impact_count > 0) {
		impact = impact_rings(world_pos.xz);
		impact.xy *= 1.0 - smoothstep(60.0, 110.0, dist);
		n = normalize(vec3(n.x - impact.x, n.y, n.z - impact.y));
	}
	vec3 wake = wake_trail(world_pos.xz);
	vec2 rings = visual_tier > 0.25 && dist < 45.0 ? lapping(mirror_raft, world_pos.xz) + lapping(mirror_boat, world_pos.xz) : vec2(0.0);
	n = normalize(vec3(n.x - wake.x - rings.x, n.y, n.z - wake.y - rings.y));
	ripple_slope *= mix(0.55, 1.15, fine) * mix(0.70, 1.0, detail_lod);
	n = normalize(vec3(n.x - ripple_slope.x, n.y, n.z - ripple_slope.y));
	// A wavelet seen from behind shows its neighbour, not a flat bright patch.
	ndv = sqrt(pow(dot(n, tocam), 2.0) + 0.0016);
	float micro_w = (ripple.x - 0.5) * fine * 0.20;

	// Irregular high-frequency breakup shared by glitter and whitecaps. It is a
	// product of two moving directional waves, stretched into lazy broken
	// streaks along the swell — lower frequency than before so the glitter
	// reads as long silk streaks, never confetti.
	float chop = mix(0.40, 1.0, ripple.x);

	// ---- Base color: day -> twilight -> night ----
	vec3 base = mix(water_day_color, water_twilight_color, twilight_factor);
	base = mix(base, water_night_color, night_factor);

	// ---- Sky tone reflected by the surface (per time of day) ----
	// Day: pale blue dome. Twilight (dawn/dusk): warm pale glow near the
	// horizon (the real reason a morning sea reads as a sea, not a dark flat
	// sheet). Night: faint navy. Used by the horizon, fresnel sheen and the
	// sky-mirror band shading so surface structure tracks the actual sky.
	vec3 sky_tone = mix(vec3(0.10, 0.25, 0.36), vec3(0.13, 0.23, 0.32), twilight_factor);
	sky_tone = mix(sky_tone, vec3(0.040, 0.10, 0.18), night_factor);

	// ---- Near/steep = deep navy; far/grazing = lighter cobalt horizon ----
	// Looking almost straight down at close water you see through to the deep
	// column (dark navy like the reference foreground). Toward the horizon the
	// water gains aerial light (medium cobalt, never pale).
	// Far sea brightens toward cobalt over 10-140 m; the steepest close water
	// (viewed almost straight down) darkens to the deep navy foreground.
	float horizon_k = smoothstep(8.0, 150.0, dist);
	// At dawn/dusk the far band catches the pale glow of the bright horizon
	// (lighter + faintly warm), which is what makes a morning sea read as a
	// morning sea instead of a dark flat sheet.
	vec3 hz = mix(water_horizon_color, water_twilight_color * 1.0, twilight_factor);
	hz = mix(hz, sky_tone * 1.35, twilight_factor * 0.6);
	hz = mix(hz, water_night_color * 1.5, night_factor);
	float near_steep = (1.0 - horizon_k) * smoothstep(0.5, 0.95, ndv);
	vec3 deep_body = mix(water_deep_color, water_night_color * 0.72, night_factor);
	base = mix(base, deep_body, near_steep * 0.92);
	base = mix(base, hz, horizon_k * 0.85);

	// ---- Fresnel sheen toward the sky tone (subtle) ----
	float fres = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);

	// ---- Wave-band shading: rolling crest faces catch light, troughs darken ----
	float crest = wave_crest;
	float trough = smoothstep(-1.0, -0.08, -crest);
	base *= 1.0 - trough * 0.32 * (1.0 - horizon_k * 0.75) * (1.0-night_factor*0.55);
	// Neutral wave-band contrast (works at any time of day, incl. night): rolling
	// crests lift and troughs fall so wave bands stay visible even without sun.
	base *= 1.0 + crest * 0.22 * (1.0 - horizon_k * 0.75);
	// At night crests pick up a faint cool lift so the far dark side still shows
	// moving swell structure instead of a uniform navy sheet.
	// Only lift moonlit crests. Subtracting this in troughs made black bands
	// that looked like cloud shadows even with the reflection disabled.
	base += max(crest,0.0) * vec3(0.008, 0.02, 0.035) * night_factor * (1.0 - horizon_k * 0.9);
	// Fragment-scale ripple shading: micro crests catch a little light, micro
	// troughs fall darker — this is what makes the near field read as moving
	// chop instead of a flat tint between the coarse mesh waves.
	base *= 1.0 + micro_w * 0.30;

	// ---- Sky-mirror wave bands (light-independent) ----
	// Wave facets that tilt up enough to reflect the sky dome lift toward the
	// sky tone; facets that reflect other water stay in the deep sea body. The
	// reflection elevation swings with every wave slope, so rolling bands read
	// from ANY viewing azimuth — the side opposite the sun/moon no longer looks
	// flat. Subtle, sea-blue, never white.
	vec3 r = reflect(-tocam, n);
	// A mobile-friendly sky reflection, strongest at grazing angles. This is
	// an analytic sky approximation rather than screen-space scene reflection.
	vec3 reflected_horizon = mix(vec3(0.22, 0.35, 0.43), vec3(0.30, 0.23, 0.20), twilight_factor);
	vec3 reflected_zenith = mix(vec3(0.045, 0.16, 0.27), vec3(0.07, 0.11, 0.22), twilight_factor);
	// Clear moonlit blue bounce at night: do not mirror a black cloud ceiling.
	reflected_horizon = mix(reflected_horizon, vec3(0.065, 0.13, 0.20), night_factor);
	reflected_zenith = mix(reflected_zenith, vec3(0.040, 0.085, 0.15), night_factor);
	reflected_horizon = mix(reflected_horizon,mix(vec3(0.16,0.19,0.21),vec3(0.025,0.04,0.06),night_factor),storm_amount);
	reflected_zenith = mix(reflected_zenith,mix(vec3(0.09,0.11,0.14),vec3(0.012,0.023,0.04),night_factor),storm_amount);
	vec3 reflection = mix(reflected_horizon, reflected_zenith, smoothstep(0.0, 0.85, abs(r.y)));
	// A low sun paints the sea under it: reflected rays that head toward the
	// sun's side of the sky pick up its warm horizon glow (sunset path).
	vec3 sun_flat = normalize(vec3(sun_dir.x, 0.0, sun_dir.z) + vec3(0.0001, 0.0, 0.0));
	vec3 r_flat = normalize(vec3(r.x, 0.0, r.z) + vec3(0.0, 0.0, 0.0001));
	float toward_sun = pow(max(dot(r_flat, sun_flat), 0.0), 3.0);
	float low_sun = smoothstep(0.55, 0.05, sun_dir.y) * smoothstep(-0.12, 0.02, sun_dir.y);
	vec3 glow_col = sun_glint_color * vec3(1.0, 0.62, 0.36);
	reflection = mix(reflection, glow_col * 0.85, toward_sun * low_sun * (1.0 - storm_amount) * smoothstep(0.35, 0.0, max(r.y, 0.0)) * 0.85);
	float photo_mix = clamp(max(pano_day_blend, pano_evening_blend), 0.0, 1.0) * (1.0 - storm_amount * 0.8);
	if (photo_mix > 0.001) {
		// Same equirectangular mapping as SkyMaterial, so clouds line up.
		// Softer slopes for the mirrored sky: full ripple normals turn a photo
		// into marbled blotches, real chop smears it into wave-aligned streaks.
		vec3 n_sky = normalize(vec3(n.x * 0.85, n.y, n.z * 0.85));
		vec3 rs = reflect(-tocam, n_sky);
		vec3 rd = normalize(vec3(rs.x, abs(rs.y) + 0.035, rs.z));
		float lon = 0.5 + atan(rd.z, rd.x) * 0.15915494;
		vec2 sky_uv = vec2(lon, acos(clamp(rd.y, -1.0, 1.0)) * 0.31830989);
		// Every pixel of rough water mirrors a wide patch of sky: a soft image,
		// never the sharp outline of one cloud.
		float sky_lod = 0.0;
		vec3 photo = textureLod(sky_day_pano, vec2(fract(sky_uv.x + pano_drift.x), sky_uv.y), sky_lod).rgb;
		if (pano_morning_blend > 0.001) photo = mix(photo, textureLod(sky_morning_pano, vec2(fract(sky_uv.x + pano_drift.y), sky_uv.y), sky_lod).rgb, pano_morning_blend);
		if (pano_evening_blend > 0.001) photo = mix(photo, textureLod(sky_evening_pano, vec2(fract(sky_uv.x + pano_drift.z), sky_uv.y), sky_lod).rgb, pano_evening_blend);
		// Water reflects a little darker than the sky itself (Fresnel ~0.6-1.0 at
		// grazing views is applied below by the reflection mix).
				photo = mix(photo, vec3(dot(photo, vec3(0.2126, 0.7152, 0.0722))) * vec3(0.92, 1.0, 1.04), 0.10) * vec3(0.86, 1.0, 1.10);
		reflection = mix(reflection, photo * 0.62, photo_mix * 0.75);
	} else {
		float cloud = water_noise(r.xz / max(r.y + 0.4, 0.2) * 2.2 + vec2(t * 0.012, 0.0)).x;
		reflection += smoothstep(0.48, 0.78, cloud) * vec3(0.14, 0.15, 0.14) * (1.0 - night_factor);
	}
	// Planar mirror stand-in: the island ahead and the raft darken the sky's image.
	float share;
	// Long waves bend the picture, ripples only fray its edge.
	vec3 calm = reflect(-tocam, normalize(vec3(wnormal.x * 0.30 - ripple_slope.x * 0.16, 1.0, wnormal.z * 0.30 - ripple_slope.y * 0.16)));
	float drawn = 1.0 - mirror_on;   // silhouettes give way to the real picture
	float seen = mirrored(mirror_isle, world_pos.xz, calm, share) * drawn;
	vec3 isle_tone = mix(vec3(0.20, 0.15, 0.10), vec3(0.030, 0.060, 0.022), smoothstep(0.12, 0.35, share));
	reflection = mix(reflection, isle_tone * mix(1.0, 0.12, night_factor), seen * 0.85);
	seen = mirrored(mirror_raft, world_pos.xz, calm, share) * drawn;
	reflection = mix(reflection, vec3(0.085, 0.060, 0.038) * mix(1.0, 0.15, night_factor), seen * 0.80);
	seen = mirrored(mirror_boat, world_pos.xz, calm, share) * drawn;
	reflection = mix(reflection, mix(vec3(0.030, 0.085, 0.090), vec3(0.26, 0.21, 0.13), smoothstep(0.45, 0.60, share)) * mix(1.0, 0.15, night_factor), seen * 0.80);
	if (mirror_on > 0.01) {
		// A point on the still plane is its own mirror image, so the picture stays
		// put even when it is a frame old. Slopes shift it: sideways a little,
		// up and down a lot, which draws the long broken streaks of real water.
		vec4 spot = mirror_view * vec4(world_pos.x, 0.0, world_pos.z, 1.0);
		vec2 uv = vec2(spot.x, -spot.y) / max(spot.w, 0.01) * 0.5 + 0.5;
		vec2 slope = vec2(wnormal.x, wnormal.z) * 0.55 - ripple_slope * 0.75;
		vec2 side = normalize(vec2(-tocam.z, tocam.x) + vec2(0.0001));
		float soft = 1.0 / (1.0 + dist * 0.018);
		vec2 bend = vec2(dot(slope, side) * 0.16, dot(slope, normalize(tocam.xz + vec2(0.0001))) * 0.42) * soft;
		vec4 image = texture(mirror_image, uv + bend) * 0.5 + texture(mirror_image, uv + bend * 1.7 + vec2(0.0, 0.006)) * 0.5;
		vec2 rim = smoothstep(vec2(0.0), vec2(0.06), uv) * smoothstep(vec2(0.0), vec2(0.06), 1.0 - uv);
		reflection = mix(reflection, image.rgb / max(image.a, 0.05) * 0.85, clamp(image.a, 0.0, 1.0) * rim.x * rim.y * mirror_on * 0.92);
	}
	base = mix(base, reflection, (0.05 + fres * 0.80) * mix(1.0,0.35,night_factor));
	// Dark troughs retain depth beneath brighter moving reflective facets.
	base *= mix(0.82,1.03,smoothstep(-0.7,0.6,crest));
	float refl_up = r.y;
	float mir_k = smoothstep(-0.14, 0.28, refl_up);
	mir_k *= 1.0 - near_steep * 0.7;  // weakest looking straight down
	base = mix(base, sky_tone * 1.1, mir_k * 0.16);
	base *= 1.0 - (1.0 - mir_k) * 0.06 * (1.0-night_factor);

	// Lit wave faces: only faces tilted toward the light on rising crests get the
	// blue-cyan lift (reference crest fronts). Faces away from the sun stay in
	// the deep navy body, so the near field keeps its dark character.
	// Night keeps the blue body: crest faces dim toward a deep sea blue
	// instead of gray, so moonlit waves stay alive (never a gray slab).
	vec3 crest_col = mix(water_crest_color, water_crest_color * vec3(0.30, 0.42, 0.62), night_factor);
	// At dawn/dusk lit crest faces catch the warm horizon glow (kept subtle,
	// still blue-green, never orange water).
	crest_col = mix(crest_col, sky_tone * 1.3, twilight_factor * 0.45);
	vec3 sun_n = normalize(sun_dir);
	float face_lit = pow(max(dot(n, sun_n), 0.0), 2.5);
	float crest_up = smoothstep(0.05, 0.9, crest);
	float face_mix = face_lit * crest_up * (1.0 - horizon_k);
	// Sun by day, moon by night — rising wave fronts facing the active light
	// still catch the crest color after dark (moonlit faces).
	float moon_face = pow(max(dot(n, normalize(moon_dir)), 0.0), 2.5);
	face_mix *= mix(face_lit, moon_face, night_factor) * mix(1.0, 0.55, night_factor);
	// Steep near views look into the water column: less face lighting, more body.
	face_mix *= 1.0 - near_steep * 0.55;
	base = mix(base, crest_col, face_mix * 0.40);
	// Swell faces turned away from the light fall into shade, the cue that
	// lets the eye read wave shapes on open water.
	float away = smoothstep(0.0, 0.42, -dot(n.xz, normalize(sun_n.xz + vec2(0.0001, 0.0))));
	base *= 1.0 - away * 0.22 * (1.0 - horizon_k * 0.8) * (1.0 - night_factor * 0.6);

	// Night dims the whole water body only gently (the deep/horizon mixes above
	// are day-scaled); moon glitter is added afterwards so it still reads.
	base *= mix(1.0, 0.98, night_factor);

	// ---- Specular: broken sun glitter by day, moon shimmer by night ----
	// Highlights only land on crest bands, break into elongated streaks via
	// chop, and fade out with distance — no round dots, no far-field grid.
	float sdot = max(dot(r, sun_n), 0.0);
	float glitter_dist = 1.0 - smoothstep(40.0, 260.0, dist);
	float glitter = (pow(sdot, 22.0) * 0.30 + pow(sdot, mix(70.0,150.0,detail_lod)) * 1.25) * chop
		* mix(0.55, 1.0, glitter_dist)
		* sparkle_strength * (1.0 - night_factor);
	// Moon path: wider lobe + stronger so the shimmer visibly tracks the swell
	// lines at night (the “path of moonlight on water”).
	// A continuous broken silver path reaches the horizon. The old 120 m
	// daytime glitter cutoff erased the distant moon reflection completely.
	float moon_alignment = max(dot(r, normalize(moon_dir)),0.0);
	float moon_distance = 1.0-smoothstep(80.0,420.0,dist);
	float moon_spark = (pow(moon_alignment,32.0)*0.20+pow(moon_alignment,110.0)*0.65)
		* mix(0.22,chop,0.78)*moon_distance*moon_factor*sparkle_strength*0.32;
	// The sun's own image: hard sparks on facets that face it exactly.
	float spark = pow(sdot, 900.0) * detail_lod * step(0.45, ripple.x) * (1.0 - night_factor) * smoothstep(-0.02, 0.10, sun_n.y);
	glitter += spark * 5.0 * (1.0 - smoothstep(20.0, 90.0, dist));
	vec3 light_add = glitter * sun_glint_color + moon_spark * moon_glint_color;

	// Soft broad sheen on wave faces facing each light (kept small).
	float sun_sheen = pow(face_lit, 3.0) * crest_up * 0.05 * (1.0 - night_factor);
	float moon_sheen = pow(max(dot(n, normalize(moon_dir)), 0.0), 8.0) * 0.10 * moon_factor;
	light_add += sun_sheen * sun_glint_color + moon_sheen * moon_glint_color;
	light_add *= 1.0-storm_amount*0.90;

	// ---- Whitecaps: sparse, broken, only on genuinely steep micro-crest
	// facets near the camera. No thresholded blobs, no far-field foam — chop
	// breaks the gate into flecks so it reads as churning foam, not circles.
	float steep = 1.0 - n.y;
	float cap = smoothstep(0.48, 0.86, surface_swell.x) * smoothstep(0.66, 0.9, ripple.x)
		* smoothstep(0.025, 0.10, steep) * smoothstep(0.42,0.82,crest) * chop;
	cap *= 1.0 - smoothstep(12.0, 70.0, dist);
	// Whitecaps stay blue-white at night (moonlit foam, not gray flecks).
	vec3 foam_col = mix(water_foam_color * 0.9, vec3(0.30, 0.40, 0.52), night_factor);
	foam_col = mix(foam_col, water_foam_color * 0.5, twilight_factor * 0.6);
	light_add += cap * foam_col * 0.12 * (1.0 - night_factor * 0.45);

	// Churned white water where something has just gone in.
	light_add += foam_col * smoothstep(0.30, 0.95, impact.z * (0.45 + ripple.x * 0.9)) * 0.55;
	base *= 1.0 + clamp((impact.x + impact.y) * 0.8, -0.35, 0.45);

	// ---- Subsurface light through thin wave crests (realism pass 2026-12) ----
	// When the sun sits behind a rising crest, light crossing the thin water
	// wedge glows turquoise. Cheap analytic term: no extra pass or texture.
	vec3 sss_dir = normalize(vec3(sun_n.x, 0.0, sun_n.z) + vec3(0.0, 0.001, 0.0));
	float back_lit = pow(max(dot(tocam, -sss_dir), 0.0), 3.0);
	float sss = back_lit * smoothstep(0.15, 0.95, crest) * (1.0 - horizon_k * 0.6)
		* smoothstep(-0.05, 0.25, sun_n.y) * (1.0 - night_factor) * (1.0 - storm_amount * 0.6);
	light_add += vec3(0.02, 0.16, 0.14) * sss * 0.55;
	// Sunlight that has crossed the thin top of a wave: the path through the
	// water (short at the crest, long lower down) eats red first, so the lip
	// glows pale green, then turquoise, then the wave's own dark body.
	float lean = max(dot(normalize(n.xz + vec2(0.0001)), sss_dir.xz), 0.0) * smoothstep(0.02, 0.16, length(n.xz));
	float path = mix(3.2, 0.35, smoothstep(-0.1, 0.95, crest));
	vec3 through = exp(-path * vec3(1.55, 0.34, 0.46));
	float open_sun = smoothstep(-0.02, 0.22, sun_n.y) * (1.0 - night_factor) * (1.0 - storm_amount * 0.8);
	float facing_sun = 0.18 + 0.82 * pow(max(dot(-tocam, sss_dir), 0.0), 2.5);
	float lip = smoothstep(0.05, 0.75, crest) * smoothstep(0.96, 0.45, ndv) * (0.25 + 0.75 * lean + 0.35 * smoothstep(0.55, 0.85, ripple.x));
	light_add += through * sun_glint_color * vec3(0.55, 0.95, 0.80) * lip * facing_sun * open_sun * 0.34 * (1.0 - smoothstep(60.0, 220.0, dist));
	// Daylight seen through the thin upper part of every steep wave face: a
	// faint teal body colour, strongest at grazing views of rising crests.
	float thin_face = smoothstep(0.25, 0.95, crest) * pow(1.0 - ndv, 1.5) * (1.0 - horizon_k * 0.7);
	light_add += vec3(0.0, 0.085, 0.075) * thin_face * (1.0 - night_factor) * (1.0 - storm_amount * 0.5) * max(sun_n.y, 0.15);
	// ---- Wind-blown crest foam: stronger winds/storms break the tallest swells.
	float crest_break = smoothstep(0.62 - storm_amount * 0.22, 0.95, crest) * smoothstep(0.35, 0.75, ripple.x + surface_swell.x * 0.5 - 0.25);
	crest_break *= (0.25 + storm_amount * 0.75) * (1.0 - smoothstep(25.0, 140.0, dist));
	light_add += foam_col * crest_break * 0.16 * (1.0 - night_factor * 0.5);
	// Long wind lanes: faint foam streaks stretched along the main swell, the
	// detail that makes open water read as wind-driven sea at a glance.
	vec2 lane_uv = vec2(dot(p, L1_DIR) * 0.55, dot(p, vec2(-L1_DIR.y, L1_DIR.x)) * 4.2) + vec2(t * 0.35, 0.0);
	float lane = smoothstep(0.72, 0.92, water_noise(lane_uv).x) * smoothstep(0.55, 0.85, water_noise(p * 0.9 + vec2(t * 0.2, 0.0)).x);
	lane *= (0.35 + storm_amount * 0.65) * smoothstep(-0.2, 0.6, crest) * (1.0 - smoothstep(18.0, 90.0, dist));
	light_add += foam_col * lane * 0.10 * (1.0 - night_factor * 0.6);

	// ---- Atmospheric haze at the very far field ----
	float haze = smoothstep(60.0, 340.0, dist);
	vec3 haze_col = mix(water_haze_color, water_night_color * 1.3, night_factor);
	haze_col = mix(haze_col, reflected_horizon, twilight_factor * 0.55);
	base = mix(base, haze_col, haze * 0.55);
	// Actual terrain-height masks keep shallows and foam at the beach instead
	// of drawing an arbitrary circular ring. The ocean remains one opaque pass.
	float shore_depth = coastal_depth(world_pos);
	float shallow = (1.0 - smoothstep(0.25, 2.2, max(shore_depth, 0.0)));
	vec3 shallow_colour = mix(vec3(0.018,0.19,0.24), vec3(0.014,0.10,0.15), night_factor);
	base = mix(base, shallow_colour, shallow * 0.60);
	if (shore_depth < 2.6) {
		// Clear shallows: the sand bed seen through the water, its colour eaten
		// by depth (red first), with sunlight dancing on it.
		float down = max(shore_depth, 0.0) * (1.0 + 0.6 * (1.0 - ndv));
		float day = (1.0 - night_factor) * (1.0 - storm_amount * 0.6) * clamp(sun_dir.y * 1.6 + 0.25, 0.1, 1.0);
		vec3 bed = vec3(0.50, 0.42, 0.30) * exp(-down * vec3(1.30, 0.42, 0.36)) * (0.80 + 0.35 * water_noise(world_pos.xz * 0.8).x);
		float net = caustic_web((world_pos.xz + ripple.yz * 0.35) * 0.17, wave_time * 0.45);
		bed *= mix(0.10, 1.0, day) + net * day * 1.1 * smoothstep(0.05, 0.35, down);
		float clear = exp(-down * 1.05) * (1.0 - smoothstep(1.7, 2.6, shore_depth)) * (1.0 - fres * 0.75);
		base = mix(base, bed, clear * 0.85);
	}
	float shore_foam = 1.0 - smoothstep(0.03, 0.24, abs(shore_depth));
	shore_foam *= smoothstep(0.22, 0.72, ripple.x + sin(t * 0.9) * 0.13);
	// Bubbles and gaps, not a smooth white band; at night only the moon lights it.
	float lace = water_noise(world_pos.xz * 5.5 + vec2(t * 0.30, -t * 0.22)).x * 0.6 + water_noise(world_pos.xz * 13.0 - vec2(t * 0.35, 0.0)).x * 0.4;
	shore_foam *= 0.25 + 0.95 * smoothstep(0.34, 0.66, lace);
	light_add += foam_col * shore_foam * 0.38 * (1.0 - night_factor * 0.82);

	light_add += foam_col * boat_foam * 0.3;
	// Trail foam breaks into a net of bubbles as it ages.
	if (wake.z > 0.01) {
		float lacework = water_noise(world_pos.xz * 4.2 + ripple.yz * 0.3).x * 0.55 + water_noise(world_pos.xz * 10.5).x * 0.45;
		light_add += foam_col * smoothstep(0.62 - wake.z * 0.62, 0.92 - wake.z * 0.42, lacework) * smoothstep(0.02, 0.25, wake.z) * 0.42 * (1.0 - night_factor * 0.8);
		base = mix(base, base * 1.25 + vec3(0.0, 0.03, 0.03) * (1.0 - night_factor), wake.z * 0.6);
	}

	// Never-black floor keeps the water reading as water even in deep night.
	// A small additive night fill retains wave/reflection contrast. A large
	// channel-wise minimum flattened most night pixels to one solid blue.
	vec3 col = max(base + light_add + vec3(0.002,0.004,0.009)*night_factor, vec3(0.001,0.002,0.004));
	float storm_luma = dot(col,vec3(0.2126,0.7152,0.0722));
	col = mix(col,vec3(storm_luma)*vec3(0.64,0.79,0.88),storm_amount*0.75);
	// Sparse plankton follows moving wave crests, fading beyond the near water.
	vec2 plankton_cell = floor(world_pos.xz * 1.8);
	float plankton_seed = fract(sin(dot(plankton_cell,vec2(127.1,311.7)))*43758.5453);
	vec2 plankton_local = fract(world_pos.xz * 1.8) - vec2(0.2+plankton_seed*0.6,0.2+fract(plankton_seed*19.7)*0.6);
	float plankton = exp(-dot(plankton_local,plankton_local)*150.0)*step(0.92,plankton_seed)*smoothstep(0.25,0.8,crest);
	col += vec3(0.004,0.07,0.055)*plankton*night_factor*(1.0-smoothstep(12.0,40.0,dist))*surface_detail;
	ALBEDO = col;
	// Compatibility outputs unshaded ALBEDO directly in display space. The
	// shared linear palette needs the same conversion already used below water.
	// Without it, the surface becomes almost black on the fallback renderer.
	if (OUTPUT_IS_SRGB) { ALBEDO = pow(max(ALBEDO, vec3(0.0)), vec3(1.0 / 2.2)); }
	}
}
