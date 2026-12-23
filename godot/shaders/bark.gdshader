// Plane trees shed their bark in pale plates.
shader_type spatial;

varying vec3 on_tree;

void vertex() {
	on_tree = VERTEX;
}

void fragment() {
	vec3 b = on_tree * vec3(5.0, 2.6, 5.0);
	float plate = sin(b.x + 2.0 * sin(b.y)) * sin(b.z + 1.7 * sin(b.y * 1.3 + 2.0)) + 0.35 * sin(b.y * 6.0 + b.x * 3.0);
	vec3 base = vec3(0.0685, 0.0578, 0.0395) * mix(0.75, 1.3, smoothstep(-0.1, 0.6, plate));
	ALBEDO = mix(base, vec3(0.05, 0.065, 0.03), 0.6 * smoothstep(1.4, 0.0, on_tree.y));
	ROUGHNESS = 0.85;
}
