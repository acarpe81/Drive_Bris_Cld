// Clipped hedges: photographed leaves turned green, pushed in and out so that no edge is straight.
shader_type spatial;
render_mode cull_disabled;

#include "surface.gdshaderinc"

varying vec3 tone;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
	tone = COLOR.rgb;
	VERTEX += (vec3(noise(world.xz * 1.9 + world.y), noise(world.zx * 1.7 + 7.0), noise(world.xz * 2.1 + 3.0)) - 0.5) * vec3(0.2, 0.22, 0.2);
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec2 at = abs(n.y) > 0.6 ? world.xz : vec2(dot(world, normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(1e-5, 0.0, 0.0))), -world.y);
	vec3 leaf = texture(surface_colour, at / surface_size * 1.6).rgb;
	vec3 detail = texture(surface_detail, at / surface_size * 1.6).rgb;
	float light = dot(leaf, vec3(0.4, 0.5, 0.1)) * surface_gain;
	float clump = fbm(at * 2.6 + 11.0);
	ALBEDO = mix(vec3(0.42, 0.95, 0.26), vec3(0.75, 0.9, 0.3), noise(at * 0.7)) * light * tone * smoothstep(0.2, 0.62, clump) * 1.5;
	ROUGHNESS = 0.7;
	SPECULAR = 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(bend(n, (detail.xy * 2.0 - 1.0) * 1.5 + (vec2(clump, fbm(at * 2.6 + 40.0)) - 0.48) * 1.4), 0.0)).xyz);
}
