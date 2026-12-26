// A turning rotor: the blades smeared round into a faint dark disc.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;

uniform float blades = 4.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float turn = fract(atan(p.y, p.x) / TAU * blades);
	float smear = pow(1.0 - turn, 3.0); // darkest just behind each blade
	ALBEDO = vec3(0.02, 0.022, 0.025);
	ALPHA = (0.13 + 0.28 * smear) * smoothstep(0.06, 0.12, r) * (1.0 - smoothstep(0.985, 1.0, r));
}
