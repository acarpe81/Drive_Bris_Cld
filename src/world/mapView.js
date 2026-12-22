// Draws a map in the format described in map/README.md.
import * as THREE from 'three';
import { createBuildings } from './buildings.js';
import { shipsIn } from './dressing.js';
import { createGround } from './ground.js';
import { createLandmarks } from './landmarks.js';
import { createLamps } from './lamps.js';
import { createLawn } from './lawn.js';
import { shapeFinder } from './plan.js';
import { createProps } from './props.js';
import { createSigns } from './signs.js';
import { hideFarTiles } from './tiles.js';
import { createTrees } from './trees.js';

/**
 * `isClear(x, z)` says whether something can stand at a point: not in a wall, a road or the water.
 * `bays` are the car park bays to mark out.
 */
export function createMapView(renderer, map, isClear, bays = []) {
  for (const building of shipsIn(map)) building.ship = true;
  const group = new THREE.Group();
  const ground = createGround(renderer, map, bays);
  const lamps = createLamps(map, isClear);
  group.add(ground, createBuildings(renderer, map.buildings), lamps.group);
  const flat = [ground, lamps.pools];
  const moving = [];
  if (map.detail) {
    const { grass, pathAreas, planting } = map.detail;
    const [inGrass, inPath, inBed] = [grass, pathAreas, planting].map(shapeFinder);
    const nearPath = (x, z) => map.detail.paths.some(({ points, width }) => nearLine(x, z, points, width / 2));
    const lawn = createLawn((x, z) => inGrass(x, z) && !inPath(x, z) && !inBed(x, z) && !nearPath(x, z) && isClear(x, z));
    const trees = createTrees(treePlaces(map, isClear));
    const props = createProps(map, isClear);
    const landmarks = createLandmarks(map);
    group.add(lawn.object, trees.group, props.group, landmarks.group, createSigns(renderer, map));
    flat.push(lawn.object);
    moving.push(lawn, trees, props, landmarks);
  }
  return {
    group,
    /** Things lying on the ground, which no puddle can show. */
    flat,
    /** Call before drawing each frame, once the camera has moved. */
    update(camera, x, z, time = 0) {
      lamps.update(x, z);
      hideFarTiles(group, x, z);
      camera.updateMatrixWorld();
      for (const part of moving) part.update(camera, time);
    },
  };
}

function nearLine(x, z, points, reach) {
  for (let i = 1; i < points.length; i++) {
    const [ax, az] = points[i - 1];
    const [bx, bz] = points[i];
    const [dx, dz] = [bx - ax, bz - az];
    const t = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz || 1)));
    if (Math.hypot(x - ax - t * dx, z - az - t * dz) < reach) return true;
  }
  return false;
}

/** Trees on grass grow large; those in the pavement are kept smaller. */
export function treePlaces(map, isClear) {
  const { trees = [], guessedTrees = [], grass = [] } = map.detail ?? {};
  const inGrass = shapeFinder(grass);
  return [...trees, ...guessedTrees]
    .filter(([x, z]) => isClear(x, z))
    .map(([x, z]) => ({ x, z, size: inGrass(x, z) ? 1 : 0.62 }));
}

/** Shows the map's credit on screen. OpenStreetMap's licence requires this. */
export function showAttribution({ attribution }, parent = document.body) {
  const credit = document.createElement(attribution.url ? 'a' : 'div');
  if (attribution.url) Object.assign(credit, { href: attribution.url, target: '_blank', rel: 'noopener' });
  credit.textContent = attribution.text;
  credit.className = 'map-credit';
  parent.append(credit);
}
