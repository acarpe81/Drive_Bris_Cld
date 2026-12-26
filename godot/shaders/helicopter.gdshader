// The helicopter's paint: dark blue with a yellow top, and dark glass round the front.
shader_type spatial;
render_mode cull_disabled;

varying vec3 at;

void vertex() {
	at = VERTEX;
}

// 1 inside a rounded box, 0 outside.
float pane(vec2 p, vec2 middle, vec2 half_size, float corner) {
	vec2 d = abs(p - middle) - half_size + corner;
	float far = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - corner;
	return 1.0 - smoothstep(-0.012, 0.012, far);
}

void fragment() {
	vec3 blue = vec3(0.013, 0.03, 0.11);
	vec3 yellow = vec3(0.75, 0.47, 0.02);
	float top = smoothstep(-0.02, 0.02, at.y - 1.98 - 0.1 * clamp(at.z, 0.0, 4.0));
	ALBEDO = mix(blue, yellow, top);
	// Windscreen, the windows in the chin, doors and cabin.
	float screen = step(at.z, -1.42) * smoothstep(1.3, 1.33, at.y + 0.18 * (at.z + 2.8));
	float chin = pane(vec2(abs(at.x), at.z), vec2(0.32, -2.6), vec2(0.2, 0.24), 0.08) * step(at.y, 1.05);
	float side = step(0.5, abs(at.x)) * step(at.z, 2.0);
	float doors = side * max(pane(at.zy, vec2(-0.86, 1.68), vec2(0.42, 0.36), 0.1), pane(at.zy, vec2(0.25, 1.68), vec2(0.5, 0.34), 0.1));
	float glass = max(max(screen, chin), doors);
	ALBEDO = mix(ALBEDO, vec3(0.006), glass);
	ROUGHNESS = mix(0.32, 0.05, glass);
	SPECULAR = 0.5;
}
