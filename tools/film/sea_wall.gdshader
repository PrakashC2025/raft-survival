shader_type spatial;
render_mode cull_disabled,diffuse_burley;
// The wall of sea. UV.y runs from the foot (0) up the hollow face and over the lip
// (1). Water is drawn up the face, so every texture stretches and climbs with it.
uniform float clock = 0.0;
uniform float size = 1.0;               // 1 for the great wave, small for a street
uniform sampler2D grain : repeat_enable,filter_linear_mipmap_anisotropic;
uniform vec3 city_glow = vec3(1.0,.50,.20);
uniform float lit = 1.0;
uniform float flash = 0.0;
varying vec3 at;
varying float lift;
float n(vec2 p){return texture(grain,p).r;}
void vertex(){
	at=VERTEX/size;
	float x=at.x;
	float wide=n(vec2(x*.00050+.13,.37+clock*.004))-.5;
	float a=n(vec2(x*.0016+clock*.006,UV.y*.75-clock*.05))-.5;
	float b=n(vec2(x*.0070-clock*.01,UV.y*2.1-clock*.12))-.5;
	float body=smoothstep(0.0,.16,UV.y);
	VERTEX+=NORMAL*(a*34.0+b*13.0)*body*size;
	VERTEX.y+=size*wide*70.0*UV.y+size*(n(vec2(x*.004,.71+clock*.03))-.5)*26.0*smoothstep(.55,1.0,UV.y);
	VERTEX.z+=size*wide*50.0*body;
	lift=a+b*.5;
}
void fragment(){
	vec2 p=vec2(at.x*.0042,UV.y*1.55-clock*.20);
	float warp=n(p*.55+.3)-.5;
	float big=n(p*vec2(.8,.5)+warp*.10);
	float mid=n(p*vec2(2.3,.85)+warp*.22);
	float fine=n(p*vec2(5.4,3.6)+mid*.30);
	float tiny=n(p*vec2(15.0,11.0)+fine*.20);
	// Foam: torn lace on the face, thick at the lip, boiling at the foot.
	float lace=smoothstep(.10,.0,abs(mid-.5+(fine-.5)*.55))*.75+smoothstep(.09,.0,abs(fine-.5+(tiny-.5)*.5))*.35;
	float up=UV.y;
	float lip=smoothstep(.56,.80,up+(mid-.5)*.75+(fine-.5)*.3);
	float foot=smoothstep(.26,.02,up+(big-.5)*.55+(fine-.5)*.2);
	float foam=clamp(lace*(.45+.55*smoothstep(.15,.8,up))*smoothstep(.20,.62,big+.14)+smoothstep(.46,.78,big*.6+mid*.4)*.5+lip+foot,0.0,1.0);
	foam*=.55+.65*tiny+.15*fine;foam=clamp(foam,0.0,1.0);
	vec3 deep=vec3(.020,.060,.080);vec3 thin=vec3(.045,.210,.230);
	float through=smoothstep(.30,.92,up+lift*.6);
	vec3 water=mix(deep,thin,through*.75+big*.12);
	vec3 white=mix(vec3(.42,.52,.56),vec3(.80,.86,.87),tiny);
	ALBEDO=mix(water,white,foam);
	ROUGHNESS=mix(.16,.9,foam);SPECULAR=.55;
	vec2 e=vec2(.004,.0);
	vec2 q=p*vec2(2.3,.85)+warp*.22;vec2 r=p*vec2(6.0,2.2);
	vec2 g=vec2(n(q+e.xy)-n(q-e.xy),n(q+e.yx)-n(q-e.yx))*4.5+vec2(n(r+e.xy)-n(r-e.xy),n(r+e.yx)-n(r-e.yx))*3.0;
	vec3 bump=normalize(vec3(-g.x*2.2,-g.y*2.2,1.0));
	NORMAL_MAP=bump*.5+.5;NORMAL_MAP_DEPTH=1.0;
	// City light climbing the face, warm streaks broken by the relief, and sky light
	// glowing through the thin crest.
	float streak=smoothstep(.35,.95,n(vec2(at.x*.010+g.x*.12,.2+up*.05)))*(.55+.9*fine);
	float low=exp(-up*4.6);
	vec3 glow=city_glow*lit*low*(streak*.55+.10)*(foam*.8+.25);
	glow+=vec3(.05,.24,.25)*through*(1.0-foam)*(.18+1.6*flash);
	glow+=vec3(.55,.68,.80)*foam*through*(.030+.75*flash);
	glow+=ALBEDO*vec3(.30,.40,.50)*(.85+.8*fine)*(1.0+1.2*flash)*mix(.8,1.7,up);
	EMISSION=glow;
}
