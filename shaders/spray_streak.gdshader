shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Drops drawn as the short streak a camera's open shutter would catch: the
// particle's Y axis follows its velocity (align_y) and the card turns about it.
global uniform vec3 sun_way;
global uniform vec3 sun_tint;
#include "res://shaders/surface_kit.gdshaderinc"
uniform sampler2D drop : source_color, filter_linear_mipmap, repeat_disable;
uniform float stretch = 2.6;
varying vec3 at;
void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 along = normalize(MODEL_MATRIX[1].xyz + vec3(0.0, 0.0001, 0.0));
	vec3 look = normalize(CAMERA_POSITION_WORLD - centre);
	vec3 across = normalize(cross(along, look) + vec3(0.0001));
	float seen = length(cross(along, look));        // a drop flying at the eye stays round
	at = centre + (across * VERTEX.x + along * VERTEX.y * mix(1.0, stretch, seen)) * size;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = at;
}
void fragment() {
	vec4 shape = texture(drop, UV);
	vec3 look = normalize(at - CAMERA_POSITION_WORLD);
	float glint = pow(max(dot(look, sun_way), 0.0), 12.0);
	vec3 sky = mix(vec3(0.50, 0.60, 0.68), vec3(0.04, 0.06, 0.10), night_glow);
	ALBEDO = COLOR.rgb * (sky + sun_tint * (0.35 + 2.0 * glint));
	ALPHA = shape.a * COLOR.a * 0.8;
}
