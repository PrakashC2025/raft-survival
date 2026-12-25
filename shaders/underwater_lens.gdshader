shader_type canvas_item;
render_mode unshaded;
// High quality only: water between the eye and the reef is never still. The
// picture sways a little, more at the rim of the mask, with a trace of colour
// splitting there. One screen read; the layer is hidden above water.
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform float amount = 0.0;
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 q = uv * 2.0 - 1.0;
	float rim = dot(q, q);
	vec2 sway = vec2(sin(uv.y * 13.0 + TIME * 1.3) + 0.5 * sin(uv.y * 29.0 - TIME * 1.9 + uv.x * 7.0),
		sin(uv.x * 11.0 - TIME * 1.1) + 0.5 * sin(uv.x * 23.0 + TIME * 1.6 + uv.y * 9.0)) * (0.0011 + 0.0011 * rim);
	vec2 hold = smoothstep(vec2(0.0), vec2(0.05), uv) * smoothstep(vec2(0.0), vec2(0.05), 1.0 - uv);
	sway *= amount * hold.x * hold.y;
	vec2 split = q * rim * 0.0011 * amount;
	COLOR = vec4(texture(scene, uv + sway - split).r, texture(scene, uv + sway).g, texture(scene, uv + sway + split).b, 1.0);
}
