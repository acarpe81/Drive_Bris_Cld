// Walls with soot, damp and rooms behind the glass, as in src/world/buildings.js of the browser game.
shader_type spatial;

#include "surface.gdshaderinc"

uniform float lit_share = 0.2;
varying vec3 tint;
varying vec2 wall; // metres above the ground floor and below the eaves
varying flat float seed; // a number that is the building's own

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
	tint = COLOR.rgb * COLOR.rgb * 4.0;
	wall = UV2;
	seed = round(COLOR.a * 255.0);
}

void fragment() {
	vec2 at = UV;
	// On a hill the walls go on down below the ground floor, without windows: a plain strip between two, repeated.
	if (wall.x < 0.0 && wall.y > 0.0) at.x = abs(mod(at.x, 1.0) - 0.5) - 0.25;
	vec4 texel = texture(surface_colour, vec2(at.x, -at.y) / surface_size);
	vec4 detail = texture(surface_detail, vec2(at.x, -at.y) / surface_size);
	vec3 base = texel.rgb;
	float glass = texel.a;
	vec2 bump = detail.xy * 2.0 - 1.0;
	float rough = detail.z;
	float shade = detail.w;
	vec3 glow = vec3(0.0);

	float up = wall.x;
	float below = wall.y;
	float blotch = fbm(vec2(at.x * 0.35 + seed, up * 0.3));
	float streak = noise(vec2(at.x * 3.1 + seed * 7.0, up * 0.12));
	float soot = 0.42 * smoothstep(1.6, 0.0, up) + 0.5 * smoothstep(1.4, 0.0, below) * (0.4 + streak);
	soot += 0.6 * smoothstep(0.42, 0.75, blotch) + 0.35 * smoothstep(0.55, 0.9, streak);
	base *= tint * mix(vec3(1.06), vec3(0.42, 0.40, 0.37), clamp(soot, 0.0, 1.0));
	base = mix(base, base * vec3(0.62, 0.75, 0.5), smoothstep(0.7, 0.05, up + blotch * 0.8 - 0.4) * (1.0 - glass) * (1.0 - 0.6 * smoothstep(0.0, -0.6, up)));
	float cornice = step(below, 0.38) * step(0.0, below) * (1.0 - glass);
	base = mix(base, vec3(0.2, 0.185, 0.155) * (0.6 + 0.7 * blotch), cornice * 0.85);
	base *= 1.0 - 0.55 * smoothstep(0.62, 0.38, below) * step(0.38, below);

	vec3 n = normalize(world_normal);
	if (glass > 0.02) {
		vec2 room = vec2(floor(at.x / 3.0), floor(at.y / 3.0 + 0.001));
		float who = hash(room + seed * 17.3 + floor(n.xz * 8.0 + 0.5));
		float lit = step(1.0 - lit_share, who);
		vec3 across = normalize(cross(vec3(0.0, 1.0, 0.0), n));
		vec3 view = normalize(world - CAMERA_POSITION_WORLD);
		vec3 ray = vec3(dot(view, across), view.y, max(0.05, -dot(view, n)));
		// Look into a room 3 m wide, 3 m high and 4 m deep behind the glass.
		vec3 from = vec3(mod(at.x, 3.0), mod(at.y, 3.0), 0.0);
		vec3 hit = (step(vec3(0.0), ray) * vec3(3.0, 3.0, 4.0) - from) / (ray + vec3(1e-4));
		hit = mix(hit, vec3(1e3), step(hit, vec3(0.0)));
		float reach = min(hit.x, min(hit.y, hit.z));
		vec3 there = from + ray * reach;
		vec3 warm = mix(vec3(1.0, 0.56, 0.24), vec3(0.85, 0.92, 1.0), step(0.72, hash(room + seed)));
		vec3 inside = vec3(0.55, 0.5, 0.42) * (reach == hit.y ? (ray.y > 0.0 ? 0.9 : 0.25) : 0.55);
		float stand = 0.5 + 1.1 * hash(vec2(floor((there.x + there.z) * 1.4), who * 91.0));
		inside *= mix(1.0, 0.28, smoothstep(0.06, -0.06, there.y - stand) * step(0.05, there.y));
		vec2 frame = abs(vec2(there.x + there.z * 0.7 - 1.2 - who, there.y - 1.75)) - vec2(0.45, 0.28);
		inside *= mix(1.0, 0.45, smoothstep(0.03, -0.03, max(frame.x, frame.y)));
		inside *= exp(-0.48 * length(there - vec3(1.5, 2.6, 2.0)));
		float curtain = step(0.28 + 0.4 * hash(room + 3.0), abs(from.x - 1.5)) * step(0.4, hash(room + 8.0 + seed));
		vec3 cloth = vec3(0.34, 0.26, 0.19) * (0.86 + 0.14 * sin(at.x * 46.0 + 2.0 * sin(at.x * 11.0)));
		inside = mix(inside, cloth * 0.7, curtain);
		float blind = step(0.75, hash(room + 5.0 + seed)) * step(1.4, from.y);
		inside = mix(inside, vec3(0.42, 0.37, 0.28), blind);
		glow = inside * warm * lit * glass * 1.1;
		base = mix(base, mix(cloth * 0.12, vec3(0.1), blind), max(curtain, blind) * (1.0 - lit) * glass * 0.7);
		rough = mix(rough, 0.05 + 0.06 * blotch, glass);
		shade = mix(shade, 1.0, glass);
		// Old panes are never quite flat.
		bump += glass * (vec2(hash(room), hash(room + 2.0)) - 0.5) * 0.035;
	}

	ALBEDO = base;
	EMISSION = glow;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	SPECULAR = mix(0.4, 0.75, glass);
	AO = shade;
	NORMAL = normalize((VIEW_MATRIX * vec4(bend(n, bump), 0.0)).xyz);
}
