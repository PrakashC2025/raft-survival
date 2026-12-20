shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Drifting specks of plankton and silt. Each speck wraps around the camera
// inside a fixed box, so a small fixed pool fills the water wherever you swim.
uniform float box_size = 14.0;
uniform float daylight = 1.0;
uniform float strength = 0.0;
varying float glow;
void vertex(){
	vec3 base = (INSTANCE_CUSTOM.xyz)*box_size;
	vec3 drift = vec3(sin(TIME*.11+base.y)*.6, TIME*.05, cos(TIME*.09+base.x)*.6);
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 world = cam + mod(base+drift-cam, vec3(box_size)) - vec3(box_size*.5);
	float dist = distance(world, cam);
	glow = (1.0-smoothstep(box_size*.25, box_size*.5, dist))*smoothstep(.4,1.2,dist);
	// Face the camera.
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	float size = .024+INSTANCE_CUSTOM.w*.036;
	world += (right*VERTEX.x+up*VERTEX.y)*size;
	POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(world,1.0);
}
void fragment(){
	float dot_shape = 1.0-smoothstep(.15,.5,distance(UV,vec2(.5)));
	ALBEDO = vec3(.62,.80,.74);
	ALPHA = dot_shape*glow*strength*(.35+.65*daylight)*.8;
}
