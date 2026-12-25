shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Living specks: plankton that flashes when the water is stirred, or the pink
// egg bundles of spawning corals drifting up.
uniform vec3 tint : source_color = vec3(.2,.7,1.0);
uniform float glow = 1.0;
uniform float strength = 0.0;
uniform vec3 stir_at = vec3(0.0);
uniform float stir = 0.0;
varying float light;
void vertex(){
	vec3 at = MODEL_MATRIX[3].xyz;
	float seed = fract(float(INSTANCE_ID)*.6180339);
	float far = distance(at,CAMERA_POSITION_WORLD);
	float blink = pow(max(0.0,sin(TIME*(.7+seed)+seed*40.0)),6.0);
	float push = (1.0-smoothstep(.4,3.2,distance(at,stir_at)))*(.25+stir);
	light = mix(.75,blink*.35+push*(.6+.4*sin(TIME*9.0+seed*60.0))*1.6,glow);
	light *= strength*smoothstep(.35,1.0,far)*(1.0-smoothstep(7.0,12.0,far));
	float s = length(MODEL_MATRIX[0].xyz)*mix(.7,1.0,seed);
	VERTEX = (INV_VIEW_MATRIX*vec4(VERTEX*s,0.0)).xyz+at;
	POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(VERTEX,1.0);
}
void fragment(){
	float r = distance(UV,vec2(.5))*2.0;
	float core = 1.0-smoothstep(mix(.55,.12,glow),mix(.75,.30,glow),r);
	ALBEDO = tint*(core+glow*pow(max(0.0,1.0-r),2.0)*.6);
	ALPHA = clamp(light,0.0,1.0)*mix(.55,1.0,glow);
}
