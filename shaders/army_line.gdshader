shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// A Lancer's aiming line: thin red while it follows, white-hot before the shot.
instance uniform float strength : hint_range(0.0, 1.0), instance_index(0) = 0.4;
varying float along;
void vertex() { along = VERTEX.z; }
void fragment() {
    float dash = mix(step(0.45, fract(along * 26.0 + TIME * 6.0)), 1.0, step(0.95, strength));
    ALBEDO = mix(vec3(1.0, 0.10, 0.04), vec3(1.0, 0.85, 0.7), step(0.95, strength)) * (0.35 + strength) * (0.35 + 0.65 * dash);
}
