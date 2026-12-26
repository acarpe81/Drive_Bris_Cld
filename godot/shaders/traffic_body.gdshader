// Everyday cars: a picture of windows, trim and dirt over plain paint. Where the picture is clear,
// the car's own colour shows.
shader_type spatial;

#include "crumple.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic;

varying vec3 rest;
varying vec3 rest_normal;
varying vec4 by;
varying flat float layer; // which car's dents, chosen in scripts/traffic_view.gd
varying mat3 to_view;

void vertex() {
	rest = VERTEX;
	rest_normal = NORMAL;
	layer = INSTANCE_CUSTOM.x;
	by = layer > 0.5 ? crumple_at(VERTEX, layer) : vec4(0.0);
	VERTEX += by.xyz;
	to_view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
}

void fragment() {
	if (dot(by.xyz, by.xyz) > 1e-5) {
		NORMAL = normalize(to_view * crumple_normal(rest, normalize(rest_normal), layer)) * (FRONT_FACING ? 1.0 : -1.0);
	}
	vec4 art = texture(picture, UV);
	float glass = art.a * step(max(art.r, art.b), 0.006);
	ALBEDO = mix(COLOR.rgb, art.rgb, art.a);
	ROUGHNESS = mix(mix(0.34, 0.75, art.a), 0.06, glass);
	METALLIC = 0.15 * (1.0 - art.a);
	CLEARCOAT = 0.8 * (1.0 - art.a);
	CLEARCOAT_ROUGHNESS = 0.12;
	if (layer > 0.5) {
		float bare = crumple_bare(rest, by.a) * (1.0 - glass);
		// Below the windows, black is a grille or a wheel arch.
		float cracks = glass * step(0.92, rest.y) * crumple_cracks(rest, smoothstep(0.03, 0.2, length(by.xyz)));
		ALBEDO = mix(mix(ALBEDO, vec3(0.20, 0.20, 0.205), bare), vec3(0.4, 0.44, 0.44), cracks);
		ROUGHNESS = mix(ROUGHNESS, 0.55, max(bare, cracks));
		METALLIC = mix(METALLIC, 0.6, bare);
		CLEARCOAT *= (1.0 - bare) * (1.0 - 0.5 * by.a);
	}
}
