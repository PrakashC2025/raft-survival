shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/surface_kit.gdshaderinc"
// One shader for every machine, gun and suit plate. COLOR.rgb is the paint,
// COLOR.a is how metallic it is. Salt streaks, chipped edges and panel grime
// come from two cheap noise samples, so no textures are loaded.
uniform float wear : hint_range(0.0, 1.0) = 0.55;
instance uniform float hit_flash : hint_range(0.0, 1.0), instance_index(0) = 0.0;
varying vec3 local_position;
varying float up_facing;

float hash(vec3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.yzx + 33.33);
    return fract((p.x + p.y) * p.z);
}
float noise(vec3 p) {
    vec3 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x),
                   mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
               mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x),
                   mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() {
    local_position = VERTEX;
    up_facing = NORMAL.y;
}
void fragment() {
    float grime = noise(local_position * vec3(9.0, 3.0, 9.0));
    float chips = noise(local_position * 46.0);
    vec3 paint = COLOR.rgb * (0.80 + 0.28 * chips);
    float bare = smoothstep(0.72, 0.80, chips * 0.55 + grime * 0.55) * wear;
    vec3 rust = vec3(0.23, 0.105, 0.045);
    paint = mix(paint, mix(vec3(0.46, 0.47, 0.47), rust, grime), bare * 0.75);
    paint *= 1.0 - 0.38 * wear * smoothstep(0.35, 0.85, grime) * (1.0 - max(up_facing, 0.0));
    ALBEDO = paint;
    METALLIC = mix(COLOR.a, 0.55, bare);
    ROUGHNESS = clamp(0.62 - COLOR.a * 0.30 + grime * 0.22 * wear + bare * 0.15, 0.18, 0.95);
    SPECULAR = 0.5;
    NORMAL = relief(VERTEX, NORMAL, chips * 0.6 - bare, 0.0012);
    AO = 1.0 - 0.35 * smoothstep(0.35, 0.85, grime) * wear;
    EMISSION = vec3(1.0, 0.95, 0.88) * hit_flash * hit_flash * 2.2 + rim_light(NORMAL, VIEW, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y, 0.30);
}
