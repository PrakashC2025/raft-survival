shader_type spatial;
render_mode cull_disabled,depth_draw_never,shadows_disabled;
instance uniform float seed = 0.0;
instance uniform float strength = 0.0;
instance uniform float wet = 0.0;
void fragment() {
	vec2 p = UV*2.0-1.0;
	float a = atan(p.y,p.x);
	float r = length(p);
	float edge = .62+.13*sin(a*3.0+seed)+.08*sin(a*7.0-seed*2.3)+.05*sin(a*13.0+seed*4.1);
	float body = 1.0-smoothstep(edge-mix(.10,.60,wet),edge,r);
	ALBEDO = mix(vec3(.16,.008,.006),vec3(.30,.02,.018),wet);
	ROUGHNESS = .55;
	SPECULAR = .3;
	ALPHA = body*strength*mix(.86,.42,wet);
}
