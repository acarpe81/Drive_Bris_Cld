// A column of light over a place to go to, brightest at the ground.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 colour : source_color = vec3(0.1, 0.9, 0.4);
uniform float strength = 1.0;

void fragment() {
	float up = 1.0 - UV.y * 2.0; // the side of a cylinder has the upper half of its picture
	float low = clamp(up, 0.0, 1.0);
	float edge = abs(dot(NORMAL, VIEW));
	float waves = 0.75 + 0.25 * sin(low * 30.0 + TIME * 3.0);
	ALBEDO = colour * strength * (pow(1.0 - low, 3.0) * 0.55 * waves + smoothstep(0.05, 0.0, low) * 0.9) * mix(0.35, 1.0, edge);
}
