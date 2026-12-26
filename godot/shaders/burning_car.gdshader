// An everyday car on fire: its paint blisters and turns to bare, burnt metal, from the windows and the bonnet down.
shader_type spatial;

#include "noise.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 paint : source_color = vec3(0.3);
instance uniform float burnt = 0.0; // 0 to 1
varying vec3 rest;

void vertex() {
	rest = VERTEX;
}

void fragment() {
	vec4 art = texture(picture, UV);
	float glass = art.a * step(max(art.r, art.b), 0.006);
	float edge = fbm(rest.xz * 2.3 + rest.y * 1.7) * 0.9 + (1.4 - rest.y) * 0.35;
	float gone = smoothstep(edge - 0.12, edge + 0.12, burnt * 1.35);
	// Soot, with ash and a little rust where it burned longest. The windows have fallen out.
	float patches = fbm(rest.zy * 3.1 + rest.x * 2.7);
	vec3 metal = mix(vec3(0.014), vec3(0.085, 0.08, 0.076), smoothstep(0.5, 0.72, fbm(rest.zx * 5.0 + rest.y * 4.3)) * (0.35 + 0.65 * smoothstep(0.9, 1.5, rest.y)));
	metal = mix(metal, vec3(0.075, 0.034, 0.016), smoothstep(0.52, 0.7, patches) * smoothstep(0.5, 1.0, burnt) * 0.7);
	metal = mix(metal, vec3(0.003), glass);
	ALBEDO = mix(mix(paint, art.rgb, art.a), metal, gone);
	ROUGHNESS = mix(mix(mix(0.34, 0.75, art.a), 0.06, glass), 0.9, gone);
	CLEARCOAT = 0.8 * (1.0 - art.a) * (1.0 - gone);
	CLEARCOAT_ROUGHNESS = 0.12;
	EMISSION = vec3(1.0, 0.28, 0.04) * glass * gone * 0.6 * (1.0 - burnt);
}
