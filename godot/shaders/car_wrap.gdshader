// Car paint with vinyl markings stuck on it. The picture is clear where the paint shows. Corner colours hold
// how much light reaches each place, so that gaps and hollows are dark.
shader_type spatial;

#include "car.gdshaderinc"
#include "crumple.gdshaderinc"

varying vec4 by; // how far it has been pushed, and how worn the paint is

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform float mirrored = 1.0; // how much of the sky shows in the lacquer

void vertex() {
	on_car = VERTEX;
	car_normal = NORMAL;
	by = crumple_layer > 0.5 ? crumple_at(VERTEX, crumple_layer) : vec4(0.0);
	VERTEX += by.xyz;
}

void fragment() {
	if (dot(by.xyz, by.xyz) > 1e-5) {
		vec3 facing = crumple_normal(on_car, normalize(car_normal), crumple_layer);
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(facing, 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0);
	}
	vec4 art = texture(picture, UV);
	float vinyl = art.a;
	float g = grime();
	float open = COLOR.r;
	vec3 base = mix(colour.rgb, art.rgb * 0.66, vinyl);
	ALBEDO = mix(base, vec3(0.045, 0.038, 0.03), g) * mix(0.25, 1.0, open);
	float bare = crumple_bare(on_car, by.a);
	ALBEDO = mix(ALBEDO, vec3(0.20, 0.20, 0.205) * mix(0.4, 1.0, open), bare);
	METALLIC = 0.6 * bare;
	ROUGHNESS = mix(mix(roughness, 0.55, vinyl), 0.8, g);
	ROUGHNESS = mix(ROUGHNESS, 0.5, max(bare, min(by.a, 0.4)));
	SPECULAR = 0.25; // the lacquer above does most of the shining
	CLEARCOAT = (1.0 - g) * mix(1.0, 0.7, vinyl) * open * mirrored * (1.0 - bare) * (1.0 - 0.5 * by.a);
	CLEARCOAT_ROUGHNESS = mix(0.04, 0.10, vinyl);
	AO = open;
	AO_LIGHT_AFFECT = 0.3;
	// Fluorescent yellow turns light that cannot be seen into yellow, which shows most at dusk.
	float yellow = vinyl * smoothstep(0.25, 0.6, art.g - art.b);
	EMISSION = vec3(0.80, 0.70, 0.01) * yellow * 0.035 * (1.0 - g) * open * (1.0 - bare);
}

#include "car_shine.gdshaderinc"
