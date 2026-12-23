// Cornices, bands, gutters and drainpipes. Pale ones are stone, dark ones painted iron.
shader_type spatial;

#include "surface.gdshaderinc"

varying vec3 tint;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
	tint = COLOR.rgb * COLOR.rgb * 4.0;
}

void fragment() {
	vec3 n = normalize(world_normal);
	float stone = smoothstep(0.05, 0.12, tint.r);
	vec3 photo = texture(surface_colour, vec2(UV.x, -UV.y) / surface_size).rgb * surface_gain;
	vec3 detail = texture(surface_detail, vec2(UV.x, -UV.y) / surface_size).rgb;
	// Soot gathers on the undersides, and rain leaves streaks.
	float streak = noise(vec2(UV.x * 5.0, UV.y * 0.6));
	float dirt = 0.55 * smoothstep(0.2, -0.6, n.y) + 0.5 * smoothstep(0.35, 0.9, streak) + 0.35 * smoothstep(0.4, 0.7, fbm(world.xz * 0.6 + world.y));
	ALBEDO = tint * mix(vec3(1.0), photo / 0.42, stone) * mix(vec3(1.0), vec3(0.36, 0.34, 0.31), clamp(dirt, 0.0, 1.0) * stone);
	ROUGHNESS = mix(0.38, detail.z, stone);
	SPECULAR = 0.45;
	NORMAL = normalize((VIEW_MATRIX * vec4(bend(n, (detail.xy * 2.0 - 1.0) * stone), 0.0)).xyz);
}
