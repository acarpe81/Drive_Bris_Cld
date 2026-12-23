// Bridges and flyovers: where their decks run, and the structure that carries them.
import * as THREE from 'three';
import { closestOnSegment, insideShape } from '@game/chase/collision.js';

const FOOTWAY = 1.5; // metres each side of the road
const OLD = new Set(['Park Street', 'Victoria Street', 'Union Street', 'Hampton Road', 'Hampton Park', 'Redland Grove', 'Saint Johns Road']);
export const SUSPENSION = 'Clifton Suspension Bridge';

const cutUp = (points, most) => {
  const out = [points[0]];
  points.slice(1).forEach((b, i) => {
    const a = points[i];
    const n = Math.max(1, Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / most));
    for (let k = 1; k <= n; k++) out.push([a[0] + ((b[0] - a[0]) * k) / n, a[1] + ((b[1] - a[1]) * k) / n]);
  });
  return out;
};

/** Every bridge deck: roads that have heights, and footbridges over water or a dip. */
export function findDecks(map, land) {
  const decks = [];
  const meetsGround = new Set(map.roads.filter((r) => !r.heights).flatMap((r) => [r.from, r.to]));
  for (const road of map.roads) {
    if (!road.heights) continue;
    const points = [...road.points], heights = [...road.heights];
    // Carry the deck on a little way into the ground at each end, so that there is no gap.
    const extend = (end, before) => {
      const long = Math.hypot(end[0] - before[0], end[1] - before[1]) || 1;
      return [end[0] + ((end[0] - before[0]) / long) * 3, end[1] + ((end[1] - before[1]) / long) * 3];
    };
    if (meetsGround.has(road.to)) {
      const p = extend(points.at(-1), points.at(-2));
      points.push(p);
      heights.push(land.at(...p) - 0.04);
    }
    if (meetsGround.has(road.from)) {
      const p = extend(points[0], points[1]);
      points.unshift(p);
      heights.unshift(land.at(...p) - 0.04);
    }
    decks.push({ ...road, points, heights });
  }
  const water = (x, z) => map.water.find((w) => insideShape(x, z, w));
  const { minX, minZ, maxX, maxZ } = map.bounds;
  for (const { points: line, width } of map.detail.footbridges) {
    if (line.some(([x, z]) => x < minX || x > maxX || z < minZ || z > maxZ)) continue;
    const points = cutUp(line, 4);
    // The footways of the bigger road bridges are part of those bridges.
    if (points.filter(([x, z]) => decks.some((road) => !road.footbridge && road.points.some((q, i) => i && closestOnSegment(x, z, ...road.points[i - 1], ...q).distance < road.width / 2 + 3))).length > points.length * 0.3) continue;
    let along = 0;
    const far = points.map(([x, z], i) => (along += i ? Math.hypot(x - points[i - 1][0], z - points[i - 1][1]) : 0));
    const [a, b] = [land.at(...points[0]), land.at(...points.at(-1))];
    const ground = points.map((p) => land.at(...p));
    const straight = far.map((d) => a + ((b - a) * d) / (along || 1));
    const wet = points.map((p) => water(...p));
    if (!wet.some(Boolean) && !ground.some((y, i) => straight[i] - y > 2.5)) continue;
    // Long ones follow the ground except where there is water.
    let heights = points.map((_, i) => Math.max(along < 130 ? straight[i] : -Infinity, ground[i] + 0.12, wet[i] ? wet[i].level + 2.2 : -Infinity));
    for (let pass = 0; pass < 6; pass++) heights = heights.map((y, i) => (i && i < heights.length - 1 ? Math.max(y, (heights[i - 1] + heights[i + 1]) / 2 - 0.15) : y));
    decks.push({ points, heights, width: Math.max(width, 3), cars: 'none', footbridge: true });
  }
  for (const deck of decks) land.addDeck(deck);
  return decks;
}

/** Collects boxes between points, all of one material. */
class Beams {
  constructor() {
    this.position = [];
  }
  quad(a, b, c, d) {
    this.position.push(...a, ...b, ...c, ...a, ...c, ...d);
  }
  /** A bar with a flat top from a to b, `half` metres to each side and `deep` metres downwards. */
  bar(a, b, half, deep, ends = false) {
    const long = Math.hypot(b[0] - a[0], b[2] - a[2]) || 1;
    const [sx, sz] = [(-(b[2] - a[2]) / long) * half, ((b[0] - a[0]) / long) * half];
    const corner = (p, side, down) => [p[0] + sx * side, p[1] - down, p[2] + sz * side];
    const [al, ar, bl, br] = [corner(a, -1, 0), corner(a, 1, 0), corner(b, -1, 0), corner(b, 1, 0)];
    const [alo, aro, blo, bro] = [corner(a, -1, deep), corner(a, 1, deep), corner(b, -1, deep), corner(b, 1, deep)];
    this.quad(al, ar, br, bl);
    this.quad(alo, blo, bro, aro);
    this.quad(al, bl, blo, alo);
    this.quad(ar, aro, bro, br);
    if (ends) {
      this.quad(al, alo, aro, ar);
      this.quad(bl, br, bro, blo);
    }
  }
  /** An upright post standing on a. */
  post([x, y, z], height, half) {
    this.bar([x - half, y + height, z], [x + half, y + height, z], half, height, true);
  }
  geometry() {
    const geometry = new THREE.BufferGeometry();
    geometry.setAttribute('position', new THREE.Float32BufferAttribute(this.position, 3));
    geometry.computeVertexNormals();
    return geometry;
  }
}

/**
 * The structure under and beside the decks, as meshes, and `rails`: lines [ax, az, bx, bz, high] that keep cars
 * on the decks. `high` is 1 where the deck is well clear of the ground, so that only cars on it are held, and 2
 * where it is close enough to hold those below as well.
 */
export function buildBridges(map, land, decks) {
  const paint = (color, roughness, metalness = 0) => new THREE.MeshStandardMaterial({ color, roughness, metalness, side: THREE.DoubleSide });
  const concrete = new Beams(), stone = new Beams(), steel = new Beams();
  const rails = [];
  const onGround = map.roads.filter((r) => !r.heights && r.cars !== 'none');
  const byRoad = (x, z, margin) => onGround.some(({ points, width }) => points.some(([bx, bz], i) => {
    if (!i) return false;
    const [ax, az] = points[i - 1];
    const reach = width / 2 + margin;
    if (Math.min(ax, bx) - x > reach || x - Math.max(ax, bx) > reach || Math.min(az, bz) - z > reach || z - Math.max(az, bz) > reach) return false;
    return closestOnSegment(x, z, ax, az, bx, bz).distance < reach;
  }));
  const wet = (x, z) => map.water.some((w) => insideShape(x, z, w));

  for (const deck of decks) {
    const { points, heights, width, footbridge, name } = deck;
    const side = points.map((_, i) => {
      const a = points[Math.max(0, i - 1)], b = points[Math.min(points.length - 1, i + 1)];
      const long = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
      return [-(b[1] - a[1]) / long, (b[0] - a[0]) / long];
    });
    const half = width / 2 + (footbridge ? 0 : FOOTWAY);
    const at = (i, off, up) => [points[i][0] + side[i][0] * off, heights[i] + up, points[i][1] + side[i][1] * off];
    const body = OLD.has(name) ? stone : concrete;
    let since = 12;
    for (let i = 1; i < points.length; i++) {
      const long = Math.hypot(points[i][0] - points[i - 1][0], points[i][1] - points[i - 1][1]);
      const [mx, mz] = [(points[i][0] + points[i - 1][0]) / 2, (points[i][1] + points[i - 1][1]) / 2];
      const y = (heights[i] + heights[i - 1]) / 2;
      const clear = y - land.at(mx, mz);
      const suspended = name === SUSPENSION;
      if (footbridge) steel.bar(at(i - 1, 0, 0.02), at(i, 0, 0.02), half, 0.3);
      else if (!suspended) body.bar(at(i - 1, 0, -0.13), at(i, 0, -0.13), half + 0.25, 1.0);
      for (const way of [-1, 1]) {
        // No parapet where another road joins, on the deck or at its ends.
        const beside = (off) => [mx + side[i][0] * way * off, mz + side[i][1] * way * off];
        const joins = ([x, z]) => land.decksAt(x, z).some((other) => other.deck !== deck && !other.deck.footbridge && other.off < 0.3 && Math.abs(other.y - y) < 1.2);
        const joined = joins(beside(width / 2 + 0.6)) || (!footbridge && joins(beside(half + 0.1))) || (clear < 1.6 && !footbridge && byRoad(...beside(width / 2 + 0.6), 0));
        if (joined) continue;
        const [a, b] = [at(i - 1, way * (half + 0.1), 0), at(i, way * (half + 0.1), 0)];
        if (footbridge) {
          for (const up of [1.15, 0.78, 0.42]) steel.bar([a[0], a[1] + up, a[2]], [b[0], b[1] + up, b[2]], 0.03, 0.05);
          steel.post(a, 1.15, 0.03);
        } else if (!suspended) {
          body.bar([a[0], a[1] + 0.95, a[2]], [b[0], b[1] + 0.95, b[2]], 0.13, 1.2, true);
          if (body === concrete) {
            steel.bar([a[0], a[1] + 1.25, a[2]], [b[0], b[1] + 1.25, b[2]], 0.05, 0.08);
            steel.post([a[0], a[1] + 0.95, a[2]], 0.3, 0.04);
          }
        }
        // What a car runs against: the kerb of the footway on bridges is low, so the parapet.
        if (!footbridge) {
          const reach = suspended ? 3.3 : half - 0.15;
          const [c, d] = [at(i - 1, way * reach, 0), at(i, way * reach, 0)];
          rails.push([c[0], c[2], d[0], d[2], clear > 4.5 ? 1 : 2]);
        }
      }
      since += long;
      if (!suspended && !footbridge && since > 24 && clear > 3.4 && !byRoad(mx, mz, 1.6) && !wet(mx, mz)) {
        since = 0;
        const foot = land.at(mx, mz) - 1;
        const [ux, uz] = side[i];
        const reach = half * 0.62;
        for (const off of width > 5 ? [-reach, reach] : [0]) {
          const [x, z] = [mx + ux * off, mz + uz * off];
          body.bar([x - uz * -0.5, y - 1, z + ux * -0.5], [x - uz * 0.5, y - 1, z + ux * 0.5], 0.5, y - 1 - foot, true);
        }
      }
    }
  }
  const group = new THREE.Group();
  for (const [beams, material] of [[concrete, paint(0x6f6c65, 0.85)], [stone, Object.assign(paint(0x8a7a66, 0.9), { userData: { masonry: true } })], [steel, paint(0x3b4144, 0.45, 0.5)]]) {
    if (beams.position.length) group.add(new THREE.Mesh(beams.geometry(), material));
  }
  return { group, rails };
}

export { Beams };
