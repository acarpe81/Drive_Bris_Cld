shader_type spatial;
render_mode cull_disabled;

#include "car.gdshaderinc"

uniform sampler2D side_window;
uniform sampler2D top_window;
uniform sampler2D rear_window;
uniform vec4 side_box;
uniform vec4 top_box;
uniform vec4 rear_box;
uniform bool has_windows = false; // openings to see the inside through

void vertex() {
	on_car = VERTEX;
	car_normal = NORMAL;
}

float opening(sampler2D map, vec4 box, vec2 p) {
	vec2 at = (p - box.xy) / (box.zw - box.xy);
	if (any(lessThan(at, vec2(0.0))) || any(greaterThan(at, vec2(1.0)))) return 0.0;
	return textureLod(map, vec2(at.x, 1.0 - at.y), 0.0).a;
}

void fragment() {
	if (from_axle() < arch && abs(on_car.x) > 0.55) discard;
	float open = 0.0;
	if (has_windows && abs(car_normal.x) > 0.3) open = opening(side_window, side_box, vec2(-on_car.z, on_car.y));
	if (has_windows && car_normal.y > 0.35) open = max(open, opening(top_window, top_box, vec2(-on_car.x, on_car.z)));
	if (has_windows && car_normal.z > 0.12 && on_car.z > 1.4) open = max(open, opening(rear_window, rear_box, on_car.xy));
	if (open > 0.5) discard;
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
