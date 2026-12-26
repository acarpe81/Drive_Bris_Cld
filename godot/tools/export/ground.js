// Everything that lies on the hills: streets, pavements, kerbs, painted lines, gardens, grass, woods and water.
//
// Each road is a stack of ribbons, wide to narrow, as in src/world/ground.js: where two roads meet, the
// upper ribbons of one cover the lower ribbons of the other, so kerbs and lines stop at junctions by themselves.
// Every ribbon is cut along the grid of the ground, so that the stack can lie millimetres apart on a slope.
import * as THREE from 'three';
import clipping from 'polygon-clipping';
import { insideShape } from '@game/chase/collision.js';
import { BLOCK, Sheet, cutToGrid } from './land.js';

const LAYER = 0.006; // height between ribbons
const TILE = 160; // metres: tiles out of sight cost nothing
export const PAVEMENT = 2.3; // metres from the kerb to a front garden
const BEYOND = 700; // carries the ground on into the haze
const BUSY = new Set(['trunk', 'primary', 'secondary', 'tertiary', 'trunk_link', 'primary_link', 'tertiary_link']);

const NONE = 0, EDGE = 1, INSIDE = 2;

/**
 * Says at a place which way a road runs and how far the place is from its middle, as one number for ground.gdshader:
 * 64 for each 1/256 of a half turn, and the metres plus 32. It is 0 off the roads.
 */
export function alongside([ax, az], [ux, uz]) {
  const turn = Math.round((((Math.atan2(uz, ux) / Math.PI) % 1) + 1) * 256) % 256;
  // The way the number says, which may be backwards.
  const [dx, dz] = [Math.cos((turn * Math.PI) / 256), Math.sin((turn * Math.PI) / 256)];
  return (x, z) => turn * 64 + 32 + Math.max(-31, Math.min(31, (z - az) * dx - (x - ax) * dz));
}

/** The outlines [[x, z], ...] that make up a strip along a road, `extra` metres wider than it. Each has its `value`, from alongside. */
export function ribbon({ points, width }, extra = 0, ends = true) {
  const half = width / 2 + extra;
  const out = [];
  const lines = [];
  const add = (outline, { value }) => out.push(Object.assign(outline, { value }));
  for (let i = 1; i < points.length; i++) {
    const [ax, az] = points[i - 1], [bx, bz] = points[i];
    const long = Math.hypot(bx - ax, bz - az);
    if (long < 1e-3) continue;
    lines.push({ value: alongside(points[i - 1], [(bx - ax) / long, (bz - az) / long]), a: points[i - 1], b: points[i], sx: (-(bz - az) / long) * half, sz: ((bx - ax) / long) * half });
  }
  lines.forEach((line, i) => {
    const { a, b, sx, sz } = line;
    add([[a[0] - sx, a[1] - sz], [a[0] + sx, a[1] + sz], [b[0] + sx, b[1] + sz], [b[0] - sx, b[1] - sz]], line);
    const next = lines[i + 1];
    if (next && Math.abs(sx * next.sz - sz * next.sx) > half * half * 0.01) {
      // Fill the outside of the bend.
      const out_ = sx * next.sz - sz * next.sx > 0 ? -1 : 1;
      const [p, q] = [[b[0] + sx * out_, b[1] + sz * out_], [b[0] + next.sx * out_, b[1] + next.sz * out_]];
      const [mx, mz] = [sx + next.sx, sz + next.sz];
      const m = Math.hypot(mx, mz);
      add(m > half * 0.2 ? [b, p, [b[0] + (mx / m) * half * out_, b[1] + (mz / m) * half * out_], q] : [b, p, q], line);
    }
  });
  if (ends && lines.length) {
    const cap = ([x, z], line, way) => {
      const { sx, sz } = line;
      // From one side round to the other, away from the road.
      const round = [];
      for (let k = 0; k <= 6; k++) {
        const [c, s] = [Math.cos((k * Math.PI) / 6), Math.sin((k * Math.PI) / 6) * way];
        round.push([x + sx * c + sz * s, z + sz * c - sx * s]);
      }
      add(round, line);
    };
    const [first, last] = [lines[0], lines.at(-1)];
    cap(first.a, first, -1);
    cap(last.b, last, 1);
  }
  return out;
}

const boxOf = (ring) => ring.reduce(([a, b, c, d], [x, z]) => [Math.min(a, x), Math.min(b, z), Math.max(c, x), Math.max(d, z)], [Infinity, Infinity, -Infinity, -Infinity]);

/** The triangles of a shape with holes. */
export function triangles({ outer, holes = [] }) {
  const rings = [outer, ...holes].map((ring) => ring.map(([x, z]) => new THREE.Vector2(x, z)));
  const all = rings.flat();
  return THREE.ShapeUtils.triangulateShape(rings[0], rings.slice(1)).map((t) => t.map((i) => [all[i].x, all[i].y]));
}

/** Dashes down the middle of two-way streets, kept clear of the junctions. */
function centreDashes(roads) {
  const dashes = [];
  for (const { points, width, oneway, heights } of roads) {
    if (oneway || width < 5.4) continue;
    const lengths = points.slice(1).map(([x, z], i) => Math.hypot(x - points[i][0], z - points[i][1]));
    const total = lengths.reduce((a, b) => a + b, 0);
    const at = (d) => {
      let i = 0;
      while (i < lengths.length - 1 && d > lengths[i]) d -= lengths[i++];
      const t = lengths[i] ? d / lengths[i] : 0;
      const mix = (a, b) => a + (b - a) * t;
      return { point: [mix(points[i][0], points[i + 1][0]), mix(points[i][1], points[i + 1][1])], height: heights && mix(heights[i], heights[i + 1]) };
    };
    for (let d = 7; d + 2 < total - 7; d += 6) {
      const [a, b] = [at(d), at(d + 2)];
      dashes.push({ points: [a.point, b.point], width: 0.1, heights: heights && [a.height, b.height] });
    }
  }
  return dashes;
}

const outlineOf = (shapes, width) => shapes.flatMap(({ outer, holes = [] }) => [outer, ...holes].map((ring) => ({ points: [...ring, ring[0]], width })));

/** The painted lines down both sides of each car park bay. */
const bayLines = (bays) =>
  bays.flatMap(({ x, z, turn }) => {
    const [cos, sin] = [Math.cos(turn), Math.sin(turn)];
    return [-1.325, 1.325].map((a) => ({ points: [-2.4, 2.4].map((b) => [x + a * cos + b * sin, z - a * sin + b * cos]), width: 0.1 }));
  });

/** Which squares of the ground a dock's edge runs through, and which are all water. */
function findDocks(land) {
  const { across, down, step, x: x0, z: z0 } = land;
  const kind = new Uint8Array(across * down);
  const near = new Map();
  for (const dock of land.docks) {
    const rings = [dock.outer, ...(dock.holes ?? [])];
    const edge = new Set();
    for (const ring of rings) {
      ring.forEach(([ax, az], n) => {
        const [bx, bz] = ring[(n + 1) % ring.length];
        const steps = Math.max(1, Math.ceil(Math.hypot(bx - ax, bz - az) / 0.5));
        for (let k = 0; k <= steps; k++) {
          const i = Math.floor((ax + ((bx - ax) * k) / steps - x0) / step), j = Math.floor((az + ((bz - az) * k) / steps - z0) / step);
          if (i >= 0 && j >= 0 && i < across - 1 && j < down - 1) edge.add(j * across + i);
        }
      });
    }
    for (const n of edge) {
      kind[n] = EDGE;
      near.set(n, [...(near.get(n) ?? []), rings]);
    }
    const [ax, az, bx, bz] = boxOf(dock.outer);
    for (let j = Math.max(0, Math.floor((az - z0) / step)); j <= Math.min(down - 2, Math.floor((bz - z0) / step)); j++) {
      for (let i = Math.max(0, Math.floor((ax - x0) / step)); i <= Math.min(across - 2, Math.floor((bx - x0) / step)); i++) {
        const n = j * across + i;
        if (kind[n] === NONE && insideShape(x0 + (i + 0.5) * step, z0 + (j + 0.5) * step, dock)) kind[n] = INSIDE;
      }
    }
  }
  return { kind, near };
}

/** Whether people live along a street and park in it. */
export const isQuiet = (r) => ['residential', 'unclassified', 'living_street'].includes(r.class) && r.cars !== 'none' && r.width >= 5;

/** Whether a street has yellow lines. `core` is the box of the old town. */
export const isLined = (core) => (r) => r.cars !== 'none' && r.class !== 'service' && r.name !== 'Clifton Suspension Bridge'
  && (BUSY.has(r.class) || isInside(core, r.points[0]));
const isInside = (box, [x, z]) => x > box.minX && x < box.maxX && z > box.minZ && z < box.maxZ;

/** `core` is paved from wall to wall. `parking` is the bays from parking.js, and `pavements` the wider pavements from gardens.js. Returns [Sheet]. */
export function layGround(map, land, bays, core, parking, pavements) {
  const { detail } = map;
  const docks = findDocks(land);
  const sheets = [];
  const sheet = (kind) => {
    const made = new Sheet(`ground_${String(sheets.length).padStart(2, '0')}_${kind}`, TILE);
    made.lift = (sheets.length - 14) * LAYER;
    sheets.push(made);
    return made;
  };

  /** Lays convex outlines on the ground. `dry` keeps them out of the docks. */
  const lay = (to, outlines, { dry = false, value = () => 0, lift = to.lift } = {}) => {
    for (const outline of outlines) {
      const at = outline.value ?? value;
      const put = (points) => to.add(points.map(([x, z]) => [x, land.at(x, z) + lift, z, ...land.normal(x, z), at(x, z)]));
      cutToGrid(outline.map(([x, z]) => [x, z, 0]), land, (piece, i, j) => {
        if (!land.seen(i, j)) return;
        const n = j * land.across + i;
        if (!dry || docks.kind[n] === NONE) put(piece);
        else if (docks.kind[n] === EDGE) {
          const left = clipping.difference([[...piece, piece[0]].map(([x, z]) => [x, z])], ...docks.near.get(n).map((rings) => rings.map((ring) => [...ring, ring[0]])));
          for (const rings of left) {
            const [outer, ...holes] = rings.map((ring) => ring.slice(0, -1));
            for (const t of triangles({ outer, holes })) put(t);
          }
        }
      });
    }
  };
  const flatten = (shapes) => shapes.flatMap(triangles);
  const strips = (roads, extra = 0) => roads.flatMap((r) => ribbon(r, extra));

  /** The same ribbons on the bridges, whose roads have heights of their own. */
  const layDecks = (to, roads, extra = 0) => {
    for (const road of roads) {
      const { points, heights, width } = road;
      const half = width / 2 + extra;
      const side = points.map((_, i) => {
        const a = points[Math.max(0, i - 1)], b = points[Math.min(points.length - 1, i + 1)];
        const long = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
        return [(-(b[1] - a[1]) / long) * half, ((b[0] - a[0]) / long) * half];
      });
      for (let i = 1; i < points.length; i++) {
        const corner = (n, way) => [points[n][0] + side[n][0] * way, heights[n] + to.lift, points[n][1] + side[n][1] * way];
        const long = Math.hypot(points[i][0] - points[i - 1][0], points[i][1] - points[i - 1][1]) || 1;
        const rise = (heights[i] - heights[i - 1]) / long;
        const m = Math.hypot(rise, 1);
        const normal = [(-rise * (points[i][0] - points[i - 1][0])) / long / m, 1 / m, (-rise * (points[i][1] - points[i - 1][1])) / long / m];
        const at = alongside(points[i - 1], [(points[i][0] - points[i - 1][0]) / long, (points[i][1] - points[i - 1][1]) / long]);
        to.add([corner(i - 1, -1), corner(i - 1, 1), corner(i, 1), corner(i, -1)].map((p) => [...p, ...normal, at(p[0], p[2])]));
      }
    }
  };

  const { minX, minZ, maxX, maxZ } = map.bounds;
  const onGround = map.roads.filter((r) => !r.heights);
  const onDecks = map.decks.filter((r) => r.cars !== 'none');
  const split = (wanted) => [onGround.filter(wanted), onDecks.filter(wanted)];
  const [cars, carsUp] = split((r) => r.cars !== 'none');
  const [streets, streetsUp] = split((r) => r.cars !== 'none' && r.class !== 'service');
  const inCore = (p) => isInside(core, p);
  const [lined, linedUp] = split(isLined(core));

  // The ground itself. Its value says how much of it is paved.
  const paved = pavedParts(map, land, streets, inCore);
  const base = sheet('land');
  const x1 = land.x + (land.across - 1) * land.step, z1 = land.z + (land.down - 1) * land.step;
  for (let j = 0; j < land.down - 1; j += 32) {
    for (let i = 0; i < land.across - 1; i += 32) {
      const [ax, az] = [land.x + i * land.step, land.z + j * land.step];
      const [bx, bz] = [Math.min(x1, ax + 32 * land.step), Math.min(z1, az + 32 * land.step)];
      lay(base, [[[ax, az], [bx, az], [bx, bz], [ax, bz]]], { dry: true, value: paved });
    }
  }
  // Beyond the map the ground goes on, first roughly and then as it was at the edge of the grid.
  const out = (x, z) => [x, land.at(x, z) + base.lift, z, 0, 1, 0, 0];
  for (let j = 0; j < land.down - 1; j += BLOCK) {
    for (let i = 0; i < land.across - 1; i += BLOCK) {
      if (land.seen(i, j)) continue;
      const [ax, az] = [land.x + i * land.step, land.z + j * land.step];
      const [bx, bz] = [Math.min(x1, ax + BLOCK * land.step), Math.min(z1, az + BLOCK * land.step)];
      base.add([out(ax, az), out(ax, bz), out(bx, bz), out(bx, az)]);
    }
  }
  for (let i = 0; i < land.down - 1; i += 2) {
    const [a, b] = [land.z + i * land.step, Math.min(z1, land.z + (i + 2) * land.step)];
    for (const [p, q] of [[minX - BEYOND, land.x], [x1, maxX + BEYOND]]) base.add([out(p, a), out(p, b), out(q, b), out(q, a)]);
  }
  for (let i = -BEYOND / 10; i < (land.across - 1) / 2 + BEYOND / 10; i++) {
    const [a, b] = [land.x + i * 10, land.x + (i + 1) * 10];
    for (const [p, q] of [[minZ - BEYOND, land.z], [z1, maxZ + BEYOND]]) base.add([out(a, p), out(a, q), out(b, q), out(b, p)]);
  }

  lay(sheet('grass'), flatten(detail.gardens), { dry: true });
  lay(sheet('wood'), flatten(detail.woods), { dry: true });
  lay(sheet('paving'), [...strips(streets, PAVEMENT), ...parking.flatMap((r) => ribbon(r, PAVEMENT - 0.3, false)), ...pavements.flatMap((r) => ribbon(r, 0.1, false))], { dry: true });
  lay(sheet('edging'), strips(outlineOf(detail.grass, 0.3)), { dry: true });
  lay(sheet('grass'), flatten(detail.grass), { dry: true });
  const gravel = sheet('gravel');
  lay(gravel, strips(detail.paths), { dry: true });
  lay(sheet('gravel'), flatten(detail.pathAreas), { dry: true });
  lay(sheet('bed'), flatten(detail.planting), { dry: true });
  lay(sheet('road'), flatten(detail.carParks), { dry: true });
  lay(sheet('paint'), strips(bayLines(bays)), { dry: true });
  // Worn stone along the quayside, and the walls below it.
  const quay = sheet('quay');
  lay(quay, strips(outlineOf(land.docks, 0.5)));
  for (const { outer, holes = [], level } of land.docks) {
    for (const ring of [outer, ...holes]) {
      const turning = ring.reduce((sum, [x, z], i) => sum + x * ring[(i + 1) % ring.length][1] - ring[(i + 1) % ring.length][0] * z, 0);
      const way = turning > 0 === (ring === outer) ? 1 : -1; // to face the water
      ring.forEach(([ax, az], i) => {
        const [bx, bz] = ring[(i + 1) % ring.length];
        const long = Math.hypot(bx - ax, bz - az);
        const steps = Math.ceil(long / 5);
        const [nx, nz] = [(-(bz - az) / long) * way, ((bx - ax) / long) * way];
        for (let k = 0; k < steps; k++) {
          const at = (t, top) => {
            const [x, z] = [ax + (bx - ax) * t, az + (bz - az) * t];
            return [x, top ? Math.max(level, land.at(x, z)) + quay.lift : level - 0.6, z, nx, 0, nz, 0];
          };
          quay.add([at(k / steps, false), at((k + 1) / steps, false), at((k + 1) / steps, true), at(k / steps, true)]);
        }
      });
    }
  }
  lay(sheet('setts'), strips(onGround.filter((r) => r.cars === 'none')), { dry: true });

  const both = (kind, flat, up, extra) => {
    const made = sheet(kind);
    lay(made, strips(flat, extra));
    // The bays share the kerb and the gutter of their street. Their ends are square.
    if (flat === streets) lay(made, parking.flatMap((r) => ribbon(r, extra, false)));
    layDecks(made, up, extra);
  };
  // The footways of the bridges.
  layDecks(sheet('paving'), onDecks, 1.5);
  both('kerb', streets, streetsUp, 0.16);
  both('gutter', streets, streetsUp, 0);
  both('road', cars, carsUp, -0.14);
  lay(sheets.at(-1), parking.flatMap((r) => ribbon(r, -0.14, false)));
  both('paintyellow', lined, linedUp, -0.28);
  both('road', lined, linedUp, -0.35);
  both('paintyellow', lined, linedUp, -0.45);
  both('road', cars, carsUp, -0.52);
  const white = sheet('paint');
  const dashes = centreDashes([...streets, ...streetsUp].filter((r) => r.class !== 'residential' || inCore(r.points[0])));
  lay(white, strips(dashes.filter((d) => !d.heights)));
  layDecks(white, dashes.filter((d) => d.heights));

  // Water lies level. Rivers reach under their banks, which rise out of them.
  const water = sheet('water');
  const coarse = { x: minX - 200, z: minZ - 200, step: 80, across: Math.ceil((maxX - minX + 400) / 80) + 1, down: Math.ceil((maxZ - minZ + 400) / 80) + 1 };
  for (const shape of map.water) {
    const flat = [...triangles(shape), ...(shape.tidal ? strips(outlineOf([shape], 24)) : [])];
    for (const piece of flat) {
      cutToGrid(piece.map(([x, z]) => [x, z, 0]), coarse, (cell) => water.add(cell.map(([x, z]) => [x, shape.level, z, 0, 1, 0, 0])), false);
    }
  }
  sheets.push(contactShade(map, land, sheets.at(-2).lift));
  return sheets;
}

/** Says how much of the ground is paved at a place, 0 to 1: near buildings and streets, but not on a hillside. */
function pavedParts(map, land, streets, inCore) {
  const { across, down, step } = land;
  const share = new Float32Array(across * down);
  const mark = ([ax, az, bx, bz], reach, near) => {
    for (let j = Math.max(0, Math.ceil((az - reach - land.z) / step)); j <= Math.min(down - 1, Math.floor((bz + reach - land.z) / step)); j++) {
      for (let i = Math.max(0, Math.ceil((ax - reach - land.x) / step)); i <= Math.min(across - 1, Math.floor((bx + reach - land.x) / step)); i++) {
        if (near(land.x + i * step, land.z + j * step)) share[j * across + i] = 1;
      }
    }
  };
  for (const { outer } of map.buildings) mark(boxOf(outer), 7, () => true);
  for (const { points, width } of streets) {
    for (let k = 1; k < points.length; k++) {
      const [ax, az] = points[k - 1], [bx, bz] = points[k];
      const reach = width / 2 + 3.5;
      mark(boxOf([points[k - 1], points[k]]), reach, (x, z) => {
        const t = Math.max(0, Math.min(1, ((x - ax) * (bx - ax) + (z - az) * (bz - az)) / ((bx - ax) ** 2 + (bz - az) ** 2 || 1)));
        return Math.hypot(x - ax - t * (bx - ax), z - az - t * (bz - az)) < reach;
      });
    }
  }
  for (let j = 0; j < down; j++) {
    for (let i = 0; i < across; i++) {
      const [x, z, n] = [land.x + i * step, land.z + j * step, j * across + i];
      if (inCore([x, z])) share[n] = 1;
      if (share[n]) share[n] *= Math.max(0, Math.min(1, (0.42 - land.slope(x, z)) / 0.12));
    }
  }
  return (x, z) => {
    const u = Math.max(0, Math.min(across - 1.0001, (x - land.x) / step)), v = Math.max(0, Math.min(down - 1.0001, (z - land.z) / step));
    const i = Math.floor(u), j = Math.floor(v), s = u - i, t = v - j, n = j * across + i;
    return (share[n] * (1 - s) + share[n + 1] * s) * (1 - t) + (share[n + across] * (1 - s) + share[n + across + 1] * s) * t;
  };
}

/** A dark, soft strip on the ground along the foot of every wall. Its value is how dark. */
function contactShade({ buildings }, land, lift) {
  const sheet = new Sheet('ground_99_contact', TILE);
  const reach = 1.7;
  for (const { outer, holes = [], ship } of buildings) {
    if (ship) continue;
    for (const ring of [outer, ...holes]) {
      const area = ring.reduce((sum, [x, z], i) => sum + x * ring[(i + 1) % ring.length][1] - ring[(i + 1) % ring.length][0] * z, 0);
      const out = (area > 0 ? 1 : -1) * (ring === outer ? 1 : -1);
      ring.forEach(([ax, az], i) => {
        const [bx, bz] = ring[(i + 1) % ring.length];
        const long = Math.hypot(bx - ax, bz - az);
        if (long < 0.4) return;
        const [ox, oz] = [((out * (bz - az)) / long) * reach, ((-out * (bx - ax)) / long) * reach];
        const steps = Math.ceil(long / 5);
        for (let k = 0; k < steps; k++) {
          const at = (t, far) => {
            const [x, z] = [ax + (bx - ax) * t + ox * far, az + (bz - az) * t + oz * far];
            return [x, land.at(x, z) + lift + 0.012, z, 0, 1, 0, 1 - far];
          };
          sheet.add([at(k / steps, 0), at((k + 1) / steps, 0), at((k + 1) / steps, 1), at(k / steps, 1)]);
        }
      });
    }
  }
  return sheet;
}

/** Packs the sheets into one block of bytes and a list of what is where, for tools/build_street.gd. */
export function packSheets(sheets) {
  const meshes = [];
  const parts = [];
  let offset = 0;
  const put = (array) => {
    parts.push(new Uint8Array(array.buffer));
    offset += array.byteLength;
  };
  for (const { name, tiles } of sheets) {
    for (const [tile, { corners, values, index }] of tiles) {
      if (!index.length) continue;
      const count = corners.size;
      meshes.push({ name: `${name}~${tile}`, corners: count, indices: index.length, offset });
      const [position, normal, value] = [new Float32Array(count * 3), new Float32Array(count * 3), new Float32Array(count)];
      for (let i = 0; i < count; i++) {
        for (let k = 0; k < 3; k++) {
          position[i * 3 + k] = values[i * 7 + k];
          normal[i * 3 + k] = values[i * 7 + 3 + k];
        }
        value[i] = values[i * 7 + 6];
      }
      put(position);
      put(normal);
      put(value);
      put(new Int32Array(index));
    }
  }
  return { meshes, bytes: new Blob(parts) };
}
