// Everything lying flat: paving, tarmac, painted lines, grass and water. Rain has just stopped.
shader_type spatial;
render_mode cull_disabled;

#include "surface.gdshaderinc"

const int PAVING = 0, GRASS = 1, GRAVEL = 2, BED = 3, ROAD = 4, PAINT = 5, WATER = 6, QUAY = 7, SETTS = 8, KERB = 9, GUTTER = 10, EDGING = 11;
uniform int kind = 0;
uniform vec3 paint : source_color = vec3(0.7);
uniform float puddles = 0.6; // higher means fewer
uniform float damp = 0.5;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void tarmac(vec2 v, inout vec3 base, inout vec2 bump) {
	float broad = fbm(v * 0.22 + 7.0);
	base *= 0.7 + 0.75 * broad;
	// Square-cut repairs where the road has been dug up.
	vec2 plot = floor(v / vec2(7.0, 9.0));
	vec2 in_plot = v - plot * vec2(7.0, 9.0);
	vec2 corner = vec2(hash(plot), hash(plot + 4.0)) * 3.5 + 0.4;
	vec2 cut = vec2(0.6, 0.9) + vec2(hash(plot + 7.0), hash(plot + 9.0)) * vec2(1.5, 3.0);
	vec2 e = min(in_plot - corner, corner + cut - in_plot);
	float dug = step(0.62, hash(plot + 2.0));
	base *= mix(1.0, 0.55 + 0.5 * hash(plot + 12.0), smoothstep(0.0, 0.03, min(e.x, e.y)) * dug);
	float seam = smoothstep(0.05, 0.0, abs(min(e.x, e.y))) * dug;
	float a = fbm(v * 0.9 + fbm(v * 2.3) * 1.2);
	float crack = smoothstep(0.010, 0.0, abs(a - 0.47)) * smoothstep(0.45, 0.6, broad);
	float dark = max(seam * 0.7, crack);
	base *= 1.0 - 0.75 * dark;
	bump *= 1.0 - 0.5 * dark;
	base *= 1.0 - 0.45 * smoothstep(0.66, 0.78, fbm(v * 0.8 + 31.0)); // oil
}

void fragment() {
	vec2 at = world.xz;
	vec3 base = texture(surface_colour, vec2(at.x, -at.y) / surface_size).rgb;
	vec4 detail = texture(surface_detail, vec2(at.x, -at.y) / surface_size);
	vec2 bump = detail.xy * 2.0 - 1.0;
	float rough = detail.z;
	float shade = detail.w;
	bool wet = true;
	float film = 0.0;

	if (kind == PAVING) {
		base *= 0.55 + 0.75 * fbm(at * 0.3);
		base = mix(base, vec3(0.05, 0.055, 0.03), 0.6 * smoothstep(0.6, 0.75, fbm(at * 1.1 + 3.0)));
	} else if (kind == GRASS) {
		base *= 0.8 + 1.1 * fbm(at * 0.09);
		base = mix(base, base * vec3(1.5, 1.2, 0.7), smoothstep(0.45, 0.7, fbm(at * 0.5 + 20.0)));
		rough = 0.85;
		wet = false;
	} else if (kind == BED) {
		base = mix(vec3(0.03, 0.021, 0.014), base, 0.35) * (0.5 + fbm(at * 2.0));
		wet = false;
	} else if (kind == GRAVEL) {
		base *= 0.7 + 0.6 * fbm(at * 0.4);
	} else if (kind == ROAD || kind == GUTTER || kind == PAINT) {
		tarmac(at, base, bump);
		if (kind == GUTTER) base *= 0.5;
		if (kind == PAINT) {
			float worn = smoothstep(0.37, 0.53, fbm(at * 3.5) * 0.65 + fbm(at * 19.0) * 0.35);
			base = mix(base, paint * (0.55 + 0.4 * shade), worn);
		}
	} else if (kind == QUAY) {
		base *= 1.35;
	} else if (kind == KERB) {
		base = vec3(0.21, 0.205, 0.195) * (0.45 + 0.9 * fbm(at * 5.0));
		bump *= 0.3;
	} else if (kind == EDGING) {
		base *= 0.7;
		wet = false;
	}

	if (kind == WATER) {
		base = vec3(0.012, 0.02, 0.018);
		vec2 wave = vec2(fbm(at * 0.9 + TIME * 0.35), fbm(at * 0.9 + 40.0 - TIME * 0.3)) - 0.48;
		wave += (vec2(noise(at * 4.0 + TIME), noise(at * 4.0 + 9.0 - TIME)) - 0.5) * 0.25;
		bump = wave * 0.22;
		rough = 0.07;
		shade = 1.0;
	} else if (wet) {
		float low = fbm(at * 0.16) * 0.7 + fbm(at * 0.7 + 50.0) * 0.3;
		float puddle = smoothstep(puddles, puddles + 0.055, low);
		float wetness = max(puddle, damp * (0.55 + 0.75 * fbm(at * 1.7 + 9.0)));
		base *= mix(1.0, 0.55, wetness);
		// Water fills the hollows between the stones, so the damp parts shine too.
		rough = mix(mix(rough, 0.13, clamp(wetness * 1.6, 0.0, 1.0)), 0.03, puddle);
		film = wetness;
		vec2 shiver = vec2(noise(at * 9.0 + TIME * 0.8), noise(at * 9.0 + 30.0 - TIME * 0.7)) - 0.5;
		bump = mix(bump * (1.0 - 0.8 * wetness), shiver * 0.012, puddle);
		shade = mix(shade, 1.0, puddle);
	}

	ALBEDO = base;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	SPECULAR = mix(0.5, 1.0, film); // more shine than real water, as in the browser game
	AO = shade;
	NORMAL = normalize((VIEW_MATRIX * vec4(bend(vec3(0.0, 1.0, 0.0), bump), 0.0)).xyz);
}
