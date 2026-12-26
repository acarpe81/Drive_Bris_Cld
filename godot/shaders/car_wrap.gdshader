// Car paint with vinyl markings stuck on it. The picture is clear where the paint shows. Corner colours hold
// how much light reaches each place, so that gaps and hollows are dark.
shader_type spatial;

#include "car.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform float mirrored = 1.0; // how much of the sky shows in the lacquer

void vertex() {
	on_car = VERTEX;
	car_normal = NORMAL;
}

void fragment() {
	vec4 art = texture(picture, UV);
	float vinyl = art.a;
	float g = grime();
	float open = COLOR.r;
	vec3 base = mix(colour.rgb, art.rgb * 0.66, vinyl);
	ALBEDO = mix(base, vec3(0.045, 0.038, 0.03), g) * mix(0.25, 1.0, open);
	ROUGHNESS = mix(mix(roughness, 0.55, vinyl), 0.8, g);
	SPECULAR = 0.25; // the lacquer above does most of the shining
	CLEARCOAT = (1.0 - g) * mix(1.0, 0.7, vinyl) * open * mirrored;
	CLEARCOAT_ROUGHNESS = mix(0.04, 0.10, vinyl);
	AO = open;
	AO_LIGHT_AFFECT = 0.3;
	// Fluorescent yellow turns light that cannot be seen into yellow, which shows most at dusk.
	float yellow = vinyl * smoothstep(0.25, 0.6, art.g - art.b);
	EMISSION = vec3(0.80, 0.70, 0.01) * yellow * 0.035 * (1.0 - g) * open;
}

#include "car_shine.gdshaderinc"
