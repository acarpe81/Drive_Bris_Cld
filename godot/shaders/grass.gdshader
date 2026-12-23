shader_type spatial;
render_mode cull_disabled;

uniform float reach = 45.0;
varying vec3 tone;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	VERTEX.xz += VERTEX.y * 0.35 * sin(TIME * 1.7 + root.xz * 0.6);
	VERTEX.y *= 1.0 - smoothstep(reach * 0.6, reach, distance(root.xz, CAMERA_POSITION_WORLD.xz));
	NORMAL = vec3(0.0, 1.0, 0.0);
	tone = COLOR.rgb * mix(vec3(0.8, 0.9, 0.7), vec3(1.25, 1.1, 0.8), fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 43758.5));
}

void fragment() {
	ALBEDO = vec3(0.107, 0.159, 0.030) * tone;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 0.5;
	SPECULAR = 0.3;
	BACKLIGHT = ALBEDO * 0.5;
}
