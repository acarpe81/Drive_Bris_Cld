// Wheel arches and road dirt, as in src/vehicle/bodywork.js of the browser game.
uniform vec4 colour : source_color = vec4(1.0);
uniform float roughness = 0.4;
uniform float metallic = 0.0;
uniform float dirt = 0.8;
varying vec3 on_car;
varying vec3 car_normal;

uniform float axle = 1.488; // metres from the middle to each axle
uniform float ahead = 0.0; // how much further from the middle the front axle is than that, and the rear axle less
uniform float wheel = 0.385;
uniform float arch = 0.44;

float dirt_hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float dirt_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(dirt_hash(i), dirt_hash(i + vec3(1, 0, 0)), f.x), mix(dirt_hash(i + vec3(0, 1, 0)), dirt_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(dirt_hash(i + vec3(0, 0, 1)), dirt_hash(i + vec3(1, 0, 1)), f.x), mix(dirt_hash(i + vec3(0, 1, 1)), dirt_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float from_axle() {
	return length(vec2(abs(on_car.z + ahead) - axle, on_car.y - wheel));
}

float grime() {
	float mud = dirt_noise(on_car * vec3(5.0, 9.0, 5.0)) * 0.6 + dirt_noise(on_car * 34.0) * 0.4;
	float low = smoothstep(0.72, 0.16, on_car.y) + 0.45 * smoothstep(arch + 0.3, arch, from_axle());
	return dirt * clamp(low * (0.25 + mud) + smoothstep(0.62, 0.9, mud) * 0.18, 0.0, 0.85);
}
