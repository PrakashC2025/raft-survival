// Shared cheap stand-ins for effects a phone renderer lacks.
#ifndef NIGHT_GLOW
#define NIGHT_GLOW
global uniform float night_glow;
#endif
#ifndef SEA_LOOK
#define SEA_LOOK
global uniform float visual_tier;   // 0 Battery Saver, 0.5 Balanced and Auto phone, 1 High
global uniform float rain_wet;      // 0 dry, 1 heavy rain (ocean.gd)
#endif

// The film of seawater on things near the sea: 1 soaked, 0 dry. Water runs off
// unevenly and every swell wets the edge again. `reach` is metres above the sea.
float sea_film(vec3 at, float reach) {
	float runs = sin(at.x * 2.3 + sin(at.z * 1.7) * 1.6) * sin(at.z * 2.9 - at.x * 0.7) * 0.6 + sin(at.x * 7.1 + at.z * 5.3 + at.y * 2.0) * 0.25;
	float lap = sin(TIME * 0.75 + at.x * 0.21 + at.z * 0.17) * 0.09;
	return 1.0 - smoothstep(0.02, reach, at.y + runs * reach * 0.30 - lap);
}

// Normal from a height value: relief without a second texture. `deep` is metres
// of relief. It fades out before the bumps get smaller than a pixel.
vec3 relief(vec3 at_view, vec3 n, float height, float deep) {
	vec3 dx = dFdx(at_view), dy = dFdy(at_view);
	vec3 r1 = cross(dy, n), r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 slope = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	float near = 1.0 - smoothstep(7.0, 24.0, -at_view.z);
	return normalize(max(abs(det), 1e-9) * n - slope * deep * near);
}

// Fresnel rim: edges that see the open sky catch it. `sky_side` is the world
// height of the normal, so undersides stay dark.
vec3 rim_light(vec3 n, vec3 v, float sky_side, float amount) {
	float edge = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 4.0);
	vec3 sky = mix(vec3(0.62, 0.70, 0.80), vec3(0.05, 0.09, 0.17), night_glow);
	return sky * edge * amount * clamp(0.45 + sky_side * 0.55, 0.0, 1.0);
}

// Sunlight focused by the waves: a bright moving net.
float caustic_web(vec2 p, float t) {
	vec2 q = mod(p * 6.28318, 6.28318) - 250.0, i = q;
	float c = 1.0;
	for (int n = 0; n < 3; n++) {
		float tt = t * (1.0 - (3.5 / float(n + 1)));
		i = q + vec2(cos(tt - i.x) + sin(tt + i.y), sin(tt - i.y) + cos(tt + i.x));
		c += 1.0 / length(vec2(q.x / (sin(i.x + tt) / 0.005), q.y / (cos(i.y + tt) / 0.005)));
	}
	c = 1.17 - pow(c / 4.0, 1.4);
	return clamp(pow(abs(c), 8.0), 0.0, 1.6);
}
