// Windows and lamp covers: tinted, and more like a mirror the more they are seen at a slant.
shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;

uniform vec4 colour : source_color = vec4(0.0, 0.0, 0.0, 0.4);

void fragment() {
	float slant = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = colour.rgb;
	ROUGHNESS = 0.03;
	SPECULAR = 0.6;
	ALPHA = clamp(colour.a + 0.10 + 0.6 * slant, 0.0, 1.0);
}

#include "car_shine.gdshaderinc"
