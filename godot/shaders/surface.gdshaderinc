// Reads a painted surface: colour with window glass in alpha, then bumps, roughness and shade in cracks.
#include "noise.gdshaderinc"

uniform sampler2D surface_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 surface_size = vec2(3.0);
uniform float surface_gain = 1.0; // photographs are brought to the brightness the evening light is set for

varying vec3 world;
varying vec3 world_normal;

vec3 bend(vec3 n, vec2 bump) {
	vec3 across = abs(n.y) > 0.99 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 up = cross(n, across);
	return normalize(across * bump.x + up * bump.y + n * sqrt(max(0.05, 1.0 - dot(bump, bump))));
}
