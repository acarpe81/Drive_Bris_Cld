import assert from 'node:assert/strict';
import { test } from 'node:test';
import { insideShape } from '../src/chase/collision.js';
import { carParkBays, parkedCars } from '../src/world/solids.js';

const outer = [[0, 0], [60, 0], [60, 40], [0, 40]];
const map = { detail: { carParks: [{ outer, holes: [] }] } };

test('bays fill a car park without overlapping', () => {
  const bays = carParkBays(map, () => true);
  assert.ok(bays.length > 40);
  for (const [i, a] of bays.entries()) {
    assert.ok(insideShape(a.x, a.z, { outer }));
    for (const b of bays.slice(i + 1)) assert.ok(Math.abs(a.x - b.x) > 2.6 || Math.abs(a.z - b.z) > 5);
  }
});

test('bays keep off walls and roads, and some are left empty', () => {
  const bays = carParkBays(map, (x) => x > 30);
  assert.ok(bays.length > 0 && bays.every((bay) => bay.x > 30));
  const cars = parkedCars(bays);
  assert.ok(cars.length > 0 && cars.length < bays.length);
  assert.deepEqual(cars, parkedCars(bays)); // the same cars every time
});

test('a map without detail has no bays', () => {
  assert.deepEqual(carParkBays({}, () => true), []);
});
