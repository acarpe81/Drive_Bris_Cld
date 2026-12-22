// Car handling with no rendering code, so tests and computer-driven cars can use it too.
//
// It is a "bicycle" model: one front and one rear tyre, each with limited grip. Weight, power
// are estimates for a modern patrol estate. Grip and steering are tuned for fun, not realism.

export const SPEC = {
  mass: 1700, // kg
  yawInertia: 2200, // kg m², lower than a real estate so that it turns in quickly
  axleDistance: 1.35, // m from the car's origin to each axle
  enginePower: 160_000, // W
  maxDriveForce: 9000, // N
  reverseForce: 5000, // N
  maxReverseSpeed: 11, // m/s
  // Grip is well above a real road tyre, for arcade cornering. The front has a little less than
  // the rear, so the car runs wide before it spins.
  frontGrip: 1.3,
  rearGrip: 1.43,
  tyreStiffness: 11,
  brakeShare: 0.85, // share of grip that full braking uses; the rest is left for steering
  stability: 5, // per second; how firmly electronic stability control stops unwanted turning
  handbrakeSideGrip: 0.45,
  drag: 0.6, // N per (m/s)²
  coastForce: 900, // N, rolling resistance plus engine braking
  maxSteer: 0.6, // rad at the wheels
  steerRate: 5.5, // full locks per second
};

const GRAVITY = 9.81;
const MAX_STEP = 1 / 240;

const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
const moveTowards = (from, to, step) => from + clamp(to - from, -step, step);

/**
 * Position (x, z) and heading, world velocity (vx, vz) and yawRate can all be changed from
 * outside, for example after hitting a wall. The other fields are outputs for the visuals.
 */
export function createVehicle({ x = 0, z = 0, heading = 0 } = {}) {
  return {
    x,
    z,
    heading,
    vx: 0,
    vz: 0,
    yawRate: 0,
    steer: 0, // smoothed steering, -1 to 1
    wheelAngle: 0, // rad
    forwardAccel: 0, // m/s²
    leftAccel: 0, // m/s²
    braking: false,
  };
}

/** Speed along the nose in m/s; negative when rolling backwards. */
export function forwardSpeed(car) {
  return -car.vx * Math.sin(car.heading) - car.vz * Math.cos(car.heading);
}

function leftSpeed(car) {
  return -car.vx * Math.cos(car.heading) + car.vz * Math.sin(car.heading);
}

/**
 * Moves the car on by dt seconds.
 * input: { throttle: 0..1, brake: 0..1, steer: -1..1 (positive is left), handbrake: boolean }
 * The brake reverses the car once it has stopped; the throttle brakes a car rolling backwards.
 */
export function stepVehicle(car, input, dt) {
  const steps = Math.ceil(dt / MAX_STEP);
  for (let i = 0; i < steps; i++) step(car, input, dt / steps);
}

function step(car, { throttle = 0, brake = 0, steer = 0, handbrake = false }, dt) {
  const s = SPEC;
  const forward = forwardSpeed(car);
  const left = leftSpeed(car);
  const speed = Math.hypot(forward, left);

  car.steer = moveTowards(car.steer, clamp(steer, -1, 1), s.steerRate * dt);
  car.wheelAngle = car.steer * steerLimit(car.steer, forward, left);

  // Pedals. The brake wins when both are pressed.
  let drive = 0;
  let brakeShare = 0;
  if (brake > 0) {
    if (forward > 0.3 || throttle > 0) brakeShare = brake;
    else drive = -brake * s.reverseForce * clamp((s.maxReverseSpeed + forward) / 2, 0, 1);
  } else if (throttle > 0) {
    if (forward < -0.3) brakeShare = throttle;
    else drive = throttle * Math.min(s.maxDriveForce, s.enginePower / Math.max(forward, 1));
  }
  car.braking = brakeShare > 0;

  // Tyres. Forces are in the car's own frame.
  const axleLoad = (s.mass * GRAVITY) / 2;
  const coast = drive === 0 ? s.coastForce : 0;
  const front = tyre({
    along: forward,
    across: left + s.axleDistance * car.yawRate,
    angle: car.wheelAngle,
    grip: s.frontGrip * axleLoad,
    sideGrip: 1,
    drive: drive / 2,
    resist: brakeShare * s.brakeShare * s.frontGrip * axleLoad + coast / 2,
    dt,
  });
  const rearResist = handbrake ? 0.75 : brakeShare * s.brakeShare;
  const rear = tyre({
    along: forward,
    across: left - s.axleDistance * car.yawRate,
    angle: 0,
    grip: s.rearGrip * axleLoad,
    sideGrip: handbrake ? s.handbrakeSideGrip : 1,
    drive: handbrake ? 0 : drive / 2,
    resist: rearResist * s.rearGrip * axleLoad + coast / 2,
    dt,
  });

  const forwardForce = front.along + rear.along - s.drag * speed * forward;
  const leftForce = front.across + rear.across - s.drag * speed * left;
  car.forwardAccel = forwardForce / s.mass;
  car.leftAccel = leftForce / s.mass;

  const sin = Math.sin(car.heading);
  const cos = Math.cos(car.heading);
  car.vx += (-car.forwardAccel * sin - car.leftAccel * cos) * dt;
  car.vz += (-car.forwardAccel * cos + car.leftAccel * sin) * dt;
  car.yawRate += ((s.axleDistance * (front.across - rear.across)) / s.yawInertia) * dt;

  // Stability control, off while the handbrake is on. Without it the car keeps turning for a
  // second or more after the steering is released at speed.
  if (!handbrake) {
    const limit = (s.frontGrip * GRAVITY) / Math.max(speed, 1);
    const asked = clamp((forward * Math.tan(car.wheelAngle)) / (2 * s.axleDistance), -limit, limit);
    const excess = car.yawRate - asked;
    if (excess * car.yawRate > 0) car.yawRate -= excess * Math.min(s.stability * dt, 1);
  }

  // Settle completely instead of creeping when nothing is pushing the car.
  if (drive === 0 && Math.hypot(car.vx, car.vz) < 0.1) {
    car.vx = car.vz = car.yawRate = 0;
  }

  car.x += car.vx * dt;
  car.z += car.vz * dt;
  car.heading += car.yawRate * dt;
}

/**
 * Keyboards only give full lock, so the limit falls with speed to about what the tyres can
 * use. When the car slides, steering into the slide gets the extra angle needed to catch it.
 */
function steerLimit(steer, forward, left) {
  const s = SPEC;
  const cornering = (2 * s.axleDistance * s.frontGrip * GRAVITY) / Math.max(forward * forward, 1);
  const slide = forward > 3 ? Math.atan2(left, forward) : 0;
  const catching = Math.sign(steer) === Math.sign(slide) ? Math.abs(slide) : 0;
  return Math.min(s.maxSteer, Math.atan(cornering) + 0.06 + catching);
}

/** Force from one axle, returned in the car's frame. */
function tyre({ along, across, angle, grip, sideGrip, drive, resist, dt }) {
  const cos = Math.cos(angle);
  const sin = Math.sin(angle);
  const rolling = along * cos + across * sin;
  const sliding = -along * sin + across * cos;

  // Brakes and rolling resistance may stop the wheel but never push it backwards.
  const stoppingForce = (Math.abs(rolling) * SPEC.mass) / 2 / dt;
  const wanted = drive - Math.sign(rolling) * Math.min(resist, stoppingForce);
  const lengthways = clamp(wanted, -grip, grip);

  // Grip is shared: whatever driving or braking uses is not available for cornering.
  const spare = Math.sqrt(grip * grip - lengthways * lengthways) * sideGrip;
  const slip = Math.atan2(sliding, Math.max(Math.abs(rolling), 3));
  const sideways = -spare * Math.sin(1.4 * Math.atan(SPEC.tyreStiffness * slip));

  return {
    along: lengthways * cos - sideways * sin,
    across: lengthways * sin + sideways * cos,
  };
}
