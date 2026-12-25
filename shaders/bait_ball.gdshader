shader_type spatial;
// A hunted school packed into a ball. The whole ball turns on the graphics
// chip: every fish keeps its own circle, and a hole opens round a hunter.
uniform sampler2D fish_skin : source_color, filter_linear_mipmap;
uniform float size = 2.0;
uniform float shown = 1.0;
uniform vec3 hunter = vec3(99.0);
varying vec3 sea_point;
varying float side_on;
void vertex(){
	float seed = INSTANCE_CUSTOM.w;
	float up = INSTANCE_CUSTOM.y;
	float turn = INSTANCE_CUSTOM.x + TIME*(1.15+.35*seed);
	float shell = INSTANCE_CUSTOM.z*size*(1.0+.10*sin(TIME*1.7+seed*9.0));
	float ring = sqrt(max(.03,1.0-up*up));
	vec3 at = vec3(cos(turn)*ring,up*.86+.10*sin(TIME*1.1+seed*20.0),sin(turn)*ring)*shell;
	vec3 gap = at-hunter; float near = length(gap);
	at += normalize(gap+vec3(.001))*max(0.0,2.4-near)*.9;
	// Heading along the circle; the mesh looks toward -Z.
	vec3 ahead = normalize(vec3(-sin(turn),.18*cos(TIME*1.1+seed*20.0),cos(turn)));
	vec3 right = normalize(cross(ahead,vec3(0.0,1.0,0.0)));
	vec3 top = cross(right,ahead);
	float tail = smoothstep(-.14,.30,VERTEX.z);
	vec3 body = VERTEX; body.x += sin(TIME*15.0+seed*40.0-VERTEX.z*13.0)*(.004+tail*tail*.05);
	mat3 frame = mat3(right,top,-ahead);
	VERTEX = at+frame*body*(.85+.3*seed)*step(.01,shown);
	NORMAL = normalize(frame*NORMAL);
	sea_point = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	side_on = pow(max(0.0,sin(turn*2.0+seed*3.0)),10.0);
}
void fragment(){
	vec3 pigment = texture(fish_skin,UV).rgb*COLOR.rgb;
	float fade = 1.0-exp(-distance(CAMERA_POSITION_WORLD,sea_point)*.025);
	vec3 haze = vec3(.045,.20,.24);
	ALBEDO = mix(pigment,haze,fade*.6);
	ROUGHNESS = .28; METALLIC = .35; SPECULAR = .7;
	EMISSION = pigment*.10+vec3(.55,.80,.85)*side_on*.30*(1.0-fade);
}
