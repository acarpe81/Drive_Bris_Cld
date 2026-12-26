// The shape of the ground: measured heights, the decks of bridges, and flat things laid over the hills.

/** Metres above a deck's surface that still belong to it, and beyond its edge that things may stand. */
const VERGE = 2.2;
const CELL = 20;
/** Metres of ground, gardens and woods past the edge of the map. */
export const SURROUNDINGS = 130;
export const BLOCK = 8; // squares of the grid

/** Metres from a place to a shape, 0 inside it. */
export function off(ring, x, z) {
  let inside = false;
  let least = Infinity;
  ring.forEach(([ax, az], i) => {
    const [bx, bz] = ring[(i + 1) % ring.length];
    if (az > z !== bz > z && x < ((bx - ax) * (z - az)) / (bz - az) + ax) inside = !inside;
    const t = Math.max(0, Math.min(1, ((x - ax) * (bx - ax) + (z - az) * (bz - az)) / ((bx - ax) ** 2 + (bz - az) ** 2 || 1)));
    least = Math.min(least, Math.hypot(x - ax - t * (bx - ax), z - az - t * (bz - az)));
  });
  return inside ? 0 : least;
}

export class Land {
  /** `heights` are whole numbers, `map.ground.metres` each, west to east and then north to south. */
  constructor(map, heights) {
    const { step, across, down, metres } = map.ground;
    Object.assign(this, { step, across, down, x: map.bounds.minX, z: map.bounds.minZ });
    this.heights = Float32Array.from(heights, (h) => h * metres);
    this.outline = map.outline;
    this.near = new Uint8Array(across * down).fill(2); // whether each square is near enough to the map to be drawn; 2 is not known yet
    this.docks = map.water.filter((w) => !w.tidal);
    this.decks = [];
    this.cells = new Map();
  }

  /** The height of the ground. Each square of the grid is two flat triangles, cut from north-west to south-east. */
  at(x, z) {
    const { heights, across, down, step } = this;
    const u = Math.max(0, Math.min(across - 1.0001, (x - this.x) / step));
    const v = Math.max(0, Math.min(down - 1.0001, (z - this.z) / step));
    const i = Math.floor(u), j = Math.floor(v);
    const s = u - i, t = v - j, n = j * across + i;
    const a = heights[n], d = heights[n + across + 1];
    return s > t ? a + (heights[n + 1] - a) * s + (d - heights[n + 1]) * t : a + (d - heights[n + across]) * s + (heights[n + across] - a) * t;
  }

  /** Whether a square of the grid is on the map or can be seen from it. They are taken BLOCK by BLOCK at a time. */
  seen(i, j) {
    const [p, q] = [Math.floor(i / BLOCK), Math.floor(j / BLOCK)];
    const n = q * this.across + p;
    if (this.near[n] === 2) this.near[n] = off(this.outline, this.x + (p + 0.5) * BLOCK * this.step, this.z + (q + 0.5) * BLOCK * this.step) < SURROUNDINGS ? 1 : 0;
    return this.near[n] === 1;
  }

  /** Which way is up from the ground, evened out so that the light does not show the grid. */
  normal(x, z) {
    const { heights, across, down, step } = this;
    const u = Math.max(0, Math.min(across - 1.0001, (x - this.x) / step));
    const v = Math.max(0, Math.min(down - 1.0001, (z - this.z) / step));
    const i = Math.floor(u), j = Math.floor(v), s = u - i, t = v - j;
    const h = (p, q) => heights[Math.max(0, Math.min(down - 1, q)) * across + Math.max(0, Math.min(across - 1, p))];
    let gx = 0, gz = 0;
    for (const [p, q, w] of [[i, j, (1 - s) * (1 - t)], [i + 1, j, s * (1 - t)], [i, j + 1, (1 - s) * t], [i + 1, j + 1, s * t]]) {
      gx += w * (h(p + 1, q) - h(p - 1, q));
      gz += w * (h(p, q + 1) - h(p, q - 1));
    }
    const nx = -gx / (2 * step), nz = -gz / (2 * step);
    const long = Math.hypot(nx, 1, nz);
    return [nx / long, 1 / long, nz / long];
  }

  /** How steep the ground is: metres up for each metre along. */
  slope(x, z) {
    const [, y] = this.normal(x, z);
    return Math.sqrt(1 / (y * y) - 1);
  }

  /** Adds something to stand on above the ground: a line of points with a height for each. */
  addDeck({ points, heights, width }) {
    const deck = { points, heights, width };
    this.decks.push(deck);
    for (let i = 1; i < points.length; i++) {
      const [ax, az] = points[i - 1], [bx, bz] = points[i];
      const reach = width / 2 + VERGE;
      for (let p = Math.floor((Math.min(ax, bx) - reach) / CELL); p <= Math.floor((Math.max(ax, bx) + reach) / CELL); p++) {
        for (let q = Math.floor((Math.min(az, bz) - reach) / CELL); q <= Math.floor((Math.max(az, bz) + reach) / CELL); q++) {
          const key = `${p}_${q}`;
          if (!this.cells.has(key)) this.cells.set(key, []);
          this.cells.get(key).push([deck, i]);
        }
      }
    }
  }

  /** The bridge decks at a place: [{ deck, y, off }], where `off` is metres outside the deck's edge. */
  decksAt(x, z) {
    const out = [];
    for (const [deck, i] of this.cells.get(`${Math.floor(x / CELL)}_${Math.floor(z / CELL)}`) ?? []) {
      const { points, heights, width } = deck;
      const [ax, az] = points[i - 1], [bx, bz] = points[i];
      const dx = bx - ax, dz = bz - az;
      const along = ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz || 1);
      if (along < -0.02 || along > 1.02) continue;
      const off = Math.hypot(x - ax - along * dx, z - az - along * dz) - width / 2;
      if (off < VERGE) out.push({ deck, y: heights[i - 1] + (heights[i] - heights[i - 1]) * along, off });
    }
    return out;
  }
}

/** Cuts a convex shape by a line, keeping where a·x + b·z ≥ c. Points are [x, z, value]. */
function keep(points, a, b, c) {
  const out = [];
  for (let i = 0; i < points.length; i++) {
    const p = points[i], q = points[(i + 1) % points.length];
    const dp = a * p[0] + b * p[1] - c, dq = a * q[0] + b * q[1] - c;
    if (dp >= 0) out.push(p);
    if ((dp > 1e-9 && dq < -1e-9) || (dp < -1e-9 && dq > 1e-9)) {
      const t = dp / (dp - dq);
      out.push([p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t, p[2] + (q[2] - p[2]) * t]);
    }
  }
  return out;
}

/**
 * Cuts a triangle along the squares of a grid, and each square along its diagonal, so that every piece lies
 * flat on the ground. Calls visit(piece, i, j) with the square it is in.
 */
export function cutToGrid(triangle, { x, z, step, across, down }, visit, diagonal = true) {
  const xs = triangle.map((p) => p[0]), zs = triangle.map((p) => p[1]);
  const j0 = Math.max(0, Math.floor((Math.min(...zs) - z) / step)), j1 = Math.min(down - 2, Math.floor((Math.max(...zs) - z) / step));
  if (Math.max(...xs) < x || Math.min(...xs) > x + (across - 1) * step) return;
  for (let j = j0; j <= j1; j++) {
    const row = keep(keep(triangle, 0, 1, z + j * step), 0, -1, -(z + (j + 1) * step));
    if (row.length < 3) continue;
    let low = Infinity, high = -Infinity;
    for (const p of row) {
      low = Math.min(low, p[0]);
      high = Math.max(high, p[0]);
    }
    const i0 = Math.max(0, Math.floor((low - x) / step)), i1 = Math.min(across - 2, Math.floor((high - x) / step));
    for (let i = i0; i <= i1; i++) {
      const cell = keep(keep(row, 1, 0, x + i * step), -1, 0, -(x + (i + 1) * step));
      if (cell.length < 3) continue;
      if (!diagonal) {
        visit(cell, i, j);
        continue;
      }
      // The diagonal runs from the north-west corner: x − z is the same all along it.
      const c = x + i * step - (z + j * step);
      const upper = keep(cell, 1, -1, c), lower = keep(cell, -1, 1, -c);
      if (upper.length > 2) visit(upper, i, j);
      if (lower.length > 2) visit(lower, i, j);
    }
  }
}

/** Collects triangles in square tiles of the map, each corner once. */
export class Sheet {
  constructor(name, tile) {
    this.name = name;
    this.tile = tile;
    this.tiles = new Map();
  }

  /** `piece` is a convex outline of [x, y, z, nx, ny, nz, value]. */
  add(piece) {
    let x = 0, z = 0;
    for (const p of piece) {
      x += p[0] / piece.length;
      z += p[2] / piece.length;
    }
    const key = `${Math.floor(x / this.tile) + 40}_${Math.floor(z / this.tile) + 40}`;
    let tile = this.tiles.get(key);
    if (!tile) this.tiles.set(key, (tile = { corners: new Map(), values: [], index: [] }));
    const ids = piece.map((p) => {
      const name = `${Math.round(p[0] * 500)},${Math.round(p[1] * 500)},${Math.round(p[2] * 500)},${Math.round(p[3] * 20)},${Math.round(p[5] * 20)},${Math.round((p[6] ?? 0) * 20)}`;
      let id = tile.corners.get(name);
      if (id === undefined) {
        id = tile.corners.size;
        tile.corners.set(name, id);
        tile.values.push(...p);
      }
      return id;
    });
    for (let i = 2; i < ids.length; i++) {
      const [a, b, c] = [ids[0], ids[i - 1], ids[i]];
      if (a === b || b === c || a === c) continue;
      // Thin slivers left over from the cutting are not worth drawing.
      const [p, q, r] = [piece[0], piece[i - 1], piece[i]];
      const [ux, uy, uz, vx, vy, vz] = [q[0] - p[0], q[1] - p[1], q[2] - p[2], r[0] - p[0], r[1] - p[1], r[2] - p[2]];
      if (Math.hypot(uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx) < 2e-4) continue;
      tile.index.push(a, b, c);
    }
  }
}
