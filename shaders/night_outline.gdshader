shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
// A second, faint pass over an animal: after dark its shape keeps a moonlit
// edge, so it can be told from the ground. By day it adds nothing.
#include "res://shaders/wind.gdshaderinc"
uniform vec3 tint : source_color = vec3(0.55, 0.72, 0.95);
void fragment() {
	float edge = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = tint * night_glow * (0.035 + 0.26 * edge * edge);
}
