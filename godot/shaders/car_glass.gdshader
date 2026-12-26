// Windows and lamp covers: tinted, and more like a mirror the more they are seen at a slant.
shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;

#include "crumple.gdshaderinc"

uniform vec4 colour : source_color = vec4(0.0, 0.0, 0.0, 0.4);

varying vec3 rest;
varying vec3 rest_normal;
varying vec4 by;

void vertex() {
	rest = VERTEX;
	rest_normal = NORMAL;
	by = crumple_layer > 0.5 ? crumple_at(VERTEX, crumple_layer) : vec4(0.0);
	VERTEX += by.xyz;
}

void fragment() {
	if (dot(by.xyz, by.xyz) > 1e-5) {
		// Glass breaks rather than folds.
		vec3 facing = mix(normalize(rest_normal), crumple_normal(rest, normalize(rest_normal), crumple_layer), 0.25);
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(facing, 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0);
	}
	float slant = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = colour.rgb;
	ROUGHNESS = 0.03;
	SPECULAR = 0.6;
	ALPHA = clamp(colour.a + 0.10 + 0.6 * slant, 0.0, 1.0);
	float cracks = crumple_cracks(rest, smoothstep(0.03, 0.2, length(by.xyz)));
	ALBEDO = mix(ALBEDO, vec3(0.55, 0.6, 0.6), cracks);
	ROUGHNESS = mix(ROUGHNESS, 0.6, cracks);
	ALPHA = max(ALPHA, cracks * 0.8);
}

#include "car_shine.gdshaderinc"
