import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { Chase } from '../src/chase/chase.js';
import { Obstacles, collideCars, collideWithObstacles } from '../src/chase/collision.js';
import { RoadNetwork } from '../src/chase/roads.js';
import { createVehicle, forwardSpeed, stepVehicle } from '../src/vehicle/physics.js';
import { createTestTown } from '../src/world/testTown.js';

const DT = 1 / 60;
const seeded = (seed) => () => {
  seed = (seed * 1664525 + 1013904223) >>> 0;
  return seed / 2 ** 32;
};
const parked = () => ({ x: -70, z: -35, heading: Math.PI, vx: 0, vz: 0, speed: 0 });

// A stand-in officer: drives the shortest road route to the suspect, straight at it once in view.
function drivePolice(player, chase, dt, topSpeed) {
  const { roads, suspect } = chase;
  let target = suspect;
  if (chase.buildings.blocksLine(player.x, player.z, suspect.x, suspect.z)) {
    const goal = roads.nearest(suspect.x, suspect.z).edge.a;
    const cost = new Map([[goal, 0]]);
    const queue = [goal];
    while (queue.length) {
      const at = queue.shift();
      for (const next of roads.links.get(at)) {
        if (cost.has(next)) continue;
        cost.set(next, cost.get(at) + 1);
        queue.push(next);
      }
    }
    let best = Infinity;
    for (const n of roads.nodes.values()) {
      const d = Math.hypot(n.x - player.x, n.z - player.z);
      if (d < 4 || chase.buildings.blocksLine(player.x, player.z, n.x, n.z)) continue;
      const total = d + cost.get(n.id) * 70;
      if (total < best) [best, target] = [total, n];
    }
  }
  const { fx, fz } = { fx: -Math.sin(player.heading), fz: -Math.cos(player.heading) };
  let speed = player.vx * fx + player.vz * fz;
  const want = Math.atan2(player.x - target.x, player.z - target.z);
  const error = Math.atan2(Math.sin(want - player.heading), Math.cos(want - player.heading));
  const rate = Math.min(2.2, 14 / Math.max(1, Math.abs(speed)));
  player.heading += Math.max(-rate, Math.min(rate, error * 5)) * dt;
  const limit = Math.abs(error) > 0.4 ? 9 : topSpeed;
  speed += Math.max(-14 * dt, Math.min(9 * dt, limit - speed));
  player.vx = -Math.sin(player.heading) * speed;
  player.vz = -Math.cos(player.heading) * speed;
  player.x += player.vx * dt;
  player.z += player.vz * dt;
}

test('a head-on hit stops a car outside the wall', () => {
  const wall = new Obstacles([{ outer: [[-5, -10], [5, -10], [5, -20], [-5, -20]] }]);
  const car = { x: 0, z: 0, heading: 0, vx: 0, vz: -20 };
  for (let i = 0; i < 60; i++) {
    car.z += car.vz * DT;
    collideWithObstacles(car, wall);
    assert.ok(car.z - 1.3 - 1.05 >= -10.01, `car nose went into the wall at z ${car.z}`);
  }
  assert.ok(car.vz >= 0);
});

test('a glancing hit keeps the car moving and turns it along the wall', () => {
  const wall = new Obstacles([{ outer: [[2, -100], [10, -100], [10, 100], [2, 100]] }]);
  const car = { x: 0, z: 0, heading: -0.2, vx: 4, vz: -19 };
  for (let i = 0; i < 90; i++) {
    car.x += car.vx * DT;
    car.z += car.vz * DT;
    collideWithObstacles(car, wall);
  }
  assert.ok(car.vz < -12 && car.z < -15, `vz ${car.vz}, z ${car.z}`);
  assert.ok(car.heading > -0.2, 'the nose should turn left, away from the wall');
});

test('a car that hits a wall at any angle can reverse out and drive off', () => {
  const wall = new Obstacles([{ outer: [[-60, -10], [60, -10], [60, -40], [-60, -40]] }]);
  for (let degrees = -80; degrees <= 80; degrees += 10) {
    const car = createVehicle({ heading: (degrees * Math.PI) / 180 });
    const drive = (input, seconds) => {
      for (let t = 0; t < seconds; t += DT) {
        stepVehicle(car, input, DT);
        collideWithObstacles(car, wall);
      }
    };
    drive({ throttle: 1 }, 5);
    drive({ brake: 1 }, 5);
    assert.ok(forwardSpeed(car) < -3, `stuck after hitting at ${degrees} degrees`);
  }
});

test('ramming from behind pushes the other car on', () => {
  const a = { x: 0, z: 0, heading: 0, vx: 0, vz: -20 };
  const b = { x: 0, z: -4, heading: 0, vx: 0, vz: -10 };
  assert.equal(collideCars(a, b), 10);
  assert.ok(a.vz > -20 && b.vz < -10);
});

test('courtyards inside a building are open', () => {
  const ring = (r) => [[-r, -r], [r, -r], [r, r], [-r, r]];
  const block = new Obstacles([{ outer: ring(20), holes: [ring(10)] }]);
  assert.equal(block.pushCircle(0, 0, 1), null);
  assert.ok(block.pushCircle(15, 0, 1));
});

test('the bridge over the dock is open and the dock is not', () => {
  const { water } = new Chase(createTestTown());
  assert.equal(water.pushCircle(0, 70, 1), null);
  assert.ok(water.pushCircle(35, 70, 1));
});

test('cars stop at the end of the map', () => {
  const map = createTestTown();
  const chase = new Chase(map);
  const car = { x: 0, z: 0, heading: 0, vx: 0, vz: -30 };
  for (let i = 0; i < 60 * 20; i++) {
    car.z += car.vz * DT;
    chase.collide(car);
    assert.ok(car.z > map.bounds.minZ);
  }
});

test('dead ends and pedestrian streets are told apart from loops', () => {
  const nodes = [[0, 0], [10, 0], [10, 10], [30, 10], [0, 10]].map(([x, z]) => ({ x, z }));
  const road = (from, to, cars = 'open') => {
    const ends = [nodes[from], nodes[to]].map(({ x, z }) => [x, z]);
    return { from, to, points: ends, width: 6, cars };
  };
  const roads = new RoadNetwork({
    nodes,
    roads: [road(0, 1), road(1, 2), road(2, 0), road(2, 3), road(3, 4, 'none'), road(4, 0)],
  });
  assert.deepEqual([...roads.loops].sort(), [0, 1, 2]);
});

test('bends in a road become part of the route', () => {
  const nodes = [{ x: 0, z: 0 }, { x: 10, z: 10 }];
  const roads = new RoadNetwork({
    nodes,
    roads: [{ from: 0, to: 1, points: [[0, 0], [10, 0], [10, 10]], width: 6, cars: 'open' }],
  });
  assert.equal(roads.edges.length, 2);
  assert.equal(roads.followToJunction(0, roads.links.get(0)[0]), 1);
});

test('the suspect stays on the roads and keeps moving', () => {
  for (let seed = 1; seed <= 10; seed++) {
    const chase = new Chase(createTestTown(), { random: seeded(seed), rules: { escapeSeconds: 1e9 } });
    const player = parked();
    chase.start(player);
    let slow = 0;
    for (let t = 0; t < 120; t += DT) {
      chase.update(DT, player);
      const { distance, edge } = chase.roads.nearest(chase.suspect.x, chase.suspect.z);
      assert.ok(distance < edge.width / 2 + 2, `seed ${seed}: ${distance.toFixed(1)} m off the road at ${t.toFixed(1)} s`);
      slow = Math.abs(chase.suspect.speed) < 1 ? slow + DT : 0;
      assert.ok(slow < 4, `seed ${seed}: stuck at ${t.toFixed(1)} s`);
    }
  }
});

test('a parked police car loses the suspect', () => {
  for (let seed = 1; seed <= 10; seed++) {
    const chase = new Chase(createTestTown(), { random: seeded(seed) });
    const player = parked();
    chase.start(player);
    for (let t = 0; t < 120 && chase.phase === 'chasing'; t += DT) chase.update(DT, player);
    assert.equal(chase.phase, 'escaped', `seed ${seed}`);
  }
});

test('a police car that keeps up makes the arrest', () => {
  const times = [];
  for (let seed = 1; seed <= 10; seed++) {
    const chase = new Chase(createTestTown(), { random: seeded(seed) });
    const player = parked();
    chase.start(player);
    while (chase.phase === 'chasing' && chase.elapsed < 240) {
      drivePolice(player, chase, DT, 28);
      chase.update(DT, player);
    }
    assert.equal(chase.phase, 'caught', `seed ${seed} after ${chase.elapsed.toFixed(0)} s`);
    times.push(chase.elapsed);
  }
  console.log('arrest times (s):', times.map((t) => t.toFixed(0)).join(' '));
});

test('chases take different routes', () => {
  const routes = new Set();
  for (let i = 0; i < 10; i++) {
    const chase = new Chase(createTestTown(), { rules: { escapeSeconds: 1e9 } });
    const player = parked();
    chase.start(player);
    for (let t = 0; t < 20; t += DT) chase.update(DT, player);
    routes.add(`${Math.round(chase.suspect.x / 10)},${Math.round(chase.suspect.z / 10)}`);
  }
  assert.ok(routes.size >= 4, `only ${routes.size} different outcomes`);
});

test('on the Harbourside streets the suspect stays on the road and gets well away', async () => {
  const map = JSON.parse(await readFile(new URL('../map/data/harbourside.json', import.meta.url)));
  for (let seed = 1; seed <= 4; seed++) {
    const chase = new Chase(map, { random: seeded(seed * 99991), rules: { escapeSeconds: 1e9 } });
    const player = { ...chase.roads.startNear(310, 0), vx: 0, vz: 0 };
    chase.start(player);
    let furthest = 0;
    let slow = 0;
    for (let i = 0; i < 45 * 60; i++) {
      chase.update(DT, player);
      const { x, z, speed } = chase.suspect;
      furthest = Math.max(furthest, chase.distance);
      slow = Math.abs(speed) < 1 ? slow + DT : 0;
      assert.ok(slow < 4, `seed ${seed}: stuck at ${x.toFixed(0)}, ${z.toFixed(0)}`);
      if (i % 30) continue;
      const { distance, edge } = chase.roads.nearest(x, z);
      assert.ok(distance < edge.width / 2 + 5, `seed ${seed}: off the road at ${x.toFixed(0)}, ${z.toFixed(0)}`);
    }
    assert.ok(furthest > 250, `seed ${seed}: only got ${furthest.toFixed(0)} m away`);
  }
});

test('a finished chase can be started again', () => {
  const chase = new Chase(createTestTown(), { random: seeded(3) });
  const player = parked();
  chase.start(player);
  while (chase.phase === 'chasing') chase.update(DT, player);
  chase.start(player);
  assert.equal(chase.phase, 'chasing');
  assert.equal(chase.arrest, 0);
  assert.equal(chase.escape, 0);
  assert.equal(chase.suspect.damage, 0);
});
