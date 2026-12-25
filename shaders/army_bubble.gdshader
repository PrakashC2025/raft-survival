shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
// Energy shield: bright at the rim, a faint honeycomb over the face.
uniform vec4 tint : source_color = vec4(0.25, 0.65, 1.0, 1.0);
instance uniform float strength : hint_range(0.0, 1.0), instance_index(0) = 0.5;
varying vec3 spot;
void vertex() { spot = VERTEX; }
float comb(vec2 p) {
    p *= 7.0;
    vec2 s = vec2(1.0, 1.732);
    vec2 a = mod(p, s) - s * 0.5;
    vec2 b = mod(p - s * 0.5, s) - s * 0.5;
    vec2 q = abs(dot(a, a) < dot(b, b) ? a : b);
    return smoothstep(0.40, 0.49, max(q.x, dot(q, normalize(s))));
}
void fragment() {
    float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.6);
    float cells = comb(spot.xy + spot.z * 0.35);
    float run = 0.65 + 0.35 * sin(spot.y * 9.0 - TIME * 5.0);
    ALBEDO = tint.rgb * (rim * 1.15 + cells * 0.22 * run + 0.035) * strength;
}
