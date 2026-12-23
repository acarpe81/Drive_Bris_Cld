// Landmarks up the hill: the Clifton Suspension Bridge, the Observatory, and the spires of Christ Church,
// the Wills Memorial Building and Clifton Cathedral. Shapes are simplified by eye.
//
// The bridge's sizes are published ones: 26 m towers, a deck 9.4 m wide, three chains on each side and 81
// rods, 20 m long at the towers and 0.9 m in the middle, and a 34 m abutment of red sandstone on the Leigh Woods side.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { CHRIST_CHURCH, WILLS } from '@game/world/dressing.js';
import { Beams, SUSPENSION } from './bridges.js';

const TOWER = 26;
const RODS = 81;
const CHAINS = 3.55; // metres from the middle of the road
const HALF_DECK = 4.7;

const join = (list) => mergeGeometries(list.map((g) => {
  const out = g.index ? g.toNonIndexed() : g;
  out.deleteAttribute('uv');
  return out;
}));
const paint = (color, roughness = 0.6, metalness = 0) => new THREE.MeshStandardMaterial({ color, roughness, metalness, side: THREE.DoubleSide });
/** Rough stone. `flood` lights it from below, as those that light the bridge at night do. */
const masonry = (color, flood = 0) => Object.assign(paint(color, 0.9), { userData: { masonry: true, flood } });
const glowing = (r, g, b) => new THREE.MeshBasicMaterial({ color: new THREE.Color(r, g, b) });

/** A tower seen along the road, with a tall pointed arch for the traffic. Its foot is at the origin. */
function tower(deep) {
  const outline = new THREE.Shape([[-6.1, -1], [6.1, -1], [5.9, 3], [5.1, 22.4], [5.1, 23.4], [5.6, 23.8], [5.6, TOWER], [-5.6, TOWER], [-5.6, 23.8], [-5.1, 23.4], [-5.1, 22.4], [-5.9, 3]].map(([x, y]) => new THREE.Vector2(x, y)));
  const arch = [];
  for (let i = 0; i <= 10; i++) {
    const t = i / 10;
    arch.push(new THREE.Vector2(-3.95 * (1 - t ** 2.2), -0.8 + 15.4 * t));
  }
  for (let i = 9; i >= 0; i--) arch.push(new THREE.Vector2(-arch[i].x, arch[i].y));
  outline.holes = [new THREE.Path(arch)];
  return new THREE.ExtrudeGeometry(outline, { depth: deep, bevelEnabled: false }).translate(0, 0, -deep / 2);
}

function suspensionBridge(add, land, { points, heights }) {
  // The deck was carried on past its ends to meet the road; the towers stand over that.
  const [w, e] = [1, points.length - 2];
  const [ax, az] = points[w], [bx, bz] = points[e];
  const long = Math.hypot(bx - ax, bz - az);
  const [ux, uz] = [(bx - ax) / long, (bz - az) / long];
  const deckAt = (d) => heights[w] + (heights[e] - heights[w]) * Math.max(0, Math.min(1, d / long));
  /** A place `d` metres along from the west end, `off` metres to the side and at a height. */
  const at = (d, off, y) => [ax + ux * d - uz * off, y, az + uz * d + ux * off];
  const turn = Math.atan2(ux, uz);

  const stands = [-3.4, long + 3.4];
  const towers = stands.map((d) => tower(6.4).rotateY(turn).translate(...at(d, 0, deckAt(d))));
  add(join(towers), masonry(0x8d8170, 0.5));

  // The abutments stand out from the cliffs, the western one by far the larger.
  const block = new Beams();
  for (const [from, to, half, deep] of [[-10, 2.5, 7.4, 40], [long - 1.5, long + 9, 7, 26]]) {
    block.bar(at(from, 0, deckAt(from) - 0.15), at(to, 0, deckAt(to) - 0.15), half, deep, true);
  }
  add(block.geometry(), masonry(0x8a5a48, 0.16));

  // Each chain hangs in a parabola between the towers, then runs straight down to its anchorage.
  const iron = new Beams(), rods = new Beams(), lamps = new Beams();
  const [d0, d1] = stands;
  const span = d1 - d0;
  const middle = (d0 + d1) / 2;
  const top = TOWER - 1.4;
  const chainAt = (d, k) => {
    const t = (d - middle) / (span / 2);
    return deckAt(d) + 1.7 + (top - 1.7) * t * t + (k - 1) * 0.62;
  };
  for (const side of [-1, 1]) {
    for (let k = 0; k < 3; k++) {
      const links = 30;
      for (let i = 0; i < links; i++) {
        const [p, q] = [d0 + (span * i) / links, d0 + (span * (i + 1)) / links];
        iron.bar(at(p, side * CHAINS, chainAt(p, k)), at(q, side * CHAINS, chainAt(q, k)), 0.09, 0.2);
      }
      for (const [from, way] of [[d0, -1], [d1, 1]]) {
        const [x, , z] = at(from + way * 58, side * 5.6, 0);
        const foot = Math.min(land.at(x, z), deckAt(from) + 12) - 0.5;
        for (let i = 0; i < 8; i++) {
          const place = (t) => at(from + way * 58 * t, side * (CHAINS + 2.05 * t), deckAt(from) + top + (k - 1) * 0.62 + (foot - deckAt(from) - top) * t);
          iron.bar(place(i / 8), place((i + 1) / 8), 0.09, 0.2);
        }
      }
    }
    for (let i = 0; i < RODS; i++) {
      const d = ((i + 0.5) / RODS) * long;
      const y = chainAt(d, i % 3);
      const [x, , z] = at(d, side * CHAINS, 0);
      rods.post([x, deckAt(d) + 0.2, z], Math.max(0.6, y - deckAt(d) - 0.2), 0.028);
      const [lx, ly, lz] = at(d, side * (CHAINS + 0.12), chainAt(d, 2) + 0.06);
      lamps.post([lx, ly, lz], 0.07, 0.05);
    }
    // The lattice girders between road and footway, then the outer railings.
    const steps = Math.round(long / 2.45);
    for (let i = 0; i < steps; i++) {
      const [p, q] = [(long * i) / steps, (long * (i + 1)) / steps];
      const beam = (off, u0, u1, half, deep) => iron.bar(at(p, off, deckAt(p) + u0), at(q, off, deckAt(q) + u1), half, deep);
      beam(side * CHAINS, 0.98, 0.98, 0.14, 0.12);
      beam(side * CHAINS, 0.14, 0.14, 0.14, 0.5);
      beam(side * CHAINS, 0.12, 0.92, 0.03, 0.07);
      beam(side * CHAINS, 0.92, 0.12, 0.03, 0.07);
      beam(side * HALF_DECK, 1.5, 1.5, 0.05, 0.08);
      beam(side * HALF_DECK, 0.75, 0.75, 0.03, 0.05);
      beam(side * HALF_DECK, 0.1, 0.1, 0.09, 0.5);
      beam(side * HALF_DECK, 0.1, 1.45, 0.02, 0.05);
      beam(side * HALF_DECK, 1.45, 0.1, 0.02, 0.05);
      rods.post(at(p, side * HALF_DECK, deckAt(p)), 1.5, 0.035);
    }
  }
  const deck = new Beams();
  for (let i = 0; i < 44; i++) {
    const [p, q] = [(long * i) / 44, (long * (i + 1)) / 44];
    deck.bar(at(p, 0, deckAt(p) - 0.12), at(q, 0, deckAt(q) - 0.12), HALF_DECK, 0.35);
    deck.bar(at(p, 0, deckAt(p) - 0.4), at(p + 0.2, 0, deckAt(p) - 0.4), HALF_DECK, 0.45);
  }
  add(deck.geometry(), paint(0x4a3f33, 0.8));
  add(iron.geometry(), paint(0x8b8d88, 0.5, 0.35));
  add(rods.geometry(), paint(0x8b8d88, 0.5, 0.35));
  add(lamps.geometry(), glowing(9, 7.6, 5.4));
}

/** A round tower on the rocks above the bridge, once a windmill, with a low wing on each side. */
function observatory(add, land) {
  const [x, z] = [-1772.5, -684];
  const y = land.at(x, z);
  const parts = [new THREE.CylinderGeometry(4.1, 4.9, 12, 20).translate(x, y + 5.4, z), new THREE.CylinderGeometry(4.5, 4.5, 0.5, 20).translate(x, y + 11.5, z)];
  for (let i = 0; i < 10; i++) {
    const turn = (i * Math.PI) / 5;
    parts.push(new THREE.BoxGeometry(1.5, 1.1, 0.5).rotateY(-turn + Math.PI / 2).translate(x + Math.cos(turn) * 4.25, y + 12.2, z + Math.sin(turn) * 4.25));
  }
  parts.push(new THREE.BoxGeometry(11, 6, 5.5).rotateY(-0.66).translate(x + 5.5, y + 2, z + 5.4), new THREE.BoxGeometry(5, 5, 6).rotateY(-0.66).translate(x - 6, y + 1.6, z - 4));
  add(join(parts), masonry(0x9b8c76, 0.12));
  add(new THREE.SphereGeometry(1.3, 16, 10).scale(1, 0.8, 1).translate(x, y + 13, z), paint(0xc9c5b8, 0.5));
}

function spires(add, land) {
  {
    const { at: [x, z], along } = CHRIST_CHURCH;
    const y = land.at(x, z);
    add(new THREE.CylinderGeometry(0.1, 3.7, 33, 8, 1).rotateY(-Math.atan2(along[1], along[0]) + Math.PI / 8).translate(x, y + 29 + 16.2, z), masonry(0x9c907a));
  }
  {
    // The lantern's stone crown.
    const { at: [x, z], along } = WILLS;
    const y = land.at(x, z);
    const parts = [new THREE.CylinderGeometry(3.4, 5.4, 3.4, 8).rotateY(-Math.atan2(along[1], along[0]) + Math.PI / 8).translate(x, y + 60.5, z)];
    for (let i = 0; i < 8; i++) {
      const turn = Math.atan2(along[1], along[0]) + Math.PI / 8 + (i * Math.PI) / 4;
      parts.push(new THREE.ConeGeometry(0.55, 5.4, 4).translate(x + Math.cos(turn) * 5.9, y + 62.4, z + Math.sin(turn) * 5.9));
    }
    add(join(parts), masonry(0xb7a98c, 0.1));
  }
  {
    // Clifton Cathedral: a hexagon of pale concrete rising to three tall slabs.
    const [x, z] = [-1069, -1027];
    const y = land.at(x, z);
    const parts = [new THREE.CylinderGeometry(8, 17, 8, 6).translate(x, y + 13, z), new THREE.CylinderGeometry(4.6, 8, 5, 6).translate(x, y + 19.5, z)];
    for (let i = 0; i < 3; i++) {
      const turn = (i * Math.PI * 2) / 3 + 0.4;
      const high = [51, 46, 42][i];
      parts.push(new THREE.BoxGeometry(5.6, high - 18, 0.8).rotateY(-turn).translate(x + Math.sin(-turn) * 2.6, y + 18 + (high - 18) / 2, z + Math.cos(turn) * 2.6));
    }
    add(join(parts), paint(0xa79f94, 0.85));
  }
}

/** All of it as meshes. */
export function buildClifton(map, land, decks) {
  const group = new THREE.Group();
  const add = (geometry, material) => group.add(new THREE.Mesh(geometry, material));
  const bridge = decks.find((d) => d.name === SUSPENSION);
  if (bridge) suspensionBridge(add, land, bridge);
  observatory(add, land);
  spires(add, land);
  return group;
}
