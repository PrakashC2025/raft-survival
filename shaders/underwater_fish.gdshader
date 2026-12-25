shader_type spatial;
// Swimming fish built by scripts/fish_visual.gd: head toward -Z, tail toward +Z.
// Colours come from the mesh's vertex colours (times a school's instance colour).
uniform sampler2D fish_skin : source_color, filter_linear_mipmap;
uniform bool textured = false;
uniform vec4 body_colour : source_color = vec4(1.0);
uniform float daylight = 1.0;
// True for a single fish node: its world position picks its own swim rhythm.
uniform bool single_fish = false;
// A school sends each fish's tail phase and effort with its instance.
uniform bool schooling = false;
// A lone fish passes its own tail beat, which follows its speed.
instance uniform float beat_phase = -1.0;
varying vec3 sea_point;
varying float back;
varying flat float fish_seed;
void vertex(){
	// A travelling body wave: the head barely moves, the tail sweeps wide.
	// Each fish beats at its own pace, so a school never moves in step.
	fish_seed = single_fish ? fract(dot(floor(MODEL_MATRIX[3].xyz * 4.0), vec3(.137, .071, .213))) * 40.0 : float(INSTANCE_ID);
	float tail = smoothstep(-.14, .30, VERTEX.z);
	float speed = 6.5 + fract(fish_seed * .37) * 2.5;
	float beat = beat_phase < 0.0 ? TIME * speed + fish_seed * .73 : beat_phase * 1.6;
	float effort = 1.0;
	if (schooling) { beat = INSTANCE_CUSTOM.x; effort = clamp(INSTANCE_CUSTOM.y,.12,1.4); }
	float wave = sin(beat - VERTEX.z * 13.0);
	VERTEX.x += wave * (.004 + tail * tail * .046) * effort;
	// The head swings a little the other way, as a real fish's does.
	VERTEX.x -= sin(beat) * .006 * (1.0 - tail) * effort;
	sea_point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	back = (MODEL_NORMAL_MATRIX*NORMAL).y;
}
void fragment(){
	vec3 skin = textured?texture(fish_skin,UV).rgb:body_colour.rgb;
	vec3 pigment = skin*COLOR.rgb;
	// Light from above: backs a little brighter, bellies a little shaded.
	pigment *= mix(.88,1.06,smoothstep(-.6,.8,back));
	float distance_fade=1.0-exp(-distance(CAMERA_POSITION_WORLD,sea_point)*.025);
	float depth=max(0.0,-sea_point.y);
	vec3 haze=mix(vec3(.055,.24,.27),vec3(.012,.055,.095),smoothstep(8.0,65.0,depth));
	ALBEDO=mix(pigment,haze,distance_fade*.65);
	// Silver scales flash when a fish turns its side to the light.
	float rim = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),3.0);
	float flash = pow(max(0.0,sin(TIME*1.3+fish_seed*2.1)),12.0);
	vec3 sheen = vec3(.55,.80,.82)*(rim*.30+flash*.28)*daylight*exp(-depth*.03);
	ROUGHNESS=.30;METALLIC=.30;SPECULAR=.7;
	EMISSION=pigment*.12*(.4+.6*daylight)+sheen*(1.0-distance_fade)+haze*distance_fade*.08;
}
