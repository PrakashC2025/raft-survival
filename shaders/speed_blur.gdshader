shader_type canvas_item;
render_mode unshaded;
// High quality only, and only while moving fast. Phones have no motion vectors,
// so the blur is worked out from the camera's own movement: things stream away
// from the point you fly toward, faster near the rim, and a quick turn smears
// sideways. The player, boat or hands in front are left out and stay sharp.
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 goal = vec2(0.5);        // where the movement points, screen space
uniform vec2 turn = vec2(0.0);        // smear of a quick turn
uniform float amount = 0.0;
uniform vec4 keep = vec4(0.5, 0.62, 0.13, 0.30);   // sharp body: centre, half size
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 body = (uv - keep.xy) / keep.zw;
	float sharp = smoothstep(0.75, 1.55, length(body));
	vec2 stream = (uv - goal) * amount * smoothstep(0.10, 0.75, length(uv - goal)) + turn;
	stream *= sharp;
	vec3 sum = texture(scene, uv).rgb * 1.5;
	float weight = 1.5;
	if (dot(stream, stream) > 0.000002) {
		float start = fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584)))) - 0.5;
		for (int i = 0; i < 6; i++) {
			vec2 at = uv - stream * (float(i) + 1.0 + start) / 6.0;
			// Never drag the sharp body out into the streaks.
			float ok = smoothstep(0.8, 1.3, length((at - keep.xy) / keep.zw)) + 0.02;
			sum += texture(scene, clamp(at, vec2(0.001), vec2(0.999))).rgb * ok;weight += ok;
		}
	}
	COLOR = vec4(sum / weight, 1.0);
}
