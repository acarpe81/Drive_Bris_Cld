shader_type spatial;
render_mode cull_disabled;

#include "surface.gdshaderinc"

varying vec3 tint;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
	tint = COLOR.rgb * COLOR.rgb * 4.0;
}

void fragment() {
	vec4 detail = texture(surface_detail, vec2(UV.x, -UV.y) / surface_size);
	ALBEDO = texture(surface_colour, vec2(UV.x, -UV.y) / surface_size).rgb * surface_gain * tint * (0.6 + 0.8 * fbm(world.xz * 0.4));
	ROUGHNESS = 0.25 + 0.45 * detail.z; // wet slate
	NORMAL = normalize((VIEW_MATRIX * vec4(bend(normalize(world_normal), detail.xy * 2.0 - 1.0), 0.0)).xyz);
}
