// Things in the street that stop a car, apart from buildings and water.

import { insideShape } from '../chase/collision.js';
import { random } from './plan.js';

/** [{ x, z, radius }] for every tree trunk and monument. */
export function solidPlaces({ detail }) {
  if (!detail) return [];
  return [...detail.trees, ...detail.guessedTrees].map(([x, z]) => ({ x, z, radius: 0.35 })).concat(MONUMENTS);
}

/** The statue of William III in the middle of Queen Square. */
export const KING_WILLIAM = [438.9, -2.1];
const MONUMENTS = [{ x: KING_WILLIAM[0], z: KING_WILLIAM[1], radius: 2 }];

/** The bays in the car parks: [{ x, z, turn, id }]. `isClear` says whether a car can stand at a point. */
export function carParkBays({ detail }, isClear) {
  const bays = [];
  for (const [n, { outer }] of (detail?.carParks ?? []).entries()) {
    // Rows run along the longest side.
    let [a, b, long] = [null, null, 0];
    outer.forEach((p, i) => {
      const q = outer[(i + 1) % outer.length];
      const d = Math.hypot(q[0] - p[0], q[1] - p[1]);
      if (d > long) [a, b, long] = [p, q, d];
    });
    const [ux, uz] = [(b[0] - a[0]) / long, (b[1] - a[1]) / long];
    const middle = [outer.reduce((s, p) => s + p[0], 0) / outer.length, outer.reduce((s, p) => s + p[1], 0) / outer.length];
    const inward = Math.sign((middle[0] - a[0]) * -uz + (middle[1] - a[1]) * ux) || 1;
    for (let row = 0; row < 12; row++) {
      // Two rows back to back, then a gap to drive through.
      const deep = 2.7 + Math.floor(row / 2) * 16.4 + (row % 2) * 11.2;
      for (let along = 1.6; along < long - 1.4; along += 2.65) {
        const id = n * 1009 + row * 101 + Math.round(along * 10);
        const [x, z] = [a[0] + ux * along - uz * inward * deep, a[1] + uz * along + ux * inward * deep];
        const [fx, fz] = [-uz, ux];
        if (![-2.3, 0, 2.3].every((d) => insideShape(x + fx * d, z + fz * d, { outer }) && isClear(x + fx * d, z + fz * d))) continue;
        bays.push({ x, z, turn: Math.atan2(-fx, -fz), id });
      }
    }
  }
  return bays;
}

/** The cars left in those bays: [{ x, z, turn, kind, id }]. */
export function parkedCars(bays) {
  return bays
    .filter(({ id }) => random(id) > 0.36)
    .map((bay) => ({
      ...bay,
      turn: bay.turn + (random(bay.id + 3) < 0.6 ? Math.PI : 0),
      kind: random(bay.id + 1) < 0.6 ? 'hatch' : random(bay.id + 2) < 0.75 ? 'suv' : 'van',
    }));
}
