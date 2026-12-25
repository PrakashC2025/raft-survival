shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// A gas bubble: clear in the middle, a bright rim, light caught on top; big
// ones flatten into rocking domes as they rise.
varying float seed;
void vertex(){
	vec3 at = MODEL_MATRIX[3].xyz;
	seed = fract(float(INSTANCE_ID)*.6180339);
	float s = length(MODEL_MATRIX[0].xyz);
	float flat_by = clamp((s-.6)*.55,0.0,.45);
	vec2 q = VERTEX.xy*vec2(1.0+flat_by,1.0-flat_by)*s;
	float rock = sin(TIME*(5.0+3.0*seed)+seed*30.0)*flat_by*.8;
	q = mat2(vec2(cos(rock),sin(rock)),vec2(-sin(rock),cos(rock)))*q;
	at.x += sin(TIME*4.0+seed*50.0)*.04*s;
	POSITION = PROJECTION_MATRIX*(VIEW_MATRIX*vec4(at,1.0)+vec4(q,0.0,0.0));
}
void fragment(){
	vec2 p = (UV-.5)*2.0; float r = length(p);
	float rim = smoothstep(.55,.92,r)*(1.0-smoothstep(.93,1.0,r));
	float spot = 1.0-smoothstep(.0,.26,distance(p,vec2(-.28,-.48)));
	ALBEDO = mix(vec3(.45,.78,.82),vec3(.95,1.0,1.0),spot);
	ALPHA = (1.0-smoothstep(.95,1.0,r))*(.07+rim*.55*(1.0-.4*p.y)+spot*.7);
}
