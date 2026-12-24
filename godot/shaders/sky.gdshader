// A photographed sky, just after sunset under broken cloud, turned so that the glow is in the west.
shader_type sky;

uniform sampler2D picture : filter_linear, repeat_enable; // the half above the horizon, stored as square roots
uniform float brightness = 0.36; // of the sky on average
uniform float white = 2.0; // what 1 in the picture means, as in tools/photos/fetch.py
uniform float glow_at = 0.642; // where across the picture the sun went down
uniform vec3 haze = vec3(0.2, 0.225, 0.26);

void sky() {
	float h = max(EYEDIR.y, 0.0);
	vec3 flat_ = normalize(vec3(EYEDIR.x, 0.0, EYEDIR.z) + vec3(1e-5, 0.0, 0.0));
	float across = atan(EYEDIR.z, EYEDIR.x) / TAU - 0.5; // 0 in the west
	float up = asin(clamp(EYEDIR.y, 0.0, 1.0)) / (PI * 0.5);
	vec3 seen = textureLod(picture, vec2(across + glow_at, 1.0 - clamp(up, 0.002, 0.998)), 0.0).rgb;
	vec3 c = seen * seen * white * brightness;
	// Grey it a little towards a wet British evening.
	float light = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(light), c, 0.35) * vec3(0.92, 1.0, 1.04) / (1.0 + 0.9 * light);
	float west = pow(max(dot(flat_, normalize(vec3(-1.0, 0.0, 0.25))), 0.0), 3.0);
	COLOR = mix(haze + vec3(0.30, 0.14, 0.05) * west * 0.35, c, smoothstep(0.0, 0.16, h));
}
