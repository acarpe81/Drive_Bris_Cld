// The water between the hose and where it lands: solid at first, then breaking up as it goes. Each corner is on the
// middle line of the water and is moved out to its edge here, so that the strip always faces the camera.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "noise.gdshaderinc"

varying float along;
varying float side;

void vertex() {
	along = UV.y;
	side = UV.x;
	vec3 way = normalize(NORMAL);
	vec3 across = normalize(cross(way, INV_VIEW_MATRIX[3].xyz - VERTEX) + vec3(1e-5));
	VERTEX += across * side * (0.022 + 0.0125 * along);
}

void fragment() {
	float wide = 0.022 + 0.0125 * along;
	float run = along - TIME * 21.0;
	float strand = noise(vec2(side * wide * 16.0 + 7.0, run * 0.55)) * 0.6 + noise(vec2(side * wide * 42.0, run * 1.7)) * 0.4;
	float apart = smoothstep(2.0, 22.0, along);
	float body = 1.0 - smoothstep(0.35, 1.0, abs(side) + (strand - 0.5) * 1.1 * apart);
	float gaps = mix(1.0, smoothstep(0.28, 0.72, strand), apart * 0.85);
	ALBEDO = mix(vec3(0.34, 0.38, 0.42), vec3(0.86, 0.9, 0.94), strand);
	ALPHA = body * gaps * mix(0.85, 0.5, apart);
}
