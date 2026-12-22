// Traffic lights. Streets running roughly north to south get green together, then those running
// east to west, so no two crossing streets are ever green at once.
import { nearestOnLines } from '../world/plan.js';

const GREEN = 11; // seconds
const AMBER = 2.5;
const ALL_RED = 2;
const HALF = GREEN + AMBER + ALL_RED;

export const groupOf = (heading) => (Math.abs(Math.cos(heading)) > Math.SQRT1_2 ? 0 : 1);

/** 'green', 'amber' or 'red' for a group of streets at a time in seconds. */
export function lightAt(group, time) {
  const t = (((time - group * HALF) % (HALF * 2)) + HALF * 2) % (HALF * 2);
  if (t < GREEN) return 'green';
  return t < GREEN + AMBER ? 'amber' : 'red';
}

/**
 * OpenStreetMap marks a light in the middle of the road. Returns [{ x, z, line, along, group }],
 * where `line` is the road, and `along` is the heading of traffic going from its start to its end.
 */
export function findLights({ detail, roads }) {
  const streets = roads.filter((r) => r.cars !== 'none' && r.class !== 'service');
  return (detail?.signals ?? []).flatMap(([x, z]) => {
    const near = nearestOnLines(x, z, streets, 12);
    return near ? [{ x: near.x, z: near.z, line: near.line, along: near.along, group: groupOf(near.along) }] : [];
  });
}
