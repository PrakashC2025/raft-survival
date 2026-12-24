shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled;
// The curved wall of the control room: a chart of the drowned world with a
// sweeping radar line, status bars and a grid.
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.7, 289.3))) * 24634.6345); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 p = vec2(UV.x * 6.0, UV.y);
	vec3 tone = vec3(0.006, 0.035, 0.06);
	vec2 grid = abs(fract(p * vec2(3.0, 9.0)) - 0.5);
	tone += vec3(0.02, 0.11, 0.15) * step(0.47, max(grid.x, grid.y));
	// The middle third is the map: only a few islands stand above the sea.
	if (p.x > 1.55 && p.x < 4.45 && p.y > 0.1 && p.y < 0.9) {
		float land = noise(p * vec2(3.4, 8.0)) * 0.65 + noise(p * vec2(9.0, 21.0)) * 0.35;
		tone += vec3(0.1, 0.55, 0.62) * smoothstep(0.66, 0.69, land);
		tone += vec3(0.16, 0.75, 0.8) * (smoothstep(0.645, 0.66, land) - smoothstep(0.66, 0.675, land));
		vec2 from = (p - vec2(3.0, 0.5)) * vec2(1.0, 2.6);
		float turn = fract((atan(from.y, from.x) - TIME * 0.6) / 6.28318);
		float reach = length(from);
		tone += vec3(0.05, 0.4, 0.3) * pow(turn, 6.0) * step(reach, 1.05);
		tone += vec3(0.1, 0.45, 0.5) * (1.0 - smoothstep(0.004, 0.012, abs(fract(reach * 2.4) - 0.5) / 2.4)) * step(reach, 1.05);
		float mark = length((p - vec2(3.55, 0.36)) * vec2(1.0, 2.6));
		tone += vec3(1.0, 0.55, 0.1) * step(mark, 0.045) * (0.6 + 0.4 * sin(TIME * 4.0));
	} else {
		// Side panels: rows of readings that change now and then.
		vec2 cell = vec2(floor(p.x * 14.0), floor(p.y * 14.0));
		float level = hash(vec2(cell.y, floor(p.x) + floor(TIME * 0.4 + cell.y * 0.37)));
		float inside = fract(p.x);
		float row = step(0.3, fract(p.y * 14.0)) * step(0.15, p.y) * step(p.y, 0.85);
		vec3 ink = hash(vec2(cell.y, floor(p.x))) > 0.82 ? vec3(0.95, 0.55, 0.12) : vec3(0.12, 0.62, 0.72);
		tone += ink * row * step(0.1, inside) * step(inside, 0.1 + level * 0.75) * 0.55;
	}
	tone += vec3(0.2, 0.7, 0.8) * (1.0 - step(0.012, UV.y) * step(UV.y, 0.988));
	ALBEDO = tone * (0.93 + 0.07 * sin(UV.y * 420.0 + TIME * 3.0));
}
