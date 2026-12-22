// Names the street the car is in.
import { nearestOnLines } from './plan.js';

const REACH = 14; // metres from the middle of the street
const EVERY = 300; // milliseconds between looks

/** Returns show(x, z, now), which puts the street's name in `element`. */
export function createStreetName(map, element) {
  const streets = map.roads.filter((road) => road.name);
  let next = 0;
  return (x, z, now) => {
    if (now < next) return;
    next = now + EVERY;
    const name = nearestOnLines(x, z, streets, REACH)?.line.name;
    // Between streets, keep the last name on screen.
    if (name && name !== element.textContent) element.textContent = name;
  };
}
