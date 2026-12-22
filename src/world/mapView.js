// Draws a map in the format described in map/README.md.
import * as THREE from 'three';
import { createBuildings } from './buildings.js';
import { createGround } from './ground.js';
import { createLamps } from './lamps.js';

/** `isClear(x, z)` says whether a lamp post can stand at a point. */
export function createMapView(renderer, map, isClear) {
  const group = new THREE.Group();
  const ground = createGround(renderer, map);
  const lamps = createLamps(map, isClear);
  group.add(ground, createBuildings(renderer, map.buildings), lamps.group);
  return { group, lamps, flat: [ground, lamps.pools] };
}

/** Shows the map's credit on screen. OpenStreetMap's licence requires this. */
export function showAttribution({ attribution }, parent = document.body) {
  const credit = document.createElement(attribution.url ? 'a' : 'div');
  if (attribution.url) Object.assign(credit, { href: attribution.url, target: '_blank', rel: 'noopener' });
  credit.textContent = attribution.text;
  credit.className = 'map-credit';
  parent.append(credit);
}
