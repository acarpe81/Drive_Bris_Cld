shader_type spatial;
render_mode cull_disabled;

#include "car.gdshaderinc"

void vertex() {
	on_car = VERTEX;
	car_normal = NORMAL;
}

void fragment() {
	if (from_axle() < arch && abs(on_car.x) > 0.55) discard;
	if (FRONT_FACING) {
		float g = grime();
		ALBEDO = mix(colour.rgb, vec3(0.045, 0.038, 0.03), g);
		ROUGHNESS = mix(roughness, 0.8, g);
		CLEARCOAT = 1.0 - g;
		CLEARCOAT_ROUGHNESS = 0.1;
	} else {
		ALBEDO = vec3(0.016);
		ROUGHNESS = 1.0;
	}
}
