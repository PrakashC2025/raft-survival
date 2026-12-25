shader_type spatial;
render_mode blend_mix,cull_back;
// Wet asphalt: see-through where water lies, so the mirrored street shows below it.
varying vec3 world;
float h21(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
float vn(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.0-2.0*f);return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
	vec2 p=world.xz;
	float pud=vn(p*.33)*.55+vn(p*.9+7.0)*.3+vn(p*2.7)*.15;
	float water=smoothstep(.34,.70,pud);
	float grit=vn(p*14.0)*.5+vn(p*37.0)*.5;
	float look=1.0-abs(dot(normalize(VIEW),NORMAL));
	float mark=step(abs(p.x),.10)*step(.45,fract(p.y/7.0))+step(abs(abs(p.x)-5.9),.07);
	float walk=smoothstep(7.0,7.04,abs(p.x));
	vec3 c=vec3(.040,.042,.047)*(.6+.8*grit);
	c=mix(c,vec3(.33,.32,.29)*(.5+.6*grit),mark*(1.0-water*.5)*.8);
	vec2 slab=abs(fract(p/1.5)-.5);
	c=mix(c,vec3(.085,.083,.082)*(.6+.7*grit)*mix(1.0,.5,step(.485,max(slab.x,slab.y))),walk);
	ALBEDO=c;
	ROUGHNESS=mix(.55,.08,water);SPECULAR=.5;
	ALPHA=1.0-mix(.20,.80,water)*pow(look,1.6);
}
