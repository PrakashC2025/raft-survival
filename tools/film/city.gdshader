shader_type spatial;
render_mode cull_back;
// City towers: a curtain wall of windows in metre units, dark glass that mirrors
// the sky, floors that light one by one, and AEON's red spreading over them.
uniform float alert : hint_range(0.0,1.0) = 0.0;      // how far the red has spread
uniform vec3 heart = vec3(0.0);                        // AEON's spire
uniform float reach = 0.0;                             // metres it has reached
varying vec3 world;
varying vec3 facing;
varying float seed;
float h21(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	facing=normalize((MODEL_MATRIX*vec4(NORMAL,0.0)).xyz);
	seed=INSTANCE_CUSTOM.x;
}
void fragment(){
	float along=abs(facing.x)>abs(facing.z)?world.z:world.x;
	float kind=floor(seed*4.0);
	vec2 pitch=kind<1.0?vec2(1.6,3.6):kind<2.0?vec2(3.2,3.4):kind<3.0?vec2(2.2,3.8):vec2(4.5,3.6);
	vec2 cell=vec2(along,world.y)/pitch;
	vec2 id=floor(cell);vec2 f=fract(cell);
	vec2 aa=fwidth(cell);
	float blur=clamp(max(aa.x,aa.y)*1.4,0.0,1.0);
	vec2 frame=kind<1.0?vec2(.05,.16):kind<2.0?vec2(.22,.30):kind<3.0?vec2(.02,.24):vec2(.10,.34);
	float glass=smoothstep(frame.x-aa.x,frame.x+aa.x,min(f.x,1.0-f.x))*smoothstep(frame.y-aa.y,frame.y+aa.y,f.y);
	glass=mix(glass,(1.0-2.0*frame.x)*(1.0-frame.y),blur);
	float roof=step(.6,abs(facing.y));glass*=1.0-roof;
	vec3 wall=mix(vec3(.30,.31,.33),vec3(.46,.41,.35),fract(seed*7.3))*(.75+.25*h21(floor(cell*vec2(.25,.5))+seed))*.36;
	float streak=h21(vec2(floor(along*1.7),seed*31.0));
	wall*=.88+.12*streak;
	float on=step(.80,h21(id+seed*91.0));
	float tint=h21(id*1.7+seed*17.0);
	vec3 lamp=mix(vec3(1.0,.72,.40),vec3(.75,.88,1.0),step(.75,tint))*(.35+.65*tint);
	float red=alert*smoothstep(0.0,60.0,reach-distance(world,heart));
	lamp=mix(lamp,vec3(1.0,.02,.01),red);on=mix(on,step(.70,h21(id+seed*3.0)),red);
	on=mix(on,mix(.2,.45,red),blur*.8);
	ALBEDO=mix(wall,mix(vec3(.035,.05,.065),vec3(.05,.075,.085),h21(id+3.0)),glass);
	ROUGHNESS=mix(.82,.10,glass);METALLIC=mix(.0,.55,glass);SPECULAR=.6;
	EMISSION=lamp*on*glass*.42;
}
