// Bristol landmarks that are not plain buildings: ships, cranes, bridges, a mirrored globe, a
// statue and a church spire. Shapes are simplified by eye; places come from the map.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { REDCLIFFE } from './dressing.js';
import { insideShape } from '../chase/collision.js';
import { random } from './plan.js';
import { createScatter } from './scatter.js';
import { KING_WILLIAM } from './solids.js';

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const plain = (g) => {
  const out = g.index ? g.toNonIndexed() : g;
  out.deleteAttribute('uv');
  return out;
};
const join = (list) => mergeGeometries(list.map(plain));
const paint = (color, roughness = 0.5, metalness = 0, more = {}) => new THREE.MeshStandardMaterial({ color, roughness, metalness, ...more });
const box = (w, h, d, x, y, z) => new THREE.BoxGeometry(w, h, d).translate(x, y, z);

/** A round bar from one point to another. */
function bar(a, b, r0, r1 = r0, sides = 6) {
  const long = a.distanceTo(b);
  const turn = new THREE.Quaternion().setFromUnitVectors(V(0, 1, 0), b.clone().sub(a).normalize());
  return new THREE.CylinderGeometry(r1, r0, long, sides).applyQuaternion(turn).translate((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2);
}

/** The long axis of an outline: its middle, its direction and its half length. */
function axisOf(ring) {
  let far = [ring[0], ring[1], 0];
  for (const a of ring) for (const b of ring) {
    const d = Math.hypot(a[0] - b[0], a[1] - b[1]);
    if (d > far[2]) far = [a, b, d];
  }
  const [a, b] = far[0][0] < far[1][0] ? far : [far[1], far[0]];
  return { x: (a[0] + b[0]) / 2, z: (a[1] + b[1]) / 2, ux: (b[0] - a[0]) / far[2], uz: (b[1] - a[1]) / far[2], half: far[2] / 2 };
}

/**
 * A ship's hull from its outline. `bands` is [[height, how wide, colour]] from the waterline up; the
 * deck line rises by `sheer` metres towards both ends.
 */
function hull(ring, bands, sheer) {
  const { x, z, ux, uz, half } = axisOf(ring);
  const position = [];
  const colour = [];
  const at = ([px, pz], [height, wide]) => {
    const along = (px - x) * ux + (pz - z) * uz;
    const across = -(px - x) * uz + (pz - z) * ux;
    const end = Math.abs(along) / half;
    const long = along * (0.9 + 0.1 * wide);
    return [x + ux * long - uz * across * wide, height + sheer * end * end * (height / bands.at(-1)[0]), z + uz * long + ux * across * wide];
  };
  const c = new THREE.Color();
  for (let b = 1; b < bands.length; b++) {
    c.set(bands[b][2]);
    ring.forEach((p, i) => {
      const q = ring[(i + 1) % ring.length];
      const [a0, b0, a1, b1] = [at(p, bands[b - 1]), at(q, bands[b - 1]), at(p, bands[b]), at(q, bands[b])];
      position.push(...a0, ...b0, ...b1, ...a0, ...b1, ...a1);
      for (let k = 0; k < 6; k++) colour.push(c.r, c.g, c.b);
    });
  }
  const top = bands.at(-1);
  const flat = ring.map((p) => at(p, [top[0] - 0.6, top[1]]));
  c.set(0x4a3a29);
  for (const [i, j, k] of THREE.ShapeUtils.triangulateShape(flat.map(([a, , b]) => new THREE.Vector2(a, b)), [])) {
    position.push(...flat[i], ...flat[j], ...flat[k]);
    for (let n = 0; n < 3; n++) colour.push(c.r, c.g, c.b);
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(position, 3));
  geometry.setAttribute('color', new THREE.Float32BufferAttribute(colour, 3));
  geometry.computeVertexNormals();
  return geometry;
}

/** Masts with yards and stays. `masts` is [[place along the ship from −1 to 1, height, number of yards]]. */
function rigging({ x, z, ux, uz, half }, deck, masts, yard) {
  const wood = [];
  const rope = [];
  const at = (along, y, across = 0) => V(x + ux * along - uz * across, y, z + uz * along + ux * across);
  masts.forEach(([place, height, yards], i) => {
    const along = place * half;
    wood.push(bar(at(along, deck - 1), at(along, height), 0.36, 0.12, 8));
    for (let k = 0; k < yards; k++) {
      const y = deck + (height - deck) * (0.42 + (0.46 * k) / Math.max(1, yards - 1));
      const w = yard * (1 - 0.18 * k);
      wood.push(bar(at(along, y, -w), at(along, y, w), 0.13, 0.13, 5));
    }
    for (const side of [-1, 1]) {
      for (const back of [-1.4, 0, 1.4]) rope.push(bar(at(along + back, deck, side * yard * 0.5), at(along, height * 0.82, 0), 0.025, 0.025, 3));
    }
    const next = masts[i + 1];
    if (next) rope.push(bar(at(along, height * 0.95), at(next[0] * half, deck + (next[1] - deck) * 0.5), 0.025, 0.025, 3));
  });
  return { wood, rope, at };
}

function greatBritain(add, outline) {
  const axis = axisOf(outline);
  add(
    hull(outline, [[0, 0.62, 0x0a0a0a], [2.2, 0.86, 0x0c0c0d], [5.2, 0.97, 0x0c0c0d], [6.3, 0.985, 0xb9b4a4], [7.3, 1, 0x0c0c0d], [7.6, 1.01, 0xa87b22]], 1.6),
    paint(0xffffff, 0.42, 0.1, { vertexColors: true, side: THREE.DoubleSide }),
  );
  const masts = [[-0.74, 30, 0], [-0.46, 32, 0], [-0.18, 34, 0], [0.13, 38, 4], [0.42, 33, 0], [0.7, 31, 0]];
  const { wood, rope, at } = rigging(axis, 7.4, masts, 9);
  wood.push(bar(at(axis.half * 0.93, 8.4), at(axis.half * 1.17, 12.2), 0.34, 0.14, 8)); // the bowsprit
  add(join(wood), paint(0x6b4a26, 0.55));
  add(join(rope), paint(0x15120e, 0.9));
  // Black painted gun ports along the white band.
  const ports = [];
  for (let along = -0.72; along <= 0.72; along += 0.09) {
    for (const side of [-1, 1]) {
      const p = at(along * axis.half, 0);
      const edge = widthAt(outline, axis, along * axis.half, side) + 0.02;
      const rise = 1.6 * along * along * 0.78;
      ports.push(new THREE.BoxGeometry(1.1, 0.72, 0.1).rotateY(-Math.atan2(axis.uz, axis.ux)).translate(p.x - axis.uz * edge, 5.75 + rise, p.z + axis.ux * edge));
    }
  }
  add(join(ports), paint(0x080808, 0.5));
  const funnel = at(-axis.half * 0.03, 0);
  add(new THREE.CylinderGeometry(1.35, 1.45, 7.5, 24).translate(funnel.x, 11, funnel.z), paint(0x111111, 0.45, 0.2));
  const house = at(-axis.half * 0.55, 8.1);
  add(new THREE.BoxGeometry(9, 2.1, 4).rotateY(-Math.atan2(axis.uz, axis.ux)).translate(house.x, house.y, house.z), paint(0xb7ae98, 0.6));
}

/** How far the side of an outline is from its axis, `along` metres from the middle. */
function widthAt(ring, { x, z, ux, uz }, along, side) {
  let best = 0;
  ring.forEach((p, i) => {
    const q = ring[(i + 1) % ring.length];
    const f = ([a, b]) => (a - x) * ux + (b - z) * uz - along;
    const g = ([a, b]) => -(a - x) * uz + (b - z) * ux;
    const [f0, f1] = [f(p), f(q)];
    if (f0 > 0 === f1 > 0) return;
    const w = g(p) + (g(q) - g(p)) * (f0 / (f0 - f1));
    if (w * side > 0 && Math.abs(w) > Math.abs(best)) best = w;
  });
  return best;
}

function matthew(add, outline) {
  const axis = axisOf(outline);
  add(hull(outline, [[0, 0.7, 0x3b2413], [1.4, 0.95, 0x4a2d17], [2.3, 1, 0x5a381c], [2.6, 1.03, 0x25160b], [3.4, 1, 0x5a381c]], 2.1), paint(0xffffff, 0.6, 0, { vertexColors: true, side: THREE.DoubleSide }));
  const { wood, rope, at } = rigging(axis, 3, [[-0.62, 11, 0], [0.02, 18, 1], [0.6, 12, 1]], 4.4);
  wood.push(bar(at(axis.half * 0.8, 5), at(axis.half * 1.35, 8.4), 0.16, 0.08));
  add(join(wood), paint(0x6d4a28, 0.6));
  add(join(rope), paint(0x15120e, 0.9));
}

function thekla(add, outline) {
  const axis = axisOf(outline);
  const turn = -Math.atan2(axis.uz, axis.ux);
  add(hull(outline, [[0, 0.9, 0x4a0f0c], [0.7, 0.96, 0x4a0f0c], [3.4, 1, 0x14171a], [3.8, 1.01, 0xc9c5b8]], 0.9), paint(0xffffff, 0.45, 0.2, { vertexColors: true, side: THREE.DoubleSide }));
  const block = (along, long, high, wide, y) => {
    const p = V(axis.x + axis.ux * along, y + high / 2, axis.z + axis.uz * along);
    return new THREE.BoxGeometry(long, high, wide).rotateY(turn).translate(p.x, p.y, p.z);
  };
  add(join([block(-15.5, 11, 2.7, 6.4, 3.3), block(-15, 7.5, 2.5, 5.6, 6), block(4, 24, 1.3, 6.2, 3.2)]), paint(0xb8b4a6, 0.55));
  const { wood, rope } = rigging(axis, 3.6, [[-0.35, 17, 0], [0.62, 14, 0]], 2.5);
  add(join([...wood, ...rope]), paint(0x20201f, 0.6));
  add(new THREE.CylinderGeometry(1, 1.1, 4, 20).translate(axis.x - axis.ux * 19, 10, axis.z - axis.uz * 19), paint(0x7b1512, 0.45));
}

/** One of the four electric cargo cranes outside M Shed. Its feet are at the origin; the jib points along −z. */
function crane() {
  const frame = [];
  const [w, d, h] = [2.6, 2.3, 7.2];
  for (const x of [-w, w]) for (const z of [-d, d]) frame.push(bar(V(x, 0, z), V(x * 0.62, h, z * 0.7), 0.24, 0.2, 4));
  for (const x of [-w, w]) frame.push(bar(V(x, 0.5, -d), V(x, 0.5, d), 0.26, 0.26, 4), bar(V(x * 0.87, 2.6, -d * 0.9), V(x * 0.66, 6.4, d * 0.75), 0.1, 0.1, 4), bar(V(x * 0.87, 2.6, d * 0.9), V(x * 0.66, 6.4, -d * 0.75), 0.1, 0.1, 4));
  frame.push(box(3.9, 0.5, 4, 0, h, 0), new THREE.CylinderGeometry(1.5, 1.6, 0.8, 24).translate(0, h + 0.6, 0));
  // The jib: four long bars, laced together.
  const foot = V(0, h + 1.6, -1.6);
  const tip = V(0, h + 23, -15.5);
  const chord = (t, sx, sy) => foot.clone().lerp(tip, t).add(V(sx * 0.62 * (1 - 0.65 * t), sy * 0.5 * Math.sin(Math.PI * Math.min(1, t * 0.9 + 0.1)), sy * 0.35));
  for (const sx of [-1, 1]) for (const sy of [-1, 1]) for (let k = 0; k < 6; k++) frame.push(bar(chord(k / 6, sx, sy), chord((k + 1) / 6, sx, sy), 0.06, 0.06, 4));
  for (let k = 0; k < 18; k++) {
    const [t0, t1] = [k / 18, (k + 1) / 18];
    const s = k % 2 ? 1 : -1;
    frame.push(bar(chord(t0, -s, 1), chord(t1, s, 1), 0.03, 0.03, 3), bar(chord(t0, -s, -1), chord(t1, s, -1), 0.03, 0.03, 3));
    for (const sx of [-1, 1]) frame.push(bar(chord(t0, sx, -s), chord(t1, sx, s), 0.03, 0.03, 3));
  }
  const back = V(0, h + 8.5, 1.4);
  for (const x of [-0.8, 0.8]) frame.push(bar(V(x, h + 4, 1.8), V(x * 0.4, back.y, back.z), 0.12, 0.1, 4), bar(V(x, h + 4, -1), V(x * 0.4, back.y, back.z), 0.1, 0.1, 4), bar(V(x * 0.3, back.y, back.z), chord(0.8, x, 1), 0.045, 0.045, 3));
  const hook = [bar(tip, V(0, 10.5, tip.z), 0.03, 0.03, 3), new THREE.SphereGeometry(0.32, 10, 8).translate(0, 10.3, tip.z), new THREE.TorusGeometry(0.25, 0.06, 6, 12, 4.4).translate(0, 9.8, tip.z)];
  const cab = [box(2.7, 3.1, 4.4, 0, h + 2.5, 0.7), box(2.9, 0.16, 4.7, 0, h + 4.1, 0.7), box(1.1, 1.7, 1.5, -1.2, h + 2.2, -1.9)];
  const glass = [box(0.9, 0.9, 0.04, -1.2, h + 2.5, -2.67), box(0.04, 0.9, 1.2, -1.77, h + 2.5, -1.9), box(0.04, 0.8, 2.2, 1.37, h + 2.9, 0.9), box(0.04, 0.8, 2.2, -1.37, h + 2.9, 1.2)];
  return [
    { geometry: join([...frame, ...hook]), material: paint(0x59646a, 0.5, 0.35) },
    { geometry: join(cab), material: paint(0x6f7d84, 0.55, 0.2) },
    { geometry: join(glass), material: new THREE.MeshBasicMaterial({ color: new THREE.Color(1.1, 0.75, 0.4) }) },
  ];
}

/** Where the cranes stand: along the quay on the north side of the sheds, looking over the water. */
export function cranePlaces({ buildings }) {
  const shed = buildings.find((b) => b.osm === 'way/397358060');
  if (!shed) return [];
  const [ux, uz] = [0.876, -0.482];
  const [x0, z0] = [136.74, 334.71];
  return [22, 52, 90, 124].map((along, i) => ({
    x: x0 + ux * along + uz * 7.4,
    z: z0 + uz * along - ux * 7.4,
    turn: Math.atan2(-uz, ux) + [0.25, -0.15, 0.5, 0.1][i],
  }));
}

/** William III on his horse, in bronze on a stone pedestal, facing north. */
function statue(add) {
  const [x, z] = KING_WILLIAM;
  const at = (g) => g.translate(x, 0, z);
  add(at(join([box(4.6, 0.35, 6, 0, 0.17, 0), box(3.8, 0.35, 5.2, 0, 0.5, 0), box(2.5, 2.7, 3.9, 0, 2, 0), box(2.9, 0.28, 4.3, 0, 3.45, 0), box(2.8, 0.3, 4.2, 0, 0.82, 0)])), paint(0x9a8f7a, 0.85));
  const y = 3.6;
  const ball = (rx, ry, rz, px, py, pz) => new THREE.SphereGeometry(1, 20, 14).scale(rx, ry, rz).translate(px, y + py, pz);
  const limb = (list, r0, r1) => list.slice(1).map((p, i) => bar(V(list[i][0], y + list[i][1], list[i][2]), V(p[0], y + p[1], p[2]), r0 + ((r1 - r0) * i) / list.length, r0 + ((r1 - r0) * (i + 1)) / list.length, 9));
  const horse = [
    ball(0.46, 0.5, 1.02, 0, 1.75, 0), ball(0.48, 0.55, 0.5, 0, 1.82, 0.72), ball(0.44, 0.52, 0.45, 0, 1.85, -0.75),
    ...limb([[0, 1.95, -0.85], [0, 2.55, -1.25], [0, 2.95, -1.35]], 0.36, 0.19),
    ball(0.17, 0.2, 0.42, 0, 2.86, -1.62), ball(0.05, 0.14, 0.05, 0.1, 3.16, -1.36), ball(0.05, 0.14, 0.05, -0.1, 3.16, -1.36),
    ...limb([[0, 2, 1.15], [0, 1.75, 1.55], [0, 1, 1.6]], 0.15, 0.07),
    ...limb([[0.24, 1.6, 0.85], [0.26, 0.95, 1.05], [0.26, 0.5, 0.95], [0.26, 0, 1.0]], 0.21, 0.08),
    ...limb([[-0.24, 1.6, 0.8], [-0.26, 0.95, 0.75], [-0.26, 0.5, 0.95], [-0.26, 0, 0.8]], 0.21, 0.08),
    ...limb([[0.22, 1.6, -0.85], [0.22, 0.8, -0.85], [0.22, 0, -0.85]], 0.17, 0.08),
    ...limb([[-0.22, 1.6, -0.9], [-0.22, 1.15, -1.4], [-0.22, 0.7, -1.2]], 0.17, 0.08),
  ];
  const rider = [
    ball(0.27, 0.42, 0.21, 0, 2.85, 0.02), ball(0.26, 0.22, 0.25, 0, 2.42, 0.05), ball(0.13, 0.17, 0.15, 0, 3.45, -0.02), ball(0.15, 0.08, 0.17, 0, 3.56, 0.02),
    ...limb([[0, 3.1, 0], [0, 3.35, 0]], 0.09, 0.08),
    ...limb([[0.2, 2.4, 0], [0.47, 2.1, -0.4], [0.5, 1.45, -0.25], [0.5, 1.35, -0.5]], 0.15, 0.08),
    ...limb([[-0.2, 2.4, 0], [-0.47, 2.1, -0.4], [-0.5, 1.45, -0.25], [-0.5, 1.35, -0.5]], 0.15, 0.08),
    ...limb([[0.27, 3.1, 0], [0.5, 2.8, -0.2], [0.62, 2.95, -0.62], [0.63, 3.1, -0.8]], 0.1, 0.05),
    ...limb([[-0.27, 3.1, 0], [-0.42, 2.7, -0.05], [-0.15, 2.6, -0.5]], 0.1, 0.05),
    ball(0.34, 0.55, 0.12, 0, 2.6, 0.27),
  ];
  add(at(join([...horse, ...rider])), paint(0x39372a, 0.42, 0.75));
}

/** The mirrored globe of the planetarium in Millennium Square. */
function globe(add) {
  const geometry = new THREE.SphereGeometry(7.3, 48, 32).translate(12.4, 7.0, 47.1);
  const mirror = paint(0xb4bcc2, 0.09, 1);
  mirror.onBeforeCompile = (shader) => {
    shader.vertexShader = shader.vertexShader.replace('#include <common>', '#include <common>\nvarying vec2 vPanel;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvPanel = uv * vec2(40.0, 20.0);');
    shader.fragmentShader = shader.fragmentShader
      .replace('#include <common>', '#include <common>\nvarying vec2 vPanel;')
      .replace('#include <map_fragment>', `vec2 seam = abs(fract(vPanel) - 0.5);
        diffuseColor.rgb *= mix(0.25, 1.0, smoothstep(0.495, 0.47, max(seam.x, seam.y)));`);
  };
  add(geometry, mirror);
  add(new THREE.CylinderGeometry(5.6, 5.9, 1.2, 40).translate(12.4, 0.6, 47.1), paint(0x35393b, 0.7));
}

/** Pero's Bridge, known for its two great horns, which are the weights that help it lift. */
function perosBridge(add) {
  const profile = Array.from({ length: 16 }, (_, i) => {
    const t = i / 15;
    return new THREE.Vector2(0.28 + 1.75 * t ** 2.6, t * 9.5);
  });
  const horns = [-1, 1].map((side) => {
    const horn = new THREE.LatheGeometry(profile, 28);
    // Lean out over the water, one each side.
    const lean = V(-0.415 * side * 0.75, 0.62, 0.91 * side * 0.75).normalize();
    return horn.applyQuaternion(new THREE.Quaternion().setFromUnitVectors(V(0, 1, 0), lean)).translate(208 - 0.415 * side * 1.6, 1.6, 40.8 + 0.91 * side * 1.6);
  });
  add(join(horns), paint(0xb9bfc2, 0.3, 0.7, { side: THREE.DoubleSide }));
}

/** Decks and rails for footbridges over the water. */
function footbridges(add, { detail, water, bounds }) {
  const overWater = (x, z) => water.some((shape) => insideShape(x, z, shape));
  const deck = [];
  const rail = [];
  for (const { points, width } of detail.footbridges) {
    const [first, last] = [points[0], points.at(-1)];
    const wet = points.slice(1).some(([x, z], i) => overWater((x + points[i][0]) / 2, (z + points[i][1]) / 2));
    if (!wet || Math.abs(first[0]) > bounds.maxX || Math.abs(first[1]) > bounds.maxZ || Math.abs(last[0]) > bounds.maxX || Math.abs(last[1]) > bounds.maxZ) continue;
    const half = Math.max(width, 3) / 2;
    points.slice(1).forEach(([bx, bz], i) => {
      const [ax, az] = points[i];
      const long = Math.hypot(bx - ax, bz - az);
      const turn = -Math.atan2(bz - az, bx - ax);
      const put = (g) => g.rotateY(turn).translate((ax + bx) / 2, 0, (az + bz) / 2);
      deck.push(put(box(long + 0.3, 0.3, half * 2, 0, 0.12, 0)));
      for (const side of [-1, 1]) {
        rail.push(put(box(long, 0.06, 0.07, 0, 1.35, side * half)), put(box(long, 0.03, 0.03, 0, 0.95, side * half)), put(box(long, 0.03, 0.03, 0, 0.6, side * half)));
        for (let k = 0; k <= long; k += 1.8) rail.push(put(box(0.05, 1.1, 0.05, k - long / 2, 0.8, side * half)));
      }
    });
  }
  if (deck.length) add(join(deck), paint(0x4c4a45, 0.7));
  if (rail.length) add(join(rail), paint(0x9aa1a5, 0.35, 0.8));
}

/** Floating pontoons. */
function piers(add, { detail, levelAt }) {
  const slabs = detail.piers.map(({ outer, holes }) => {
    const ring = (points) => points.map(([x, z]) => new THREE.Vector2(x, -z));
    const shape = new THREE.Shape(ring(outer));
    shape.holes = holes.map((hole) => new THREE.Path(ring(hole)));
    return new THREE.ExtrudeGeometry(shape, { depth: 0.35, bevelEnabled: false }).rotateX(-Math.PI / 2).translate(0, levelAt?.(...outer[0]) ?? 0, 0);
  });
  if (slabs.length) add(join(slabs), paint(0x3d362c, 0.8));
}

function spire(add) {
  const { tower: [x, z], along: [ux, uz] } = REDCLIFFE;
  add(new THREE.CylinderGeometry(0.12, 4.6, 47, 8, 24).rotateY(-Math.atan2(uz, ux) + Math.PI / 8).translate(x, 36.5 + 23.5, z), paint(0xa2967c, 0.9));
  add(join([bar(V(x, 83, z), V(x, 86, z), 0.06), box(0.9, 0.08, 0.08, x, 85, z)]), paint(0xb48a30, 0.35, 0.9));
}

function cabotTower(add) {
  const [x, z] = [-404.5, -392.8];
  const parts = [box(7, 0.5, 7, x, 17.2, z), box(4.2, 5.2, 4.2, x, 26.2, z), new THREE.ConeGeometry(2.9, 5.2, 4).rotateY(Math.PI / 4).translate(x, 31.3, z)];
  for (const [a, b] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) parts.push(box(1.1, 26.5, 1.1, x + a * 2.7, 13.2, z + b * 2.7), new THREE.ConeGeometry(0.8, 2.4, 4).rotateY(Math.PI / 4).translate(x + a * 2.7, 27.6, z + b * 2.7));
  add(join(parts), paint(0x86553d, 0.9));
  add(new THREE.SphereGeometry(0.22, 12, 8).translate(x, 34.2, z), new THREE.MeshBasicMaterial({ color: new THREE.Color(7, 0.6, 0.4) }));
}

/** Any other ship on the map: a tug, lightship or barge with a deckhouse, a funnel and a mast. */
function ship(add, { outer, name, osm }) {
  const axis = axisOf(outer);
  const long = axis.half * 2;
  const n = Number(osm.split('/')[1]) % 97;
  const red = name?.includes('Lightship');
  const barge = !name || ['The Apple', 'Under the Stars', 'Grain Barge', 'Three Brothers Burgers'].includes(name) || name.includes('Glassboat');
  const colour = red ? 0x8e1512 : [0x14181b, 0x1b2c22, 0x18233a, 0x2b1512][n % 4];
  const deck = barge ? 1.5 : 1.5 + long * 0.035;
  const beam = widthAt(outer, axis, 0, 1) - widthAt(outer, axis, 0, -1);
  add(hull(outer, [[-0.1, 0.88, 0x3c0f0c], [0.4, 0.95, 0x3c0f0c], [deck, 1, colour], [deck + 0.3, 1.01, 0xb7b09c]], barge ? 0.3 : 1), paint(0xffffff, 0.45, 0.15, { vertexColors: true, side: THREE.DoubleSide }));
  const turn = -Math.atan2(axis.uz, axis.ux);
  const block = (along, l, h, w, y) => new THREE.BoxGeometry(l, h, w).rotateY(turn).translate(axis.x + axis.ux * along, y + h / 2, axis.z + axis.uz * along);
  const cabins = barge
    ? [block(0, long * 0.72, 2.3, beam * 0.78, deck - 0.4), block(0, long * 0.75, 0.12, beam * 0.86, deck + 1.9)]
    : [block(-long * 0.05, long * 0.36, 2.1, beam * 0.6, deck - 0.3), block(long * 0.05, long * 0.13, 2, beam * 0.52, deck + 1.8)];
  add(join(cabins), paint([0xa9a390, 0x6d2a1e, 0x8c8f86, 0x2f4a3c][(n >> 2) % 4], 0.5));
  // Lit windows down both sides.
  const windows = [];
  const [cabin, wide, y] = barge ? [long * 0.72, beam * 0.78, deck + 0.95] : [long * 0.36, beam * 0.6, deck + 0.95];
  for (let along = -cabin / 2 + 1; along < cabin / 2 - 0.5; along += 1.7) {
    windows.push(new THREE.BoxGeometry(0.9, 0.6, wide + 0.05).rotateY(turn).translate(axis.x + axis.ux * (along - (barge ? 0 : long * 0.05)), y, axis.z + axis.uz * (along - (barge ? 0 : long * 0.05))));
  }
  if (windows.length) add(join(windows), new THREE.MeshBasicMaterial({ color: new THREE.Color(1.25, 0.72, 0.32) }));
  if (barge) return;
  const at = (along, h) => V(axis.x + axis.ux * along, h, axis.z + axis.uz * along);
  add(join([bar(at(long * 0.2, deck), at(long * 0.19, deck + 5 + long * 0.13), 0.13, 0.06, 6), bar(at(-long * 0.32, deck), at(-long * 0.32, deck + 5), 0.09, 0.05, 6)]), paint(0x8f7a4c, 0.6));
  add(bar(at(-long * 0.12, deck + 1.5), at(-long * 0.13, deck + 5), long * 0.024, long * 0.022, 18), paint(red ? 0xb9b4a4 : 0x9a5b1c, 0.45));
  if (red) add(new THREE.CylinderGeometry(0.7, 0.7, 1.3, 14).translate(axis.x + axis.ux * long * 0.19, deck + 9, axis.z + axis.uz * long * 0.19), new THREE.MeshBasicMaterial({ color: new THREE.Color(3, 2.1, 1.1) }));
}

// Narrowboats and small cruisers. Both point along −z.
function narrowboat(hullColour, cabinColour) {
  const outline = [[-1, 7.6], [-1, -6.2], [-0.55, -7.8], [0, -8.4], [0.55, -7.8], [1, -6.2], [1, 7.6], [0.5, 8.3], [-0.5, 8.3]];
  const windows = [];
  for (let z = -3.4; z < 5.4; z += 1.9) for (const side of [-1, 1]) windows.push(new THREE.CircleGeometry(0.2, 16).rotateY((side * Math.PI) / 2).translate(side * 0.835, 1.22, z));
  return [
    { geometry: hull(outline, [[-0.1, 0.94, hullColour], [0.6, 1, hullColour], [0.72, 1.02, 0xa83a22], [0.95, 1, hullColour]], 0.25), material: paint(0xffffff, 0.45, 0.1, { vertexColors: true, side: THREE.DoubleSide }) },
    { geometry: join([box(1.66, 0.95, 10.6, 0, 1.15, 0.9), box(1.76, 0.06, 10.8, 0, 1.65, 0.9), new THREE.CylinderGeometry(0.07, 0.07, 0.6, 10).translate(0.4, 1.9, 3)]), material: paint(cabinColour, 0.35) },
    { geometry: plain(join(windows)), material: new THREE.MeshBasicMaterial({ color: new THREE.Color(1.6, 0.95, 0.45) }) },
  ];
}
function cruiser() {
  const outline = [[-1.5, 4.2], [-1.6, 0], [-1.35, -2.6], [-0.7, -4.6], [0, -5.4], [0.7, -4.6], [1.35, -2.6], [1.6, 0], [1.5, 4.2]];
  return [
    { geometry: hull(outline, [[-0.1, 0.8, 0x1b2b45], [0.4, 0.92, 0x1b2b45], [1.5, 1, 0xd8d8d2]], 0.4), material: paint(0xffffff, 0.3, 0, { vertexColors: true, side: THREE.DoubleSide }) },
    { geometry: join([box(2.3, 0.8, 4.2, 0, 1.6, -0.6), box(1.9, 0.75, 2.2, 0, 2.3, 0.2), bar(V(0, 2.6, 0.9), V(0, 4.6, 1.2), 0.04)]), material: paint(0xcfd0ca, 0.35) },
    { geometry: join([box(1.96, 0.4, 2.26, 0, 2.36, 0.2), box(2.34, 0.25, 3.4, 0, 1.72, -0.6)]), material: paint(0x0b1015, 0.08, 0.3) },
  ];
}

/** Boats lie along the quays, clear of bridges and of each other. */
function moorings({ water, roads, detail, buildings }) {
  const places = [];
  const bridges = [...roads.filter((r) => r.bridge), ...detail.footbridges].flatMap(({ points }) => points.slice(1).map((b, i) => [(b[0] + points[i][0]) / 2, (b[1] + points[i][1]) / 2]));
  const ships = buildings.filter((b) => b.ship).map((b) => axisOf(b.outer));
  water.forEach((shape, w) => {
    const wet = (x, z) => insideShape(x, z, shape);
    for (const ring of [shape.outer, ...(shape.holes ?? [])]) {
      ring.forEach((a, i) => {
        const b = ring[(i + 1) % ring.length];
        const long = Math.hypot(b[0] - a[0], b[1] - a[1]);
        const [ux, uz] = [(b[0] - a[0]) / long, (b[1] - a[1]) / long];
        for (let d = 11; d < long - 11; d += 19) {
          const n = w * 31 + i * 7.7 + d;
          if (random(n) > 0.55) continue;
          for (const side of [-1, 1]) {
            const at = (along, off) => [a[0] + ux * (d + along) - uz * side * off, a[1] + uz * (d + along) + ux * side * off];
            const [x, z] = at(0, 2.3);
            if (![[-9, 0.9], [0, 0.9], [9, 0.9], [-9, 14], [0, 14], [9, 14]].every(([u, v]) => wet(...at(u, v)))) continue;
            if (places.some((p) => Math.hypot(p.x - x, p.z - z) < 18)) continue;
            if (bridges.some((p) => Math.hypot(p[0] - x, p[1] - z) < 20)) continue;
            if (ships.some((s) => Math.hypot(s.x - x, s.z - z) < s.half + 11)) continue;
            places.push({ x, z, turn: Math.atan2(-ux, -uz) + (random(n + 1) < 0.5 ? Math.PI : 0) });
          }
        }
      });
    }
  });
  return places;
}

export function createLandmarks(map) {
  const group = new THREE.Group();
  const ground = map.heightAt ?? (() => 0); // hilly maps say how high the ground and the water are
  const levelAt = map.levelAt ?? (() => 0);
  const lifted = (y) => (geometry, material) => {
    geometry.translate(0, y, 0);
    const mesh = new THREE.Mesh(geometry, material);
    geometry.computeBoundingSphere();
    mesh.userData.tile = true; // hidden when far away
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    group.add(mesh);
  };
  const named = new Set(['way/48859354', 'way/73537773', 'way/90958156']);
  for (const building of map.buildings) if (building.ship && !named.has(building.osm)) ship(lifted(levelAt(...building.outer[0])), building);
  const outline = (osm) => map.buildings.find((b) => b.osm === osm)?.outer;
  for (const [osm, build, place] of [['way/48859354', greatBritain], ['way/73537773', matthew], ['way/90958156', thekla], ['relation/2623669', globe, [12.4, 47.1]], ['way/15718953', spire, REDCLIFFE.tower], ['way/22751075', cabotTower, [-404.5, -392.8]], ['way/397358060', perosBridge, [194, 35]], ['way/397358060', statue, KING_WILLIAM]]) {
    const ring = outline(osm);
    if (ring) build(lifted(place ? ground(...place) : levelAt(...ring[0])), ring);
  }
  if (!map.heightAt) footbridges(lifted(0), map);
  piers(lifted(0), map);
  const scatters = [createScatter([{ until: 480, parts: crane() }], cranePlaces(map))];
  const boats = moorings(map);
  const kinds = [narrowboat(0x10151a, 0x1d3f2b), narrowboat(0x14110f, 0x5d1713), narrowboat(0x0e1420, 0x1b2f57), cruiser()];
  kinds.forEach((parts, k) => {
    const mine = boats.filter((_, i) => i % kinds.length === k);
    if (mine.length) scatters.push(createScatter([{ until: 320, parts }], mine));
  });
  for (const scatter of scatters) group.add(scatter.group);
  return { group, update: (camera) => scatters.forEach((scatter) => scatter.update(camera)) };
}
