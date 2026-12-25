shader_type spatial;
render_mode cull_back;
// Night facades in metres: rooms lit in different ways, curtains, blinds, dark
// flats, shop fronts, floor slabs and wet stone. Below y=0 the same boxes are the
// street's mirror image, rippled and stretched.
uniform float power : hint_range(0.0,1.0) = 1.0;
uniform float dead_from = -99999.0;     // everything beyond this z has lost its light
uniform float clock = 0.0;
varying vec3 world;
varying vec3 facing;
varying flat vec4 own;
float h21(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
float vn(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.0-2.0*f);return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	facing=normalize((MODEL_MATRIX*vec4(NORMAL,0.0)).xyz);
	own=INSTANCE_CUSTOM;
}
void fragment(){
	bool mirror=world.y<0.0;
	vec3 at=world;at.y=abs(at.y);
	if(mirror){float r=vn(vec2(world.x*1.3+world.z*.9,world.y*.55+clock*1.5));at.y+=(r-.5)*2.4;at.x+=(r-.5)*.5;at.z+=(r-.5)*.5;}
	float along=abs(facing.x)>abs(facing.z)?at.z:at.x;
	float kind=floor(own.x*5.0);
	vec2 pitch=kind<1.0?vec2(1.7,3.3):kind<2.0?vec2(3.1,3.1):kind<3.0?vec2(2.3,3.5):kind<4.0?vec2(3.9,3.2):vec2(1.35,3.6);
	vec2 cell=vec2(along+own.y*7.0,at.y-4.2)/pitch;
	vec2 id=floor(cell);vec2 f=fract(cell);
	vec2 aa=fwidth(cell);float blur=smoothstep(.25,1.1,max(aa.x,aa.y));
	vec2 fr=kind<1.0?vec2(.16,.22):kind<2.0?vec2(.24,.28):kind<3.0?vec2(.06,.26):kind<4.0?vec2(.13,.24):vec2(.04,.14);
	float win=smoothstep(fr.x-aa.x,fr.x+aa.x,min(f.x,1.0-f.x))*smoothstep(fr.y-aa.y,fr.y+aa.y,f.y)*smoothstep(.0,.0+aa.y+.02,.93-f.y);
	win=mix(win,(1.0-2.0*fr.x)*(.93-fr.y),blur);
	float side=1.0-step(.6,abs(facing.y));
	float shop=(1.0-step(4.0,at.y))*side;
	win*=side*step(4.2,at.y);
	// The wall: plaster or brick, dirt drawn down by rain, a slab line per floor.
	vec3 wall=mix(mix(vec3(.21,.19,.17),vec3(.30,.22,.17),h21(vec2(own.y*9.0,2.0))),vec3(.20,.23,.26),step(.6,own.y));
	float dirt=vn(vec2(along*.9,at.y*.07+own.y*30.0))*.6+vn(vec2(along*.16,at.y*.16))*.4;
	wall*=.45+.65*dirt;
	wall*=mix(1.0,.55,(1.0-smoothstep(.0,.05,f.y))*(1.0-blur));
	float mull=(1.0-smoothstep(.02,.02+aa.x,abs(f.x-.5)))*(1.0-blur);
	// Rooms.
	vec2 room=vec2(floor(id.x/(kind<3.0?2.0:1.0)),id.y);
	float r1=h21(room+own.y*91.0);float r2=h21(room*1.7+own.y*17.0);float r3=h21(id*2.3+own.x*5.0);
	float lit=step(mix(.52,.70,own.z),r1);
	vec3 lamp=r2<.70?mix(vec3(1.0,.50,.19),vec3(1.0,.68,.36),r3):r2<.85?vec3(.95,.92,.80):r2<.93?vec3(.42,.62,1.0)*(.7+.3*sin(clock*7.0+r1*40.0)):vec3(1.0,.42,.36);
	float inside=mix(.35,1.0,smoothstep(1.1,.2,length((f-vec2(.35+.3*r3,.86))*vec2(1.0,1.2))));
	float curtain=r3<.4?mix(1.0,.30,step(f.x,.36)+step(.68,f.x)*step(r3,.2)):r3<.62?mix(.35,1.0,step(f.y,.5+.4*r2)):1.0;
	inside=mix(inside*curtain,.62,blur);
	lamp*=lit*inside*(.45+.9*r2)*(1.0-mull*.8);
	lamp=mix(lamp,vec3(1.0,.66,.36)*.32,blur*.75);
	// Shop fronts.
	float sx=along/6.5+own.y*3.0;float sid=floor(sx);float sf=fract(sx);
	vec3 shopc=mix(vec3(1.0,.66,.34),mix(vec3(.8,.85,.8),vec3(1.0,.35,.22),step(.7,h21(vec2(sid,own.x*9.0)))),step(.45,h21(vec2(sid,own.y*4.0))));
	float pane=shop*step(.07,sf)*step(sf,.93)*step(.7,at.y)*step(at.y,3.0)*step(.3,h21(vec2(sid,own.y+3.0)));
	float goods=.4+.6*vn(vec2(along*3.0,at.y*4.0));
	float has=power*step(dead_from,world.z);
	float glint=.25+.75*vn(vec2(along*.3,at.y*.3));
	ALBEDO=mix(wall,vec3(.02,.028,.036),max(win,pane));
	ROUGHNESS=mix(.75,.12,win);SPECULAR=.5;METALLIC=0.0;
	vec3 glow=(lamp*win*1.0+shopc*pane*goods*goods*.75)*has;
	glow+=vec3(.030,.045,.065)*win*glint+wall*vec3(.20,.26,.34)*side*(1.0-win)*.55;
	EMISSION=glow*(mirror?.75:1.0);
}
