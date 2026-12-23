// A low, broken overcast just after sunset, as in src/look/sky.js of the browser game.
shader_type sky;

#include "noise.gdshaderinc"

uniform vec3 haze = vec3(0.2, 0.225, 0.26);

void sky() {
	float h = max(EYEDIR.y, 0.0);
	vec2 p = EYEDIR.xz / (h + 0.18) * 1.6 + 40.0;
	vec2 warp = vec2(fbm(p * 0.8), fbm(p * 0.8 + 9.0));
	float cloud = fbm(p + warp * 1.6);
	float wisps = fbm(p * vec2(2.0, 3.4) + warp * 2.0);
	float thick = smoothstep(0.32, 0.72, cloud * 0.75 + wisps * 0.25);
	vec3 gap = mix(vec3(0.50), vec3(0.27, 0.35, 0.46), smoothstep(0.05, 0.6, h));
	vec3 c = mix(gap, vec3(0.115, 0.13, 0.155) * (0.7 + 0.7 * wisps), thick);
	float west = pow(max(dot(normalize(vec3(EYEDIR.x, 0.0, EYEDIR.z)), normalize(vec3(-1.0, 0.0, 0.25))), 0.0), 3.0);
	c += vec3(0.62, 0.30, 0.13) * west * exp(-h * 7.0) * (1.0 - 0.55 * thick);
	COLOR = mix(haze + vec3(0.30, 0.14, 0.05) * west * 0.6, c, smoothstep(0.0, 0.22, h));
}
