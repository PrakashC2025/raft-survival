shader_type spatial;
#include "res://shaders/surface_kit.gdshaderinc"
// Layered dry palm thatch over a roof tile. Rows run across the tile every
// 25 cm so neighbouring tiles continue the same courses; each row's lower edge
// is ragged and shadowed by the row above it.
uniform vec3 straw_dark : source_color = vec3(0.27,0.21,0.11);
uniform vec3 straw_light : source_color = vec3(0.55,0.45,0.27);
varying vec3 v_pos;
varying vec3 v_world;
varying vec3 v_world_normal;
float hash12(vec2 p){p=fract(p*vec2(123.34,345.45));p+=dot(p,p+34.345);return fract(p.x*p.y);}
float vnoise(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.0-2.0*f);
	return mix(mix(hash12(i),hash12(i+vec2(1,0)),f.x),mix(hash12(i+vec2(0,1)),hash12(i+vec2(1,1)),f.x),f.y);}
void vertex(){
	v_pos=VERTEX;
	v_world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	v_world_normal=normalize((MODEL_MATRIX*vec4(NORMAL,0.0)).xyz);
}
void fragment(){
	float course=(v_pos.z+1.0)/0.25+(vnoise(vec2(v_pos.x*9.0,floor((v_pos.z+1.0)/0.25)))-0.5)*0.35;
	float row=floor(course);
	float t=fract(course);
	float fiber=vnoise(vec2(v_pos.x*70.0+row*13.0,v_pos.z*2.5));
	float fiber2=vnoise(vec2(v_pos.x*31.0-row*7.0,v_pos.z*5.0+3.0));
	vec3 straw=mix(straw_dark,straw_light,clamp(fiber*0.7+fiber2*0.5-0.1,0.0,1.0));
	straw*=0.90+0.18*vnoise(vec2(v_world.x*1.3+row*3.1,row*0.7));
	// Shadow under the overlapping edge of the course above.
	straw*=mix(0.50,1.0,smoothstep(0.0,0.30,t));
	// Sun-greyed patches across the whole roof, independent of tile edges.
	float aged=smoothstep(0.45,0.85,vnoise(v_world.xz*0.9));
	straw=mix(straw,vec3(dot(straw,vec3(0.3,0.59,0.11)))*vec3(0.96,0.94,0.88),aged*0.30);
	ALBEDO=straw;
	ROUGHNESS=0.86+fiber*0.12;
	NORMAL=relief(VERTEX,NORMAL,fiber*0.6+smoothstep(0.0,0.30,t),0.012);
	SPECULAR=0.12;
	AO=mix(0.75,1.0,smoothstep(0.0,0.3,t));
}
