// Any plain part of a car that can be dented: trim, lamps, plates, the inside. Corner colours hold how much light
// reaches each place.
shader_type spatial;

#include "crumple.gdshaderinc"

uniform vec4 colour : source_color = vec4(1.0);
uniform float roughness = 0.5;
uniform float metallic = 0.0;
uniform float specular = 0.5;
uniform bool shaded = false;
uniform vec3 light : source_color = vec3(0.0);
uniform float glow = 0.0;
uniform float within = 0.0; // metres that it lies behind the car's skin, to stay behind it when the skin is dented
varying vec3 rest;
varying vec3 rest_normal;
varying vec4 by;

void vertex() {
	rest = VERTEX;
	rest_normal = NORMAL;
	by = vec4(0.0);
	if (crumple_layer > 0.5) {
		float side = sign(VERTEX.x) * smoothstep(0.3, 0.6, abs(VERTEX.x));
		by = crumple_at(VERTEX + vec3(side * within, 0.0, 0.0), crumple_layer);
		by.x -= side * min(length(by.xyz) * 0.6, 0.07) * step(0.001, within);
		VERTEX += by.xyz;
	}
}

void fragment() {
	if (dot(by.xyz, by.xyz) > 1e-5) {
		vec3 facing = crumple_normal(rest, normalize(rest_normal), crumple_layer);
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(facing, 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0);
	}
	float bare = crumple_bare(rest, by.a);
	ALBEDO = mix(colour.rgb * (shaded ? COLOR.rgb : vec3(1.0)), vec3(0.09), bare * 0.6);
	ROUGHNESS = mix(roughness, 0.8, max(bare, min(by.a, 0.5)));
	METALLIC = metallic * (1.0 - bare * 0.5);
	SPECULAR = specular;
	// A lamp goes out where it is crushed.
	EMISSION = light * glow * (1.0 - smoothstep(0.08, 0.14, length(by.xyz)));
}
