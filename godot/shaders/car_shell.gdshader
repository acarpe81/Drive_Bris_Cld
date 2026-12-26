shader_type spatial;
render_mode cull_disabled;

#include "car.gdshaderinc"
#include "crumple.gdshaderinc"

varying vec4 by; // how far it has been pushed, and how worn the paint is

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
	if (FRONT_FACING) {
		float g = grime();
		ALBEDO = mix(colour.rgb, vec3(0.045, 0.038, 0.03), g);
		float bare = crumple_bare(on_car, by.a);
		ALBEDO = mix(ALBEDO, vec3(0.20, 0.20, 0.205), bare);
		METALLIC = 0.6 * bare;
		ROUGHNESS = mix(mix(roughness, 0.8, g), 0.5, max(bare, min(by.a, 0.4)));
		CLEARCOAT = (1.0 - g) * (1.0 - bare) * (1.0 - 0.5 * by.a);
		CLEARCOAT_ROUGHNESS = 0.1;
	} else {
		ALBEDO = vec3(0.016);
		ROUGHNESS = 1.0;
	}
}
