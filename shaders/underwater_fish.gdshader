shader_type spatial;
uniform sampler2D fish_skin : source_color, filter_linear_mipmap;
uniform bool textured = false;
uniform vec4 body_colour : source_color = vec4(.57,.65,.63,1.0);
uniform float daylight = 1.0;
varying vec3 sea_point;
varying float back;
varying flat float fish_seed;
void vertex(){
	// Body wave from head to tail, a little faster for each fish so the school never beats in step.
	float tail = smoothstep(-.1,.7,VERTEX.z);
	float speed = 4.8+fract(float(INSTANCE_ID)*.37)*1.6;
	VERTEX.x += sin(TIME*speed+float(INSTANCE_ID)*.73-VERTEX.z*7.0)*tail*.028;
	sea_point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	back = (MODEL_NORMAL_MATRIX*NORMAL).y;
	fish_seed = float(INSTANCE_ID);
}
void fragment(){
	vec3 skin = textured?texture(fish_skin,UV).rgb:body_colour.rgb;
	vec3 pigment = skin*COLOR.rgb;
	// Countershading: dark back seen from above, pale silver belly seen from below.
	pigment *= mix(1.18,.62,smoothstep(-.35,.75,back));
	float distance_fade=1.0-exp(-distance(CAMERA_POSITION_WORLD,sea_point)*.025);
	float depth=max(0.0,-sea_point.y);
	vec3 haze=mix(vec3(.055,.24,.27),vec3(.012,.055,.095),smoothstep(8.0,65.0,depth));
	ALBEDO=mix(pigment,haze,distance_fade*.65);
	// Silver scales flash when a fish turns its side to the light.
	float rim = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),3.0);
	float flash = pow(max(0.0,sin(TIME*1.3+fish_seed*2.1)),12.0);
	vec3 sheen = vec3(.55,.80,.82)*(rim*.35+flash*.30)*daylight*exp(-depth*.03);
	ROUGHNESS=.32;METALLIC=.35;SPECULAR=.7;
	EMISSION=pigment*.16*(.4+.6*daylight)+sheen*(1.0-distance_fade)+haze*distance_fade*.08;
}
