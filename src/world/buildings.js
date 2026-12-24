// Turns building outlines into brick, stone, render, concrete and glass, with roofs and chimneys.
// dressing.js decides which.
import * as THREE from 'three';
import { bakeSurface } from '../look/bake.js';
import { BAY, FACADES, GOTHIC_WALL, SLATE, STOREY } from '../look/surfaces.js';
import { worldMaterial } from '../look/worldMaterial.js';
import { CONCRETE, GLASS, GOTHIC, STONE, TIMBER, WAREHOUSE, dress } from './dressing.js';
import { random } from './plan.js';
import { cutIntoTiles } from './tiles.js';

const GROUND_FLOOR = 3.4;
const TILE = 170;

const signedArea = (ring) =>
  ring.reduce((sum, [x, z], i) => {
    const [nx, nz] = ring[(i + 1) % ring.length];
    return sum + (x * nz - nx * z) / 2;
  }, 0);

/** The corners of a ring that matter, wound so that (dz, −dx) points outwards. */
function tidy(ring, hole) {
  let points = signedArea(ring) > 0 === !hole ? ring : [...ring].reverse();
  points = points.filter((p, i) => {
    const q = points[(i + 1) % points.length];
    return Math.hypot(p[0] - q[0], p[1] - q[1]) > 0.05;
  });
  return points.filter((p, i) => {
    const a = points[(i + points.length - 1) % points.length];
    const b = points[(i + 1) % points.length];
    const cross = (p[0] - a[0]) * (b[1] - p[1]) - (p[1] - a[1]) * (b[0] - p[0]);
    return Math.abs(cross) > 0.02 * Math.hypot(p[0] - a[0], p[1] - a[1]) * Math.hypot(b[0] - p[0], b[1] - p[1]);
  });
}

/** Collects quads and triangles for one mesh. `wall` is where a wall's top is and the building's seed. */
class Pieces {
  constructor() {
    this.position = [];
    this.normal = [];
    this.metres = [];
    this.tint = [];
    this.wall = [];
    this.base = [];
  }
  /** Lifts everything added since `from`, a number of corners, to stand on the ground at `height`. */
  lift(from, height) {
    for (let i = from; i < this.position.length / 3; i++) {
      this.position[i * 3 + 1] += height;
      this.wall[i * 2] += height;
      this.base[i] = height;
    }
  }
  triangle(points, normal, metres, tint, wall) {
    points.forEach((p, i) => {
      this.position.push(...p);
      this.normal.push(...normal);
      this.metres.push(...metres[i]);
      this.tint.push(...tint);
      this.wall.push(...wall);
    });
  }
  quad([a, b, c, d], normal, [ma, mb, mc, md], tint, wall) {
    this.triangle([a, b, c], normal, [ma, mb, mc], tint, wall);
    this.triangle([a, c, d], normal, [ma, mc, md], tint, wall);
  }
  geometry() {
    const geometry = new THREE.BufferGeometry();
    geometry.setAttribute('position', new THREE.Float32BufferAttribute(this.position, 3));
    geometry.setAttribute('normal', new THREE.Float32BufferAttribute(this.normal, 3));
    geometry.setAttribute('metres', new THREE.Float32BufferAttribute(this.metres, 2));
    geometry.setAttribute('tint', new THREE.Float32BufferAttribute(this.tint, 3));
    geometry.setAttribute('wall', new THREE.Float32BufferAttribute(this.wall, 2));
    geometry.setAttribute('base', new THREE.Float32BufferAttribute(this.base, 1));
    return geometry;
  }
}

const slopeNormal = (a, b, c) => {
  const u = new THREE.Vector3().subVectors(new THREE.Vector3(...b), new THREE.Vector3(...a));
  const v = new THREE.Vector3().subVectors(new THREE.Vector3(...c), new THREE.Vector3(...a));
  const n = u.cross(v).normalize();
  return n;
};

/** `footing` is how far the walls go down below the ground floor: on a hill, to the lowest ground around. */
function addWalls(ring, height, tint, seed, upper, ground, tall, footing = 0.1) {
  const floors = Math.max(0, Math.round((height - GROUND_FLOOR) / 3.1));
  const wall = [height, seed];
  ring.forEach((a, i) => {
    const b = ring[(i + 1) % ring.length];
    const length = Math.hypot(b[0] - a[0], b[1] - a[1]);
    const normal = [(b[1] - a[1]) / length, 0, -(b[0] - a[0]) / length];
    // Short walls get no windows: they show only the plain wall between two bays.
    const bays = length < 2.1 ? 0 : Math.max(1, Math.round(length / 3.1));
    const shift = Math.floor(random(seed + i * 3.3) * 40) * BAY;
    const [u0, u1] = bays ? [shift, shift + bays * BAY] : [shift - length / 2, shift + length / 2].map((u) => u * 0.45 + shift * 0.55);
    const strip = (pieces, y0, y1, v0, v1) =>
      pieces.quad(
        [[b[0], y0, b[1]], [a[0], y0, a[1]], [a[0], y1, a[1]], [b[0], y1, b[1]]],
        normal,
        [[u0, v0], [u1, v0], [u1, v1], [u0, v1]],
        tint,
        wall,
      );
    const deep = footing > 0.1;
    if (deep) strip(tall ? upper : ground, -footing, 0, -footing, 0);
    const foot = deep ? 0 : footing; // a little below ground, so that no sky shows under distant walls
    if (tall) {
      // One row of tall windows fills the wall from bottom to top.
      strip(upper, -foot, height, (-foot / height) * GOTHIC_WALL, GOTHIC_WALL * 0.998);
      return;
    }
    const split = floors ? Math.min(GROUND_FLOOR, height) : height;
    strip(ground, -foot, split, (-foot / split) * STOREY, STOREY * 0.995);
    if (floors) strip(upper, split, height, 0, floors * STOREY);
  });
}

function addFlatRoof(rings, height, roofs) {
  const [outer, ...holes] = rings.map((ring) => ring.map(([x, z]) => new THREE.Vector2(x, z)));
  const all = [outer, ...holes].flat();
  for (const [i, j, k] of THREE.ShapeUtils.triangulateShape(outer, holes)) {
    const points = [all[i], all[j], all[k]].map((p) => [p.x, height - 0.5, p.y]);
    if (slopeNormal(...points).y < 0) points.reverse();
    roofs.triangle(points, [0, 1, 0], points.map((p) => [p[0], p[2]]), [0.62, 0.6, 0.58], [height, 0]);
  }
}

/** A ring moved inwards by `by` metres, or null where the shape is too narrow for that. */
function inset(ring, by) {
  const lines = ring.map((a, i) => {
    const b = ring[(i + 1) % ring.length];
    const long = Math.hypot(b[0] - a[0], b[1] - a[1]);
    const [nx, nz] = [-(b[1] - a[1]) / long, (b[0] - a[0]) / long];
    return { x: a[0] + nx * by, z: a[1] + nz * by, ux: (b[0] - a[0]) / long, uz: (b[1] - a[1]) / long };
  });
  const out = lines.map((q, i) => {
    const p = lines[(i + lines.length - 1) % lines.length];
    const cross = p.ux * q.uz - p.uz * q.ux;
    if (Math.abs(cross) < 0.05) return null;
    const t = ((q.x - p.x) * q.uz - (q.z - p.z) * q.ux) / cross;
    return [p.x + p.ux * t, p.z + p.uz * t];
  });
  if (out.some((p) => !p)) return null;
  // Every side must still run the same way as before.
  const kept = out.every((a, i) => {
    const b = out[(i + 1) % out.length];
    return (b[0] - a[0]) * lines[i].ux + (b[1] - a[1]) * lines[i].uz > 0.15;
  });
  return kept ? out : null;
}

/** Slates rising from every wall to a flat top, for houses that are not plain rectangles. Returns whether it fits. */
function addHippedRoof(ring, height, tint, seed, roofs, upper) {
  const by = [3.2, 2.4, 1.6, 1].find((d) => inset(ring, d));
  if (!by) return false;
  const top = inset(ring, by);
  const rise = by * 0.75;
  ring.forEach((a, i) => {
    const n = (i + 1) % ring.length;
    const b = ring[n];
    const corners = [[b[0], height, b[1]], [a[0], height, a[1]], [top[i][0], height + rise, top[i][1]], [top[n][0], height + rise, top[n][1]]];
    const long = Math.hypot(b[0] - a[0], b[1] - a[1]);
    const normal = slopeNormal(corners[0], corners[1], corners[2]);
    if (normal.y < 0) normal.negate();
    roofs.quad(corners, normal.toArray(), [[0, 0], [long, 0], [long - by, by * 1.25], [by, by * 1.25]], [1, 1, 1], [height, 0]);
  });
  addFlatRoof([top], height + rise + 0.5, roofs);
  // A chimney stack on the longest wall.
  const far = ring.reduce((best, a, i) => {
    const b = ring[(i + 1) % ring.length];
    const long = Math.hypot(b[0] - a[0], b[1] - a[1]);
    return long > best.long ? { a, b, long } : best;
  }, { long: 0 });
  const [ux, uz] = [(far.b[0] - far.a[0]) / far.long, (far.b[1] - far.a[1]) / far.long];
  const along = far.long * (0.25 + 0.5 * random(seed + 5));
  const [cx, cz] = [far.a[0] + ux * along - uz * 0.7, far.a[1] + uz * along + ux * 0.7];
  addBox(upper, [cx, cz], [ux, uz], [0.8, 0.34], height - 0.2, height + rise + 1.5, tint, seed);
  for (const side of [-0.5, 0, 0.5]) addBox(roofs, [cx + ux * side, cz + uz * side], [ux, uz], [0.1, 0.1], height + rise + 1.5, height + rise + 1.9, [3.2, 1.5, 0.9], seed);
  return true;
}

/** Returns which walls end in a gable. */
function addPitchedRoof(ring, height, tint, seed, roofs, upper, church) {
  const long = (i) => Math.hypot(ring[i][0] - ring[(i + 1) % 4][0], ring[i][1] - ring[(i + 1) % 4][1]);
  const start = long(0) + long(2) >= long(1) + long(3) ? 0 : 1;
  const [a, b, c, d] = [0, 1, 2, 3].map((i) => ring[(start + i) % 4]); // ab and cd run along the ridge
  const span = Math.hypot(b[0] - c[0], b[1] - c[1]);
  const top = height + Math.min(span * 0.38, 3.6);
  const at = ([x, z], y) => [x, y, z];
  const middle = (p, q) => [(p[0] + q[0]) / 2, (p[1] + q[1]) / 2];
  const ridgeA = middle(a, d);
  const ridgeB = middle(b, c);
  const rise = Math.hypot(span / 2, top - height);
  for (const [p, q, rq, rp] of [[a, b, ridgeB, ridgeA], [c, d, ridgeA, ridgeB]]) {
    const corners = [at(q, height), at(p, height), at(rp, top), at(rq, top)];
    let normal = slopeNormal(corners[0], corners[1], corners[2]);
    if (normal.y < 0) {
      normal.negate();
      corners.reverse();
    }
    const run = Math.hypot(q[0] - p[0], q[1] - p[1]);
    const metres = [[0, 0], [run, 0], [run, rise], [0, rise]];
    roofs.quad(corners, normal.toArray(), corners[0][1] > height ? metres.reverse() : metres, [1, 1, 1], [height, 0]);
  }
  for (const [p, q, r] of [[b, c, ridgeB], [d, a, ridgeA]]) {
    const points = [at(q, height), at(p, height), at(r, top)];
    let normal = slopeNormal(...points);
    // Plain wall only: a strip narrow enough to miss the windows.
    upper.triangle(points, normal.toArray(), [[-0.3, 0], [0.3, 0], [0, 1]], tint, [top + 1, seed]);
  }
  const gables = [(start + 1) % 4, (start + 3) % 4];
  if (church) return gables;
  // A chimney stack at one or both ends of the ridge.
  for (const [end, other, odds] of [[ridgeA, ridgeB, 0.8], [ridgeB, ridgeA, 0.35]]) {
    if (random(seed + end[0]) > odds) continue;
    const run = Math.hypot(other[0] - end[0], other[1] - end[1]) || 1;
    const [ux, uz] = [(other[0] - end[0]) / run, (other[1] - end[1]) / run];
    const [cx, cz] = [end[0] + ux * 0.5, end[1] + uz * 0.5];
    addBox(upper, [cx, cz], [ux, uz], [0.32, 0.75], top - 0.9, top + 1.1, tint, seed);
    for (const side of [-0.4, 0, 0.4]) {
      addBox(roofs, [cx - uz * side, cz + ux * side], [ux, uz], [0.1, 0.1], top + 1.1, top + 1.5, [3.2, 1.5, 0.9], seed);
    }
  }
  return gables;
}

function addBox(pieces, [cx, cz], [ux, uz], [halfAlong, halfAcross], y0, y1, tint, seed) {
  const corner = (s, t) => [cx + ux * s * halfAlong - uz * t * halfAcross, cz + uz * s * halfAlong + ux * t * halfAcross];
  const ring = tidy([corner(-1, -1), corner(1, -1), corner(1, 1), corner(-1, 1)], false);
  ring.forEach((a, i) => {
    const b = ring[(i + 1) % 4];
    const length = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
    pieces.quad(
      [[b[0], y0, b[1]], [a[0], y0, a[1]], [a[0], y1, a[1]], [b[0], y1, b[1]]],
      [(b[1] - a[1]) / length, 0, -(b[0] - a[0]) / length],
      [[-0.2, 0], [0.2, 0], [0.2, 0.5], [-0.2, 0.5]], tint, [y1 + 2, seed],
    );
  });
  const lid = ring.map(([x, z]) => [x, y1, z]).reverse();
  pieces.quad(lid, [0, 1, 0], [[-0.2, 0], [0.2, 0], [0.2, 0.5], [-0.2, 0.5]], tint, [y1 + 2, seed]);
}

/** Four slender stone points on the corners of a church tower. */
function addPinnacles(ring, height, tint, seed, pieces) {
  const cx = ring.reduce((sum, p) => sum + p[0], 0) / ring.length;
  const cz = ring.reduce((sum, p) => sum + p[1], 0) / ring.length;
  for (const [x, z] of ring) {
    const [px, pz] = [x + (cx - x) * 0.1, z + (cz - z) * 0.1];
    addBox(pieces, [px, pz], [1, 0], [0.55, 0.55], height - 0.6, height + 2.4, tint, seed);
    const top = [px, height + 6.4, pz];
    const foot = [[-0.6, -0.6], [0.6, -0.6], [0.6, 0.6], [-0.6, 0.6]].map(([a, b]) => [px + a, height + 2.4, pz + b]);
    foot.forEach((a, i) => {
      const points = [foot[(i + 1) % 4], a, top];
      const normal = slopeNormal(...points);
      if (normal.y < 0) {
        points.reverse();
        normal.negate();
      }
      pieces.triangle(points, normal.toArray(), [[-0.2, 0], [0.2, 0], [0, 0.4]], tint, [height + 9, seed]);
    });
  }
}

const BATH_STONE = [0.36, 0.3, 0.21], IRON = [0.022, 0.024, 0.026];

/** Runs a shape along a wall. `profile` is [metres out from the wall, height] from bottom to top. */
function runAlong(pieces, a, b, normal, profile, tint, wall) {
  const long = Math.hypot(b[0] - a[0], b[1] - a[1]);
  const [ux, uz] = [(b[0] - a[0]) / long, (b[1] - a[1]) / long];
  const at = (end, out, y, more) => [end[0] + normal[0] * out + ux * more, y, end[1] + normal[2] * out + uz * more];
  for (let i = 1; i < profile.length; i++) {
    const [o0, y0] = profile[i - 1], [o1, y1] = profile[i];
    const run = Math.hypot(o1 - o0, y1 - y0);
    const [out, up] = [(y1 - y0) / run, (o0 - o1) / run];
    // Each end goes on round the corner as far as the shape stands out.
    pieces.quad([at(b, o0, y0, o0), at(a, o0, y0, -o0), at(a, o1, y1, -o1), at(b, o1, y1, o1)], [normal[0] * out, up, normal[2] * out],
      [[long, y0], [0, y0], [0, y0 + run], [long, y0 + run]], tint, wall);
  }
}

/** What stands out from the walls: cornices, bands, gutters, drainpipes and the ledges over shops. */
function addTrim(ring, height, { style, seed, shop }, roof, trim, isFront) {
  if (style === GOTHIC || style === TIMBER || height < 3) return;
  const plain = style === GLASS || style === CONCRETE;
  const stone = plain ? [0.24, 0.235, 0.22] : style === WAREHOUSE ? [0.2, 0.17, 0.13] : BATH_STONE;
  const iron = random(seed + 21) < 0.7 ? IRON : [0.3, 0.3, 0.29];
  const wall = [height, seed];
  ring.forEach((a, i) => {
    const b = ring[(i + 1) % ring.length];
    const long = Math.hypot(b[0] - a[0], b[1] - a[1]);
    if (long < 1.2) return;
    const normal = [(b[1] - a[1]) / long, 0, -(b[0] - a[0]) / long];
    if (!isFront((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, normal[0], normal[2])) return;
    const run = (profile, tint) => runAlong(trim, a, b, normal, profile, tint, wall);
    if (roof === 'flat') {
      const deep = plain ? 0.08 : 0.16 + 0.14 * random(seed + 22);
      if (plain) run([[0, height - 0.3], [deep, height - 0.3], [deep, height + 0.05], [-0.3, height + 0.05]], stone);
      else run([[0, height - 0.95], [0.07, height - 0.8], [deep, height - 0.62], [deep, height - 0.5], [0.04, height - 0.44], [0.04, height], [0.09, height], [0.09, height + 0.09], [-0.3, height + 0.09]], stone);
    } else if (roof === 'hipped' || (long > 2 && !roof.gables.includes(i))) {
      run([[0, height - 0.12], [0.13, height - 0.06], [0.17, height + 0.05], [0.09, height + 0.05]], iron);
    }
    if (!plain && height > 7.5 && !shop && style !== STONE && random(seed + 23) < 0.6) run([[0, 3.3], [0.05, 3.32], [0.05, 3.5], [0, 3.53]], stone);
    if ((shop || style === STONE || style === CONCRETE) && height > 4) run([[0.06, 3.24], [0.2, 3.3], [0.22, 3.39], [0.02, 3.45]], [0.17, 0.165, 0.15]);
    // One drainpipe at an end of the wall, beside the neighbour's.
    if (style === GLASS || long < 4 || random(seed + 24 + i) < 0.25) return;
    const [ux, uz] = [(b[0] - a[0]) / long, (b[1] - a[1]) / long];
    const along = random(seed + 25 + i) < 0.5 ? 0.16 : long - 0.16;
    addPipe(trim, [a[0] + ux * along + normal[0] * 0.08, a[1] + uz * along + normal[2] * 0.08], [ux, uz], 0, height - (roof === 'flat' ? 0.9 : 0.1), iron, seed);
  });
}

function addPipe(pieces, [x, z], [ux, uz], y0, y1, tint, seed) {
  const r = 0.045;
  const sides = 3;
  const point = (k) => {
    const [c, s] = [Math.cos((k * Math.PI) / sides), Math.sin((k * Math.PI) / sides)];
    // Only the half that shows, away from the wall.
    return { at: [x + (ux * c + uz * s) * r, z + (uz * c - ux * s) * r], n: [ux * c + uz * s, 0, uz * c - ux * s] };
  };
  for (let k = 0; k < sides; k++) {
    const p = point(k), q = point(k + 1), m = point(k + 0.5);
    pieces.quad([[p.at[0], y0, p.at[1]], [q.at[0], y0, q.at[1]], [q.at[0], y1, q.at[1]], [p.at[0], y1, p.at[1]]], m.n, [[0, y0], [0.05, y0], [0.05, y1], [0, y1]], tint, [y1 + 2, seed]);
  }
}

const FACADE_COLOUR = /* glsl */ `
  float up = vWorld.y;
  float below = vWall.x - up;                    // distance below the eaves
  float seed = vWall.y;
  float along = at.x;
  // Years of soot: heavier at the foot of the wall, under the eaves, and in streaks.
  float blotch = fbm(vec2(along * 0.35 + seed, up * 0.3), WIDE);
  float streak = noise(vec2(along * 3.1 + seed * 7.0, up * 0.12), WIDE);
  float soot = 0.42 * smoothstep(1.6, 0.0, up) + 0.5 * smoothstep(1.4, 0.0, below) * (0.4 + streak);
  soot += 0.6 * smoothstep(0.42, 0.75, blotch) + 0.35 * smoothstep(0.55, 0.9, streak);
  base *= vTint * mix(vec3(1.06), vec3(0.42, 0.40, 0.37), clamp(soot, 0.0, 1.0));
  // Rising damp and green near the pavement.
  base = mix(base, base * vec3(0.62, 0.75, 0.5), smoothstep(0.7, 0.05, up + blotch * 0.8 - 0.4) * (1.0 - glass));
  // A stone cornice along the top.
  float cornice = step(below, 0.38) * step(0.0, below) * (1.0 - glass);
  base = mix(base, vec3(0.2, 0.185, 0.155) * (0.6 + 0.7 * blotch), cornice * 0.85);
  base *= 1.0 - 0.55 * smoothstep(0.62, 0.38, below) * step(0.38, below);
  shade *= mix(0.5, 1.0, smoothstep(0.0, 9.0, up)); // narrow streets see little sky
  if (glass > 0.02) {
    vec2 room = vec2(floor(at.x / 3.0), floor(at.y / 3.0 + 0.001));
    float who = hash(room + seed * 17.3 + floor(vWorldNormal.xz * 8.0 + 0.5));
    float lit = step(vLit, who);
    vec3 n = normalize(vWorldNormal);
    vec3 across = normalize(cross(vec3(0.0, 1.0, 0.0), n));
    vec3 view = normalize(vWorld - cameraPosition);
    vec3 ray = vec3(dot(view, across), view.y, max(0.05, -dot(view, n)));
    // Look into a room 3 m wide, 3 m high and 4 m deep behind the glass.
    vec3 from = vec3(mod(at.x, 3.0), mod(at.y, 3.0), 0.0);
    vec3 size = vec3(3.0, 3.0, 4.0);
    vec3 hit3 = (step(0.0, ray) * size - from) / (ray + vec3(1e-4));
    hit3 = mix(hit3, vec3(1e3), step(hit3, vec3(0.0)));
    float reach = min(hit3.x, min(hit3.y, hit3.z));
    vec3 there = from + ray * reach;
    vec3 warm = mix(vec3(1.0, 0.56, 0.24), vec3(0.85, 0.92, 1.0), step(0.72, hash(room + seed)));
    vec3 inside = vec3(0.55, 0.5, 0.42) * (reach == hit3.y ? (ray.y > 0.0 ? 0.9 : 0.25) : 0.55);
    // Furniture: dark shapes along the lower part of the walls, and a picture or shelf above.
    float stand = 0.5 + 1.1 * hash(vec2(floor((there.x + there.z) * 1.4), who * 91.0));
    inside *= mix(1.0, 0.28, smoothstep(0.06, -0.06, there.y - stand) * step(0.05, there.y));
    vec2 frame = abs(vec2(there.x + there.z * 0.7 - 1.2 - who, there.y - 1.75)) - vec2(0.45, 0.28);
    inside *= mix(1.0, 0.45, smoothstep(0.03, -0.03, max(frame.x, frame.y)));
    inside *= exp(-0.8 * length(there - vec3(1.5, 2.6, 2.0)) * 0.6);
    float side = abs(from.x - 1.5);
    float curtain = step(0.28 + 0.4 * hash(room + 3.0), side) * step(0.4, hash(room + 8.0 + seed));
    vec3 cloth = vec3(0.34, 0.26, 0.19) * (0.86 + 0.14 * sin(at.x * 46.0 + 2.0 * sin(at.x * 11.0)));
    inside = mix(inside, cloth * 0.7, curtain);
    float blind = step(0.75, hash(room + 5.0 + seed)) * step(1.4, from.y);
    inside = mix(inside, vec3(0.42, 0.37, 0.28), blind);
    glow = inside * warm * lit * glass * 1.1;
    base = mix(base, mix(cloth * 0.12, vec3(0.1), blind) , max(curtain, blind) * (1.0 - lit) * glass * 0.7);
    rough = 0.05 + 0.1 * blotch;
    shade = mix(shade, 1.7, glass); // glass mirrors the open sky across the street
    // Old panes are never quite flat.
    bump += glass * (vec2(hash(room), hash(room + 2.0)) - 0.5) * 0.035;
  }
  if (up < 0.5) wetness = 0.0;
`;

// Churches are lit from the ground, and their coloured glass glows a little.
const FLOODLIT = /* glsl */ `
  glow = base * vec3(1.0, 0.66, 0.36) * 0.75 * exp(-max(up - 1.0, 0.0) * 0.07) * (1.0 - glass);
  vec2 pane = floor(vec2(at.x + at.y * 0.7, at.x - at.y * 0.7) * 6.0);
  vec3 stained = mix(vec3(0.75, 0.42, 0.16), 0.4 + 0.4 * cos(6.28 * (hash(pane) + vec3(0.0, 0.33, 0.67))), 0.45);
  float lead = smoothstep(0.02, 0.07, min(fract((at.x + at.y * 0.7) * 6.0), fract((at.x - at.y * 0.7) * 6.0)));
  glow += glass * stained * lead * 0.16 * (0.35 + hash(vec2(floor(at.x / 3.0), seed)));
`;

function facadeMaterial(surface, key, litShare, more = '') {
  return worldMaterial(surface, {
    key,
    uvs: 'vMetres',
    vertexPars: 'attribute vec2 metres; attribute vec3 tint; attribute vec2 wall; varying vec2 vMetres; varying vec3 vTint; flat varying vec2 vWall;',
    vertex: 'vMetres = metres; vTint = tint; vWall = wall;',
    pars: `varying vec2 vMetres; varying vec3 vTint; flat varying vec2 vWall; const float vLit = ${(1 - litShare).toFixed(2)};`,
    colour: FACADE_COLOUR + more,
    metalness: 0,
    envMapIntensity: 1,
  });
}

/** `isFront(x, z, nx, nz)` says which walls get cornices, gutters and drainpipes, from the middle of each and the way it faces. */
export function createBuildings(renderer, buildings, isFront = null) {
  const group = new THREE.Group();
  const styles = FACADES.map(() => ({ upper: new Pieces(), ground: new Pieces() }));
  const roofs = new Pieces();
  const trim = new Pieces();

  buildings.forEach((building, index) => {
    const area = Math.abs(signedArea(building.outer));
    for (const { outer, holes, height, style, tint, seed, roof } of dress(building, index, area)) {
      const rings = [tidy(outer, false), ...holes.map((hole) => tidy(hole, true))].filter((r) => r.length > 2);
      if (!rings.length) continue;
      const { upper } = styles[style];
      const { ground } = styles[building.shop && style !== GOTHIC && style !== TIMBER && style !== GLASS && style !== CONCRETE ? STONE : style];
      const { base = 0, footing } = building; // on hilly maps
      const from = [upper, ground, roofs, trim].map((pieces) => pieces.position.length / 3);
      for (const ring of rings) addWalls(ring, height, tint, seed, upper, ground, style === GOTHIC, footing);
      const simple = rings.length === 1 && rings[0].length === 4;
      const small = area < (building.base === undefined ? 260 : 420) && area > 18 && style !== CONCRETE && style !== GLASS && roof !== 'flat';
      let top = 'hipped';
      if (simple && roof !== 'parapet' && (small || roof === 'gabled')) top = { gables: addPitchedRoof(rings[0], height, tint, seed, roofs, upper, style === GOTHIC) };
      else if (building.base === undefined || !small || rings.length > 1 || roof === 'parapet' || !addHippedRoof(rings[0], height, tint, seed, roofs, upper)) {
        addFlatRoof(rings, height, roofs);
        top = 'flat';
      }
      if (isFront) for (const ring of rings) addTrim(ring, height, { style, seed, shop: building.shop }, top, trim, isFront);
      if (roof === 'parapet' && height > 25) addPinnacles(rings[0], height, tint, seed, upper);
      [upper, ground, roofs, trim].forEach((pieces, i) => pieces.lift(from[i], base));
    }
  });

  const add = (pieces, material) => {
    if (!pieces.position.length) return;
    for (const tile of cutIntoTiles(pieces.geometry(), TILE)) {
      const mesh = new THREE.Mesh(tile, material);
      mesh.userData.tile = true;
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      group.add(mesh);
    }
  };
  styles.forEach(({ upper, ground }, i) => {
    if (upper.position.length) add(upper, facadeMaterial(bakeSurface(renderer, FACADES[i].upper), `facade-${i}`, i === GLASS ? 0.3 : 0.2, i === GOTHIC ? FLOODLIT : ''));
    if (ground.position.length) add(ground, facadeMaterial(bakeSurface(renderer, FACADES[i].ground), 'facade-ground', 0.4));
  });
  if (isFront) {
    const material = new THREE.MeshStandardMaterial();
    material.customProgramCacheKey = () => 'trim';
    add(trim, material);
  }
  add(
    roofs,
    worldMaterial(bakeSurface(renderer, SLATE), {
      key: 'roof',
      uvs: 'vMetres',
      vertexPars: 'attribute vec2 metres; attribute vec3 tint; varying vec2 vMetres; varying vec3 vTint;',
      vertex: 'vMetres = metres; vTint = tint;',
      pars: 'varying vec2 vMetres; varying vec3 vTint;',
      colour: 'base *= vTint * (0.6 + 0.8 * fbm(vWorld.xz * 0.4, WIDE)); rough = 0.45;',
      side: THREE.DoubleSide,
    }),
  );
  return group;
}
