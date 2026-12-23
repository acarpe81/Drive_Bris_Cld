// Cars left along the residential streets, in bays beside the carriageway where there is room between it and the houses.
import { random } from '@game/world/plan.js';
import { isQuiet } from './ground.js';

const SLOT = 5.7; // metres of kerb for each car
export const BAY_WIDTH = 2.1;
const FOOTWAY = 1.7; // metres left for people behind the cars

/**
 * `isFree(x, z, margin)` says whether there is no building or water within a margin, `things` are [x, z, radius] of what stands on
 * the pavements, and `lined` says which streets have yellow lines. Returns { bays: [strips for layGround, with the road, the stretch and the side of it], cars: [{ x, z, turn, kind, id }] }.
 */
export function streetParking(map, { roads, isFree, things, lined, land }) {
  const cells = new Map();
  const cell = (x, z) => `${Math.floor(x / 8)},${Math.floor(z / 8)}`;
  for (const thing of things) {
    const key = cell(thing[0], thing[1]);
    cells.set(key, [...(cells.get(key) ?? []), thing]);
  }
  const blocked = (x, z, margin) => {
    for (const dx of [-8, 0, 8]) for (const dz of [-8, 0, 8]) {
      for (const [tx, tz, radius] of cells.get(cell(x + dx, z + dz)) ?? []) if (Math.hypot(tx - x, tz - z) < radius + margin) return true;
    }
    return false;
  };
  const bays = [];
  const cars = [];
  for (const [n, road] of map.roads.entries()) {
    if (!isQuiet(road) || road.heights || lined(road)) continue;
    const total = road.points.slice(1).reduce((sum, [x, z], i) => sum + Math.hypot(x - road.points[i][0], z - road.points[i][1]), 0);
    for (const side of [1, -1]) {
      const busy = 0.45 + 0.5 * random(n * 2.7 + side); // how full this side of the street is
      let gone = 0;
      for (let i = 1; i < road.points.length; i++) {
        const [ax, az] = road.points[i - 1], [bx, bz] = road.points[i];
        const long = Math.hypot(bx - ax, bz - az);
        const [ux, uz] = [(bx - ax) / long, (bz - az) / long];
        const at = (along, off) => [ax + ux * along - uz * off * side, az + uz * along + ux * off * side];
        const edge = road.width / 2;
        const slots = Math.floor((long - 0.6) / SLOT);
        const first = (long - slots * SLOT) / 2;
        let open = null;
        const close = (end) => {
          if (open !== null && end - open > SLOT * 0.9) bays.push({ points: [at(open, edge + BAY_WIDTH / 2 - 0.2), at(end, edge + BAY_WIDTH / 2 - 0.2)], width: BAY_WIDTH + 0.4, side: `${n},${i},${side}` });
          open = null;
        };
        for (let k = 0; k < slots; k++) {
          const from = first + k * SLOT;
          const good = gone + from > 9 && gone + from + SLOT < total - 9 && [0.2, SLOT / 2, SLOT - 0.2].every((d) => {
            const [x, z] = at(from + d, edge + BAY_WIDTH / 2);
            const [px, pz] = at(from + d, edge + BAY_WIDTH + FOOTWAY / 2);
            return isFree(x, z, BAY_WIDTH / 2) && isFree(px, pz, FOOTWAY / 2) && !blocked(x, z, BAY_WIDTH / 2 + 0.4) && land.slope(x, z) < 0.3
              && roads.near(x, z, BAY_WIDTH / 2 + 0.6).every(({ road: other }) => other === road);
          });
          if (!good) {
            close(from);
            continue;
          }
          open ??= from;
          const id = n * 97 + k * 7 + i * 31 + (side > 0 ? 3 : 0);
          if (random(id) > busy) continue;
          const [x, z] = at(from + SLOT / 2 + (random(id + 5) - 0.5) * 0.7, edge + 1.02 + (random(id + 6) - 0.5) * 0.16);
          // Most people park facing the way they were driving, on the left.
          const back = (side > 0) === (random(id + 7) < 0.82);
          cars.push({
            x, z, id, turn: Math.atan2(-ux, -uz) + (back ? Math.PI : 0) + (random(id + 8) - 0.5) * 0.05,
            kind: random(id + 1) < 0.66 ? 'hatch' : random(id + 2) < 0.8 ? 'suv' : 'van',
          });
        }
        close(first + slots * SLOT);
        gone += long;
      }
    }
  }
  return { bays, cars };
}
