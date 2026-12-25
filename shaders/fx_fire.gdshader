shader_type spatial;
render_mode blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, specular_disabled, diffuse_lambert_wrap, vertex_lighting;
// One puff that is fire first and smoke after: white-hot heart, gold, orange,
// dark red, then a grey cloud that takes the light of whatever burns near it.
// One layer instead of a fire sprite over a smoke sprite, so half the overdraw.
uniform sampler2D shape : source_color, filter_linear_mipmap;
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
}
void fragment() {
	vec4 tex = texture(shape, UV);
	float body = max(tex.r, max(tex.g, tex.b)) * tex.a;
	// The flame is eaten from its thin edge inward as it cools.
	float heat = clamp(body * mix(1.35, 0.25, smoothstep(0.0, 0.75, age)) + tex.g * tex.a * 0.35 * (1.0 - age) - age * 0.42, 0.0, 1.3) * fire;
	vec3 flame = vec3(1.9, 0.16, 0.02) * smoothstep(0.02, 0.40, heat)
		+ vec3(0.9, 0.85, 0.10) * smoothstep(0.30, 0.72, heat)
		+ vec3(0.3, 0.9, 1.2) * smoothstep(0.72, 1.08, heat);
	float late = mix(1.0, smoothstep(0.12, 0.50, age), fire);
	float cloud = smoothstep(0.05, 0.75, body) * late * smoke * COLOR.a * (1.0 - smoothstep(0.55, 1.0, age));
	float cover = clamp(cloud + smoothstep(0.1, 0.6, heat) * 0.55, 0.0, 0.95);
	float lump = mix(0.55, 1.15, dot(tex.rgb, vec3(0.3, 0.5, 0.2)));
	ALBEDO = COLOR.rgb * lump * cloud;
	EMISSION = flame * (1.0 - smoothstep(0.75, 1.0, age)) + vec3(1.0, 0.30, 0.06) * cloud * warm * (1.0 - smoothstep(0.0, 0.55, age));
	PREMUL_ALPHA_FACTOR = 1.0;
	ALPHA = cover;
	ROUGHNESS = 1.0;
}
