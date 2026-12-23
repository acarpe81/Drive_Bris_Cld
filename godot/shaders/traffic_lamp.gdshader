// The lamps of everyday cars. Each car sets its own colour, brighter than white when lit.
shader_type spatial;
render_mode cull_disabled, shadows_disabled;

void fragment() {
	ALBEDO = vec3(0.02);
	EMISSION = COLOR.rgb;
	ROUGHNESS = 0.2;
}
