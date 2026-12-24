shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// The circle on the ground that says where a blow will land. It fills from the
// middle; when it is full, the blow is there.
uniform vec3 tint : source_color = vec3(1.0, 0.3, 0.1);
instance uniform float fill : hint_range(0.0, 1.0), instance_index(0) = 0.0;
instance uniform float shown : hint_range(0.0, 1.0), instance_index(1) = 1.0;

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float rim = smoothstep(0.86, 0.90, r) * smoothstep(1.0, 0.96, r);
	float inside = smoothstep(fill * 0.88 + 0.015, fill * 0.88, r);
	float lip = smoothstep(0.07, 0.0, abs(r - fill * 0.88)) * step(r, 0.9);
	ALBEDO = mix(tint, vec3(1.0), lip * 0.4);
	ALPHA = clamp(rim * 0.95 + inside * 0.26 + lip * 0.45, 0.0, 1.0) * shown;
}
