// A soft dark strip on the ground along the foot of every wall.
shader_type spatial;
render_mode cull_disabled, unshaded, blend_mul, depth_draw_never, shadows_disabled, fog_disabled;

void fragment() {
	ALBEDO = vec3(1.0 - 0.4 * UV.x * UV.x);
}
