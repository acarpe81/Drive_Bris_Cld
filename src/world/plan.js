// Small sums on the ground plan, in metres.
import { closestOnSegment, insideShape } from '../chase/collision.js';

/** Always the same "random" number, 0 to 1, for the same n. */
export const random = (n) => {
  const s = Math.sin(n * 127.1 + 311.7) * 43758.5453;
  return s - Math.floor(s);
};

/** The nearest point on any of the lines ({ points }), as { x, z, distance, line, along }, or null. */
export function nearestOnLines(x, z, lines, limit = Infinity) {
  let best = null;
  for (const line of lines) {
    for (let i = 1; i < line.points.length; i++) {
      const [ax, az] = line.points[i - 1];
      const [bx, bz] = line.points[i];
      if (Math.min(ax, bx) - x > limit || x - Math.max(ax, bx) > limit) continue;
      if (Math.min(az, bz) - z > limit || z - Math.max(az, bz) > limit) continue;
      const c = closestOnSegment(x, z, ax, az, bx, bz);
      if (c.distance < limit && (!best || c.distance < best.distance)) best = { ...c, line, along: Math.atan2(ax - bx, az - bz) };
    }
  }
  return best;
}

/** The turn that points a model's −z side from one place to another. */
export const turnTo = (x, z, tx, tz) => Math.atan2(x - tx, z - tz);

/** Answers "is this point in any of these shapes?" quickly. */
export function shapeFinder(shapes) {
  const boxes = shapes.map((shape) => {
    const xs = shape.outer.map((p) => p[0]);
    const zs = shape.outer.map((p) => p[1]);
    return { shape, x0: Math.min(...xs), x1: Math.max(...xs), z0: Math.min(...zs), z1: Math.max(...zs) };
  });
  return (x, z) => boxes.some((b) => x > b.x0 && x < b.x1 && z > b.z0 && z < b.z1 && insideShape(x, z, b.shape));
}
