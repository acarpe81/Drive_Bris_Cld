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
	vec2 at = vec2(dot(world, across), abs(n.y) > 0.9 ? world.z : world.y) / 3.4; // blocks about 0.7 m long
	vec4 detail = texture(surface_detail, at / surface_size);
	float stone = dot(texture(surface_colour, at / surface_size).rgb, vec3(4.2));
	vec3 base = tint.rgb * tint.rgb * clamp(0.35 + stone, 0.4, 1.3) * (0.6 + 0.8 * fbm(vec2(at.x * 2.0, at.y * 3.4)));
	float streak = noise(vec2(at.x * 9.0, at.y * 0.4));
	base *= mix(1.0, 0.6, smoothstep(0.5, 0.9, streak));
	ALBEDO = base;
	EMISSION = base * vec3(1.0, 0.72, 0.42) * tint.a * 1.3 * detail.w;
	ROUGHNESS = 0.8;
	SPECULAR = 0.35;
	AO = detail.w;
	NORMAL = normalize((VIEW_MATRIX * vec4(bend(n, (detail.xy * 2.0 - 1.0) * 1.3), 0.0)).xyz);
}
