// Markings, lamps and glass: thin painted layers over the bodywork, drawn in order.
shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;

#include "car.gdshaderinc"
#include "crumple.gdshaderinc"

varying vec4 by; // how far it has been pushed, and how worn the paint is

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic;
uniform bool is_glass = false;
uniform float glow = 0.0;

void vertex() {
	on_car = VERTEX;
	car_normal = NORMAL;
	by = crumple_layer > 0.5 ? crumple_at(VERTEX, crumple_layer) : vec4(0.0);
	VERTEX += by.xyz;
}

void fragment() {
	if (from_axle() < arch && abs(on_car.x) > 0.55) discard;
	if (dot(by.xyz, by.xyz) > 1e-5) {
		vec3 facing = crumple_normal(on_car, normalize(car_normal), crumple_layer);
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(facing, 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0);
	}
	vec4 art = texture(picture, UV) * colour;
	float g = grime();
	ALBEDO = mix(art.rgb, vec3(0.045, 0.038, 0.03), glow > 0.0 ? 0.0 : g);
	ROUGHNESS = mix(roughness, 0.8, g);
	METALLIC = metallic;
	EMISSION = art.rgb * glow * (1.0 - smoothstep(0.08, 0.14, length(by.xyz)));
	float bare = is_glass ? 0.0 : crumple_bare(on_car, by.a);
	ALPHA = art.a * (1.0 - bare);
	if (is_glass) {
		// Clear glass still shows reflections, more so at a slant.
		float slant = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		ALPHA = art.a > 0.05 ? clamp(art.a + 0.12 + 0.6 * slant, 0.0, 1.0) : 0.0;
		float cracks = art.a > 0.05 ? crumple_cracks(on_car, smoothstep(0.03, 0.2, length(by.xyz))) : 0.0;
		ALBEDO = mix(ALBEDO, vec3(0.55, 0.6, 0.6), cracks);
		ROUGHNESS = mix(ROUGHNESS, 0.6, cracks);
		ALPHA = max(ALPHA, cracks * 0.8);
	}
}
