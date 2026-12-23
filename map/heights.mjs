// Ground heights: a grid of measured heights, levelled along the streets, and the decks of the bridges.
import { readFile, readdir } from 'node:fs/promises';
import { PNG } from 'pngjs';
import { pointInRing, ringArea } from './convert.mjs';

const ZOOM = 15;
const TILE = 256;
const WORLD = 2 ** ZOOM * TILE; // pixels round the world
export const STEP = 5; // metres between heights
const CLEAR = 5.3; // metres from a road up to the deck of a bridge over it
const STEEPEST = 0.2; // Bristol's steepest streets rise about 1 m in every 5
const QUAY_DROP = 1.6; // metres from the harbour's edge down to its water

/** Reads "terrarium" height tiles named x_y.png and returns height(lat, lon) in metres above the sea. */
export async function readTiles(folder) {
  const tiles = new Map();
  for (const file of await readdir(folder)) {
    if (!/^\d+_\d+\.png$/.test(file)) continue;
    const { data } = PNG.sync.read(await readFile(`${folder}/${file}`));
    const heights = new Float32Array(TILE * TILE);
    for (let i = 0; i < heights.length; i++) heights[i] = data[i * 4] * 256 + data[i * 4 + 1] + data[i * 4 + 2] / 256 - 32768;
    tiles.set(file.slice(0, -4), heights);
  }
  const at = (px, py) => {
    const tile = tiles.get(`${Math.floor(px / TILE)}_${Math.floor(py / TILE)}`);
    if (!tile) throw new Error(`No height tile for pixel ${px}, ${py}`);
    return tile[(py % TILE) * TILE + (px % TILE)];
  };
  return (lat, lon) => {
    const u = ((lon + 180) / 360) * WORLD - 0.5;
    const v = ((1 - Math.asinh(Math.tan((lat * Math.PI) / 180)) / Math.PI) / 2) * WORLD - 0.5;
    const [i, j] = [Math.floor(u), Math.floor(v)];
    const [s, t] = [u - i, v - j];
    return (at(i, j) * (1 - s) + at(i + 1, j) * s) * (1 - t) + (at(i, j + 1) * (1 - s) + at(i + 1, j + 1) * s) * t;
  };
}

/** A grid of heights over the bounds. Between the grid's points the ground is two flat triangles a square. */
export class Grid {
  constructor({ minX, minZ, maxX, maxZ }, step = STEP) {
    this.x = minX;
    this.z = minZ;
    this.step = step;
    this.across = Math.ceil((maxX - minX) / step) + 1;
    this.down = Math.ceil((maxZ - minZ) / step) + 1;
    this.heights = new Float32Array(this.across * this.down);
  }
  /** Each square is cut from its north-west to its south-east corner. */
  at(x, z) {
    const u = Math.max(0, Math.min(this.across - 1.001, (x - this.x) / this.step));
    const v = Math.max(0, Math.min(this.down - 1.001, (z - this.z) / this.step));
    const [i, j] = [Math.floor(u), Math.floor(v)];
    const [s, t] = [u - i, v - j];
    const n = j * this.across + i;
    const [a, d] = [this.heights[n], this.heights[n + this.across + 1]];
    return s > t ? a + (this.heights[n + 1] - a) * s + (d - this.heights[n + 1]) * t : a + (d - this.heights[n + this.across]) * s + (this.heights[n + this.across] - a) * t;
  }
  /** Calls visit(n, x, z) for the grid's points in a box. */
  each([x0, z0, x1, z1], visit) {
    for (let j = Math.max(0, Math.ceil((z0 - this.z) / this.step)); j <= Math.min(this.down - 1, Math.floor((z1 - this.z) / this.step)); j++) {
      for (let i = Math.max(0, Math.ceil((x0 - this.x) / this.step)); i <= Math.min(this.across - 1, Math.floor((x1 - this.x) / this.step)); i++) {
        visit(j * this.across + i, this.x + i * this.step, this.z + j * this.step);
      }
    }
  }
}

const boxOf = (points, more = 0) => [
  Math.min(...points.map((p) => p[0])) - more, Math.min(...points.map((p) => p[1])) - more,
  Math.max(...points.map((p) => p[0])) + more, Math.max(...points.map((p) => p[1])) + more,
];
const lengthOf = (a, b) => Math.hypot(b[0] - a[0], b[1] - a[1]);
const round = (n) => Math.round(n * 100) / 100 + 0;

/** Where a point falls on a straight: { t from 0 to 1, distance }. */
function onStraight([x, z], [ax, az], [bx, bz]) {
  const [dx, dz] = [bx - ax, bz - az];
  const t = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz || 1)));
  return { t, distance: Math.hypot(x - ax - t * dx, z - az - t * dz) };
}

/** Adds points so that no straight is longer than `most`. */
export function subdivide(points, most) {
  const out = [points[0]];
  points.slice(1).forEach((b, i) => {
    const a = points[i];
    const n = Math.ceil(lengthOf(a, b) / most);
    for (let k = 1; k < n; k++) out.push([round(a[0] + ((b[0] - a[0]) * k) / n), round(a[1] + ((b[1] - a[1]) * k) / n)]);
    out.push(b);
  });
  return out;
}

const isRiver = ({ osm, name }) => osm === 'way/164062056' || name === 'New Cut';

/**
 * Works out the ground for a map. `measured(x, z)` gives a height. Sets `level` on each water shape and
 * `tidal` on rivers, adds `heights` to roads on bridges (one for each point), and returns the grid.
 */
export function layGround(map, measured) {
  const grid = new Grid(map.bounds);
  const { heights } = grid;
  const count = heights.length;
  grid.each([-Infinity, -Infinity, Infinity, Infinity], (n, x, z) => {
    let sum = 0;
    for (const dx of [-1.5, 0, 1.5]) for (const dz of [-1.5, 0, 1.5]) sum += measured(x + dx, z + dz);
    heights[n] = sum / 9;
  });
  measuredWater(map, measured);
  fillDocks(map, grid);

  // Streets are level from side to side, and even along their length.
  const ground = map.roads.filter((r) => !r.bridge);
  const reach = (r) => r.width / 2 + STEP * 1.5;
  const fade = 6;
  const sum = new Float64Array(count);
  const weight = new Float64Array(count);
  const share = new Float32Array(count);
  const lines = [...ground.map((r) => ({ points: r.points, reach: reach(r), r })), ...map.roads.filter((r) => r.bridge).map((r) => ({ points: r.points, reach: 0, r }))];
  const dock = map.water.filter((w) => !w.tidal);
  // By a dock the measured ground may be the water, so there the quay's height is used.
  const inDock = (x, z) => dock.some((w) => x > w.box[0] - 9 && x < w.box[2] + 9 && z > w.box[1] - 9 && z < w.box[3] + 9 && (pointInRing([x, z], w.outer) || rimNear(w, x, z, 9)));
  const atBridge = new Set(map.roads.filter((r) => r.bridge).flatMap((r) => [r.from, r.to]));
  for (const line of lines) {
    if (!line.reach) continue;
    const points = subdivide(line.points, 4);
    let ys = points.map(([x, z]) => (inDock(x, z) ? grid.at(x, z) : measured(x, z)));
    // The ground has often started to fall away before a bridge begins, but the road has not.
    const back = Math.min(3, ys.length - 1);
    if (atBridge.has(line.r.from)) for (let i = 0; i < back; i++) ys[i] = ys[back];
    if (atBridge.has(line.r.to)) for (let i = 0; i < back; i++) ys[ys.length - 1 - i] = ys[ys.length - 1 - back];
    for (let pass = 0; pass < 200; pass++) {
      for (let i = 1; i < ys.length; i++) {
        const over = Math.abs(ys[i] - ys[i - 1]) - STEEPEST * lengthOf(points[i], points[i - 1]);
        if (over <= 0) continue;
        const way = Math.sign(ys[i] - ys[i - 1]);
        ys[i] -= (way * over) / 2;
        ys[i - 1] += (way * over) / 2;
      }
    }
    // An average over about 20 m, but the ends stay put so that roads still meet.
    for (let pass = 0; pass < 6; pass++) ys = ys.map((y, i) => (i && i < ys.length - 1 ? (ys[i - 1] + 2 * y + ys[i + 1]) / 4 : y));
    for (let i = 1; i < points.length; i++) {
      const [a, b] = [points[i - 1], points[i]];
      grid.each(boxOf([a, b], line.reach + fade), (n, x, z) => {
        const { t, distance } = onStraight([x, z], a, b);
        if (distance > line.reach + fade) return;
        const w = 1 / (0.5 + distance) ** 4;
        sum[n] += w * (ys[i - 1] + (ys[i] - ys[i - 1]) * t);
        weight[n] += w;
        share[n] = Math.max(share[n], Math.min(1, (line.reach + fade - distance) / fade));
      });
    }
  }
  for (let n = 0; n < count; n++) if (weight[n]) heights[n] += (sum[n] / weight[n] - heights[n]) * share[n];

  raiseBridges(map, grid);
  for (const w of map.water) delete w.box;
  return grid;
}

function measuredWater(map, measured) {
  for (const w of map.water) {
    w.box = boxOf(w.outer);
    const edge = subdivide(w.outer, 10).map(([x, z]) => measured(x, z)).sort((a, b) => a - b);
    w.tidal = isRiver(w);
    // The Avon rises and falls by many metres; this is about half tide.
    if (w.tidal) w.level = 4.2;
    w.edge = edge;
  }
  const harbour = map.water.find((w) => w.name === 'Floating Harbour');
  for (const w of map.water) {
    if (w.tidal) continue;
    const low = w.edge[Math.floor(w.edge.length * 0.5)];
    const joined = harbour && low < 8.4 && ringArea(w.outer) > 250;
    w.level = joined ? 6.4 : round(w.edge[Math.floor(w.edge.length * 0.1)] - 0.35);
  }
  for (const w of map.water) delete w.edge;
}

/** Carries the height of the quays out over the docks, so that the edge of the water is a wall, not a slope. */
function fillDocks(map, grid) {
  const { heights, across } = grid;
  const unknown = new Set();
  for (const w of map.water) {
    if (w.tidal) continue;
    const rim = [...w.outer, w.outer[0]];
    grid.each([w.box[0] - 4, w.box[1] - 4, w.box[2] + 4, w.box[3] + 4], (n, x, z) => {
      if (pointInRing([x, z], w.outer) || rim.slice(1).some((b, i) => onStraight([x, z], rim[i], b).distance < 3.5)) unknown.add(n);
    });
    w.floor = w.level + QUAY_DROP;
  }
  const known = (n) => n >= 0 && n < heights.length && !unknown.has(n);
  let ring = [...unknown].filter((n) => [n - 1, n + 1, n - across, n + across].some(known));
  while (ring.length) {
    const found = ring.map((n) => {
      const near = [n - 1, n + 1, n - across, n + across, n - across - 1, n - across + 1, n + across - 1, n + across + 1].filter(known);
      return near.reduce((s, m) => s + heights[m], 0) / near.length;
    });
    ring.forEach((n, i) => (heights[n] = found[i]));
    ring.forEach((n) => unknown.delete(n));
    ring = [...new Set(ring.flatMap((n) => [n - 1, n + 1, n - across, n + across]))].filter((n) => unknown.has(n));
  }
  // The quays stand clear of the water everywhere.
  for (const w of map.water) {
    if (w.tidal) continue;
    if (w.level > 6.39 && w.level < 6.41) grid.each([w.box[0] - 4, w.box[1] - 4, w.box[2] + 4, w.box[3] + 4], (n, x, z) => {
      if (heights[n] < w.floor && (pointInRing([x, z], w.outer) || rimNear(w, x, z))) heights[n] = w.floor;
    });
    delete w.floor;
  }
}
const rimNear = (w, x, z, reach = 6) => w.outer.some((a, i) => onStraight([x, z], a, w.outer[(i + 1) % w.outer.length]).distance < reach);

/** Where two straights cross, as shares of each, or null. */
function crossing([ax, az], [bx, bz], [cx, cz], [dx, dz]) {
  const d = (bx - ax) * (dz - cz) - (bz - az) * (dx - cx);
  if (Math.abs(d) < 1e-9) return null;
  const s = ((cx - ax) * (dz - cz) - (cz - az) * (dx - cx)) / d;
  const t = ((cx - ax) * (bz - az) - (cz - az) * (bx - ax)) / d;
  return s >= 0 && s <= 1 && t >= 0 && t <= 1 ? [s, t] : null;
}

/**
 * Gives each road on a bridge a height for each of its points. A deck is a string pulled tight between the
 * ground at its ends, pushed up by the roads and water it has to clear.
 */
function raiseBridges(map, grid) {
  const bridges = map.roads.filter((r) => r.bridge);
  for (const r of bridges) r.points = subdivide(r.points, 5);
  const touching = new Map();
  for (const r of map.roads) for (const n of [r.from, r.to]) touching.set(n, [...(touching.get(n) ?? []), r]);

  // One entry for each point; roads that meet share the entry at their node.
  const spots = [];
  const atNode = new Map();
  const spot = (x, z, layer) => spots.push({ x, z, layer, y: 0, low: -Infinity, near: [], fixed: false }) - 1;
  for (const r of bridges) {
    r.spots = r.points.map(([x, z], i) => {
      const node = i === 0 ? r.from : i === r.points.length - 1 ? r.to : null;
      if (node === null) return spot(x, z, r.layer);
      if (!atNode.has(node)) {
        const id = spot(x, z, r.layer);
        atNode.set(node, id);
        const land = touching.get(node).filter((other) => !other.bridge);
        if (land.length || map.nodes[node].edge) {
          // Measure a little way back from the edge, where the ground has not started to fall away.
          const back = land.map((other) => {
            const line = subdivide(other.from === node ? other.points : [...other.points].reverse(), 4);
            return Math.max(...line.slice(0, 3).map(([px, pz]) => grid.at(px, pz)));
          });
          spots[id].fixed = true;
          spots[id].y = back.length ? Math.max(...back) : NaN;
        }
      }
      return atNode.get(node);
    });
    r.spots.slice(1).forEach((b, i) => {
      const a = r.spots[i];
      const long = Math.max(0.1, lengthOf(r.points[i], r.points[i + 1]));
      spots[a].near.push([b, long]);
      spots[b].near.push([a, long]);
    });
  }
  // A bridge cut off by the edge of the map stays at the height it had there.
  const fixed = spots.filter((s) => s.fixed && !Number.isNaN(s.y));
  for (const s of spots) if (s.fixed && Number.isNaN(s.y)) s.fixed = false;
  for (const s of spots) if (!s.fixed) s.y = nearestOf(fixed, s)?.y ?? grid.at(s.x, s.z);

  // What passes under what.
  const over = [];
  for (const r of bridges) {
    const box = boxOf(r.points);
    for (const other of map.roads) {
      if (other === r || other.cars === 'none' || [other.from, other.to].some((n) => n === r.from || n === r.to)) continue;
      if (other.bridge && (other.layer > r.layer || (other.layer === r.layer && other.id >= r.id))) continue;
      other.box ??= boxOf(other.points);
      if (other.box[0] > box[2] || other.box[2] < box[0] || other.box[1] > box[3] || other.box[3] < box[1]) continue;
      for (let i = 1; i < r.points.length; i++) {
        for (let k = 1; k < other.points.length; k++) {
          const hit = crossing(r.points[i - 1], r.points[i], other.points[k - 1], other.points[k]);
          if (!hit) continue;
          const [x, z] = [r.points[i - 1][0] + (r.points[i][0] - r.points[i - 1][0]) * hit[0], r.points[i - 1][1] + (r.points[i][1] - r.points[i - 1][1]) * hit[0]];
          over.push({ spots: [r.spots[i - 1], r.spots[i]], under: other.bridge ? [other.spots[k - 1], other.spots[k]] : null, ground: grid.at(x, z), upper: r.name, lower: other.name, x, z });
        }
      }
    }
  }
  for (const r of map.roads) delete r.box;
  const settle = () => {
    for (let pass = 0; pass < 4000; pass++) {
      let moved = 0;
      for (const s of spots) {
        if (s.fixed) continue;
        let [total, by] = [0, 0];
        for (const [id, long] of s.near) {
          total += spots[id].y / long;
          by += 1 / long;
        }
        const y = Math.max(s.low, total / by);
        moved = Math.max(moved, Math.abs(y - s.y));
        s.y += (y - s.y) * 1.6;
        if (s.y < s.low) s.y = s.low;
      }
      if (moved < 0.002) break;
    }
  };
  settle();
  for (let round = 0; round < 4; round++) {
    for (const o of over) {
      const under = o.under ? Math.max(...o.under.map((id) => spots[id].y)) : o.ground;
      for (const id of o.spots) spots[id].low = Math.max(spots[id].low, under + CLEAR);
    }
    settle();
  }
  // Round off the kinks.
  for (let pass = 0; pass < 12; pass++) {
    const next = spots.map((s) => (s.fixed || !s.near.length ? s.y : (s.y + s.near.reduce((sum, [id]) => sum + spots[id].y, 0) / s.near.length) / 2));
    spots.forEach((s, i) => (s.y = next[i]));
  }
  for (const r of bridges) {
    r.heights = r.spots.map((id) => round(spots[id].y));
    delete r.spots;
  }
  // Ground that would stick up through a deck is dug away.
  for (const r of bridges) {
    const ends = [r.points[0], r.points.at(-1)].filter((_, i) => touching.get(i ? r.to : r.from).some((other) => !other.bridge));
    for (let i = 1; i < r.points.length; i++) {
      grid.each(boxOf([r.points[i - 1], r.points[i]], r.width / 2 + STEP * 1.5), (n, x, z) => {
        const { t, distance } = onStraight([x, z], r.points[i - 1], r.points[i]);
        if (distance > r.width / 2 + STEP * 1.5 || ends.some((e) => lengthOf(e, [x, z]) < STEP * 1.5 + 1)) return;
        const deck = r.heights[i - 1] + (r.heights[i] - r.heights[i - 1]) * t;
        grid.heights[n] = Math.min(grid.heights[n], deck - 0.5);
      });
    }
  }
  map.crossings = over;
}

const nearestOf = (list, { x, z }) => list.reduce((best, s) => (!best || Math.hypot(s.x - x, s.z - z) < Math.hypot(best.x - x, best.z - z) ? s : best), null);
