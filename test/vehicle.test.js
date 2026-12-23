import test from 'node:test';
import assert from 'node:assert/strict';
import { createVehicle, forwardSpeed, stepVehicle } from '../src/vehicle/physics.js';
import { beaconPattern } from '../src/vehicle/beacons.js';

const MPH = 0.44704;

/** Drives until `until(car)` is true or `limit` seconds pass, and returns the time taken. */
function drive(car, input, limit, until = () => false, dt = 1 / 60) {
  let time = 0;
  while (time < limit && !until(car)) {
    stepVehicle(car, input, dt);
    time += dt;
  }
  return time;
}

function carAt(speed) {
  const car = createVehicle();
  car.vz = -speed; // heading 0 faces -Z
  return car;
}

test('0 to 60 mph takes 5 to 9 seconds, straight ahead', () => {
  const car = createVehicle();
  const time = drive(car, { throttle: 1 }, 20, (c) => forwardSpeed(c) >= 60 * MPH);
  assert.ok(time > 5 && time < 9, `took ${time}`);
  assert.ok(car.z < 0);
  assert.equal(car.x, 0);
});

test('top speed is between 120 and 150 mph', () => {
  const car = createVehicle();
  drive(car, { throttle: 1 }, 120);
  const mph = forwardSpeed(car) / MPH;
  assert.ok(mph > 120 && mph < 150, `reached ${mph}`);
});

test('full braking from 60 mph stops in 25 to 45 metres', () => {
  const car = carAt(60 * MPH);
  drive(car, { brake: 1 }, 10, (c) => forwardSpeed(c) < 0.5);
  assert.ok(-car.z > 25 && -car.z < 45, `took ${-car.z} m`);
});

test('holding the brake after stopping reverses, up to a modest speed', () => {
  const car = createVehicle();
  drive(car, { brake: 1 }, 15);
  assert.ok(forwardSpeed(car) < -5 && forwardSpeed(car) > -12, `${forwardSpeed(car)}`);
});

test('a car left alone rolls to a complete stop', () => {
  const car = carAt(5);
  drive(car, {}, 30);
  assert.deepEqual([car.vx, car.vz, car.yawRate], [0, 0, 0]);
});

test('steering left turns left, and mirrors steering right', () => {
  const left = carAt(10);
  const right = carAt(10);
  drive(left, { steer: 1, throttle: 0.3 }, 1.5);
  drive(right, { steer: -1, throttle: 0.3 }, 1.5);
  assert.ok(left.heading > 0.3 && left.x < 0);
  assert.ok(Math.abs(left.x + right.x) < 1e-9 && Math.abs(left.heading + right.heading) < 1e-9);
});

for (const [mph, metres] of [[15, 5.5], [30, 16], [50, 45]]) {
  test(`full lock at ${mph} mph turns within a ${metres} m radius`, () => {
    const car = carAt(mph * MPH);
    for (let i = 0; i < 300; i++) {
      stepVehicle(car, { steer: 1, throttle: forwardSpeed(car) < mph * MPH ? 1 : 0 }, 1 / 60);
    }
    const radius = Math.hypot(car.vx, car.vz) / car.yawRate;
    assert.ok(radius > 0 && radius < metres, `${radius} m`);
  });
}

test('steering while reversing swings the nose the other way', () => {
  const car = carAt(-5);
  drive(car, { steer: 1, brake: 0.5 }, 1);
  assert.ok(car.heading < -0.1, `${car.heading}`);
});

for (const mph of [30, 60, 100]) {
  test(`full lock at ${mph} mph corners within the tyres' grip and does not spin`, () => {
    const car = carAt(mph * MPH);
    let worstSlide = 0;
    let hardest = 0;
    drive(car, { steer: 1, throttle: 0.4 }, 4, (c) => {
      const travel = Math.atan2(-c.vx, -c.vz);
      const slide = Math.atan2(Math.sin(c.heading - travel), Math.cos(c.heading - travel));
      worstSlide = Math.max(worstSlide, Math.abs(slide));
      hardest = Math.max(hardest, Math.abs(c.leftAccel));
    });
    assert.ok(worstSlide < 0.35, `slid ${worstSlide} rad`);
    assert.ok(hardest > 9 && hardest < 14, `pulled ${hardest} m/s²`);
  });
}

for (const mph of [40, 70, 100]) {
  test(`the car stops turning soon after the steering is released at ${mph} mph`, () => {
    const car = carAt(mph * MPH);
    drive(car, { steer: 1, throttle: 0.3 }, 0.5);
    const turning = car.yawRate;
    drive(car, { throttle: 0.3 }, 0.6);
    assert.ok(Math.abs(car.yawRate) < 0.2 * turning, `${turning} to ${car.yawRate}`);
  });
}

test('the handbrake swings the tail out much further than steering alone', () => {
  const slideAfter = (handbrake) => {
    const car = carAt(18);
    drive(car, { steer: 1, handbrake }, 0.9);
    return Math.abs(car.heading - Math.atan2(-car.vx, -car.vz));
  };
  assert.ok(slideAfter(true) > 0.4, `${slideAfter(true)}`);
  assert.ok(slideAfter(true) > 3 * slideAfter(false));
});

test('handling is nearly the same at 30 and 144 frames a second', () => {
  const run = (dt) => {
    const car = carAt(15);
    drive(car, { steer: 1, throttle: 1 }, 2, undefined, dt);
    return car;
  };
  const a = run(1 / 30);
  const b = run(1 / 144);
  assert.ok(Math.hypot(a.x - b.x, a.z - b.z) < 1, `${Math.hypot(a.x - b.x, a.z - b.z)}`);
});

test('blue lights take turns, and both sides flash', () => {
  const samples = Array.from({ length: 200 }, (_, i) => beaconPattern(i / 100));
  assert.ok(samples.every((s) => s.left === 0 || s.right === 0));
  assert.ok(samples.some((s) => s.left === 1) && samples.some((s) => s.right === 1));
});

test('the smaller lamps and the headlamps also flash in turn', () => {
  const samples = Array.from({ length: 200 }, (_, i) => beaconPattern(i / 100));
  for (const group of ['strobes', 'heads']) {
    assert.ok(samples.every((s) => s[group][0] === 0 || s[group][1] === 0));
    assert.ok([0, 1].every((i) => samples.some((s) => s[group][i] === 1)));
  }
});
