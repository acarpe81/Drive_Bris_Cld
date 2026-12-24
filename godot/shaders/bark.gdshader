// Plane bark, photographed, wrapped round the trunk and the branches.
shader_type spatial;

#include "surface.gdshaderinc"

varying vec3 on_tree;
varying vec3 facing;
varying mat3 to_view;

void vertex() {
	on_tree = VERTEX;
	facing = NORMAL;
	to_view = MODELVIEW_NORMAL_MATRIX;
}

void fragment() {
	// Seen from the two sides at once, so that no seam shows.
	vec2 share = pow(abs(facing.xz) + 0.01, vec2(4.0));
	share /= share.x + share.y;
	vec2 a = vec2(on_tree.z, -on_tree.y) / surface_size;
	vec2 b = vec2(on_tree.x, -on_tree.y) / surface_size + 0.4;
	vec3 base = (texture(surface_colour, a).rgb * share.x + texture(surface_colour, b).rgb * share.y) * surface_gain;
	vec3 detail = texture(surface_detail, a).rgb * share.x + texture(surface_detail, b).rgb * share.y;
	base *= 0.55 + 0.9 * fbm(on_tree.xy * vec2(1.4, 0.6) + on_tree.z);
	ALBEDO = mix(base, vec3(0.05, 0.065, 0.03), 0.45 * smoothstep(1.4, 0.0, on_tree.y));
	ROUGHNESS = detail.z;
	vec3 n = normalize(facing);
	NORMAL = normalize(to_view * bend(n, (detail.xy * 2.0 - 1.0) * 1.3));
}
