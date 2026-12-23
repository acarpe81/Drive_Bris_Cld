shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic;
instance uniform vec3 tint = vec3(1.0);
varying vec3 tone;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float gust = TIME * 1.1 + root.x * 0.05 + root.z * 0.04;
	VERTEX.xz += (sin(gust + VERTEX.y * 0.35) + 0.4 * sin(gust * 2.7 + VERTEX.x)) * 0.006 * VERTEX.y;
	VERTEX.y += sin(TIME * 3.1 + VERTEX.x * 2.0 + VERTEX.z * 2.3) * 0.02;
	tone = COLOR.rgb;
}

void fragment() {
	vec4 leaf = texture(picture, UV);
	ALBEDO = leaf.rgb * tone * tint;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.6;
	SPECULAR = 0.3;
	BACKLIGHT = leaf.rgb * tone * tint * vec3(0.9, 1.0, 0.4); // lamps shine through the leaves
}
