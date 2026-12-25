shader_type spatial;
render_mode cull_back;
#include "res://shaders/surface_kit.gdshaderinc"
// Corals, sponges and reef heads (models/reef): colour and the dark of the
// hollows come with the mesh, an instance colour tints each colony.
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D stone_colour : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D stone_height : filter_linear_mipmap, repeat_enable;
uniform float stone = 0.0;      // 1 for a reef head: limestone grain between the colonies
uniform float daylight = 1.0;
uniform vec4 rim = vec4(0.0, 0.0, 100000.0, 100001.0);
varying vec3 sea_point;
varying vec3 sea_normal;
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	sea_point = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	float sink = 8.5*smoothstep(rim.z,rim.w,distance(root.xz,rim.xy));
	VERTEX += (inverse(MODEL_MATRIX)*vec4(0.0,-sink,0.0,0.0)).xyz;sea_point.y -= sink;
	sea_normal = normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
	vec3 pigment = COLOR.rgb;
	float range = distance(CAMERA_POSITION_WORLD,sea_point);
	// The side that faces the eye most picks the plane the grain lies on.
	vec3 a = abs(sea_normal);
	vec2 plane = a.y>max(a.x,a.z) ? sea_point.xz : (a.x>a.z ? sea_point.zy : sea_point.xy);
	// Pores and folds deep enough to hide behind each other, on High and near.
	float scale = mix(3.0,1.3,stone);
	float walk = relief_share(range,8.0);
	float hollow = 1.0;
	if (walk>.01) {
		vec3 to_eye = normalize(CAMERA_POSITION_WORLD-sea_point);
		vec3 v = a.y>max(a.x,a.z) ? vec3(to_eye.x,to_eye.z,abs(to_eye.y)) : (a.x>a.z ? vec3(to_eye.z,to_eye.y,abs(to_eye.x)) : vec3(to_eye.x,to_eye.y,abs(to_eye.z)));
		plane = parallax_walk(stone_height,plane*scale,v,mix(.012,.045,stone)*scale*walk,log2(max(range*.7,1.0)))/scale;
		hollow = mix(1.0,smoothstep(-.2,.6,texture(stone_height,plane*scale).r),walk);
	}
	vec3 grain = texture(stone_colour,plane*1.3).rgb;
	float light = dot(grain,vec3(.3,.6,.1));
	float saturation = max(pigment.r,max(pigment.g,pigment.b))-min(pigment.r,min(pigment.g,pigment.b));
	pigment *= mix(1.0,.45+light*2.1,stone*(1.0-smoothstep(.10,.30,saturation)*.7));
	// Living tissue: rows of little polyps, near enough to be seen.
	float near = 1.0-smoothstep(3.0,11.0,range);
	float polyps = sin(plane.x*170.0+sin(plane.y*31.0)*2.0)*sin(plane.y*170.0+sin(plane.x*37.0)*2.0);
	pigment *= (1.0+polyps*.13*near)*mix(.55,1.0,hollow);
	NORMAL_MAP = texture(stone_normal,plane*scale).rgb;
	NORMAL_MAP_DEPTH = .35+.5*stone;
	float depth = max(0.0,-sea_point.y);
	float sun = daylight*exp(-depth*.030);
	vec2 c = sea_point.xz*1.7+sea_point.y*.6;
	float net = sin(c.x+TIME*.9+sin(c.y*1.3-TIME*.6)*1.4)*sin(c.y*1.1-TIME*.7+sin(c.x*.9+TIME*.5)*1.6);
	float caustic = pow(1.0-abs(net),7.0)*smoothstep(.0,.8,sea_normal.y)*sun;
	vec3 haze = mix(vec3(.055,.24,.27),vec3(.012,.055,.095),smoothstep(8.0,65.0,depth));
	float fade = 1.0-exp(-range*.021);
	ALBEDO = mix(pigment,haze,fade*.88);
	ROUGHNESS = .78;SPECULAR = .3;
	EMISSION = haze*fade*.10+pigment*(.10*sun+caustic*.55)*(1.0-fade);
}
