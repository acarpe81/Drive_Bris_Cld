// Drops thrown off where the water lands.
shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "noise.gdshaderinc"

varying flat float age;
varying flat float seed;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	seed = float(INSTANCE_ID % 61) * 3.3;
	float size = length(MODEL_MATRIX[0].xyz) * (0.6 + age);
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(VERTEX.xy * size, 0.0);
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float drops = smoothstep(0.58, 0.74, noise(p * 6.0 + seed)) * (1.0 - smoothstep(0.4, 1.0, length(p)));
	ALBEDO = vec3(0.72, 0.77, 0.82);
	ALPHA = drops * (1.0 - age) * 0.85;
}
