// Rough blocks of stone, laid along whichever way each wall faces. The corners bring the colour, and in
// alpha how brightly the wall is lit from below at night.
shader_type spatial;
render_mode cull_disabled;

#include "surface.gdshaderinc"

varying vec4 tint;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
	tint = COLOR;
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 across = abs(n.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec2 at = vec2(dot(world, across), abs(n.y) > 0.9 ? world.z : world.y);
	vec2 spot = vec2(at.x, -at.y) / surface_size;
	vec4 detail = texture(surface_detail, spot);
	vec3 photo = texture(surface_colour, spot).rgb * surface_gain / 0.15; // 1 on average
	vec3 base = tint.rgb * tint.rgb * mix(vec3(dot(photo, vec3(0.33))), photo, 0.4) * (0.6 + 0.8 * fbm(at * vec2(0.6, 1.0)));
	float streak = noise(vec2(at.x * 2.6, at.y * 0.12));
	base *= mix(1.0, 0.6, smoothstep(0.5, 0.9, streak));
	ALBEDO = base;
	EMISSION = base * vec3(1.0, 0.72, 0.42) * tint.a * 1.3;
	ROUGHNESS = 0.8;
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(bend(n, (detail.xy * 2.0 - 1.0) * 1.3), 0.0)).xyz);
}
