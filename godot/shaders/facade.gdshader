// Walls of photographed brick and stone, with soot and damp, windows and doors set back into them, and rooms
// behind the glass. The painted surface says what is where, as in src/world/buildings.js of the browser game.
shader_type spatial;

#include "surface.gdshaderinc"

// Where the bare wall shows, how far things are set back as a share of 0.2 m, and what the owner paints.
uniform sampler2D surface_mask : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D photo_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D photo_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float photo_metres = 2.0;
uniform float photo_gain = 1.0;
uniform float photo_strength = 1.0; // of its colour; 0 is grey
uniform float photo_share = 0.0; // 0 keeps the painted wall
uniform float lit_share = 0.2;
// Windows on fire (scripts/blaze.gd): where each is and how fiercely it burns, and how black it has made the wall.
uniform int fire_count = 0;
uniform vec4 fires[8];
uniform float burnt[8];
const float DEEP = 0.2;
const float RELIEF = 38.0; // metres from the camera within which windows are really set back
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

// Front doors and shopfronts, as they are painted in Bristol.
vec3 owners_colour(float who) {
	int n = int(who * 11.99);
	const vec3 COLOURS[12] = { vec3(0.012), vec3(0.012, 0.022, 0.05), vec3(0.014, 0.04, 0.024), vec3(0.075, 0.01, 0.012), vec3(0.09, 0.095, 0.1), vec3(0.4, 0.38, 0.32),
		vec3(0.02, 0.075, 0.085), vec3(0.03, 0.03, 0.034), vec3(0.19, 0.03, 0.02), vec3(0.24, 0.29, 0.25), vec3(0.05, 0.06, 0.11), vec3(0.33, 0.2, 0.05) };
	return COLOURS[n];
}

void fragment() {
	vec2 at = UV;
	// On a hill the walls go on down below the ground floor, without windows.
	bool footing = wall.x < 0.0 && wall.y > 0.0;
	if (footing) at.x = abs(mod(at.x, 1.0) - 0.5) - 0.25; // a plain strip between two windows, repeated
	vec3 n = normalize(world_normal);
	vec3 across = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(1e-5, 0.0, 0.0));
	vec3 view = normalize(world - CAMERA_POSITION_WORLD);
	vec2 dx = dFdx(at) * vec2(1.0, -1.0) / surface_size;
	vec2 dy = dFdy(at) * vec2(1.0, -1.0) / surface_size;
	// Follow the line of sight into the wall until it meets the glass, the door or the side of the opening.
	float sunk = 0.0;
	float reveal = 0.0;
	float far = distance(world, CAMERA_POSITION_WORLD);
	if (photo_share > 0.0 && far < RELIEF && abs(n.y) < 0.5 && !footing) {
		float fade = 1.0 - smoothstep(RELIEF * 0.7, RELIEF, far);
		vec2 slide = vec2(dot(view, across), view.y) / max(0.15, -dot(view, n)) * DEEP;
		float lod = clamp(log2(max(length(dx), length(dy)) * float(textureSize(surface_mask, 0).x)) - 1.0, 0.0, 2.0);
		int steps = int(clamp(length(slide) / 0.02, 6.0, 28.0));
		float above = 0.0;
		float under = 1.0;
		for (int i = 0; i <= steps; i++) {
			float d = float(i) / float(steps);
			if (d >= textureLod(surface_mask, vec2(at.x + slide.x * d, -at.y - slide.y * d) / surface_size, lod).g - 0.01) {
				under = d;
				break;
			}
			above = d;
		}
		for (int i = 0; i < 6; i++) {
			float d = 0.5 * (above + under);
			if (d >= textureLod(surface_mask, vec2(at.x + slide.x * d, -at.y - slide.y * d) / surface_size, lod).g - 0.01) under = d;
			else above = d;
		}
		sunk = under;
		// Just past the side of an opening the wall is much shallower than the line of sight has come.
		vec2 past = at + slide * (under + 0.06);
		reveal = fade * smoothstep(0.1, 0.2, under - textureLod(surface_mask, vec2(past.x, -past.y) / surface_size, lod).g);
		at += slide * sunk * fade;
	}
	vec2 spot = vec2(at.x, -at.y) / surface_size;
	vec4 texel = textureGrad(surface_colour, spot, dx, dy);
	vec4 detail = textureGrad(surface_detail, spot, dx, dy);
	vec3 mask = textureGrad(surface_mask, spot, dx, dy).rgb;
	mask = mix(mask, vec3(1.0, 0.0, 0.0), footing ? 1.0 : reveal);
	vec3 base = texel.rgb;
	float glass = footing ? 0.0 : texel.a * (1.0 - reveal);
	vec2 bump = detail.xy * 2.0 - 1.0;
	float rough = detail.z;
	float shade = detail.w;
	if (photo_share > 0.0) {
		// True metres, so that bricks are the same size on every wall.
		vec2 place = vec2(dot(world, across) + seed * 0.37, -wall.x) / photo_metres;
		vec3 photo = texture(photo_colour, place).rgb * photo_gain;
		photo = mix(vec3(dot(photo, vec3(0.3, 0.6, 0.1))), photo, photo_strength);
		vec3 relief = texture(photo_detail, place).rgb;
		float bare = mask.r * photo_share;
		base = mix(base, photo, bare);
		bump *= 1.0 - reveal;
		bump = mix(bump, (relief.xy * 2.0 - 1.0) * 1.2 + bump * smoothstep(1.0, 0.6, mask.r), bare);
		rough = mix(rough, relief.z, bare);
		shade = mix(shade, mix(1.0, shade, smoothstep(1.0, 0.7, mask.r)), bare);
		// Each house and shop has its own paint.
		vec2 unit = vec2(floor(at.x / surface_size.x), seed);
		base = mix(base, owners_colour(hash(unit * 1.37 + 2.0)) * clamp(dot(base, vec3(0.3, 0.6, 0.1)) / 0.03, 0.4, 1.7), mask.b * (1.0 - glass));
		// Less light reaches into the openings, least at the top.
		shade *= 1.0 - 0.45 * reveal;
		base *= 1.0 - 0.35 * reveal;
	}
	vec3 glow = vec3(0.0);

	float up = wall.x;
	float below = wall.y;
	float blotch = fbm(vec2(at.x * 0.35 + seed, up * 0.3));
	float streak = noise(vec2(at.x * 3.1 + seed * 7.0, up * 0.12));
	float soot = 0.42 * smoothstep(1.6, 0.0, up) + 0.5 * smoothstep(1.4, 0.0, below) * (0.4 + streak);
	soot += 0.6 * smoothstep(0.42, 0.75, blotch) + 0.35 * smoothstep(0.55, 0.9, streak);
	base *= mix(vec3(1.0), tint, max(1.0 - mask.b, 1.0 - photo_share)) * mix(vec3(1.06), vec3(0.42, 0.40, 0.37), clamp(soot, 0.0, 1.0));
	base = mix(base, base * vec3(0.62, 0.75, 0.5), smoothstep(0.7, 0.05, up + blotch * 0.8 - 0.4) * (1.0 - glass) * (1.0 - 0.6 * smoothstep(0.0, -0.6, up)));
	float cornice = step(below, 0.38) * step(0.0, below) * (1.0 - glass) * (1.0 - photo_share); // photographed walls have real ones
	base = mix(base, vec3(0.2, 0.185, 0.155) * (0.6 + 0.7 * blotch), cornice * 0.85);
	base *= 1.0 - 0.55 * smoothstep(0.62, 0.38, below) * step(0.38, below) * (1.0 - 0.6 * photo_share);
	if (footing) base *= 0.55; // as dark as the plinth above it

	if (glass > 0.02) {
		vec2 room = vec2(floor(at.x / 3.0), floor(at.y / 3.0 + 0.001));
		float who = hash(room + seed * 17.3 + floor(n.xz * 8.0 + 0.5));
		float lit = step(1.0 - lit_share, who);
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

	for (int i = 0; i < fire_count; i++) {
		vec3 off = world - fires[i].xyz;
		if (dot(off, off) > 36.0) continue;
		float side = abs(dot(off, across));
		// The room behind the window is alight, and what is left of it glows.
		float here = smoothstep(1.6, 1.3, side) * smoothstep(1.7, 1.4, abs(off.y)) * glass;
		float waver = fbm(vec2(side * 1.3 + float(i), off.y * 0.9 - TIME * 1.6));
		base *= 1.0 - 0.9 * here * burnt[i];
		glow = mix(glow, vec3(1.0, 0.30, 0.045) * (0.12 + 3.0 * waver * waver) * fires[i].w, here * burnt[i]);
		// Soot, in a plume over it.
		float up_ = off.y + 0.7;
		float wide = 0.75 + 0.22 * max(up_, 0.0) + 0.5 * (blotch - 0.5);
		float black = smoothstep(wide, wide * 0.35, side) * smoothstep(-0.7, 0.4, up_) * smoothstep(5.0, 1.2, up_ + streak * 1.5);
		base *= 1.0 - 0.93 * black * burnt[i] * (1.0 - glass);
	}

	ALBEDO = base;
	EMISSION = glow;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	SPECULAR = mix(0.4, 0.75, glass);
	AO = shade;
	NORMAL = normalize((VIEW_MATRIX * vec4(bend(n, bump), 0.0)).xyz);
}
