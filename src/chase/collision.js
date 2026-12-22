// Building and water collisions for cars, in plan view (metres, +X east, −Z north).
// A shape is { outer, holes }, each ring an array of [x, z] points, as in map/README.md.

const CELL = 25;
const key = (i, j) => `${i},${j}`;

const ringsOf = ({ outer, holes = [] }) => [outer, ...holes];

function* sidesOf(shape) {
  for (const ring of ringsOf(shape)) {
    for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) yield [...ring[j], ...ring[i]];
  }
}

export function insideShape(x, z, shape) {
  let inside = false;
  for (const [ax, az, bx, bz] of sidesOf(shape)) {
    if (az > z !== bz > z && x < ((bx - ax) * (z - az)) / (bz - az) + ax) inside = !inside;
  }
  return inside;
}

export function closestOnSegment(x, z, ax, az, bx, bz) {
  const dx = bx - ax;
  const dz = bz - az;
  const len2 = dx * dx + dz * dz;
  const t = len2 ? Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / len2)) : 0;
  const px = ax + t * dx;
  const pz = az + t * dz;
  return { x: px, z: pz, t, distance: Math.hypot(x - px, z - pz) };
}

function segmentsCross(ax, az, bx, bz, cx, cz, dx, dz) {
  const side = (px, pz, qx, qz, rx, rz) => (qx - px) * (rz - pz) - (qz - pz) * (rx - px);
  return (
    side(ax, az, bx, bz, cx, cz) * side(ax, az, bx, bz, dx, dz) < 0 &&
    side(cx, cz, dx, dz, ax, az) * side(cx, cz, dx, dz, bx, bz) < 0
  );
}

/** A set of solid shapes with a grid lookup, so large maps stay cheap to query. */
export class Obstacles {
  /**
   * @param {{outer: number[][], holes?: number[][][]}[]} shapes
   * @param {{ passable?: (x: number, z: number) => boolean }} [options]
   *   `passable` marks points that are open even inside a shape, such as a bridge over water.
   */
  constructor(shapes, { passable = () => false } = {}) {
    this.passable = passable;
    this.grid = new Map();
    for (const shape of shapes) {
      const xs = shape.outer.map((p) => p[0]);
      const zs = shape.outer.map((p) => p[1]);
      for (let i = Math.floor(Math.min(...xs) / CELL); i <= Math.floor(Math.max(...xs) / CELL); i++) {
        for (let j = Math.floor(Math.min(...zs) / CELL); j <= Math.floor(Math.max(...zs) / CELL); j++) {
          const k = key(i, j);
          if (!this.grid.has(k)) this.grid.set(k, []);
          this.grid.get(k).push(shape);
        }
      }
    }
  }

  near(minX, minZ, maxX, maxZ) {
    const found = new Set();
    for (let i = Math.floor(minX / CELL); i <= Math.floor(maxX / CELL); i++) {
      for (let j = Math.floor(minZ / CELL); j <= Math.floor(maxZ / CELL); j++) {
        for (const shape of this.grid.get(key(i, j)) ?? []) found.add(shape);
      }
    }
    return found;
  }

  /** The push that moves a circle clear of the deepest shape it touches, or null. */
  pushCircle(x, z, radius) {
    let best = null;
    for (const shape of this.near(x - radius, z - radius, x + radius, z + radius)) {
      let closest = null;
      for (const side of sidesOf(shape)) {
        const c = closestOnSegment(x, z, ...side);
        if (!closest || c.distance < closest.distance) closest = c;
      }
      const inside = insideShape(x, z, shape);
      if (!inside && closest.distance >= radius) continue;
      if (closest.distance < 1e-6) continue;
      const sign = inside ? -1 : 1;
      const nx = (sign * (x - closest.x)) / closest.distance;
      const nz = (sign * (z - closest.z)) / closest.distance;
      const depth = radius - sign * closest.distance;
      if (!best || depth > best.depth) best = { nx, nz, depth };
    }
    return best && !this.passable(x, z) ? best : null;
  }

  /** True when a straight line between two points crosses the side of a shape. */
  blocksLine(ax, az, bx, bz) {
    const steps = Math.max(1, Math.ceil(Math.hypot(bx - ax, bz - az) / CELL));
    const checked = new Set();
    for (let s = 0; s < steps; s++) {
      const x0 = ax + ((bx - ax) * s) / steps;
      const z0 = az + ((bz - az) * s) / steps;
      const x1 = ax + ((bx - ax) * (s + 1)) / steps;
      const z1 = az + ((bz - az) * (s + 1)) / steps;
      const shapes = this.near(Math.min(x0, x1), Math.min(z0, z1), Math.max(x0, x1), Math.max(z0, z1));
      for (const shape of shapes) {
        if (checked.has(shape)) continue;
        checked.add(shape);
        for (const side of sidesOf(shape)) {
          if (segmentsCross(ax, az, bx, bz, ...side)) return true;
        }
      }
    }
    return false;
  }
}

// A car is treated as three circles along its length. A longer vehicle can bring its own `circles`.
const CAR_CIRCLES = [1.3, 0, -1.3];
const CAR_RADIUS = 1.05;
const WALL_BOUNCE = 0.15;
const WALL_FRICTION = 0.3; // share of the impact speed also lost along the wall
const CAR_BOUNCE = 0.2;

const forward = (car) => ({ fx: -Math.sin(car.heading), fz: -Math.cos(car.heading) });

/**
 * Moves a car out of any obstacle and takes away the speed it had into the wall.
 * `car` needs x, z, heading, vx and vz, and is changed in place. Returns the impact speed, 0 for no hit.
 */
export function collideWithObstacles(car, obstacles) {
  let impact = 0;
  for (let pass = 0; pass < 3; pass++) {
    const { fx, fz } = forward(car);
    let deepest = null;
    for (const offset of car.circles ?? CAR_CIRCLES) {
      const push = obstacles.pushCircle(car.x + fx * offset, car.z + fz * offset, CAR_RADIUS);
      if (push && (!deepest || push.depth > deepest.depth)) deepest = { ...push, offset };
    }
    if (!deepest) break;
    const { nx, nz, depth, offset } = deepest;
    car.x += nx * depth;
    car.z += nz * depth;
    const into = -(car.vx * nx + car.vz * nz);
    if (into <= 0) continue;
    impact = Math.max(impact, into);
    const tx = car.vx + nx * into;
    const tz = car.vz + nz * into;
    const along = Math.hypot(tx, tz);
    const kept = along ? Math.max(0, along - into * WALL_FRICTION) / along : 0;
    car.vx = tx * kept + nx * into * WALL_BOUNCE;
    car.vz = tz * kept + nz * into * WALL_BOUNCE;
    // Turn the end that hit away from the wall, so a car can slide free.
    const turn = (fz * nx - fx * nz) * Math.sign(offset);
    car.heading += turn * Math.min(0.06, into * 0.01);
  }
  return impact;
}

/** Separates two touching cars and shares their momentum. Returns the closing speed, 0 for no hit. */
export function collideCars(a, b) {
  const fa = forward(a);
  const fb = forward(b);
  let best = null;
  for (const oa of a.circles ?? CAR_CIRCLES) {
    for (const ob of b.circles ?? CAR_CIRCLES) {
      const dx = b.x + fb.fx * ob - a.x - fa.fx * oa;
      const dz = b.z + fb.fz * ob - a.z - fa.fz * oa;
      const d = Math.hypot(dx, dz) || 1e-6;
      const depth = CAR_RADIUS * 2 - d;
      if (depth > 0 && (!best || depth > best.depth)) best = { nx: dx / d, nz: dz / d, depth };
    }
  }
  if (!best) return 0;
  const { nx, nz, depth } = best;
  a.x -= (nx * depth) / 2;
  a.z -= (nz * depth) / 2;
  b.x += (nx * depth) / 2;
  b.z += (nz * depth) / 2;
  const closing = (a.vx - b.vx) * nx + (a.vz - b.vz) * nz;
  if (closing <= 0) return 0;
  const impulse = (closing * (1 + CAR_BOUNCE)) / 2;
  a.vx -= nx * impulse;
  a.vz -= nz * impulse;
  b.vx += nx * impulse;
  b.vz += nz * impulse;
  return closing;
}
