shader_type spatial;
// Winter Isle ice outcrops: cloudy blue body, fracture lines and settled snow.
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 at;
varying vec3 up;
void vertex() { at = VERTEX * vec3(1.4, 2.6, 1.2); up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	float grain = texture(rock_albedo, at.xy * 0.33).g + texture(rock_albedo, at.zy * 0.33 + 0.37).g;
	vec3 body = mix(vec3(0.045, 0.13, 0.20), vec3(0.24, 0.40, 0.50), smoothstep(0.25, 0.75, grain));
	float snow = smoothstep(0.45, 0.72, up.y + (grain - 0.5) * 0.7);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(body + vec3(0.12, 0.20, 0.26) * rim, vec3(0.52, 0.60, 0.70), snow);
	ROUGHNESS = mix(0.18, 0.92, snow);
	SPECULAR = mix(0.6, 0.2, snow);
}
