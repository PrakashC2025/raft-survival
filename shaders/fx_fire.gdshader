shader_type spatial;
render_mode blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, specular_disabled, diffuse_lambert_wrap, vertex_lighting;
// One puff that is fire first and smoke after: white-hot heart, gold, orange,
// dark red, then a grey cloud that takes the light of whatever burns near it.
// One layer instead of a fire sprite over a smoke sprite, so half the overdraw.
uniform sampler2D shape : source_color, filter_linear_mipmap;
uniform sampler2D grain : source_color, filter_linear_mipmap;
uniform float fire : hint_range(0.0, 1.0) = 1.0;     // 0: a cloud of smoke only
uniform float smoke : hint_range(0.0, 1.0) = 1.0;    // 0: a flame that leaves nothing
uniform float warm : hint_range(0.0, 1.0) = 0.6;     // glow of the fire inside young smoke
varying float age;
void vertex() {
	age = INSTANCE_CUSTOM.y;
	float size = length(MODEL_MATRIX[0].xyz);
	float s = sin(INSTANCE_CUSTOM.x); float c = cos(INSTANCE_CUSTOM.x);
	mat4 face = mat4(vec4(normalize(INV_VIEW_MATRIX[0].xyz), 0.0), vec4(normalize(INV_VIEW_MATRIX[1].xyz), 0.0), vec4(normalize(INV_VIEW_MATRIX[2].xyz), 0.0), MODEL_MATRIX[3]);
	mat4 turn = mat4(vec4(c, s, 0.0, 0.0), vec4(-s, c, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * face * turn * mat4(vec4(size, 0.0, 0.0, 0.0), vec4(0.0, size, 0.0, 0.0), vec4(0.0, 0.0, size, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	NORMAL = normalize(vec3(sign(UV.x - 0.5), sign(0.5 - UV.y), 0.9));    // a round puff, not a card
	float cell = floor(fract(INSTANCE_CUSTOM.z) * 4.0);
	UV = (UV + vec2(mod(cell, 2.0), floor(cell * 0.5))) * 0.5;
	// The puff is drawn where it is but measured half its size nearer, so the
	// ground does not cut it off along a straight line.
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * seen;
	vec4 near = PROJECTION_MATRIX * vec4(seen.xyz * max(0.35, 1.0 - size * 0.55 / max(length(seen.xyz), 0.01)), 1.0);
	POSITION.z = near.z / near.w * POSITION.w;
}
void fragment() {
	vec4 tex = texture(shape, UV);
	float body = max(tex.r, max(tex.g, tex.b)) * tex.a;
	vec4 coarse = texture(grain, UV.yx);
	float relief = mix(0.50, 1.0, smoothstep(0.15, 0.75, coarse.g * coarse.a));
	// The flame is eaten from its thin edge inward as it cools.
	float heat = clamp((tex.b * 0.68 + tex.g * 0.27 + tex.r * 0.35) * tex.a * relief * mix(1.22, 0.42, smoothstep(0.0, 0.8, age)) - age * 0.36, 0.0, 1.3) * fire;
	vec3 flame = vec3(1.75, 0.15, 0.015) * smoothstep(0.02, 0.38, heat)
		+ vec3(0.9, 0.62, 0.05) * smoothstep(0.32, 0.80, heat)
		+ vec3(0.3, 0.9, 1.0) * smoothstep(0.86, 1.15, heat);
	float late = mix(1.0, smoothstep(0.12, 0.50, age), fire);
	float cloud = smoothstep(0.05, 0.75, body) * late * smoke * COLOR.a * (1.0 - smoothstep(0.55, 1.0, age));
	float cover = clamp(cloud + smoothstep(0.02, 0.30, heat) * 0.92, 0.0, 0.95);
	float lump = mix(0.72, 1.06, dot(tex.rgb, vec3(0.3, 0.5, 0.2)));
	ALBEDO = COLOR.rgb * lump * cloud;
	EMISSION = flame * (1.0 - smoothstep(0.75, 1.0, age)) + vec3(1.0, 0.30, 0.06) * cloud * warm * (1.0 - smoothstep(0.0, 0.55, age));
	PREMUL_ALPHA_FACTOR = 1.0;
	ALPHA = cover;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
