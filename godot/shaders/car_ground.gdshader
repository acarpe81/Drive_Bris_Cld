// The soft dark patch on the road under a car, darkest where the tyres touch.
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec2 half_size = vec2(0.92, 2.3);
uniform vec2 wheels = vec2(0.815, 1.43); // metres from the middle to where each tyre touches
uniform float ahead = 0.0; // how much further that is in front than behind
varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	vec2 out_by = abs(at) - half_size + 0.3;
	float under = 1.0 - smoothstep(-0.25, 0.62, length(max(out_by, 0.0)) + min(max(out_by.x, out_by.y), 0.0));
	float tyre = 1.0 - smoothstep(0.35, 1.0, length((abs(at + vec2(0.0, ahead)) - wheels) / vec2(0.26, 0.34)));
	ALBEDO = vec3((1.0 - 0.72 * under) * (1.0 - 0.6 * tyre));
}
