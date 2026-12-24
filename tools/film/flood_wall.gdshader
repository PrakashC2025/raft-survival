shader_type spatial;
render_mode cull_disabled,diffuse_burley;
// The great wave: a standing wall of sea with a curling crest, streaks of foam
// drawn up its face and spray torn from the lip. UV.y runs from foot to lip.
uniform float clock = 0.0;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
varying vec3 at;
float n(vec2 p){return texture(grain,p).r;}
void vertex(){
	at=VERTEX;
	float a=n(vec2(VERTEX.x*.0026+clock*.010,UV.y*.35-clock*.05));
	float b=n(vec2(VERTEX.x*.011-clock*.02,UV.y*1.1-clock*.16));
	VERTEX+=NORMAL*((a-.5)*26.0+(b-.5)*7.0)*smoothstep(0.0,.2,UV.y);
	VERTEX.y+=(n(vec2(VERTEX.x*.0016,.37+clock*.012))-.5)*34.0*UV.y;
}
void fragment(){
	vec2 p=vec2(at.x*.012,UV.y*1.5-clock*.22);
	float big=n(p*.6);float mid=n(p*vec2(2.6,1.2)+big*.12);float fine=n(p*vec2(9.0,3.4)+mid*.2);
	float veins=smoothstep(.52,.70,mid*.55+fine*.45);
	float lip=smoothstep(.70,.98,UV.y+(mid-.5)*.32);
	float foot=smoothstep(.20,.0,UV.y+(big-.5)*.28);
	float foam=clamp(veins*(.30+.5*UV.y)+lip+foot,0.0,1.0);
	vec3 deep=vec3(.010,.045,.058);vec3 thin=vec3(.045,.23,.24);
	ALBEDO=mix(mix(deep,thin,smoothstep(.35,.95,UV.y)*.8+big*.15),vec3(.74,.80,.80)*(.72+.28*fine),foam);
	ROUGHNESS=mix(.14,.85,foam);SPECULAR=.5;
	EMISSION=thin*smoothstep(.45,.9,UV.y)*(1.0-foam)*.35;
	vec3 bump=normalize(vec3((n(p*vec2(7.0,4.0)+.01)-n(p*vec2(7.0,4.0)-.01))*2.4,(n(p*vec2(7.0,4.0)+vec2(0,.012))-n(p*vec2(7.0,4.0)-vec2(0,.012)))*2.4,1.0));
	NORMAL_MAP=bump*.5+.5;NORMAL_MAP_DEPTH=1.2;
}
