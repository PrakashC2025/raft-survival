shader_type spatial;
render_mode cull_disabled;
// A brinicle: freezing brine sinking from the ice, sheathed in new ice. It
// grows downward and spreads as frost where it meets the sea floor.
uniform float grown = 0.0;
varying float along;
varying vec3 ridge;
float hash(vec2 p){ return fract(sin(dot(p,vec2(41.3,289.1)))*43758.5453); }
float noise(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f); return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y); }
void vertex(){
	along = .5-VERTEX.y;
	float turn = atan(VERTEX.z,VERTEX.x);
	float knob = noise(vec2(turn*2.2,along*16.0))*.7+noise(vec2(turn*5.0+3.0,along*38.0))*.4;
	float tip = smoothstep(grown,grown-.16,along);
	float foot = smoothstep(.90,1.0,along)*smoothstep(.9,1.0,grown);
	// A crust of new ice spreads where it hangs from the roof.
	float root = smoothstep(.14,0.0,along);
	VERTEX.xz *= (.55+knob*.9)*tip+foot*7.0+root*root*3.5;
	VERTEX.x += sin(along*7.0)*.10; VERTEX.z += cos(along*5.0)*.08;
	if(along>grown) VERTEX.y = .5-grown;
	ridge = vec3(turn,along,knob);
}
void fragment(){
	if(along>grown+.01) discard;
	NORMAL = FRONT_FACING?NORMAL:-NORMAL;
	float rim = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),2.0);
	float frost = noise(vec2(ridge.x*9.0,ridge.y*90.0));
	ALBEDO = mix(vec3(.50,.74,.84),vec3(.90,.97,1.0),frost*.6+rim*.4);
	ROUGHNESS = .22+.4*frost; SPECULAR = .7;
	EMISSION = vec3(.20,.42,.52)*(.45+rim);
}
