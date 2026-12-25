shader_type spatial;
// The dark visor and the face on it. UV runs -1..1 across the visor.
uniform vec2 look = vec2(0.0);          // where the eyes point
uniform float blink = 0.0;              // 1 = shut
uniform float happy = 0.0;              // arched, smiling eyes
uniform float alarm = 0.0;              // narrow and warmer
uniform float sad = 0.0;
uniform float talk = 0.0;               // 0..1 loudness of the voice
uniform float awake = 1.0;
uniform vec3 light_color : source_color = vec3(0.45, 0.86, 1.0);
varying vec2 at;
void vertex() { at = UV; }
float round_box(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
void fragment() {
	vec2 p = at * vec2(1.0, 0.72);
	float side = sign(p.x);
	vec2 e = vec2(abs(p.x) - 0.40, p.y - 0.10) - vec2(look.x * side, look.y) * vec2(0.13, 0.10);
	float open = mix(0.235, 0.022, blink) * mix(1.0, 0.55, alarm);
	// Alarm tilts the lids inward, sadness outward.
	e.y += e.x * (0.45 * alarm - 0.42 * sad);
	float eye = round_box(e, vec2(0.135, open), min(0.125, open));
	float arch = abs(length(e - vec2(0.0, -0.13)) - 0.20) - 0.045;
	arch = max(arch, -(e.y + 0.03));
	eye = mix(eye, arch, step(0.5, happy) * (1.0 - step(0.5, blink)));
	float w = fwidth(p.x) * 1.2 + 0.004;
	float ink = 1.0 - smoothstep(-w, w, eye);
	float halo = exp(-max(eye, 0.0) * 13.0) * 0.32;
	// Bright lower lid and a small glint keep the eye from looking flat.
	float depth = mix(0.72, 1.15, smoothstep(-0.2, 0.2, -e.y));
	float glint = 1.0 - smoothstep(0.030, 0.045, length(e - vec2(-0.05 * side, 0.10)));
	// Mouth: a short line that opens and waves with the voice.
	float wave = sin(p.x * 34.0 + TIME * 19.0) * 0.6 + sin(p.x * 21.0 - TIME * 13.0) * 0.4;
	float curve = p.y + 0.37 - p.x * p.x * mix(0.55, -0.6, sad) * (1.0 - talk);
	float reach = 1.0 - smoothstep(0.13, 0.26, abs(p.x));
	float mouth = abs(curve - wave * talk * 0.10 * reach) - (0.014 + 0.030 * talk * reach);
	float lip = (1.0 - smoothstep(-w, w, mouth)) * reach;
	vec3 tint = mix(light_color, vec3(1.0, 0.55, 0.22), alarm * 0.75);
	float edge = 1.0 - smoothstep(0.90, 1.0, length(at));
	ALBEDO = vec3(0.010, 0.016, 0.022);
	ROUGHNESS = 0.07;
	SPECULAR = 0.7;
	float scan = 0.94 + 0.06 * sin(at.y * 130.0);
	EMISSION = (tint * (ink * depth + halo) * 1.9 * scan + vec3(1.0) * glint * ink * (1.0 - happy) * 1.1 + tint * lip * (0.9 + 1.3 * talk)) * edge * awake;
}
