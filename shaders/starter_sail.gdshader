shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/surface_kit.gdshaderinc"
#include "res://shaders/wind.gdshaderinc"
void vertex() {
	// Slack without wind, full and rippling in a gust.
	float strength = clamp(length(world_wind) * 0.38, 0.0, 2.6);
	float gust = wind_gust(NODE_POSITION_WORLD.xz);
	VERTEX.z += (sin(UV.x*6.0+TIME*(1.0+strength))*0.022 + 0.05*gust*sin(UV.x*3.14159))*strength*(1.0-UV.y);
}
void fragment() {
	float weave = sin(UV.x*230.0)*sin(UV.y*190.0)*0.035;
	float stain = sin(UV.x*15.0+UV.y*9.0)*0.04;
	ALBEDO = vec3(0.52,0.48,0.37)+weave+stain;
	ROUGHNESS = 0.90 + weave;
	NORMAL = relief(VERTEX, NORMAL, weave, 0.02);
	BACKLIGHT = vec3(0.42, 0.37, 0.25);
}
