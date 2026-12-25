shader_type spatial;
render_mode cull_back;
#include "res://shaders/surface_kit.gdshaderinc"
uniform sampler2D surface_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D surface_arm : filter_linear_mipmap, repeat_enable;
uniform sampler2D surface_height : filter_linear_mipmap, repeat_enable;
uniform bool masonry = false;
uniform float daylight = 1.0;
uniform float sea_clock = 0.0;
uniform float surface_scale = 0.32;
uniform vec2 stream_center = vec2(0.0);
uniform float stream_cut = 0.0;
// The streamed floor sinks at its rim until it dips under the far floor, so
// no straight step shows where the close tiles end. x,z centre, start, end.
uniform vec4 rim = vec4(0.0, 0.0, 100000.0, 100001.0);
varying vec3 sea_point;
varying vec3 sea_normal;
vec3 read_normal(vec2 uv) {
 vec2 rg=texture(surface_normal,uv).rg*2.0-1.0;
 return vec3(rg,sqrt(max(0.0,1.0-dot(rg,rg))));
}
float caustic_net(vec2 uv, float t) {
 vec2 p = mod(uv*6.28318, 6.28318)-250.0;
 vec2 i = p;
 float c = 1.0;
 for (int n=0; n<3; n++) {
  float tt = t*(1.0-(3.5/float(n+1)));
  i = p+vec2(cos(tt-i.x)+sin(tt+i.y), sin(tt-i.y)+cos(tt+i.x));
  c += 1.0/length(vec2(p.x/(sin(i.x+tt)/.005), p.y/(cos(i.y+tt)/.005)));
 }
 c /= 4.0;
 c = 1.17-pow(c,1.4);
 return clamp(pow(abs(c),8.0),0.0,1.4);
}
void vertex() {
 sea_point = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 float sink = 8.5*smoothstep(rim.z,rim.w,distance(sea_point.xz,rim.xy));
 VERTEX.y -= sink;sea_point.y -= sink;
 sea_normal = normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
 if(stream_cut>0.0 && distance(sea_point.xz,stream_center)<stream_cut) { discard; }
 vec3 weights = pow(abs(sea_normal),vec3(4.0));
 weights /= max(dot(weights,vec3(1.0)),.001);
 vec2 xy = sea_point.xy*surface_scale;
 vec2 yz = sea_point.zy*surface_scale;
 vec2 xz = sea_point.xz*surface_scale;
 float walk = relief_share(distance(CAMERA_POSITION_WORLD,sea_point),11.0);
 float hollow = 1.0;
 if(walk>.01) {
  vec3 to_eye = normalize(CAMERA_POSITION_WORLD-sea_point);
  float lod = log2(max(distance(CAMERA_POSITION_WORLD,sea_point)*surface_scale*.9,1.0));
  if(!masonry || weights.y>max(weights.x,weights.z)) {
   xz = parallax_walk(surface_height,xz,vec3(to_eye.x,to_eye.z,abs(to_eye.y)),(masonry?.05:.085)*surface_scale*walk,lod);
   hollow = texture(surface_height,xz).r;
  } else if(weights.x>weights.z) {
   yz = parallax_walk(surface_height,yz,vec3(to_eye.z,to_eye.y,abs(to_eye.x)),.05*surface_scale*walk,lod);hollow = texture(surface_height,yz).r;
  } else {
   xy = parallax_walk(surface_height,xy,vec3(to_eye.x,to_eye.y,abs(to_eye.z)),.05*surface_scale*walk,lod);hollow = texture(surface_height,xy).r;
  }
  hollow = mix(1.0,smoothstep(-.15,.55,hollow),walk);
 }
 vec3 base = texture(surface_texture,xz).rgb;
 vec3 arm = texture(surface_arm,xz).rgb;
 vec3 bump = read_normal(xz);
 vec3 world_bump = vec3(bump.x,bump.z,bump.y);
 float meadow = 0.0;
 if(masonry) {
  base = texture(surface_texture,yz).rgb*weights.x + texture(surface_texture,xz).rgb*weights.y + texture(surface_texture,xy).rgb*weights.z;
  arm = texture(surface_arm,yz).rgb*weights.x + texture(surface_arm,xz).rgb*weights.y + texture(surface_arm,xy).rgb*weights.z;
  vec3 nx = read_normal(yz);
  vec3 nz = read_normal(xy);
  world_bump = vec3(nx.z*sign(sea_normal.x),nx.y,nx.x)*weights.x + world_bump*weights.y + vec3(nz.x,nz.y,nz.z*sign(sea_normal.z))*weights.z;
  // Sculpted rocks: worn edges and cracks in COLOR (white on plain walls).
  base = mix(base,base*1.5+.03,(1.0-COLOR.g)*.7)*(1.0-(1.0-COLOR.b)*.6);
  float algae = smoothstep(.05,.9,sea_normal.y) * (.4+.6*sin(sea_point.x*.7)*sin(sea_point.z*.6));
  base *= mix(vec3(.15,.23,.21),vec3(.11,.21,.12),algae*.55);
  // Bright green algae carpets the tops of reef rock (owner's underwater reference).
  float carpet = smoothstep(.35,.8,sea_normal.y) * smoothstep(-.2,.5,sin(sea_point.x*1.9+sin(sea_point.z*1.3)*1.5)*.5+.35);
  base = mix(base, vec3(.17,.24,.10)*(.75+.25*sin(sea_point.z*5.0+sea_point.x*3.0)), carpet*.75);
  // Encrusting life: pink coralline crust, orange sponge, dark weed in the folds.
  vec3 q = sea_point*1.1;
  float crust = sin(q.x*1.7+sin(q.y*1.9)*1.6)*sin(q.y*1.3+sin(q.z*1.6)*1.8)+.5*sin(q.z*3.7+q.x*2.0)*sin(q.y*4.3);
  base *= mix(.40,1.0,COLOR.r);
  base = mix(base, vec3(.23,.15,.15)*(.6+arm.r*.7), smoothstep(.15,1.1,crust)*.55);
  base = mix(base, vec3(.25,.17,.09)*(.6+arm.r*.7), smoothstep(.35,1.2,-crust)*.55);
 } else {
  float ripples = sin(sea_point.x*4.2+sin(sea_point.z*.64)*2.2);
  base *= vec3(1.05,1.00,.86) * (.96+ripples*.035);
  // Seagrass meadows: same pattern as underwater_terrain.gd meadow_at(), so
  // the green floor sits under the real tufts and carries them into the
  // distance where tufts are no longer drawn.
  float wave = sin(sea_point.x*.045+sin(sea_point.z*.031)*2.0)*cos(sea_point.z*.038-sin(sea_point.x*.027)*1.7);
  wave += sin(sea_point.x*.19+sea_point.z*.13)*.18;
  meadow = clamp((wave-.05)/.45,0.0,1.0) * smoothstep(.6,.9,sea_normal.y);
  float tuft_noise = .70+.30*sin(sea_point.x*3.1+sin(sea_point.z*2.3)*1.4)*sin(sea_point.z*2.7-sea_point.x*1.3);
  base = mix(base, vec3(.09,.25,.05)*tuft_noise, meadow*.92);
  // Between the meadows: brown and green algae film in the hollows, pale grit
  // where the swell keeps the sand clean, in patches of every size.
  vec2 w = sea_point.xz;
  float film = sin(w.x*.31+sin(w.y*.23)*1.7)*sin(w.y*.27-sin(w.x*.19)*1.9)+.55*sin(w.x*.9+sin(w.y*1.1)*1.3)*sin(w.y*.83+sin(w.x*.7))+.3*(arm.r+base.g-1.0);
  float felt = smoothstep(-.45,.55,film)*(1.0-meadow);
  base = mix(base, mix(vec3(.21,.20,.10),vec3(.13,.21,.09),smoothstep(-.4,.6,sin(w.x*.13+w.y*.11)))*(.55+base.g*.9), felt*.80);
 }
 base *= mix(.45,1.0,hollow);
 float depth = max(0.0,-sea_point.y);
 float attenuation = exp(-depth*.029)*daylight;
 // Sunlight focused by surface waves: a bright moving net that tiles every
 // eight metres, fades with depth and is softer on sloped rock faces.
 float web = caustic_net(sea_point.xz*.125, sea_clock*.45);
 float shallow = 1.0-smoothstep(4.0,38.0,depth)*.65;
 float facing = masonry ? smoothstep(.15,.85,sea_normal.y) : 1.0;
 // Grass blades shade the sand, so caustics fade inside meadows.
 float caustic = web*attenuation*shallow*facing*(masonry?1.0:2.0)*(1.0-meadow*.65);
 vec3 haze = mix(vec3(.055,.24,.27),vec3(.012,.055,.095),smoothstep(8.0,65.0,depth));
 float distance_fade = 1.0-exp(-distance(CAMERA_POSITION_WORLD,sea_point)*mix(.018,.034,smoothstep(15.0,65.0,depth)));
 vec3 depth_tint = mix(vec3(.98,1.0,.88),vec3(.12,.32,.43),smoothstep(8.0,65.0,depth));
 ALBEDO = mix(base*depth_tint,haze,distance_fade*.90);
 EMISSION = (base*.10*attenuation+caustic*(base*.85+.20*(1.0-meadow))*vec3(.85,1.0,.95))*(1.0-distance_fade) + haze*distance_fade*.12;
 NORMAL = normalize(mat3(VIEW_MATRIX)*normalize(mix(sea_normal,world_bump,masonry?.42:.28)));
 ROUGHNESS = clamp(arm.g,.70,1.0); AO = arm.r;
}
