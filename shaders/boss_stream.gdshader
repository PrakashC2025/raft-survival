shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// A jet, flame or beam between a machine and whatever it hits. The mesh is a
// unit cylinder scaled to length; UV.y runs along it from the muzzle.
uniform sampler2D noise : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.6, 0.85, 1.0);
uniform vec3 heart : source_color = vec3(1.0);
uniform float long_ = 10.0;
uniform float ragged = 0.5;
uniform float solid = 0.7;
uniform float speed = 3.0;

void fragment() {
	float edge = abs(dot(normalize(NORMAL), normalize(VIEW)));
	vec2 at = vec2(UV.x * 2.0, UV.y * long_ * 0.22 - TIME * speed);
	float a = texture(noise, at * vec2(0.5, 0.35)).g;
	float b = texture(noise, at * vec2(1.0, 0.8) + vec2(0.37, TIME * -0.7)).g;
	float cloud = mix(1.0, smoothstep(0.25, 0.75, a * 0.6 + b * 0.5), ragged);
	float core = smoothstep(0.55, 1.0, edge);
	ALBEDO = mix(tint, heart, core * (1.0 - ragged * 0.5)) * mix(0.8, 1.25, cloud);
	float ends = smoothstep(0.0, 0.03, UV.y) * smoothstep(1.0, 0.86 - ragged * 0.25, UV.y);
	ALPHA = clamp(smoothstep(0.05, 0.75, edge) * cloud * solid * ends, 0.0, 1.0);
}
