shader_type spatial;
// Splits and bullet holes drawn on bark. The bark sways and has its own relief,
// so the marks are drawn a hand's width nearer to the eye than they stand.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
void vertex() {
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float far = length(seen);
	POSITION = PROJECTION_MATRIX * vec4(seen * (1.0 - min(0.07, far * 0.3) / max(far, 0.01)), 1.0);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = smoothstep(0.04, 0.42, COLOR.a);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL);
}
