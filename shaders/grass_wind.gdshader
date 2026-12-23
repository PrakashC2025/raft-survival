// Wind-sway grass shader (Part 8 of the island guide).
// Reads the black->white vertex-paint (COLOR_0) baked into grass_blade.glb:
//   black base = planted, white tip = sways the most.
// Per-blade variation comes from INSTANCE_CUSTOM (set by island_grass.gd:
//   x = wind phase offset, y = random 0.8..1.2 strength factor), so every
//   blade sways slightly out of sync. Works fine with all-zero custom data too.
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/wind.gdshaderinc"

uniform vec3 grass_color : source_color = vec3(0.23, 0.36, 0.12);
uniform vec3 tip_color : source_color = vec3(0.48, 0.55, 0.25);
uniform vec3 dry_color : source_color = vec3(0.49, 0.43, 0.24);
uniform bool use_albedo_texture = false;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.35;
uniform vec3 wind_direction = vec3(-0.707, 0.0, 0.707); // matches Sky3D wind_direction = 2.356 rad (135 deg)
uniform float wind_strength = 0.07;   // keep 0.35 m grass rooted during gusts
uniform float wind_speed = 1.6;       // sway cycles per second
uniform float wind_gustiness = 0.5;   // how much strength varies over time
uniform bool use_clearance_mask = false;
uniform sampler2D clearance_mask : filter_nearest, repeat_disable;
uniform vec4 clearance_bounds = vec4(0.0, 0.0, 16.0, 16.0);

varying float v_mask;
varying float v_tint;
varying float v_dry;

void vertex() {
    // 0 at the planted base, 1 at the whip end (Blender COLOR_0, black->white)
    v_mask = COLOR.r;
    v_tint = INSTANCE_CUSTOM.z;
    v_dry = INSTANCE_CUSTOM.w;

    // Per-blade desync from MultiMesh custom data
    float phase = INSTANCE_CUSTOM.x * 6.2831853;
    float rand = mix(0.8, 1.2, INSTANCE_CUSTOM.y);

    // Slow global gust so clumps breathe together, plus per-blade phase
    vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    float distance_fade = 1.0 - smoothstep(55.0, 95.0, distance(wp, CAMERA_POSITION_WORLD));
    if (use_clearance_mask) {
        vec2 ground_uv = (MODEL_MATRIX[3].xz - clearance_bounds.xy) / (clearance_bounds.zw * 2.0) + 0.5;
        if (all(greaterThanEqual(ground_uv, vec2(0.0))) && all(lessThanEqual(ground_uv, vec2(1.0)))) {
            distance_fade *= 1.0 - step(0.5, textureLod(clearance_mask, ground_uv, 0.0).r);
        }
    }
    VERTEX *= distance_fade;
    // Traveling gusts cross the field; individual blades flutter behind them.
    float gust = wind_gust(wp.xz) * clamp(length(world_wind) * 0.38, 0.3, 2.6);
    float amp = wind_strength * rand * (1.0 + wind_gustiness * gust);

    float wave = sin(TIME * wind_speed + phase + v_mask * 1.5);
    // Quadratic falloff: base barely moves, tip moves fully
    // The whole field leans away from the wind; the wave rides on that lean.
    vec3 way = length(world_wind) > 0.01 ? normalize(vec3(world_wind.x, 0.0, world_wind.y)) : wind_direction;
    VERTEX += inverse(mat3(MODEL_MATRIX)) * way * ((wave * 0.6 + gust * 0.9) * amp * v_mask * v_mask) * distance_fade;
    VERTEX.y -= abs(wave) * amp * 0.12 * v_mask * distance_fade;
}

void fragment() {
    vec3 green = mix(grass_color, tip_color, v_mask * 0.72);
    vec3 base_albedo = mix(green, dry_color, smoothstep(0.78, 1.0, v_dry) * 0.55);
    if (use_albedo_texture) {
        vec4 tex = texture(albedo_texture, UV);
        if (tex.a < alpha_scissor_threshold) {
            discard;
        }
        base_albedo = mix(tex.rgb, dry_color, smoothstep(0.82, 1.0, v_dry) * 0.35);
    }
    ALBEDO = base_albedo * vec3(0.70, 0.78, 0.66) * mix(0.83, 1.08, v_tint);
    ALBEDO *= 0.92 + 0.08 * sin(UV.x * 3.14159);
    NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
    ROUGHNESS = 0.86;
    SPECULAR = 0.22;
    BACKLIGHT = ALBEDO * 0.28 * v_mask;
    AO = mix(0.68, 1.0, v_mask);
}
