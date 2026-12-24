shader_type spatial;
// Volcano Isle and Winter Isle ground.
render_mode cull_back;
#include "res://shaders/surface_kit.gdshaderinc"
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_arm : filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool winter = false;
// A loose volcanic boulder: basalt only, no beach, ash or cracks.
uniform bool boulder = false;
varying vec3 local_point;
varying vec3 local_normal;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// Distance to the edge of a cell, for cooled-crust cracks.
float crack(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	float first = 8.0; float second = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 n = vec2(float(x), float(y));
			vec2 d = n + vec2(hash(i + n), hash(i + n + 17.0)) - f;
			float l = dot(d, d);
			if (l < first) { second = first; first = l; } else if (l < second) { second = l; }
		}
	}
	return sqrt(second) - sqrt(first);
}
void vertex() { local_point = VERTEX; local_normal = NORMAL; }
void fragment() {
	vec3 n = normalize(local_normal);
	vec3 weights = pow(abs(n), vec3(5.0)); weights /= max(dot(weights, vec3(1.0)), 0.001);
	vec3 p = local_point * 0.24;
	vec3 rock = texture(rock_albedo, p.yz).rgb * weights.x + texture(rock_albedo, p.xz).rgb * weights.y + texture(rock_albedo, p.xy).rgb * weights.z;
	float grain = texture(rock_arm, p.xz * 3.7).r;
	float tone = dot(rock, vec3(.2126, .7152, .0722));
	vec2 at = local_point.xz;
	float broad = noise(at * 0.11 + 5.0);
	float patchy = noise(at * 0.42 + 13.0);
	float fine = noise(at * 2.1);
	vec3 bump = texture(rock_normal, p.xz).rgb;
	float depth = 0.6;
	vec3 colour;
	float rough = 0.93;
	vec3 glow = vec3(0.0);
	if (winter) {
		float wet = 1.0 - smoothstep(0.25, 0.75, local_point.y + (patchy - 0.5) * 0.3);
		float snow = smoothstep(.76, .96, n.y) * smoothstep(.55, 1.25, local_point.y + (patchy - 0.5) * 0.7 + (fine - 0.5) * 0.25);
		// Wind scours the crests down to frozen ground here and there.
		float scoured = smoothstep(0.66, 0.80, broad * 0.45 + patchy * 0.45 + grain * 0.18) * smoothstep(8.0, 15.0, length(at));
		snow *= 1.0 - scoured * 0.9;
		vec3 frozen = mix(rock * vec3(.20, .22, .24), vec3(.11, .10, .07), smoothstep(0.4, 0.8, fine));
		// Blue hollows, bright wind-packed ridges and streaks along the wind.
		float drift = noise(vec2(at.x * 0.18 + at.y * 0.06, at.y * 0.75 - at.x * 0.22));
		float shade = smoothstep(0.2, 0.8, drift * 0.55 + broad * 0.45);
		vec3 white = mix(vec3(.30, .39, .52), vec3(.55, .60, .66), shade) * (0.93 + 0.10 * fine);
		white += vec3(0.20) * step(0.985, hash(floor(at * 26.0)));
		colour = mix(frozen * (1.0 - wet * .35), white, snow);
		// A thin glaze of ice where the snow meets the sea.
		float glaze = (1.0 - smoothstep(0.05, 0.22, abs(local_point.y + (patchy - 0.5) * 0.3 - 0.62))) * step(0.35, fine);
		colour = mix(colour, vec3(.26, .42, .52), glaze);
		rough = mix(mix(0.93, 0.35, wet), mix(0.78, 0.55, shade), snow);
		rough = mix(rough, 0.15, glaze);
		vec2 ripple = vec2(cos(at.y * 4.6 + noise(at * 0.7) * 6.0), sin(at.x * 1.3 + at.y * 4.6)) * 0.035;
		bump = mix(bump, vec3(0.5 + ripple.x, 0.5 + ripple.y, 1.0), snow * 0.85);
		depth = mix(0.6, 0.45, snow);
	} else {
		float steep = 1.0 - n.y;
		float r = length(at);
		vec3 basalt = vec3(.030, .030, .034) * (0.5 + tone * 2.6);
		vec3 ash = vec3(.135, .112, .092) * (0.65 + tone * 1.3) * (0.82 + 0.36 * fine);
		vec3 rust = vec3(.185, .062, .030) * (0.55 + tone * 2.0);
		colour = mix(basalt, ash, smoothstep(0.38, 0.62, broad * 0.6 + patchy * 0.4 - steep * 0.8));
		// Iron-red scoria on the cone and in scattered beds below it.
		float cone = smoothstep(21.0, 13.0, r);
		float red = smoothstep(0.50, 0.70, patchy * 0.6 + noise(at * 0.17 + 40.0) * 0.55 + cone * 0.22 - 0.06);
		colour = mix(colour, rust, red * (0.55 + 0.45 * cone));
		// Flow ropes down the flanks and pale sulphur round the vent.
		float ropes = noise(vec2(atan(at.y, at.x) * 14.0, r * 0.35));
		colour = mix(colour, basalt * 0.7, smoothstep(0.55, 0.75, ropes) * cone * smoothstep(0.05, 0.2, steep));
		float sulphur = smoothstep(9.5, 7.2, r) * smoothstep(0.45, 0.7, fine * 0.5 + patchy * 0.5);
		colour = mix(colour, vec3(.36, .28, .06), sulphur);
		// Loose dark grit.
		colour *= 1.0 - 0.35 * step(0.82, hash(floor(at * 9.0)));
		colour += vec3(.07, .055, .045) * step(0.975, hash(floor(at * 7.0) + 3.0));
		// Black sand beach, glossy where the sea wets it.
		float lap = (noise(at * 0.5) - 0.5) * 0.18;
		float beach = 1.0 - smoothstep(0.95, 1.30, local_point.y + lap + (fine - 0.5) * 0.18);
		vec3 black_sand = texture(sand_albedo, at * 0.42).rgb * vec3(.11, .105, .11) + vec3(.10) * step(0.985, hash(floor(at * 14.0)));
		colour = mix(colour, black_sand, beach);
		float wet = 1.0 - smoothstep(0.22, 0.38, local_point.y + lap);
		colour *= mix(1.0, 0.45, wet);
		rough = mix(0.93, 0.18, wet);
		depth = mix(0.9, 0.25, beach);
		// Cooled crust cracks; the ones beside the lava still glow.
		float angle = atan(at.y, at.x);
		float along = clamp((r - 8.2) / 22.8, 0.0, 1.0);
		float way = 2.4 + sin(along * 5.0) * 0.12;
		float aside = distance(at, vec2(cos(way), sin(way)) * mix(8.2, 31.0, along));
		float hot = max(1.0 - smoothstep(0.6, 3.4, aside + (patchy - 0.5) * 1.6), (1.0 - smoothstep(5.6, 8.4, r + (patchy - 0.5) * 2.0)) * step(0.0, angle + 9.0));
		float split = crack(at * 0.85 + vec2(noise(at * 1.3), noise(at * 1.3 + 9.0)) * 0.55);
		float open = (1.0 - smoothstep(0.02, 0.09, split)) * (1.0 - beach);
		float shown = smoothstep(0.30, 0.55, noise(at * 0.2 + 70.0));
		colour *= 1.0 - open * max(shown, hot) * 0.75;
		glow = vec3(1.0, 0.20, 0.015) * open * hot * (1.6 + sin(TIME * 1.6 + patchy * 20.0) * 0.5);
		colour = mix(colour, basalt * 0.6, hot * 0.7);
		if (boulder) {
			colour = mix(basalt, rust, smoothstep(0.55, 0.8, noise(local_point.xy * 3.0 + local_point.z * 2.0)) * 0.6) * 1.2;
			glow = vec3(0.0); rough = 0.88; depth = 0.9;
		}
	}
	ALBEDO = colour;
	ROUGHNESS = rough;
	float sunk = 1.0 - smoothstep(-0.35, 0.05, local_point.y);
	float net = sunk > 0.01 ? caustic_web(local_point.xz * 0.16, TIME * 0.5) * sunk * (1.0 - night_glow) : 0.0;
	EMISSION = glow + ALBEDO * net * 1.4;
	NORMAL_MAP = bump; NORMAL_MAP_DEPTH = depth;
	AO = mix(.75, 1.0, grain);
}
