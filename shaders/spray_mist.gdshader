shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://shaders/surface_kit.gdshaderinc"
// Fine water spray and mist. Every puff is treated as a small ball of droplets:
// it has a lit and a shaded side, light passes through its thin edge, and it
// flares up when it hangs between the eye and the sun. It breaks into wisps as
// it ages instead of fading like a card. Works for CPUParticles (billboard data
// in INSTANCE_CUSTOM: angle, phase, picture) and for the crest mist pool.
global uniform vec3 sun_way;
global uniform vec3 sun_tint;
uniform sampler2D puff : source_color, filter_linear_mipmap, repeat_disable;
uniform float gain = 1.0;
uniform bool dusty = false;    // sand and bark dust keep their own colour
varying float phase;
varying flat vec2 frame;
varying vec3 at;
varying vec2 turn;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	turn = vec2(cos(INSTANCE_CUSTOM.x), sin(INSTANCE_CUSTOM.x));
	vec2 p = vec2(VERTEX.x * turn.x - VERTEX.y * turn.y, VERTEX.x * turn.y + VERTEX.y * turn.x) * size;
	at = centre + INV_VIEW_MATRIX[0].xyz * p.x + INV_VIEW_MATRIX[1].xyz * p.y;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = at;
	phase = INSTANCE_CUSTOM.y;
	float pick = floor(fract(INSTANCE_CUSTOM.z) * 3.999);
	frame = vec2(mod(pick, 2.0), floor(pick * 0.5));
}

void fragment() {
	vec4 sprite = texture(puff, (UV + frame) * 0.5);
	vec2 q = UV * 2.0 - 1.0;
	float round_edge = 1.0 - smoothstep(0.55, 1.0, length(q));
	float thick = sprite.a * round_edge;
	// Droplets drift apart: thin places open first.
	thick *= smoothstep(phase * 0.55, phase * 0.55 + 0.38, sprite.a);
	// The puff's own surface, turned with the picture.
	vec2 bulge = vec2(q.x * turn.x + q.y * turn.y, q.x * turn.y - q.y * turn.x) + (sprite.rg - 0.55) * 0.8;
	vec3 ball = normalize(INV_VIEW_MATRIX[0].xyz * bulge.x + INV_VIEW_MATRIX[1].xyz * bulge.y + INV_VIEW_MATRIX[2].xyz * 0.75);
	vec3 look = normalize(at - CAMERA_POSITION_WORLD);
	float side = dot(ball, sun_way) * 0.5 + 0.5;
	float toward = max(dot(look, sun_way), 0.0);
	float flare = pow(toward, 5.0) * 0.8 + pow(toward, 40.0) * 2.4;       // light bent forward by drops
	vec3 sky = mix(vec3(0.34, 0.42, 0.50), vec3(0.030, 0.045, 0.075), night_glow);
	vec3 light = sky * (0.75 + 0.35 * ball.y) + sun_tint * (0.16 + 0.62 * side * side);
	light += sun_tint * flare * (1.15 - thick);
	// A faint bow where the sun stands behind the eye.
	float bow = dot(look, -sun_way);
	vec3 ring = vec3(smoothstep(0.030, 0.0, abs(bow - 0.745)), smoothstep(0.030, 0.0, abs(bow - 0.757)), smoothstep(0.030, 0.0, abs(bow - 0.770)));
	light += dusty ? vec3(0.0) : ring * sun_tint * 0.22 * visual_tier;
	ALBEDO = light * COLOR.rgb * (dusty ? 1.15 : 1.0);
	float near = smoothstep(0.25, 1.4, distance(at, CAMERA_POSITION_WORLD));
	ALPHA = clamp(thick * COLOR.a * gain * near * (1.0 + flare * 0.5), 0.0, 0.92);
}
