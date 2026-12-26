// Dented bodywork: moves a car's surface along with the grid of points in scripts/crumple.gd, and works out how
// the light falls on it afterwards.
uniform sampler2DArray crumpled : filter_linear, repeat_disable, hint_default_black;
uniform vec3 crumple_low = vec3(-1.0, 0.0, -2.35);
uniform vec3 crumple_size = vec3(2.0, 1.7, 4.7);
uniform float crumple_layer = 0.0; // 0 for a car without a scratch

const vec3 CRUMPLE_GRID = vec3(11.0, 6.0, 25.0);

float crumple_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float crumple_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(crumple_hash(i), crumple_hash(i + vec3(1, 0, 0)), f.x), mix(crumple_hash(i + vec3(0, 1, 0)), crumple_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(crumple_hash(i + vec3(0, 0, 1)), crumple_hash(i + vec3(1, 0, 1)), f.x), mix(crumple_hash(i + vec3(0, 1, 1)), crumple_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// The push in metres, and how worn the paint is, straight from the grid.
vec4 crumple_grid(vec3 at, float layer) {
	vec3 g = clamp((at - crumple_low) / crumple_size, 0.0, 1.0) * (CRUMPLE_GRID - 1.0);
	float slice = min(floor(g.z), CRUMPLE_GRID.z - 2.0);
	vec2 size = vec2(CRUMPLE_GRID.x, CRUMPLE_GRID.y * CRUMPLE_GRID.z);
	vec2 uv = vec2(g.x + 0.5, g.y + 0.5 + slice * CRUMPLE_GRID.y);
	vec4 near = textureLod(crumpled, vec3(uv / size, layer), 0.0);
	vec4 far = textureLod(crumpled, vec3((uv + vec2(0.0, CRUMPLE_GRID.y)) / size, layer), 0.0);
	return mix(near, far, g.z - slice);
}

// Sharp creases with flat metal between them, about 0 to 1.
float crumple_folds(vec3 at) {
	return abs(crumple_noise(at * vec3(5.0, 6.5, 6.5)) * 2.0 - 1.0) + 0.38 * abs(crumple_noise(at * 12.0 + 7.0) * 2.0 - 1.0);
}

// Sheet metal does not bend smoothly: it folds, more where it was pushed further.
vec4 crumple_at(vec3 at, float layer) {
	vec4 by = crumple_grid(at, layer);
	float far = length(by.xyz);
	if (far > 0.004) {
		by.xyz += normalize(by.xyz + vec3(0.0, 0.02, 0.0)) * (crumple_folds(at) - 0.55) * min(far * 0.42, 0.085);
	}
	return by;
}

// Which way a dented surface faces, from how the points beside it have moved.
vec3 crumple_normal(vec3 at, vec3 normal, float layer) {
	vec3 side = normalize(abs(normal.y) < 0.9 ? cross(normal, vec3(0.0, 1.0, 0.0)) : cross(normal, vec3(1.0, 0.0, 0.0)));
	vec3 up = cross(side, normal);
	const float NEAR = 0.018;
	vec3 along = side * 2.0 * NEAR + crumple_at(at + side * NEAR, layer).xyz - crumple_at(at - side * NEAR, layer).xyz;
	vec3 over = up * 2.0 * NEAR + crumple_at(at + up * NEAR, layer).xyz - crumple_at(at - up * NEAR, layer).xyz;
	vec3 made = cross(over, along);
	// Folded right over, it would face into the car.
	return length(made) > 1e-7 && dot(made, normal) > 0.0 ? normalize(made) : normal;
}

// How bare the metal is, 0 to 1: scratches run along the car.
float crumple_bare(vec3 at, float worn) {
	if (worn < 0.02) return 0.0;
	float rubbed = crumple_noise(at * vec3(6.0, 170.0, 2.2)) * 0.55 + crumple_noise(at * vec3(12.0, 55.0, 4.0) + 3.0) * 0.45;
	float chipped = 1.0 - smoothstep(0.0, 0.09, abs(crumple_noise(at * vec3(5.0, 6.5, 6.5)) * 2.0 - 1.0)); // along the creases
	chipped *= smoothstep(0.35, 0.65, crumple_noise(at * 30.0));
	return clamp(smoothstep(0.92, 1.0, rubbed + worn * 0.42) + chipped * smoothstep(0.15, 0.6, worn), 0.0, 1.0);
}

// Cracks in glass, 0 to 1: the edges between scattered points.
float crumple_cracks(vec3 at, float much) {
	if (much < 0.01) return 0.0;
	vec3 p = at * 15.0;
	vec3 cell = floor(p);
	float first = 9.0;
	float second = 9.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 c = cell + vec3(float(x), float(y), float(z));
		float d = distance(p, c + vec3(crumple_hash(c), crumple_hash(c + 31.0), crumple_hash(c + 57.0)));
		if (d < first) { second = first; first = d; } else if (d < second) { second = d; }
	}
	return smoothstep(0.02 + 0.09 * much, 0.01, second - first) * smoothstep(0.0, 0.25, much);
}
