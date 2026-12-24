shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/surface_kit.gdshaderinc"
// Modern house finishes in one material. COLOR.rgb is the finish colour and
// COLOR.a picks it: 0.1 plaster, 0.3 poured concrete, 0.5 boarded wood,
// 0.7 floor tile, 0.9 brushed metal. Photographed stone and timber give grain;
// object-space mapping means a wall and its neighbour continue one surface.
uniform sampler2D stone_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 spot;
varying vec3 face;

void vertex() {
    // World scale without world swimming: pieces never move once placed.
    spot = VERTEX + fract(MODEL_MATRIX[3].xyz * 0.13) * 3.0;
    face = abs(NORMAL);
}
void fragment() {
    vec2 uv = face.y > 0.6 ? spot.xz : (face.x > 0.6 ? spot.zy : spot.xy);
    float kind = COLOR.a;
    float stone = dot(texture(stone_texture, uv * 0.42).rgb, vec3(0.333));
    float broad = dot(texture(stone_texture, uv * 0.09 + 0.37).rgb, vec3(0.333));
    vec3 tone = COLOR.rgb;
    float rough = 0.85;
    float metal = 0.0;
    float bump = stone;
    if (kind < 0.2) {
        tone *= 0.93 + (stone - 0.4) * 0.16 + (broad - 0.4) * 0.10;
        rough = 0.82;
    } else if (kind < 0.4) {
        tone *= 0.80 + (stone - 0.35) * 0.55 + (broad - 0.4) * 0.45;
        // Tie holes and board joints of cast concrete.
        vec2 panel = abs(fract(uv + 0.5) - 0.5);
        tone *= 1.0 - 0.30 * smoothstep(0.012, 0.004, min(panel.x, panel.y));
        bump -= 0.5 * smoothstep(0.012, 0.004, min(panel.x, panel.y));
        rough = 0.74 + stone * 0.2;
    } else if (kind < 0.6) {
        float board = floor(uv.y / 0.14);
        vec2 grain = vec2(uv.x * 0.35 + board * 0.37, fract(uv.y / 0.14) * 0.11 + fract(board * 0.271) * 0.6);
        vec3 wood = texture(wood_texture, grain).rgb;
        tone = mix(tone, wood * 1.25, 0.55) * (0.86 + 0.24 * fract(sin(board * 12.9) * 43.7));
        float gap = abs(fract(uv.y / 0.14) - 0.5);
        tone *= 1.0 - 0.65 * smoothstep(0.455, 0.49, gap);
        bump = dot(wood, vec3(0.5)) - 0.8 * smoothstep(0.455, 0.49, gap);
        rough = 0.48 + dot(wood, vec3(0.12));
    } else if (kind < 0.8) {
        vec2 tile = abs(fract(uv / 0.6667 + 0.5) - 0.5);
        tone *= 0.90 + (stone - 0.4) * 0.22;
        tone *= 1.0 - 0.35 * smoothstep(0.010, 0.004, min(tile.x, tile.y));
        bump = stone * 0.25 - 0.6 * smoothstep(0.010, 0.004, min(tile.x, tile.y));
        rough = 0.32 + stone * 0.18;
    } else {
        tone *= 0.85 + stone * 0.25;
        rough = 0.38;
        metal = 0.75;
    }
    ALBEDO = tone;
    ROUGHNESS = rough;
    METALLIC = metal;
    SPECULAR = 0.45;
    AO = 0.80 + 0.20 * smoothstep(0.1, 0.5, bump);
    NORMAL = relief(VERTEX, NORMAL, bump, 0.006);
}
