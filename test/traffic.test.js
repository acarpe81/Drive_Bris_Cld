import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { Chase } from '../src/chase/chase.js';
import { lightAt } from '../src/traffic/lights.js';
import { Traffic } from '../src/traffic/traffic.js';
import { addDetail } from '../src/world/detail.js';
import { createTestTown } from '../src/world/testTown.js';

const DT = 1 / 30;
const seeded = (seed) => () => {
  seed = (seed * 1664525 + 1013904223) >>> 0;
  return seed / 2 ** 32;
};
const parked = (x = 0, z = 0) => ({ x, z, heading: 0, vx: 0, vz: 0 });
const read = async (name) => JSON.parse(await readFile(new URL(`../map/data/${name}.json`, import.meta.url), 'utf8'));
const harbourside = await read('harbourside');
addDetail(harbourside, await read('harbourside-detail'));

/** Metres from a car to the middle of the nearest road, and which side of it the car is on. */
function placeOnRoad(roads, car) {
  const { x, z, distance } = roads.nearest(car.x, car.z);
  const left = -(car.x - x) * Math.cos(car.heading) + (car.z - z) * Math.sin(car.heading);
  return { distance, left };
}

test('crossing streets are never green together', () => {
  for (let t = 0; t < 70; t += 0.1) {
    assert.ok(lightAt(0, t) === 'red' || lightAt(1, t) === 'red', `at ${t} seconds`);
  }
  const seen = new Set(Array.from({ length: 700 }, (_, i) => lightAt(1, i / 10)));
  assert.equal(seen.size, 3);
});

test('cars keep moving, keep left and stay out of walls in the test town', () => {
  const town = createTestTown();
  const chase = new Chase(town);
  const traffic = new Traffic(town, { random: seeded(3), rules: { count: 14 } });
  const player = parked(-900, -900); // out of the way
  traffic.rules.forget = 5000;
  let [travelled, onLeft, looks] = [0, 0, 0];
  for (let i = 0; i < 90 / DT; i++) {
    traffic.update(DT, player);
    for (const car of traffic.cars) {
      travelled += car.speed * DT;
      if (i % 15) continue;
      assert.equal(chase.buildings.pushCircle(car.x, car.z, 0.9), null, 'inside a wall');
      const { left } = placeOnRoad(chase.roads, car);
      looks++;
      if (left > 0) onLeft++;
    }
  }
  assert.ok(traffic.cars.length === 14);
  assert.ok(travelled / 14 / 90 > 2.5, `average ${travelled / 14 / 90} m/s`);
  assert.ok(onLeft / looks > 0.85, `on the left ${onLeft / looks}`);
});

test('traffic flows on the real map', () => {
  const chase = new Chase(harbourside);
  const traffic = new Traffic(harbourside, { random: seeded(8), clearView: () => false });
  const player = parked(310, -300); // in a building, out of the traffic's way
  let [moved, inWall, looks, offRoad] = [0, 0, 0, 0];
  for (let i = 0; i < 80 / DT; i++) {
    traffic.update(DT, player);
    for (const car of traffic.cars) {
      moved += car.speed * DT;
      if (i % 30) continue;
      looks++;
      if (chase.buildings.pushCircle(car.x, car.z, 0.8)) inWall++;
      if (!chase.roads.contains(car.x, car.z, 1)) offRoad++;
    }
  }
  assert.ok(traffic.cars.length > 25, `${traffic.cars.length} cars`);
  assert.ok(moved / 30 / 80 > 1.8, `average ${moved / 30 / 80} m/s`);
  assert.ok(inWall / looks < 0.01, `in walls ${inWall / looks}`);
  assert.ok(offRoad / looks < 0.02, `off the road ${offRoad / looks}`);
});

test('cars pull over for the siren and stop for the police car', () => {
  const town = createTestTown();
  const make = () => {
    const traffic = new Traffic(town, { random: seeded(5), rules: { count: 1 } });
    traffic.update(DT, parked(1e3, 1e3));
    for (let i = 0; i < 400 && !traffic.cars.length; i++) traffic.update(DT, parked());
    return traffic;
  };
  const after = (siren) => {
    const traffic = make();
    const [car] = traffic.cars;
    for (let i = 0; i < 5 / DT; i++) {
      const behind = { ...parked(car.x + Math.sin(car.heading) * 25, car.z + Math.cos(car.heading) * 25), heading: car.heading };
      traffic.update(DT, behind, { siren });
    }
    return car;
  };
  const calm = after(false);
  const alarmed = after(true);
  assert.ok(alarmed.speed <= 2.01 && alarmed.speed < calm.speed);
  assert.ok(alarmed.shift > calm.shift + 0.8);
});

test('a hard hit knocks a car loose and it comes to rest', () => {
  const town = createTestTown();
  const traffic = new Traffic(town, { random: seeded(5), rules: { count: 1 } });
  for (let i = 0; i < 400 && !traffic.cars.length; i++) traffic.update(DT, parked());
  const [car] = traffic.cars;
  const rammer = { x: car.x + 3.2, z: car.z, heading: Math.PI / 2, vx: -14, vz: 0 };
  traffic.update(DT, rammer);
  for (let i = 0; i < 4 / DT; i++) {
    rammer.x += rammer.vx * DT;
    rammer.vx *= 0.9;
    traffic.update(DT, rammer);
  }
  assert.ok(car.loose < 0, 'it has stopped');
  assert.ok(Math.hypot(rammer.vx, rammer.vz) < 14);
});
