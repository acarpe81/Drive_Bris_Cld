// Markings, lamps and glass: thin painted layers over the bodywork, drawn in order.
shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;

#include "car.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic;
uniform bool is_glass = false;
uniform float glow = 0.0;

void vertex() {
	on_car = VERTEX;
	car_normal = NORMAL;
}

void fragment() {
	if (from_axle() < arch && abs(on_car.x) > 0.55) discard;
	vec4 art = texture(picture, UV) * colour;
	float g = grime();
	ALBEDO = mix(art.rgb, vec3(0.045, 0.038, 0.03), glow > 0.0 ? 0.0 : g);
	ROUGHNESS = mix(roughness, 0.8, g);
	METALLIC = metallic;
	EMISSION = art.rgb * glow;
	ALPHA = art.a;
	if (is_glass) {
		// Clear glass still shows reflections, more so at a slant.
		float slant = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		ALPHA = art.a > 0.05 ? clamp(art.a + 0.12 + 0.6 * slant, 0.0, 1.0) : 0.0;
	}
}
