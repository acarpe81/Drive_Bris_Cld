// Smoke, steam and spray: soft, uneven puffs that face the camera, lit by the street and from below by the fire.
shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "noise.gdshaderinc"

uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform vec3 colour : source_color = vec3(0.1);
uniform vec3 lit : source_color = vec3(1.0, 0.4, 0.1); // the fire's light on new smoke
uniform float glow = 0.0;
uniform float thick = 0.6;
varying flat float age;
varying flat float seed;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	seed = float(INSTANCE_ID % 89) * 2.17;
	float size = length(MODEL_MATRIX[0].xyz);
	float turn = INSTANCE_CUSTOM.x;
	vec2 flat_ = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * size;
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(flat_, 0.0);
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float lump = fbm(p * 1.7 + seed + vec2(0.0, TIME * 0.12));
	float round_ = 1.0 - smoothstep(0.15, 1.0, length(p) + (0.5 - lump) * 0.9);
	float behind = texture(depth, SCREEN_UV).r;
	vec4 there = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, behind, 1.0);
	float soft = smoothstep(0.0, 0.8, VERTEX.z - there.z / there.w);
	soft *= smoothstep(0.3, 1.6, -VERTEX.z); // clear of the camera
	ALBEDO = colour * (0.65 + 0.7 * lump) + lit * glow * exp(-age * 9.0) * (0.4 + lump);
	ALPHA = clamp(round_ * thick * COLOR.a * soft, 0.0, 1.0);
}
