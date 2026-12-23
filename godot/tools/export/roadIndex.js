// Finds the roads near a place quickly.
import { closestOnSegment } from '@game/chase/collision.js';

const CELL = 24;

export class RoadIndex {
  constructor(roads) {
    this.cells = new Map();
    for (const road of roads) {
      road.points.slice(1).forEach((b, i) => {
        const a = road.points[i];
        const reach = road.width / 2 + CELL / 2;
        for (let p = Math.floor((Math.min(a[0], b[0]) - reach) / CELL); p <= Math.floor((Math.max(a[0], b[0]) + reach) / CELL); p++) {
          for (let q = Math.floor((Math.min(a[1], b[1]) - reach) / CELL); q <= Math.floor((Math.max(a[1], b[1]) + reach) / CELL); q++) {
            const key = p * 4096 + q;
            if (!this.cells.has(key)) this.cells.set(key, []);
            this.cells.get(key).push({ road, a, b });
          }
        }
      });
    }
  }

  /** Roads whose edge is within `margin` metres, up to 12, as [{ road, x, z, distance }], the nearest middle first. */
  near(x, z, margin) {
    const found = new Map();
    for (const { road, a, b } of this.cells.get(Math.floor(x / CELL) * 4096 + Math.floor(z / CELL)) ?? []) {
      const c = closestOnSegment(x, z, a[0], a[1], b[0], b[1]);
      if (c.distance > road.width / 2 + margin) continue;
      if (!found.has(road) || found.get(road).distance > c.distance) found.set(road, { road, ...c });
    }
    return [...found.values()].sort((m, n) => m.distance - n.distance);
  }
}
