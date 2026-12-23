// Low front garden walls along the residential streets, some with a hedge behind, open at gates and drives.
import * as THREE from 'three';
import { random } from '@game/world/plan.js';
import { PAVEMENT, isQuiet } from './ground.js';
import { BAY_WIDTH } from './parking.js';

const THICK = 0.24;
const STONES = [0x6f6258, 0x7a5a4a, 0x8a7c66, 0x64605c].map((c) => new THREE.Color(c));

/** Collects boxes that follow the ground, for one material. */
class Boxes {
  constructor() {
    this.position = [];
    this.colour = [];
  }
  quad(a, b, c, d, { r, g, b: blue }) {
    this.position.push(...a, ...b, ...c, ...a, ...c, ...d);
    for (let i = 0; i < 6; i++) this.colour.push(r, g, blue);
  }
  /** From one end to the other: `low` and `high` are heights above the ground there. */
  run([ax, az], [bx, bz], half, low, high, land, colour) {
    const long = Math.hypot(bx - ax, bz - az);
    const [sx, sz] = [(-(bz - az) / long) * half, ((bx - ax) / long) * half];
    const [ya, yb] = [land.at(ax, az), land.at(bx, bz)];
    const at = (end, side, y) => (end ? [bx + sx * side, yb + y, bz + sz * side] : [ax + sx * side, ya + y, az + sz * side]);
    this.quad(at(0, 1, low), at(1, 1, low), at(1, 1, high), at(0, 1, high), colour);
    this.quad(at(1, -1, low), at(0, -1, low), at(0, -1, high), at(1, -1, high), colour);
    this.quad(at(0, 1, high), at(1, 1, high), at(1, -1, high), at(0, -1, high), colour);
    this.quad(at(0, -1, low), at(0, 1, low), at(0, 1, high), at(0, -1, high), colour);
    this.quad(at(1, 1, low), at(1, -1, low), at(1, -1, high), at(1, 1, high), colour);
  }
  mesh(material) {
    const geometry = new THREE.BufferGeometry();
    geometry.setAttribute('position', new THREE.Float32BufferAttribute(this.position, 3));
    geometry.setAttribute('color', new THREE.Float32BufferAttribute(this.colour, 3));
    geometry.computeVertexNormals();
    return new THREE.Mesh(geometry, material);
  }
}

/**
 * `hasHouse(x, z)` says whether a house stands close behind, and `isOpen(x, z)` whether a wall can stand there. `bays` are from
 * parking.js. Returns { group, lines: [ax, az, bx, bz] that stop a car, pavements: strips of paving up to the walls }.
 */
export function frontGardens(map, { roads, land, lined, bays, hasHouse, isOpen }) {
  const [stone, coping, hedge] = [new Boxes(), new Boxes(), new Boxes()];
  const lines = [];
  const pavements = [];
  const withBays = new Set(bays.map(({ side }) => side));
  for (const [n, road] of map.roads.entries()) {
    if (!isQuiet(road) || road.heights || lined(road)) continue;
    for (const side of [1, -1]) {
      for (let i = 1; i < road.points.length; i++) {
        const [ax, az] = road.points[i - 1], [bx, bz] = road.points[i];
        const long = Math.hypot(bx - ax, bz - az);
        if (long < 5) continue;
        const [ux, uz] = [(bx - ax) / long, (bz - az) / long];
        const edge = road.width / 2;
        const off = edge + (withBays.has(`${n},${i},${side}`) ? BAY_WIDTH + 2 : PAVEMENT) + THICK / 2;
        const at = (along, out = off) => [ax + ux * along - uz * out * side, az + uz * along + ux * out * side];
        // The street is the same all along, but each house has built its own wall.
        const plots = Math.max(1, Math.round(long / 6.4));
        const plot = long / plots;
        let paved = null;
        const close = (end) => {
          if (paved !== null) pavements.push({ points: [at(paved, (edge + off) / 2), at(end, (edge + off) / 2)], width: off - edge });
          paved = null;
        };
        for (let k = 0; k < plots; k++) {
          const from = k * plot;
          const seed = n * 53 + i * 17 + k * 3 + (side > 0 ? 1 : 0);
          const good = [0, 0.33, 0.66, 1].every((t) => {
            const [x, z] = at(from + t * plot);
            return isOpen(x, z) && roads.near(x, z, PAVEMENT + 0.1).every(({ road: other }) => other === road);
          }) && hasHouse(...at(from + plot / 2, off + 6));
          if (!good) {
            close(from);
            continue;
          }
          paved ??= from;
          if (random(seed) < 0.1) continue; // no wall is left here
          const high = 0.5 + 0.5 * random(seed + 0.1);
          const colour = STONES[Math.floor(random(n + side * 0.3 + (random(seed + 0.2) < 0.25 ? k : 0)) * STONES.length)];
          const gap = random(seed + 0.3) < 0.16 ? 2.9 : 1.05;
          const gate = random(seed + 0.4) < 0.5 ? 0.35 : plot - gap - 0.35;
          const tall = random(seed + 0.5) < 0.36 ? high + 0.25 + 0.7 * random(seed + 0.6) : 0;
          for (const [p, q] of [[from, from + gate], [from + gate + gap, from + plot]]) {
            const steps = Math.max(1, Math.ceil((q - p) / 2.4));
            for (let s = 0; s < steps; s++) {
              const [a, b] = [at(p + ((q - p) * s) / steps), at(p + ((q - p) * (s + 1)) / steps)];
              stone.run(a, b, THICK / 2, -0.35, high, land, colour);
              coping.run(a, b, THICK / 2 + 0.035, high, high + 0.07, land, STONES[2]);
              if (tall && q - p > 1) {
                const back = (along) => at(along, off + 0.42);
                hedge.run(back(p + ((q - p) * s) / steps), back(p + ((q - p) * (s + 1)) / steps), 0.27 + 0.05 * random(seed + s), 0, tall, land, new THREE.Color(1, 1, 1).multiplyScalar(0.7 + 0.3 * random(seed)));
              }
            }
            lines.push([...at(p), ...at(q)]);
          }
          // A pillar on each side of the gate.
          for (const middle of [from + gate, from + gate + gap]) {
            const [a, b] = [at(middle - 0.17), at(middle + 0.17)];
            stone.run(a, b, 0.17, -0.35, high + 0.28, land, colour);
            coping.run(at(middle - 0.21), at(middle + 0.21), 0.21, high + 0.28, high + 0.37, land, STONES[2]);
          }
        }
        close(long);
      }
    }
  }
  const group = new THREE.Group();
  const rough = new THREE.MeshStandardMaterial({ vertexColors: true });
  rough.userData.masonry = true;
  const leaves = new THREE.MeshStandardMaterial({ vertexColors: true });
  leaves.userData.hedge = true;
  group.add(stone.mesh(rough), coping.mesh(rough), hedge.mesh(leaves));
  return { group, lines: lines.map((l) => l.map((v) => Math.round(v * 100) / 100)), pavements };
}
