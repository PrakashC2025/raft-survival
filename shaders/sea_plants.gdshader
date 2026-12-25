shader_type spatial;
render_mode cull_disabled;
uniform vec4 leaf_colour : source_color = vec4(.55,.68,.40,1.0);
uniform sampler2D leaf_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 current = vec2(.8,.3);
uniform float daylight = 1.0;
uniform vec4 rim = vec4(0.0, 0.0, 100000.0, 100001.0);   // see undersea_surface.gdshader
varying vec3 sea_point;
varying float up;
void vertex(){
 float height = max(VERTEX.y,0.0);
 float phase = MODEL_MATRIX[3].x*.43 + MODEL_MATRIX[3].z*.61;
 // One slow swell passes over the whole meadow; each leaf trails a little behind.
 float bend = sin(TIME*.62+phase*.55+height*.7)+.35*sin(TIME*1.45+phase+VERTEX.x*3.0+height*2.0);
 VERTEX.xz += (current*bend + vec2(cos(TIME*.37+phase),sin(TIME*.32+phase))*.30)*height*(.07+.05*height);
 float sink = 8.5*smoothstep(rim.z,rim.w,distance(MODEL_MATRIX[3].xz,rim.xy));
 VERTEX += (inverse(MODEL_MATRIX)*vec4(0.0,-sink,0.0,0.0)).xyz;
 sea_point = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 up = UV.y;
 // Leaves are lit like the meadow they stand in, not like flat cards.
 NORMAL = normalize(mix(NORMAL,vec3(0.0,1.0,0.0),.55));
}
void fragment(){
 vec3 leaf = mix(texture(leaf_texture,UV).rgb,vec3(.62),.45)*leaf_colour.rgb*COLOR.rgb;
 float veins = sin(UV.x*42.0)*.05+sin(UV.y*61.0+sin(UV.x*9.0)*2.0)*.035;
 // Dark at the root among its neighbours, pale and thin at the tip.
 leaf *= mix(.34,1.02,smoothstep(0.0,.75,up))*(1.0+veins);
 leaf = mix(leaf,leaf.ggr*vec3(1.25,1.0,.55),smoothstep(.70,1.0,up)*.30);
 float depth = max(0.0,-sea_point.y);
 float sun = daylight*exp(-depth*.030);
 vec2 c = sea_point.xz*1.7+sea_point.y*.6;
 float net = sin(c.x+TIME*.9+sin(c.y*1.3-TIME*.6)*1.4)*sin(c.y*1.1-TIME*.7+sin(c.x*.9+TIME*.5)*1.6);
 float caustic = pow(1.0-abs(net),7.0)*sun*up;
 vec3 haze = mix(vec3(.055,.24,.27),vec3(.012,.055,.095),smoothstep(8.0,65.0,depth));
 float fade = 1.0-exp(-distance(CAMERA_POSITION_WORLD,sea_point)*.021);
 NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
 if (NORMAL.y<0.0) { NORMAL.y = -NORMAL.y; }
 ALBEDO = mix(leaf,haze,fade*.86);
 EMISSION = leaf*(.07*sun+caustic*.40)*(1.0-fade)+haze*fade*.10;
 // Light from the surface shines through a thin blade held against it: the
 // green deepens, the veins stay dark. Strongest looking up toward the sun.
 vec3 to_eye = normalize(CAMERA_POSITION_WORLD-sea_point);
 float against = pow(clamp(dot(-to_eye,normalize(vec3(.22,.95,.18)))*.5+.62,0.0,1.0),4.0);
 vec3 juice = leaf*leaf*vec3(2.1,3.4,.9)+leaf*vec3(.10,.42,.06);
 EMISSION += juice*(1.0-veins*6.0*step(0.0,veins))*against*sun*(.30+.70*up)*(1.0-fade)*.55;
 ROUGHNESS=.46; SPECULAR=.42; BACKLIGHT=juice*.75*daylight;
}
