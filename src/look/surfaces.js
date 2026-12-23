// What each surface looks like, as GLSL for bake.js. Lengths are in metres, colours are linear.

export const ASPHALT = {
  metres: [3, 3],
  pixels: [1024, 1024],
  code: /* glsl */ `
    void surface(vec2 p, out Surface s) {
      vec2 stones = cells(p * 70.0, vec2(210.0));
      vec2 grit = cells(p * 170.0, vec2(510.0));
      float bump = 1.0 - smoothstep(0.1, 0.62, stones.x);
      float broad = fbm(p * 2.0, vec2(6.0));
      vec3 bitumen = vec3(0.026, 0.027, 0.029) * (0.75 + 0.6 * broad);
      vec3 stone = mix(vec3(0.075), vec3(0.17, 0.165, 0.155), stones.y * stones.y);
      s.colour = mix(bitumen, stone, bump * 0.62) * (0.85 + 0.3 * grit.y);
      s.height = bump * 0.0036 + (1.0 - grit.x) * 0.0008;
      s.rough = 0.86 - 0.12 * bump;
      s.shade = 0.55 + 0.45 * bump;
      s.glass = 0.0;
    }`,
};

export const PAVING = {
  metres: [3.6, 3.6],
  pixels: [1024, 1024],
  code: /* glsl */ `
    void surface(vec2 p, out Surface s) {
      vec2 slab = vec2(0.9, 0.6);
      float row = floor(p.y / slab.y);
      vec2 q = vec2(p.x + mod(row, 2.0) * 0.45, p.y);
      vec2 id = mod(floor(q / slab), vec2(4.0, 6.0));
      vec2 f = fract(q / slab) * slab;
      float wobble = (noise(p * 9.0, vec2(32.4)) - 0.5) * 0.004;
      vec2 e = min(f, slab - f);
      float joint = smoothstep(0.004, 0.011, min(e.x, e.y) + wobble);
      float tone = hash(id + 4.0);
      float grain = fbm(p * 20.0, vec2(72.0));
      float speck = noise(p * 220.0, vec2(792.0));
      vec3 c = mix(vec3(0.155, 0.150, 0.140), vec3(0.23, 0.215, 0.19), tone) * (0.62 + 0.6 * grain) * (0.88 + 0.24 * speck);
      // Old chewing gum.
      vec2 gum = cells(p * 2.5, vec2(9.0));
      c = mix(c, c * 0.45, step(gum.x, 0.06 + 0.05 * gum.y) * step(0.45, gum.y));
      s.colour = mix(vec3(0.045, 0.043, 0.038), c, joint);
      s.height = joint * 0.006 + (tone - 0.5) * 0.003 + grain * 0.003 + speck * 0.0005;
      s.rough = mix(0.95, 0.72 + 0.2 * grain, joint);
      s.shade = mix(0.45, 1.0, joint);
      s.glass = 0.0;
    }`,
};

export const SETTS = {
  metres: [2.4, 2.4],
  pixels: [1024, 1024],
  code: /* glsl */ `
    void surface(vec2 p, out Surface s) {
      vec2 sett = vec2(0.2, 0.12);
      float row = mod(floor(p.y / sett.y), 20.0);
      vec2 q = p + vec2(hash(vec2(row, 3.0)) * 0.2, 0.0);
      vec2 id = vec2(mod(floor(q.x / sett.x), 12.0), row);
      vec2 f = (fract(q / sett) - 0.5) * sett;
      vec2 d = abs(f) - sett * 0.5 + 0.03;
      float edge = length(max(d, 0.0)) - 0.03 + (noise(p * 40.0, vec2(96.0)) - 0.5) * 0.008;
      float stone = smoothstep(0.0, -0.016, edge);
      float tone = hash(id + 9.0), grain = fbm(p * 30.0, vec2(72.0));
      s.colour = mix(vec3(0.035, 0.033, 0.028), mix(vec3(0.10, 0.10, 0.105), vec3(0.19, 0.17, 0.155), tone) * (0.55 + 0.8 * grain), stone);
      s.height = stone * 0.014 + grain * 0.004 + tone * 0.004;
      s.rough = mix(0.95, 0.62, stone);
      s.shade = mix(0.35, 1.0, stone);
      s.glass = 0.0;
    }`,
};

export const SLATE = {
  metres: [3, 3],
  pixels: [512, 512],
  code: /* glsl */ `
    void surface(vec2 p, out Surface s) {
      vec2 tile = vec2(0.3, 0.2);
      float row = mod(floor(p.y / tile.y), 15.0);
      float x = p.x + mod(row, 2.0) * 0.15;
      vec2 id = vec2(mod(floor(x / tile.x), 10.0), row);
      vec2 f = vec2(fract(x / tile.x), fract(p.y / tile.y));
      float tone = hash(id + 2.0), grain = fbm(p * 12.0, vec2(36.0));
      float gap = smoothstep(0.0, 0.035, min(f.x, 1.0 - f.x)) * smoothstep(0.0, 0.07, f.y);
      s.colour = mix(vec3(0.045, 0.05, 0.06), vec3(0.10, 0.10, 0.115), tone) * (0.6 + 0.7 * grain) * mix(0.35, 1.0, gap);
      s.colour = mix(s.colour, vec3(0.08, 0.09, 0.045), smoothstep(0.55, 0.75, grain) * 0.5); // moss
      s.height = (1.0 - f.y) * 0.012 * gap + tone * 0.004;
      s.rough = 0.62; s.shade = mix(0.5, 1.0, gap); s.glass = 0.0;
    }`,
};

// Facades. One texture holds two bays by two storeys of upper floor, another two bays of ground
// floor. A bay is 3 m wide and a storey 3 m high; buildings.js stretches them a little to fit.
export const BAY = 3;
export const STOREY = 3;

const FACADE = /* glsl */ `
  float box(vec2 p, vec2 centre, vec2 half_) {
    vec2 d = abs(p - centre) - half_;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
  }
  float inside(float d) { return smoothstep(0.004, -0.004, d); }

  void brick(vec2 p, out Surface s, vec3 a, vec3 b, vec3 mortar) {
    vec2 size = vec2(0.25, 0.075);
    float row = mod(floor(p.y / size.y), 80.0);
    float x = p.x + mod(row, 2.0) * 0.125;
    vec2 id = vec2(mod(floor(x / size.x), 24.0), row);
    vec2 f = vec2(fract(x / size.x), fract(p.y / size.y)) * size;
    vec2 e = min(f, size - f);
    float rough = (noise(p * 60.0, vec2(360.0)) - 0.5) * 0.005;
    float face = smoothstep(0.003, 0.0085, min(e.x, e.y) + rough);
    float tone = hash(id), burnt = step(0.9, hash(id + 5.5));
    float grain = noise(p * 130.0, vec2(780.0));
    vec3 c = mix(a, b, tone) * (0.72 + 0.5 * grain) * mix(1.0, 0.42, burnt);
    s.colour = mix(mortar * (0.7 + 0.5 * grain), c, face);
    s.height = face * 0.007 + grain * 0.0012 + tone * 0.002;
    s.rough = 0.92;
    s.shade = mix(0.6, 1.0, face);
    s.glass = 0.0; s.wall = 1.0;
  }
  void ashlar(vec2 p, out Surface s, vec3 a) {
    vec2 size = vec2(0.75, 0.375);
    float row = mod(floor(p.y / size.y), 16.0);
    float x = p.x + mod(row, 2.0) * 0.375;
    vec2 id = vec2(mod(floor(x / size.x), 8.0), row);
    vec2 f = vec2(fract(x / size.x), fract(p.y / size.y)) * size;
    vec2 e = min(f, size - f);
    float face = smoothstep(0.002, 0.007, min(e.x, e.y));
    float grain = fbm(p * 14.0, vec2(84.0)), pits = noise(p * 90.0, vec2(540.0));
    s.colour = a * (0.8 + 0.3 * hash(id)) * (0.6 + 0.65 * grain) * (0.9 + 0.2 * pits) * mix(0.45, 1.0, face);
    s.height = face * 0.005 + grain * 0.004;
    s.rough = 0.88; s.shade = mix(0.6, 1.0, face); s.glass = 0.0; s.wall = 1.0;
  }
  void render_(vec2 p, out Surface s, vec3 a) {
    float broad = fbm(p * 1.0, vec2(6.0)), grain = noise(p * 110.0, vec2(660.0));
    float crack = smoothstep(0.012, 0.0, abs(fbm(p * 1.5 + 3.0, vec2(9.0)) - 0.5)) * smoothstep(0.5, 0.62, broad);
    s.colour = a * (0.68 + 0.55 * broad) * (0.93 + 0.14 * grain) * (1.0 - 0.45 * crack);
    s.height = grain * 0.0016 + broad * 0.004 - crack * 0.002;
    s.rough = 0.9; s.shade = 1.0; s.glass = 0.0; s.wall = 1.0;
  }
  void concrete(vec2 p, out Surface s, vec3 a) {
    vec2 f = mod(p, vec2(3.0, 1.5));
    vec2 e = min(f, vec2(3.0, 1.5) - f);
    float face = smoothstep(0.004, 0.014, min(e.x, e.y));
    float broad = fbm(p * vec2(2.0, 0.6667), vec2(12.0, 4.0)), pits = cells(p * 14.0, vec2(84.0)).x;
    s.colour = a * (0.55 + 0.75 * broad) * mix(0.4, 1.0, face) * mix(0.75, 1.0, smoothstep(0.03, 0.09, pits));
    s.height = face * 0.012 + broad * 0.002 + smoothstep(0.03, 0.09, pits) * 0.002;
    s.rough = 0.88; s.shade = mix(0.5, 1.0, face); s.glass = 0.0; s.wall = 1.0;
  }
  void cover(inout Surface s, float amount, vec3 colour, float height, float rough) {
    s.colour = mix(s.colour, colour, amount);
    s.height = mix(s.height, height, amount);
    s.rough = mix(s.rough, rough, amount);
    s.shade = mix(s.shade, 1.0, amount);
    s.wall *= 1.0 - amount;
    s.deep *= 1.0 - amount;
    s.own *= 1.0 - amount;
  }
  // Sets a part of the wall back by some metres.
  void sink(inout Surface s, float amount, float metres) { s.deep = mix(s.deep, metres, amount); }
  // The same, for paint of the owner's own choice.
  void painted(inout Surface s, float amount, vec3 colour, float height, float rough) {
    cover(s, amount, colour, height, rough);
    s.own = mix(s.own, 1.0, amount);
  }
  // A window set back into the wall. d is the distance to the opening, bars marks the frame.
  void window_(inout Surface s, float d, float bars, vec3 frame) {
    float hole = inside(d);
    s.shade *= mix(1.0, 0.65, smoothstep(0.09, 0.0, abs(d)));
    cover(s, hole, vec3(0.012, 0.014, 0.017), -0.03, 0.06);
    s.glass = hole;
    float f = hole * bars;
    cover(s, f, frame, -0.015, 0.5);
    s.glass *= 1.0 - bars;
    sink(s, hole, 0.13 - 0.025 * bars);
    s.shade *= mix(1.0, 0.5, hole * smoothstep(-0.1, 0.0, d));
  }
  float grid(vec2 p, vec2 pitch, float w) {
    vec2 f = abs(fract(p / pitch + 0.5) - 0.5) * pitch;
    return 1.0 - smoothstep(w, w + 0.006, min(f.x, f.y));
  }
`;

/** Height in metres of the painted church wall, which is stretched to fit each real one. */
export const GOTHIC_WALL = 12;

const wrapFacade = (wall, upper, ground, groundBays = 2) => {
  const make = (body, rows, bays = 2) => ({
    metres: [BAY * bays, STOREY * rows],
    pixels: [512 * bays, 512 * rows],
    code: /* glsl */ `
      ${FACADE}
      void surface(vec2 p, out Surface s) {
        p = mod(p, vec2(${(BAY * bays).toFixed(1)}, ${(STOREY * rows).toFixed(1)}));
        ${wall}
        vec2 bay = floor(p / vec2(3.0));
        vec2 q = vec2(mod(p.x, 3.0) - 1.5, mod(p.y, 3.0)); // from the middle of the bay, at floor level
        float dirt = fbm(p * 4.0, vec2(12.0 * ${bays.toFixed(1)}, 12.0 * ${rows.toFixed(1)}));
        ${body}
        s.colour *= 0.8 + 0.35 * dirt;
      }`,
  });
  return { upper: make(upper, 2), ground: make(ground, 1, groundBays) };
};

const sash = (w, h, sill, frame, trim) => /* glsl */ `
  {
    vec2 c = vec2(0.0, ${sill} + ${h} * 0.5), half_ = vec2(${w} * 0.5, ${h} * 0.5);
    cover(s, inside(box(q, c + vec2(0.0, half_.y + 0.14), vec2(half_.x + 0.12, 0.14))), ${trim}, 0.018, 0.85);
    cover(s, inside(box(q, c - vec2(0.0, half_.y + 0.05), vec2(half_.x + 0.1, 0.05))), ${trim} * 0.8, 0.05, 0.85);
    float d = box(q, c, half_);
    // Rain streaks below the sill.
    s.colour *= 1.0 - 0.4 * smoothstep(half_.x + 0.1, half_.x, abs(q.x)) * smoothstep(${sill} - 0.9, ${sill}, q.y) * step(q.y, ${sill} - 0.1) * noise(vec2(p.x * 18.0, 0.0), vec2(108.0));
    float bars = max(1.0 - smoothstep(0.05, 0.056, -d), 1.0 - smoothstep(0.03, 0.036, abs(q.y - c.y)));
    bars = max(bars, 1.0 - smoothstep(0.012, 0.018, abs(q.x)));
    bars = max(bars, 1.0 - smoothstep(0.012, 0.018, abs(abs(q.y - c.y) - half_.y * 0.5)));
    window_(s, d, bars, ${frame});
  }`;

const HOUSE_GROUND = (door, frame, trim) => /* glsl */ `
  if (bay.x < 0.5) {
    float surround = box(q, vec2(0.0, 1.35), vec2(0.72, 1.4));
    cover(s, inside(surround), ${trim}, 0.03, 0.85);
    float leaf = inside(box(q, vec2(0.0, 1.1), vec2(0.5, 1.12)));
    painted(s, leaf, ${door} * (0.7 + 0.5 * dirt), -0.02, 0.35);
    sink(s, leaf, 0.17);
    float panel = min(box(vec2(abs(q.x) - 0.23, q.y), vec2(0.0, 0.6), vec2(0.15, 0.3)), box(vec2(abs(q.x) - 0.23, q.y), vec2(0.0, 1.5), vec2(0.15, 0.45)));
    s.height += 0.012 * smoothstep(0.02, 0.0, abs(panel));
    // A brass letterbox and handle.
    cover(s, inside(box(q, vec2(0.0, 1.02), vec2(0.13, 0.03))) + inside(length(q - vec2(0.38, 1.05)) - 0.035), vec3(0.32, 0.22, 0.08), 0.0, 0.3);
    sink(s, leaf, 0.17);
    window_(s, box(q, vec2(0.0, 2.45), vec2(0.5, 0.2)), 1.0 - smoothstep(0.03, 0.036, -box(q, vec2(0.0, 2.45), vec2(0.5, 0.2))), ${frame});
  } else ${sash('1.15', '1.65', '0.85', frame, trim)}
  cover(s, inside(box(q, vec2(0.0, 0.15), vec2(2.0, 0.17))), ${trim} * 0.45, 0.02, 0.9);`;

// Shops, four bays long: a window, a door beside a window, a wide window, and one with its shutter down.
const SHOP_GROUND = (paint) => /* glsl */ `
  painted(s, inside(box(q, vec2(0.0, 1.35), vec2(1.42, 1.35))), ${paint} * (0.6 + 0.5 * dirt), 0.02, 0.55);
  painted(s, inside(box(q, vec2(0.0, 2.68), vec2(2.0, 0.24))), ${paint} * (0.8 + 0.4 * dirt), 0.06, 0.45);
  cover(s, inside(box(q, vec2(0.0, 2.94), vec2(2.0, 0.045))), vec3(0.2), 0.12, 0.7);
  if (bay.x < 0.5) {
    float d = box(q, vec2(0.0, 1.42), vec2(1.28, 0.9));
    window_(s, d, max(1.0 - smoothstep(0.045, 0.05, -d), 1.0 - smoothstep(0.02, 0.026, abs(abs(q.x) - 0.42))), ${paint} * 0.8);
    s.own = max(s.own, inside(d) * (1.0 - s.glass));
    // Panels below the glass.
    s.height += 0.012 * smoothstep(0.02, 0.0, abs(box(vec2(abs(q.x) - 0.64, q.y), vec2(0.0, 0.27), vec2(0.52, 0.15))));
  } else if (bay.x < 1.5) {
    float d = box(q, vec2(0.42, 1.42), vec2(0.86, 0.9));
    window_(s, d, max(1.0 - smoothstep(0.045, 0.05, -d), 1.0 - smoothstep(0.02, 0.026, abs(q.y - 1.95))), ${paint} * 0.8);
    float door = box(q, vec2(-0.92, 1.14), vec2(0.42, 1.18));
    float pane = box(q, vec2(-0.92, 1.35), vec2(0.3, 0.85));
    window_(s, door, 1.0 - inside(pane), ${paint} * 0.8);
    s.own = max(s.own, max(inside(d), inside(door)) * (1.0 - s.glass));
    cover(s, inside(box(q, vec2(-0.6, 1.1), vec2(0.012, 0.16))), vec3(0.4), 0.02, 0.3);
    sink(s, inside(door), 0.19);
  } else if (bay.x < 2.5) {
    float d = box(q, vec2(0.0, 1.32), vec2(1.32, 1.0));
    window_(s, d, max(1.0 - smoothstep(0.03, 0.035, -d), 1.0 - smoothstep(0.012, 0.018, abs(q.x))), ${paint} * 0.8);
    s.own = max(s.own, inside(d) * (1.0 - s.glass));
  } else {
    float d = box(q, vec2(0.0, 1.2), vec2(1.24, 1.2));
    float slat = abs(fract(q.y / 0.09) - 0.5) * 2.0;
    vec3 steel = vec3(0.2, 0.205, 0.21) * (0.45 + 0.75 * fbm(p * 3.0, vec2(36.0, 9.0)));
    steel = mix(steel, vec3(0.13, 0.055, 0.025), smoothstep(0.58, 0.75, dirt) * 0.5);
    cover(s, inside(d), steel, -0.03, 0.5);
    sink(s, inside(d), 0.08);
    s.height += inside(d) * slat * 0.012;
    s.shade *= mix(1.0, 0.65 + 0.35 * slat, inside(d));
  }`;

export const FACADES = [
  // Dark red Bristol brick with sash windows.
  wrapFacade(
    'brick(p, s, vec3(0.20, 0.062, 0.036), vec3(0.30, 0.11, 0.065), vec3(0.17, 0.155, 0.135));',
    sash('1.15', '1.75', '0.75', 'vec3(0.42)', 'vec3(0.33, 0.29, 0.22)'),
    HOUSE_GROUND('vec3(0.02, 0.05, 0.035)', 'vec3(0.42)', 'vec3(0.33, 0.29, 0.22)'),
  ),
  // Sooty Bath stone.
  wrapFacade(
    'ashlar(p, s, vec3(0.42, 0.34, 0.225));',
    sash('1.2', '1.85', '0.7', 'vec3(0.40)', 'vec3(0.38, 0.31, 0.21)'),
    SHOP_GROUND('vec3(0.018, 0.03, 0.045)'),
    4,
  ),
  // Painted render, tinted differently for each building.
  wrapFacade(
    'render_(p, s, vec3(0.50, 0.49, 0.46));',
    sash('1.05', '1.6', '0.8', 'vec3(0.45)', 'vec3(0.42, 0.41, 0.39)'),
    HOUSE_GROUND('vec3(0.09, 0.014, 0.012)', 'vec3(0.42)', 'vec3(0.38)'),
  ),
  // Harbour warehouse: brown brick, arched iron windows.
  wrapFacade(
    'brick(p, s, vec3(0.13, 0.062, 0.042), vec3(0.22, 0.115, 0.075), vec3(0.12, 0.11, 0.10));',
    /* glsl */ `
      vec2 c = vec2(0.0, 1.35);
      float arch = max(length(q - vec2(0.0, 1.0)) - 1.22, abs(q.x) - 0.75);
      float d = max(max(arch, 0.65 - q.y), q.y - 2.4);
      cover(s, inside(d - 0.16) * step(1.6, q.y), vec3(0.24, 0.17, 0.09) * (0.7 + 0.5 * dirt), 0.02, 0.9);
      cover(s, inside(box(q, vec2(0.0, 0.6), vec2(0.9, 0.06))), vec3(0.2, 0.19, 0.17), 0.05, 0.9);
      window_(s, d, max(1.0 - smoothstep(0.04, 0.046, -d), grid(q, vec2(0.375, 0.42), 0.014)), vec3(0.03, 0.04, 0.045));`,
    /* glsl */ `
      cover(s, inside(box(q, vec2(0.0, 0.2), vec2(2.0, 0.22))), vec3(0.15, 0.145, 0.135) * (0.7 + 0.5 * dirt), 0.03, 0.9);
      float d = max(max(length(q - vec2(0.0, 1.0)) - 1.55, abs(q.x) - 1.05), 0.42 - q.y);
      d = max(d, q.y - 2.6);
      cover(s, inside(d - 0.2) * step(1.7, q.y), vec3(0.24, 0.17, 0.09) * (0.7 + 0.5 * dirt), 0.02, 0.9);
      if (bay.x < 0.5) window_(s, d, max(1.0 - smoothstep(0.05, 0.056, -d), grid(q, vec2(0.42, 0.55), 0.016)), vec3(0.03, 0.04, 0.045));
      else {
        float plank = smoothstep(0.0, 0.05, abs(fract(q.x / 0.17) - 0.5));
        cover(s, inside(d), vec3(0.03, 0.055, 0.075) * (0.5 + 0.9 * dirt) * mix(0.4, 1.0, plank), -0.02, 0.7);
        sink(s, inside(d), 0.15);
      }`,
  ),
  // Post-war concrete offices.
  wrapFacade(
    'concrete(p, s, vec3(0.26, 0.25, 0.23));',
    /* glsl */ `
      float d = box(q, vec2(0.0, 1.75), vec2(1.32, 0.78));
      cover(s, inside(box(q, vec2(0.0, 0.9), vec2(1.45, 0.05))), vec3(0.22), 0.04, 0.85);
      s.colour *= 1.0 - 0.5 * step(q.y, 0.85) * noise(vec2(p.x * 9.0, 0.0), vec2(54.0)) * smoothstep(0.0, 0.85, q.y);
      float bars = max(1.0 - smoothstep(0.045, 0.05, -d), 1.0 - smoothstep(0.025, 0.03, abs(abs(q.x) - 0.44)));
      window_(s, d, bars, vec3(0.12, 0.12, 0.125));`,
    SHOP_GROUND('vec3(0.05, 0.05, 0.055)'),
    4,
  ),
  // Modern glass and metal.
  wrapFacade(
    'render_(p, s, vec3(0.21, 0.215, 0.225));',
    /* glsl */ `
      float d = max(abs(abs(q.x) - 0.75) - 0.72, max(0.42 - q.y, q.y - 2.96));
      s.rough = 0.42;
      window_(s, d, 1.0 - smoothstep(0.02, 0.026, -d), vec3(0.05));`,
    /* glsl */ `
      float d = max(abs(abs(q.x) - 0.75) - 0.7, max(0.12 - q.y, q.y - 2.7));
      s.rough = 0.42;
      window_(s, d, max(1.0 - smoothstep(0.03, 0.036, -d), 1.0 - smoothstep(0.02, 0.026, abs(q.y - 2.15))), vec3(0.06));`,
  ),
  // Church stone: buttresses between tall pointed windows.
  (() => {
    const wall = {
      metres: [BAY * 2, GOTHIC_WALL],
      pixels: [1024, 2048],
      code: /* glsl */ `
        ${FACADE}
        void surface(vec2 p, out Surface s) {
          p = mod(p, vec2(6.0, ${GOTHIC_WALL.toFixed(1)}));
          ashlar(p, s, vec3(0.42, 0.36, 0.26));
          float dirt = fbm(p * 4.0, vec2(24.0, 48.0));
          vec2 q = vec2(mod(p.x, 3.0) - 1.5, p.y);
          float buttress = max(1.18 - abs(q.x), q.y - 10.4);
          cover(s, inside(buttress), vec3(0.36, 0.31, 0.225) * (0.55 + 0.7 * dirt), 0.09, 0.9);
          s.shade *= 1.0 - 0.45 * smoothstep(0.22, 0.0, abs(abs(q.x) - 1.1)) * step(abs(q.x), 1.18) * step(q.y, 10.4);
          // A pointed arch is where two circles overlap.
          float point = max(length(vec2(abs(q.x) + 0.62, q.y - 7.2)) - 1.42, abs(q.x) - 0.8);
          float d = q.y > 7.2 ? point : box(q, vec2(0.0, 4.9), vec2(0.8, 2.35));
          cover(s, inside(d - 0.16) * step(2.3, q.y), vec3(0.40, 0.34, 0.24) * (0.8 + 0.4 * dirt), 0.05, 0.85);
          float bars = max(1.0 - smoothstep(0.05, 0.056, -d), 1.0 - smoothstep(0.045, 0.05, abs(abs(q.x) - 0.27)) * step(q.y, 7.3));
          bars = max(bars, 1.0 - smoothstep(0.03, 0.036, abs(mod(q.y, 1.5) - 0.75)));
          bars = max(bars, 1.0 - smoothstep(0.04, 0.046, abs(length(q - vec2(0.0, 7.65)) - 0.27)));
          window_(s, d, bars, vec3(0.30, 0.26, 0.19));
          float band = min(abs(q.y - 1.9), min(abs(q.y - 9.6), abs(q.y - 11.2)));
          cover(s, 1.0 - smoothstep(0.08, 0.1, band), vec3(0.34, 0.29, 0.21), 0.1, 0.9);
          // A pierced parapet.
          cover(s, step(11.3, q.y) * step(0.28, abs(fract(q.x / 0.75) - 0.5)), vec3(0.09, 0.08, 0.065), -0.05, 0.95);
          s.colour *= 0.75 + 0.4 * dirt;
        }`,
    };
    return { upper: wall, ground: wall };
  })(),
  // Black timber and white plaster.
  wrapFacade(
    'render_(p, s, vec3(0.50, 0.47, 0.39));',
    /* glsl */ `
      float beam = min(min(abs(q.y - 0.12), abs(q.y - 2.9)), min(abs(abs(q.x) - 1.42), abs(q.y - 0.95)));
      beam = min(beam, abs(abs(q.x) - 0.82));
      float brace = q.y < 0.95 ? abs(abs(q.x) - 0.75 * q.y - 0.05) : 9.0;
      cover(s, 1.0 - smoothstep(0.085, 0.095, min(beam, brace)), vec3(0.020, 0.016, 0.013) * (0.7 + 0.8 * dirt), 0.03, 0.75);
      float d = box(q, vec2(0.0, 1.9), vec2(0.7, 0.72));
      float leads = max(grid(vec2(q.x + q.y, q.y - q.x), vec2(0.2), 0.006), 1.0 - smoothstep(0.05, 0.056, -d));
      leads = max(leads, 1.0 - smoothstep(0.03, 0.036, abs(abs(q.x) - 0.23)));
      window_(s, d, leads, vec3(0.025, 0.02, 0.017));`,
    /* glsl */ `
      cover(s, inside(box(q, vec2(0.0, 0.25), vec2(2.0, 0.28))), vec3(0.12, 0.11, 0.10) * (0.6 + 0.6 * dirt), 0.04, 0.9);
      cover(s, inside(box(q, vec2(0.0, 2.85), vec2(2.0, 0.13))), vec3(0.022, 0.018, 0.015), 0.09, 0.7);
      cover(s, 1.0 - smoothstep(0.1, 0.11, abs(abs(q.x) - 1.42)), vec3(0.022, 0.018, 0.015), 0.04, 0.7);
      if (bay.x < 0.5) {
        float d = box(q, vec2(0.0, 1.6), vec2(1.1, 0.75));
        window_(s, d, max(grid(q, vec2(0.36, 0.38), 0.016), 1.0 - smoothstep(0.05, 0.056, -d)), vec3(0.03, 0.024, 0.02));
      } else cover(s, inside(box(q, vec2(0.0, 1.15), vec2(0.6, 1.15))), vec3(0.05, 0.022, 0.012) * (0.6 + 0.7 * dirt), -0.03, 0.5);
      sink(s, (1.0 - s.wall) * inside(box(q, vec2(0.0, 1.15), vec2(0.6, 1.15))) * step(0.5, bay.x), 0.08);`,
  ),
  // Dark local Pennant stone with Bath stone round the windows, as in Redland and Cotham.
  wrapFacade(
    'ashlar(p, s, vec3(0.21, 0.165, 0.14));',
    sash('1.15', '1.8', '0.7', 'vec3(0.42)', 'vec3(0.40, 0.33, 0.23)'),
    HOUSE_GROUND('vec3(0.02, 0.03, 0.05)', 'vec3(0.42)', 'vec3(0.40, 0.33, 0.23)'),
  ),
  // Bath stone houses, with front doors instead of shops.
  wrapFacade(
    'ashlar(p, s, vec3(0.42, 0.34, 0.225));',
    sash('1.15', '1.9', '0.65', 'vec3(0.42)', 'vec3(0.39, 0.32, 0.22)'),
    HOUSE_GROUND('vec3(0.02, 0.02, 0.022)', 'vec3(0.42)', 'vec3(0.39, 0.32, 0.22)'),
  ),
];

export const GRASS = {
  metres: [3, 3],
  pixels: [1024, 1024],
  code: /* glsl */ `
    void surface(vec2 p, out Surface s) {
      float broad = fbm(p * 1.3333333, vec2(4.0));
      // Three layers of short blades, each leaning its own way.
      float blades = 0.0, tone = 0.0;
      for (int i = 0; i < 3; i++) {
        // Whole numbers of cells in 3 m, so that the texture tiles.
        vec2 per = i == 0 ? vec2(180.0, 42.0) : i == 1 ? vec2(162.0, 36.0) : vec2(120.0, 48.0);
        vec2 q = (i == 1 ? p.yx : p) / 3.0 * per;
        q.x += 2.0 * sin(q.y * 6.28318 / per.y * (5.0 + float(i)));
        float b = pow(noise(q, per), 1.6);
        if (b > blades) tone = hash(mod(floor(q), per) + float(i));
        blades = max(blades, b);
      }
      vec3 green = mix(vec3(0.030, 0.050, 0.012), vec3(0.075, 0.105, 0.026), tone);
      s.colour = mix(vec3(0.020, 0.024, 0.010), green, smoothstep(0.1, 0.75, blades)) * (0.65 + 0.7 * broad);
      // Clover, fallen leaves and bare earth.
      vec2 leaf = cells(p * 5.0, vec2(15.0));
      s.colour = mix(s.colour, vec3(0.13, 0.065, 0.02) * (0.5 + leaf.y), step(leaf.x, 0.11) * step(0.72, leaf.y));
      s.colour = mix(s.colour, vec3(0.055, 0.042, 0.028), smoothstep(0.62, 0.8, broad) * 0.7);
      s.height = blades * 0.022;
      s.rough = 0.82; s.shade = 0.5 + 0.5 * blades; s.glass = 0.0;
    }`,
};

export const GRAVEL = {
  metres: [2.4, 2.4],
  pixels: [1024, 1024],
  code: /* glsl */ `
    void surface(vec2 p, out Surface s) {
      vec2 stones = cells(p * 45.0, vec2(108.0));
      vec2 grit = cells(p * 130.0, vec2(312.0));
      float broad = fbm(p * 2.5, vec2(6.0));
      float bump = 1.0 - smoothstep(0.1, 0.6, stones.x);
      vec3 sand = vec3(0.17, 0.135, 0.092) * (0.6 + 0.75 * broad) * (0.8 + 0.4 * grit.y);
      s.colour = mix(sand, mix(vec3(0.13, 0.115, 0.095), vec3(0.30, 0.26, 0.20), stones.y), bump * 0.45);
      s.height = bump * 0.003 + (1.0 - grit.x) * 0.001;
      s.rough = 0.92; s.shade = 0.75 + 0.25 * bump; s.glass = 0.0;
    }`,
};
