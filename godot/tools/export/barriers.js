// What keeps cars out of the docks, off the cliffs and on the map. Whatever stops a car can be seen: a stone
// edge along each quay, railings along the top of a cliff, and fences and closed roads at the edge of the map.
import * as THREE from 'three';
import { insideShape } from '@game/chase/collision.js';
import { Beams } from './bridges.js';

const CLIFF = 0.9; // metres up for each metre along; cars may drive on anything less steep
const TALL = 8; // metres from top to bottom before a steep place counts as a cliff
const PAVEMENT = 4; // metres beside a road that are always left open

/** Returns `rails`, lines [ax, az, bx, bz] that stop cars, and `group` with what is seen of them. */
export function buildBarriers(map, land, roads) {
  const rails = [];
  const stone = new Beams(), iron = new Beams(), wood = new Beams(), red = new Beams(), white = new Beams();
  // Where a road crosses low over something, its own parapets take over.
  const low = (x, z) => land.decksAt(x, z).some(({ deck, y, off }) => !deck.footbridge && off < 1 && y - land.at(x, z) <= 3);
  // Where a bridge sets off from the top of a cliff, cars must be able to drive on to it.
  const setsOff = (x, z) => land.decksAt(x, z).some(({ deck, off }) => !deck.footbridge && off < 1 && [0, -1].some((end) => Math.hypot(deck.points.at(end)[0] - x, deck.points.at(end)[1] - z) < 28));
  const nearRoad = (x, z, margin) => roads.near(x, z, margin).some(({ road }) => !road.heights);
  const inHouse = shapesAt(map.buildings);
  const lines = linesAt(map.detail.paths), squares = shapesAt(map.detail.pathAreas);
  const onPath = (x, z) => lines(x, z) || squares(x, z);

  /** Cuts a line into the stretches that are not open, in steps of about a metre. */
  const along = ([ax, az], [bx, bz], open, keep) => {
    const steps = Math.max(1, Math.ceil(Math.hypot(bx - ax, bz - az)));
    const at = (i) => [ax + ((bx - ax) * i) / steps, az + ((bz - az) * i) / steps];
    let from = null;
    for (let i = 0; i <= steps; i++) {
      const good = i < steps && !open(...at(i + 0.5));
      if (good && from === null) from = i;
      if (!good && from !== null) {
        keep(at(from), at(i));
        from = null;
      }
    }
  };
  const stop = (a, b) => rails.push([...a, ...b]);
  const place = ([x, z], up) => [x, land.at(x, z) + up, z];
  /** Rails on posts, following the ground. */
  const fence = (beams, a, b, heights, gap, half) => {
    const n = Math.max(1, Math.round(Math.hypot(b[0] - a[0], b[1] - a[1]) / gap));
    const at = (i) => [a[0] + ((b[0] - a[0]) * i) / n, a[1] + ((b[1] - a[1]) * i) / n];
    for (let i = 0; i < n; i++) {
      for (const up of heights) beams.bar(place(at(i), up), place(at(i + 1), up), half, half * 2.2);
      beams.post(place(at(i), -0.3), heights[0] + 0.36, half * 1.5);
    }
    beams.post(place(b, -0.3), heights[0] + 0.36, half * 1.5);
  };

  for (const { outer, holes = [], tidal } of map.water) {
    for (const ring of [outer, ...holes]) {
      ring.forEach((p, i) => along(p, ring[(i + 1) % ring.length], (x, z) => nearRoad(x, z, 1) || low(x, z), (a, b) => {
        stop(a, b);
        // The river's own water is plain to see at the foot of its banks.
        if (!tidal) stone.bar(place(a, 0.34), place(b, 0.34), 0.17, 0.7, true);
      }));
    }
  }

  for (const { line: [a, b], top } of cliffEdges(land)) {
    along(a, b, (x, z) => nearRoad(x, z, PAVEMENT) || low(x, z) || setsOff(x, z) || onPath(x, z) || inHouse(x, z), (c, d) => {
      stop(c, d);
      // At the foot of a cliff the rock itself is in the way.
      if (top) fence(iron, c, d, [1.15, 0.7, 0.3], 2.4, 0.025);
    });
  }

  const corners = map.outline;
  const wet = (x, z) => map.water.some((w) => insideShape(x, z, w));
  corners.forEach((a, i) => along(a, corners[(i + 1) % corners.length], (x, z) => roads.near(x, z, 2.2).length || wet(x, z) || inHouse(x, z), (c, d) => fence(wood, c, d, [1.2, 0.8, 0.4], 3, 0.045)));
  for (const { points, width, cars, heights, from: first, to: last } of map.roads) {
    if (cars === 'none') continue;
    for (const end of [0, -1]) {
      if (!map.nodes[end ? last : first].edge) continue;
      const [x, z] = points.at(end);
      const [ux, uz] = edgeAt(corners, x, z);
      const [nx, nz] = points.at(end ? -2 : 1);
      // Red and white blocks from one pavement to the other, along the edge of the map even if the road meets it askew.
      const across = Math.abs((nx - x) * uz - (nz - z) * ux) / (Math.hypot(nx - x, nz - z) || 1);
      const count = Math.ceil((width + 4.4) / Math.max(0.35, across) / 1.5);
      for (let n = 0; n < count; n++) {
        const from = (n - count / 2) * 1.5;
        const block = (off) => {
          const [px, pz] = [x + ux * off, z + uz * off];
          return [px, (heights ? heights.at(end) : land.at(px, pz)) + 0.95, pz];
        };
        (n % 2 ? white : red).bar(block(from + 0.04), block(from + 1.46), 0.2, 1, true);
      }
    }
  }

  const group = new THREE.Group();
  for (const [beams, color, roughness, metalness] of [[stone, 0x77716a, 0.85, 0], [iron, 0x23282a, 0.5, 0.5], [wood, 0x4d4236, 0.9, 0], [red, 0xa51d14, 0.5, 0], [white, 0xc9c8c2, 0.5, 0]]) {
    if (beams.position.length) group.add(new THREE.Mesh(beams.geometry(), new THREE.MeshStandardMaterial({ color, roughness, metalness, side: THREE.DoubleSide })));
  }
  return { rails, group };
}

/** Which way the edge of the map runs at a place on it. */
function edgeAt(corners, x, z) {
  let best = [Infinity, 1, 0];
  corners.forEach(([ax, az], i) => {
    const [bx, bz] = corners[(i + 1) % corners.length];
    const long = Math.hypot(bx - ax, bz - az);
    const t = Math.max(0, Math.min(1, ((x - ax) * (bx - ax) + (z - az) * (bz - az)) / long ** 2));
    const off = Math.hypot(x - ax - t * (bx - ax), z - az - t * (bz - az));
    if (off < best[0]) best = [off, (bx - ax) / long, (bz - az) / long];
  });
  return best.slice(1);
}

/** The outline of every cliff, as { line, top }: `top` is true along the upper side. */
function cliffEdges(land) {
  const { across, down, step } = land;
  const middle = (n) => [land.x + ((n % across) + 0.5) * step, land.z + (Math.floor(n / across) + 0.5) * step];
  const steep = new Uint8Array(across * down);
  for (let j = 0; j < down - 1; j++) for (let i = 0; i < across - 1; i++) if (land.slope(...middle(j * across + i)) > CLIFF) steep[j * across + i] = 1;
  const seen = new Uint8Array(across * down);
  for (let n = 0; n < steep.length; n++) {
    if (!steep[n] || seen[n]) continue;
    const patch = [n];
    seen[n] = 1;
    for (const m of patch) for (const o of [m - 1, m + 1, m - across, m + across]) if (steep[o] && !seen[o]) {
      seen[o] = 1;
      patch.push(o);
    }
    const ys = patch.map((m) => land.at(...middle(m)));
    if (ys.reduce((a, b) => Math.max(a, b)) - ys.reduce((a, b) => Math.min(a, b)) < TALL) for (const m of patch) steep[m] = 0;
  }
  const edges = [];
  const meets = new Map(); // corner of the grid to the corners it is joined to
  const join = (a, b) => meets.set(a, [...(meets.get(a) ?? []), b]);
  for (let j = 1; j < down - 1; j++) {
    for (let i = 1; i < across - 1; i++) {
      const n = j * across + i;
      for (const [o, end] of [[n - across, n + 1], [n - 1, n + across]]) {
        if (steep[n] === steep[o]) continue;
        const [cliff, flat] = steep[n] ? [n, o] : [o, n];
        edges.push([n, end, land.at(...middle(flat)) > land.at(...middle(cliff))]);
        join(n, end);
        join(end, n);
      }
    }
  }
  // The outline goes in steps along the grid; drawing each corner in between its neighbours straightens it.
  const at = (n) => {
    const p = [land.x + (n % across) * step, land.z + Math.floor(n / across) * step];
    const others = meets.get(n);
    if (others.length !== 2) return p;
    return p.map((v, k) => v / 2 + others.reduce((sum, o) => sum + (k ? land.z + Math.floor(o / across) * step : land.x + (o % across) * step), 0) / 4);
  };
  return edges.map(([a, b, top]) => ({ line: [at(a), at(b)], top }));
}

const CELL = 24;
function cellsOf(list, boxes, more = 0) {
  const cells = new Map();
  list.forEach((thing, n) => {
    const xs = boxes(thing).map((p) => p[0]), zs = boxes(thing).map((p) => p[1]);
    for (let x = Math.floor((Math.min(...xs) - more) / CELL); x <= Math.floor((Math.max(...xs) + more) / CELL); x++) {
      for (let z = Math.floor((Math.min(...zs) - more) / CELL); z <= Math.floor((Math.max(...zs) + more) / CELL); z++) {
        const key = `${x}_${z}`;
        if (!cells.has(key)) cells.set(key, []);
        cells.get(key).push(list[n]);
      }
    }
  });
  return (x, z) => cells.get(`${Math.floor(x / CELL)}_${Math.floor(z / CELL)}`) ?? [];
}

function shapesAt(shapes) {
  const near = cellsOf(shapes, (s) => s.outer);
  return (x, z) => near(x, z).some((s) => insideShape(x, z, s));
}

/** Whether a place is on one of some paths. */
function linesAt(paths) {
  const pieces = paths.flatMap(({ points, width = 2 }) => points.slice(1).map((b, i) => ({ ends: [points[i], b], reach: width / 2 + 0.4 })));
  const near = cellsOf(pieces, (p) => p.ends, 3);
  return (x, z) => near(x, z).some(({ ends: [[ax, az], [bx, bz]], reach }) => {
    const [dx, dz] = [bx - ax, bz - az];
    const t = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz || 1)));
    return Math.hypot(x - ax - t * dx, z - az - t * dz) < reach;
  });
}
