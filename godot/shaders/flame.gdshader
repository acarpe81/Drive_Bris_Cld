// One tongue of flame, drawn on a card that stands upright and faces the camera. Many of them make a fire.
shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "noise.gdshaderinc"

uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform float bright = 0.46; // where many lie over each other it never gets whiter than this
varying flat float age; // 0 to 1
varying flat float seed;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	seed = float(INSTANCE_ID % 97) * 1.37;
	vec3 middle = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 back = INV_VIEW_MATRIX[3].xyz - middle;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), back) + vec3(1e-5, 0.0, 0.0));
	float lean = sin(INSTANCE_CUSTOM.x) * 0.25;
	vec3 up = normalize(vec3(0.0, 1.0, 0.0) + right * lean);
	VERTEX = (VIEW_MATRIX * vec4(middle + (right * VERTEX.x + up * VERTEX.y) * size, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y); // -1 to 1 across, 0 to 1 up
	float curl = fbm(vec2(p.x * 1.6 + seed * 3.1, p.y * 1.7 - TIME * 1.9 + seed));
	float lick = fbm(vec2(p.x * 4.3 - seed, p.y * 3.2 - TIME * 3.4 + seed * 5.0));
	float x = p.x + (curl - 0.48) * 1.5 * p.y;
	float wide = 0.78 * sqrt(max(p.y, 0.0) * 5.0) * pow(max(1.0 - p.y, 0.0), 0.8);
	float body = 1.0 - abs(x) / max(min(wide, 0.72), 0.001);
	float heat = clamp(body, 0.0, 1.0) * smoothstep(0.0, 0.16, p.y) * (0.35 + 1.25 * lick);
	heat *= smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.45, 1.0, age));
	// Soft where it meets a wall or the road.
	float behind = texture(depth, SCREEN_UV).r;
	vec4 there = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, behind, 1.0);
	heat *= smoothstep(0.0, 0.25, VERTEX.z - there.z / there.w + 0.12);
	float t = smoothstep(0.06, 0.62, heat);
	vec3 colour = mix(vec3(0.7, 0.05, 0.004), vec3(1.0, 0.24, 0.02), smoothstep(0.0, 0.55, t));
	colour = mix(colour, vec3(1.45, 0.58, 0.11), smoothstep(0.55, 1.0, t));
	ALBEDO = colour * bright * t;
	ALPHA = 0.55 * t;
	PREMUL_ALPHA_FACTOR = 1.0;
}
