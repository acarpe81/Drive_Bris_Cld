// The helicopter's beam in damp air: a cone, brightest through its middle and near the lamp.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_back, fog_disabled;

uniform vec3 colour : source_color = vec3(0.75, 0.86, 1.0);
uniform float strength = 1.0;
varying float down;

void vertex() {
	down = 0.5 - VERTEX.y; // 0 at the lamp, 1 at the ground
}

void fragment() {
	float middle = pow(clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.5);
	// Nothing of it close to the camera or the ground, where its shape would show as a ring.
	float far = smoothstep(12.0, 60.0, -VERTEX.z) * (1.0 - smoothstep(0.6, 0.95, down));
	ALBEDO = colour * strength * middle * far * mix(0.2, 0.045, sqrt(down));
	ALPHA = 1.0;
}
