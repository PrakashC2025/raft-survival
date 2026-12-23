shader_type spatial;
render_mode unshaded, shadows_disabled;
// Lamps, optics and power lines on machines. COLOR is the light's colour.
instance uniform float power : instance_index(1) = 1.0;
instance uniform vec4 tint : source_color, instance_index(2) = vec4(1.0, 1.0, 1.0, 0.0);
uniform float pulse = 0.12;
void fragment() {
    float beat = 1.0 + sin(TIME * 5.0) * pulse;
    float rim = pow(clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 7.0);
    ALBEDO = mix(mix(COLOR.rgb, tint.rgb, tint.a), vec3(1.0), rim * 0.45) * power * beat;
}
