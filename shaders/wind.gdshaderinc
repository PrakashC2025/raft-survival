// One wind for every plant, vine and cloth. rain_system.gd sets world_wind
// (metres per second, x and z) every frame, so a storm bends the whole forest.
global uniform vec2 world_wind;
// 0 by day, 1 at night or in an eclipse. ocean_atmosphere.gd sets it.
#ifndef NIGHT_GLOW
#define NIGHT_GLOW
global uniform float night_glow;
#endif

// 0..1 strength of the gust passing over this spot. Three waves whose speeds
// never line up again, carried along by the wind: gusts cross the island like
// they do in a real forest and no two trees move together.
float wind_gust(vec2 place) {
	vec2 way = normalize(world_wind + vec2(0.0001, 0.0));
	float along = dot(place, way);
	float across = dot(place, vec2(-way.y, way.x));
	float a = sin(along * 0.110 - TIME * 0.83 + sin(across * 0.071 + TIME * 0.13) * 1.7);
	float b = sin(along * 0.043 - TIME * 0.37 + across * 0.029 + 2.1);
	float c = sin(along * 0.270 - TIME * 1.61 + across * 0.190 + 4.7);
	return clamp(0.42 + a * 0.26 + b * 0.24 + c * 0.12, 0.0, 1.0);
}

// How far a tree top leans (world metres) for a tree standing at `root`.
// It leans downwind with the gust and rocks at its own slow frequency.
vec2 tree_lean(vec2 root) {
	float phase = fract(sin(dot(root, vec2(12.9898, 78.233))) * 43758.5453) * 6.2831853;
	float own = 1.15 + 0.5 * fract(phase * 3.7);
	float strength = length(world_wind);
	float gust = wind_gust(root);
	vec2 way = world_wind / max(strength, 0.001);
	float push = strength * strength * 0.0042 * (0.35 + gust * 1.1);
	float rock = sin(TIME * own + phase) * 0.55 + sin(TIME * own * 1.73 + phase * 2.0) * 0.25;
	float side = sin(TIME * own * 0.81 + phase * 1.7) * 0.45;
	return way * push * (1.0 + rock * 0.8) + vec2(-way.y, way.x) * push * side;
}
