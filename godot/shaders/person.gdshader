// People: every part is one plain colour chosen for each person, with cloth, seams and dirt worked out
// from where the point is on the figure at rest (tools/people/build.py puts that in the UVs).
shader_type spatial;

#include "noise.gdshaderinc"

instance uniform vec3 skin = vec3(0.6, 0.4, 0.3);
instance uniform vec3 top = vec3(0.03);
instance uniform vec3 bottom = vec3(0.03);
instance uniform vec3 hair = vec3(0.03);
instance uniform vec3 hat = vec3(0.1, 0.02, 0.02);
instance uniform vec3 shoe = vec3(0.02);
instance uniform vec3 bag = vec3(0.02);
instance uniform int cloth = 0; // 0 nylon, 1 wool, 2 cotton
instance uniform float zip = 0.0;
instance uniform float phone = 0.0;

const int SKIN = 0;
const int TOP = 1;
const int BOTTOM = 2;
const int HAIR = 3;
const int SHOE = 4;
const int HAT = 5;
const int BAG = 6;
const int PHONE = 7;
const int EYE = 8;

varying flat int part;
varying vec3 rest; // x to the right, y up, z forward, in metres

void vertex() {
	part = int(UV2.y * 16.0);
	rest = vec3(UV.x, UV.y, UV2.x);
	if (part == PHONE && phone < 0.5) {
		VERTEX = vec3(0.0);
	}
}

// Tips the normal by the slope of a height in metres.
vec3 dent(vec3 normal, vec3 at, float height) {
	vec3 across = dFdx(at);
	vec3 down = dFdy(at);
	vec3 r1 = cross(down, normal);
	vec3 r2 = cross(normal, across);
	float size = dot(across, r1);
	vec3 slope = sign(size) * (dFdx(height) * r1 + dFdy(height) * r2);
	return normalize(abs(size) * normal - slope);
}

void fragment() {
	vec3 shade = COLOR.rgb * COLOR.rgb;
	// Round the body, then up it: a flat place to draw cloth on.
	vec2 flat_at = vec2(atan(rest.x, rest.z + 0.0001) * 0.16, rest.y);
	float near = 1.0 - smoothstep(6.0, 18.0, -VERTEX.z);
	float bumps = 0.0;
	vec3 colour = skin;
	float rough = 0.6;
	float shine = 0.35;
	float dirt = noise(flat_at * 9.0) * 0.5 + noise(flat_at * 31.0) * 0.3 + 0.35;
	if (part == TOP) {
		colour = top * mix(0.8, 1.12, dirt);
		rough = cloth == 1 ? 0.97 : cloth == 2 ? 0.9 : 0.74;
		shine = cloth == 0 ? 0.28 : 0.1;
		bumps = (fbm(flat_at * vec2(16.0, 10.0)) - 0.5) * (cloth == 1 ? 0.004 : 0.009);
		// Rain on the shoulders.
		rough -= 0.16 * smoothstep(1.15, 1.45, rest.y) * dirt;
		if (rest.z > 0.0) {
			float line = zip * (1.0 - smoothstep(0.004, 0.007, abs(rest.x)));
			colour = mix(colour, vec3(0.012), line);
			bumps += zip * 0.003 * smoothstep(0.03, 0.022, abs(rest.x));
		}
	} else if (part == BOTTOM) {
		// Worn pale at the thighs, dark and wet at the hems.
		colour = bottom * mix(0.75, 1.15, dirt) * mix(1.0, 1.5, smoothstep(0.0, 0.14, rest.z) * smoothstep(0.45, 0.65, rest.y));
		colour *= mix(0.55, 1.0, smoothstep(0.05, 0.22, rest.y + dirt * 0.06));
		rough = mix(0.55, 0.88, smoothstep(0.05, 0.25, rest.y));
		shine = 0.2;
		bumps = (fbm(vec2(rest.x * 20.0, rest.y * 13.0)) - 0.5) * 0.007;
	} else if (part == HAIR) {
		colour = hair;
		rough = 0.66;
		shine = 0.25;
		bumps = noise(vec2(flat_at.x * 420.0, flat_at.y * 24.0)) * 0.0016;
	} else if (part == SHOE) {
		colour = shoe;
		rough = 0.36;
	} else if (part == HAT) {
		colour = hat;
		rough = 0.95;
		shine = 0.1;
		bumps = sin(flat_at.x * 1500.0) * 0.0006 * near;
	} else if (part == BAG) {
		colour = bag * mix(0.8, 1.1, dirt);
		rough = 0.8;
		shine = 0.2;
		bumps = (fbm(rest.xy * 14.0 + rest.z * 9.0) - 0.5) * 0.008;
	} else if (part == PHONE) {
		colour = vec3(0.01);
		rough = 0.15;
		EMISSION = vec3(0.62, 0.78, 1.0) * 0.5 * step(0.5, shade.r);
		shade = vec3(1.0);
	} else if (part == EYE) {
		colour = vec3(1.0);
		rough = 0.12;
	} else {
		colour *= mix(0.92, 1.05, dirt);
	}
	ALBEDO = colour * shade;
	ROUGHNESS = rough;
	SPECULAR = shine;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.55;
	if (near > 0.01 && bumps != 0.0) {
		NORMAL = normalize(mix(NORMAL, dent(NORMAL, VERTEX, bumps), near));
	}
}
