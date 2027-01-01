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
instance uniform float phone = 0.0; // 1 shows what they hold: a phone, or a baton, or handcuffs
instance uniform int kit = 0; // 1 is the police officer, 2 the suspect, 3 an ambulance crew, 4 the firefighter
uniform sampler2D badge : source_color, filter_linear_mipmap;
uniform bool mirrored = false; // drawn the other way round, so that words have to be turned back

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

// The yellow vest of an officer or a paramedic: how much of it is here, and its colours.
float vest(vec3 at, inout vec3 colour, inout float rough, inout vec3 light) {
	float side = abs(at.x);
	float worn = smoothstep(0.006, 0.0, side - mix(0.225, 0.150, smoothstep(1.26, 1.56, at.y))) * smoothstep(1.045, 1.050, at.y) * smoothstep(1.575, 1.568, at.y);
	// Open at the neck, like a V in front.
	worn *= smoothstep(-0.004, 0.004, side - (at.y - 1.42) * 0.55) + step(at.z, 0.0) * step(at.y, 1.54);
	worn = clamp(worn, 0.0, 1.0);
	vec3 yellow = vec3(0.60, 0.70, 0.03);
	float band = max(step(abs(at.y - 1.115), 0.024), step(abs(at.y - 1.215), 0.024));
	band = max(band, step(abs(side - 0.105), 0.022) * step(1.215, at.y));
	vec3 fabric = mix(yellow, vec3(0.62, 0.64, 0.66), band);
	fabric *= 1.0 - 0.75 * step(side, 0.006) * step(0.0, at.z);
	float flip = mirrored ? -1.0 : 1.0;
	vec2 back = vec2(0.5 + at.x * flip / 0.27, 0.5 - (at.y - 1.385) / 0.075);
	vec2 front = vec2(0.5 - (at.x * flip - 0.088) / 0.11, 0.5 - (at.y - 1.385) / 0.030);
	vec2 on = at.z < 0.0 ? back : front;
	float lettered = step(0.0, on.x) * step(on.x, 1.0) * step(0.0, on.y) * step(on.y, 1.0);
	fabric = mix(fabric, textureLod(badge, on, at.z < 0.0 ? 0.5 : 1.5).rgb, lettered);
	colour = mix(colour, fabric, worn);
	rough = mix(rough, mix(0.7, 0.35, band), worn);
	light = yellow * 0.045 * worn * (1.0 - band) * (1.0 - lettered) + vec3(0.10) * band * worn * (1.0 - lettered);
	return worn;
}

// The bright bands round a firefighter's kit, yellow with silver in the middle. `off` is how far away the middle of one is.
void band(float off, inout vec3 colour, inout float rough, inout vec3 light) {
	float on = smoothstep(0.0265, 0.0250, off);
	float silver = smoothstep(0.0125, 0.0110, off);
	vec3 yellow = vec3(0.62, 0.72, 0.03);
	colour = mix(colour, mix(yellow, vec3(0.62, 0.64, 0.66), silver), on);
	rough = mix(rough, mix(0.7, 0.35, silver), on);
	light += on * mix(yellow * 0.045, vec3(0.10), silver);
}

// The bands of a firefighter's tunic: round the chest and the hem, and round each sleeve, which hangs outwards at rest.
void tunic(vec3 at, inout vec3 colour, inout float rough, inout vec3 light) {
	float along = length(vec2(abs(at.x) - 0.17, at.y - 1.47));
	float arm = smoothstep(0.235, 0.245, abs(at.x) + max(at.y - 1.30, 0.0) * 0.28);
	float off = mix(min(abs(at.y - 1.235), abs(at.y - 0.985)), min(abs(along - 0.245), abs(along - 0.475)), step(0.5, arm));
	band(off, colour, rough, light);
}

void fragment() {
	vec3 glow = vec3(0.0);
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
		if (kit == 1 || kit == 3) {
			vest(rest, colour, rough, glow);
		} else if (kit == 4) {
			tunic(rest, colour, rough, glow);
		}
	} else if (part == BOTTOM) {
		// Worn pale at the thighs, dark and wet at the hems.
		colour = bottom * mix(0.75, 1.15, dirt) * mix(1.0, 1.5, smoothstep(0.0, 0.14, rest.z) * smoothstep(0.45, 0.65, rest.y));
		colour *= mix(0.55, 1.0, smoothstep(0.05, 0.22, rest.y + dirt * 0.06));
		rough = mix(0.55, 0.88, smoothstep(0.05, 0.25, rest.y));
		shine = 0.2;
		bumps = (fbm(vec2(rest.x * 20.0, rest.y * 13.0)) - 0.5) * 0.007;
		if (kit == 4) {
			band(abs(rest.y - 0.36), colour, rough, glow);
		}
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
		if (kit == 1) {
			// Chequers round the band of the cap.
			float up = (rest.y - 1.791) / 0.0135;
			if (up > 0.0 && up < 3.0) {
				float across = floor(atan(rest.x, rest.z - 0.055) / TAU * 44.0);
				colour = mod(across + floor(up), 2.0) < 1.0 ? vec3(0.62) : vec3(0.008);
			}
			bumps = 0.0;
			rough = 0.8;
		} else if (kit == 4) {
			bumps = 0.0;
			rough = 0.24;
			shine = 0.5;
			// A dark edge, and a silver strip along each side.
			colour = mix(colour, vec3(0.012), smoothstep(1.668, 1.662, rest.y));
			colour = mix(colour, vec3(0.62, 0.64, 0.66), step(abs(rest.y - 1.738), 0.010) * step(rest.z, 0.06) * step(0.04, abs(rest.x)));
		}
	} else if (part == BAG) {
		colour = bag * mix(0.8, 1.1, dirt);
		rough = 0.8;
		shine = 0.2;
		bumps = (fbm(rest.xy * 14.0 + rest.z * 9.0) - 0.5) * 0.008;
	} else if (part == PHONE) {
		colour = vec3(0.01);
		rough = 0.15;
		if (kit == 0) {
			glow = vec3(0.62, 0.78, 1.0) * 0.5 * step(0.5, shade.r);
			shade = vec3(1.0);
		} else if (kit == 2) {
			colour = vec3(0.9);
			METALLIC = 1.0;
			rough = 0.25;
		} else if (kit == 4) {
			colour = vec3(0.55, 0.56, 0.57);
			METALLIC = 0.8 * step(0.5, shade.r);
			rough = 0.4;
		} else {
			colour = vec3(0.6);
			rough = 0.3;
		}
	} else if (part == EYE) {
		colour = vec3(1.0);
		rough = 0.12;
	} else {
		colour *= mix(0.92, 1.05, dirt);
		if ((kit == 1 || kit == 3 || kit == 4) && abs(rest.x) > 0.3) { // gloves
			colour = kit == 3 ? vec3(0.10, 0.16, 0.42) : vec3(0.012);
			rough = 0.75;
		}
	}
	EMISSION = glow;
	ALBEDO = colour * shade;
	ROUGHNESS = rough;
	SPECULAR = shine;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.55;
	if (near > 0.01 && bumps != 0.0) {
		NORMAL = normalize(mix(NORMAL, dent(NORMAL, VERTEX, bumps), near));
	}
}
