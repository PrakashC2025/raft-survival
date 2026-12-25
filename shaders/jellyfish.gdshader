shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// A moon jelly: the bell squeezes, throws the animal upward and opens again,
// arms and threads trailing behind the beat. UV2.x: 0 bell, 1 arm, 2 thread.
varying float kind;
varying float rim;
varying flat float seed;
void vertex(){
	seed = INSTANCE_CUSTOM.x; kind = UV2.x;
	float beat = TIME*(1.5+.5*seed)+seed*40.0;
	float squeeze = pow(max(0.0,sin(beat)),1.6);
	rim = UV.y;
	if(kind<.5){
		VERTEX.xz *= 1.0-.30*squeeze*UV.y; VERTEX.y += -.10*squeeze*UV.y*UV.y+.06*squeeze;
		VERTEX.xz *= 1.0+.03*sin(UV.x*50.3)*UV.y;
	}else{
		float late = beat-UV.y*2.2; float drag = UV.y*UV.y;
		VERTEX.xz *= 1.0-.22*pow(max(0.0,sin(late)),1.6);
		VERTEX.x += sin(late*.8+UV.x*9.0)*.16*drag; VERTEX.z += cos(late*.7+UV.x*7.0)*.16*drag;
	}
	VERTEX.y += .20*sin(beat-1.1)+.5*sin(TIME*.13+seed*20.0);
	VERTEX.x += sin(TIME*.11+seed*31.0)*.8; VERTEX.z += cos(TIME*.09+seed*17.0)*.8;
}
void fragment(){
	vec3 n = FRONT_FACING?NORMAL:-NORMAL; NORMAL = n;
	float edge = 1.0-clamp(abs(dot(n,VIEW)),0.0,1.0);
	vec3 milk = mix(vec3(.62,.80,.95),vec3(.95,.66,.86),step(.6,seed));
	float alpha;
	if(kind<.5){
		float veins = pow(abs(sin(UV.x*50.3)),10.0)*smoothstep(.35,.9,UV.y);
		// The four horseshoes in the middle of the bell.
		vec2 q = vec2(cos(UV.x*6.2832),sin(UV.x*6.2832))*UV.y; float a = atan(q.y,q.x);
		vec2 c = vec2(cos(floor(a/1.5708)*1.5708+.7854),sin(floor(a/1.5708)*1.5708+.7854))*.27;
		float ringed = smoothstep(.05,.0,abs(distance(q,c)-.13));
		alpha = .14+edge*.42+veins*.12+ringed*.5+smoothstep(.93,1.0,UV.y)*.35;
		milk = mix(milk,vec3(.98,.72,.92),ringed);
	}else alpha = (kind<1.5?.34:.22)*(1.0-UV.y*.75);
	ALBEDO = milk; ALPHA = clamp(alpha,0.0,.85);
	ROUGHNESS = .25; SPECULAR = .5; EMISSION = milk*(.10+edge*.16); BACKLIGHT = milk*.5;
}
