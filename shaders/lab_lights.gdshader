shader_type spatial;
render_mode unshaded, shadows_disabled;
// Light strips and status lamps of the AEON lab. COLOR.rgb is the light; with
// `blink` set, COLOR.a gives every lamp its own rhythm.
uniform float blink : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	float phase = COLOR.a * 97.0;
	float on = step(0.32, fract(TIME * (0.25 + fract(phase) * 1.3) + phase));
	ALBEDO = COLOR.rgb * mix(1.0, 0.12 + 0.88 * on, blink);
}
