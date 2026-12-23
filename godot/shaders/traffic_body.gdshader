// Everyday cars: a picture of windows, trim and dirt over plain paint. Where the picture is clear,
// the car's own colour shows.
shader_type spatial;

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic;
instance uniform vec3 paint = vec3(1.0); // for parked cars; moving ones bring a colour each

void fragment() {
	vec4 art = texture(picture, UV);
	float glass = art.a * step(max(art.r, art.b), 0.006);
	ALBEDO = mix(COLOR.rgb * paint, art.rgb, art.a);
	ROUGHNESS = mix(mix(0.34, 0.75, art.a), 0.06, glass);
	METALLIC = 0.15 * (1.0 - art.a);
	CLEARCOAT = 0.8 * (1.0 - art.a);
	CLEARCOAT_ROUGHNESS = 0.12;
}
