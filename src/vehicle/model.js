import * as THREE from 'three';
import { curve, path, write } from './bodywork.js';
import { createCar, numberPlate } from './car.js';
import { SPEC } from './physics.js';

// An original patrol estate. The yellow and blue checks follow the general UK style, but it copies
// no real maker's car, and the force named on it and its number plate are invented.

const YELLOW = '#cfdc1c';
const BLUE = '#123a92';
const RED = '#b3151b';
const WHITE = '#d9dcdd';
const GAP = '#07080a';

const ESTATE = {
  nose: 2.28,
  tail: -2.28,
  top: curve([[-2.28, 0.99], [-2.2, 1.09], [-2.04, 1.31], [-1.92, 1.42], [-1.5, 1.465], [-0.6, 1.485], [0, 1.47], [0.25, 1.425], [0.6, 1.25], [1.0, 1.035], [1.13, 0.985], [1.5, 0.945], [1.9, 0.875], [2.15, 0.8], [2.28, 0.735]]),
  belt: curve([[-2.28, 0.92], [-1.5, 0.96], [0, 0.945], [1, 0.925], [1.6, 0.87], [2.28, 0.68]]),
  half: curve([[-2.28, 0.755], [-2.2, 0.83], [-1.95, 0.895], [-1.35, 0.92], [0, 0.912], [1.35, 0.92], [1.8, 0.89], [2.1, 0.8], [2.28, 0.64]]),
  roofHalf: curve([[-2.28, 0.7], [-2, 0.63], [-1.8, 0.605], [0, 0.6], [0.3, 0.62], [1, 0.755], [1.15, 0.8], [1.7, 0.78], [2.28, 0.54]]),
  sill: curve([[-2.28, 0.33], [-2.0, 0.24], [-1.7, 0.2], [1.8, 0.19], [2.1, 0.2], [2.28, 0.235]]),
  lean: (() => {
    const front = curve([[0.2, -0.05], [0.33, 0.035], [0.48, 0.035], [0.6, 0.01], [0.74, -0.06]]);
    const back = curve([[0.33, 0.05], [0.42, -0.045], [0.58, -0.045], [0.65, 0], [1, 0.03]]);
    const near = (d) => Math.max(0, 1 - d / 0.4) ** 2;
    return (s, y, x) => near(2.28 - s) * (front(y) + 0.09 * (1 - (x / 0.8) ** 2)) + near(s + 2.28) * (back(y) - 0.05 * (1 - (x / 0.8) ** 2));
  })(),
};

/** Returns { object, update }. The object's origin is on the ground, midway between the axles. */
export function createPoliceCar() {
  const car = createCar(ESTATE, {
    paint: { color: 0xc9cccd },
    dirt: 0.85,
    axle: SPEC.axleDistance,
    wheelRadius: 0.34,
    wheelTrack: 0.772,
    spokes: 5,
  });
  const { object, body, add, addSkin, addSides, trim, GLASS } = car;
  const VINYL = { roughness: 0.38 };

  // Sides.
  addSides([-2.4, 0.15, 2.4, 1.5], 850, drawSide, VINYL, (ctx, side) => {
    write(ctx, 'POLICE', side * 0.12, 0.715, 0.2, BLUE, { width: 1.06, spacing: 4 });
    write(ctx, 'HARBOURSIDE CONSTABULARY', side * 0.12, 0.545, 0.05, BLUE, { width: 1.0, spacing: 4 });
    write(ctx, 'Emergency call 999', side * -1.72, 0.945, 0.035, BLUE, { width: 0.4 });
  });
  addSides([-2.1, 0.93, 1.0, 1.46], 500, drawSideGlass, GLASS);

  // Top: windscreen, bonnet and roof markings.
  addSkin('top', [-0.95, -2.3, 0.95, 2.2], 480, drawTop, VINYL);
  addSkin('top', [-0.95, -1.2, 0.95, -0.1], 480, drawWindscreen, GLASS);

  // Nose.
  addSkin('front', [-0.95, 0.15, 0.95, 0.9], 850, drawNose, { roughness: 0.55 });
  addSkin('front', [-0.95, 0.5, 0.95, 0.85], 850, drawHeadlampGlass, GLASS);
  const running = addSkin('front', [-0.95, 0.5, 0.95, 0.85], 850, drawRunningLights, { glow: 7 });

  // Tail.
  addSkin('rear', [-0.95, 0.25, 0.95, 1.45], 850, drawTail, VINYL);
  addSkin('rear', [-0.95, 0.98, 0.95, 1.45], 500, drawRearGlass, GLASS);
  const tailLamps = addSkin('rear', [-0.95, 0.6, 0.95, 1.0], 850, drawTailLamps, { glow: 1.4 });
  const brakeLamps = addSkin('rear', [-0.95, 0.6, 0.95, 1.45], 700, drawBrakeLamps, { glow: 0.001 });

  car.addMirrors(0.74, 0.985, trim);
  car.addHandles([[-0.16, 0.835], [-1.02, 0.845]], trim);

  // Roof rails and aerials.
  for (const side of [-1, 1]) {
    add(new THREE.CapsuleGeometry(0.014, 1.5, 4, 8).rotateX(Math.PI / 2 + 0.012), trim, [side * 0.545, 1.455, 0.9]);
  }
  add(new THREE.CylinderGeometry(0.003, 0.005, 0.42, 6).rotateX(0.35), trim, [0.18, 1.67, 1.25]);
  add(new THREE.CylinderGeometry(0.035, 0.045, 0.03, 16), trim, [0.18, 1.483, 1.18]);
  add(new THREE.CylinderGeometry(0.06, 0.07, 0.035, 20), trim, [-0.2, 1.488, 1.1]);
  // Wipers.
  for (const x of [-0.42, 0.2]) {
    const wiper = add(new THREE.BoxGeometry(0.62, 0.012, 0.018), trim, [x + 0.1, 1.045, -0.985]);
    wiper.rotation.set(0.5, 0.05, 0.02);
  }

  const beacons = addBeacons(body, add, trim);

  // Dipped headlights on the road ahead.
  const beam = new THREE.SpotLight(0xe8f0ff, 160, 48, 0.62, 0.75, 1.5);
  beam.position.set(0, 0.72, -2.2);
  beam.target.position.set(0, -0.6, -16);
  body.add(beam, beam.target);

  /** Matches the model to the physics state. `pattern` comes from beaconPattern, or null when off. */
  function update(state, speed, pattern, dt) {
    car.pose(state, speed, dt);
    brakeLamps.emissiveIntensity = state.braking ? 9 : 0;
    brakeLamps.opacity = state.braking ? 1 : 0;
    beacons.update(pattern);
  }

  return { object, update, lamps: { running, tailLamps } };
}

function addBeacons(body, add, trim) {
  // Low roof bar: a black tray, a blue lens and a row of LED blocks inside each half.
  const oval = (width, depth) => {
    const [w, d] = [width / 2, depth / 2];
    const shape = new THREE.Shape();
    shape.moveTo(-w + 0.1, -d);
    shape.lineTo(w - 0.1, -d);
    shape.quadraticCurveTo(w, -d, w, -d * 0.2);
    shape.quadraticCurveTo(w, d, w - 0.16, d);
    shape.lineTo(-w + 0.16, d);
    shape.quadraticCurveTo(-w, d, -w, -d * 0.2);
    shape.quadraticCurveTo(-w, -d, -w + 0.1, -d);
    return shape;
  };
  const slab = (width, depth, height) =>
    new THREE.ExtrudeGeometry(oval(width, depth), { depth: height, bevelThickness: 0.012, bevelSize: 0.012, bevelSegments: 3, curveSegments: 12 }).rotateX(Math.PI / 2);
  const z = 0.2;
  add(slab(1.22, 0.27, 0.012), trim, [0, 1.507, z]).castShadow = true;
  add(slab(1.2, 0.25, 0.012), trim, [0, 1.593, z]);
  const lens = new THREE.MeshStandardMaterial({ color: 0x0a2c9c, roughness: 0.08, transparent: true, opacity: 0.5, depthWrite: false });
  add(slab(1.19, 0.245, 0.055), lens, [0, 1.577, z]).renderOrder = 60;
  add(new THREE.BoxGeometry(0.16, 0.06, 0.2), trim, [0, 1.547, z]);
  for (const x of [-0.45, 0.45]) add(new THREE.BoxGeometry(0.07, 0.05, 0.1), trim, [x, 1.48, z]);

  const lamp = () => new THREE.MeshStandardMaterial({ color: 0x10182c, emissive: 0x1238ff, emissiveIntensity: 0, roughness: 0.3 });
  const [left, right] = [lamp(), lamp()];
  const glows = [];
  for (const [side, blue] of [[-1, left], [1, right]]) {
    for (let i = 0; i < 4; i++) {
      for (const face of [-1, 1]) add(new THREE.BoxGeometry(0.095, 0.036, 0.02), blue, [side * (0.15 + i * 0.115), 1.547, z + face * 0.09]);
    }
    const tip = add(new THREE.BoxGeometry(0.02, 0.036, 0.1), blue, [side * 0.575, 1.547, z]);
    tip.rotation.y = side * 0.1;
    add(new THREE.BoxGeometry(0.13, 0.03, 0.02), blue, [side * 0.2, 0.5, -2.405]); // grille
    const glow = new THREE.PointLight(0x1f4bff, 0, 34, 1.5);
    glow.position.set(side * 1.1, 2.0, z);
    body.add(glow);
    glows.push(glow);
  }
  return {
    update(pattern) {
      left.emissiveIntensity = (pattern?.left ?? 0) * 26;
      right.emissiveIntensity = (pattern?.right ?? 0) * 26;
      glows[0].intensity = (pattern?.leftGlow ?? 0) * 36;
      glows[1].intensity = (pattern?.rightGlow ?? 0) * 36;
    },
  };
}

// The drawings below are in metres; see VIEWS in car.js for which way each one faces.

const both = (points) => [points, points.map(([x, y]) => [-x, y])];

function drawSide(ctx) {
  // Two rows of checks, 0.5 m by 0.22 m.
  const [bottom, rowHeight, columnWidth] = [0.41, 0.225, 0.5];
  for (let row = 0; row < 2; row++) {
    for (let column = 0; column < 9; column++) {
      ctx.fillStyle = (row + column) % 2 ? BLUE : YELLOW;
      ctx.fillRect(-2.27 + column * columnWidth, bottom + row * rowHeight, columnWidth + 0.002, rowHeight + 0.002);
    }
  }
  path(ctx, [[-0.55, 0.49], [0.79, 0.49], [0.79, 0.86], [-0.55, 0.86]], { fill: WHITE });
  // Plastic sill.
  path(ctx, [[-2.4, 0.15], [2.4, 0.15], [2.4, 0.275], [-2.4, 0.275]], { fill: '#0d0e0f' });
  path(ctx, [[-2.4, 0.2], [-1.6, 0.2], [-1.6, 0.44], [-2.4, 0.44]], { fill: '#0c0d0e' });
  // Gaps between the panels, with a thin worn edge beside each.
  const gaps = [
    [[0.98, 0.29], [0.99, 0.6], [0.93, 0.955]],
    [[-0.3, 0.29], [-0.31, 0.7], [-0.33, 0.97]],
    [[-0.86, 0.29], [-0.9, 0.42], [-1.1, 0.68], [-1.22, 0.8], [-1.25, 0.97]],
    [[-0.86, 0.29], [0.98, 0.29]],
    [[1.78, 0.47], [1.86, 0.66], [2.02, 0.72]],
    [[-1.77, 0.45], [-1.95, 0.56], [-2.3, 0.6]],
    [[-1.99, 0.62], [-2.03, 0.97]],
  ];
  for (const line of gaps) {
    path(ctx, line.map(([x, y]) => [x + 0.004, y - 0.002]), { stroke: 'rgba(255,255,255,0.28)', width: 0.004, close: false });
    path(ctx, line, { stroke: GAP, width: 0.0065, close: false });
  }
  path(ctx, [[-1.62, 0.72], [-1.44, 0.72], [-1.44, 0.88], [-1.62, 0.88]], { stroke: GAP, width: 0.004, radius: 0.02 }); // fuel flap
  // Shadow where the handles sink into the doors.
  for (const x of [-0.16, -1.02]) {
    ctx.fillStyle = 'rgba(5,5,8,0.5)';
    ctx.beginPath();
    ctx.ellipse(x, 0.83, 0.1, 0.024, 0, 0, Math.PI * 2);
    ctx.fill();
  }
  // Scuffs and scratches.
  let n = 7;
  const next = () => (n = (n * 16807) % 2147483647) / 2147483647;
  for (let i = 0; i < 60; i++) {
    const [x, y] = [next() * 4.4 - 2.2, 0.3 + next() * 0.5];
    path(ctx, [[x, y], [x + next() * 0.14 - 0.03, y + next() * 0.02 - 0.01]], { stroke: `rgba(${next() > 0.5 ? '240,240,240' : '20,20,20'},${0.1 + next() * 0.22})`, width: 0.0015, close: false });
  }
  // Rubber seal round the windows.
  path(ctx, SIDE_GLASS, { stroke: '#08090a', width: 0.034, radius: 0.03 });
}

const SIDE_GLASS = [[0.86, 0.975], [0.6, 1.13], [0.13, 1.385], [-0.6, 1.412], [-1.4, 1.395], [-1.74, 1.35], [-1.97, 1.05], [-1.92, 0.985]];

function drawSideGlass(ctx) {
  path(ctx, SIDE_GLASS, { fill: '#0b0f12', radius: 0.03 });
  ctx.save();
  ctx.clip();
  // Seats and headrests, just visible inside.
  ctx.fillStyle = 'rgba(52,58,62,0.55)';
  for (const x of [-0.12, -0.98]) {
    ctx.beginPath();
    ctx.ellipse(x - 0.03, 1.21, 0.075, 0.085, 0.15, 0, Math.PI * 2);
    ctx.ellipse(x, 0.98, 0.15, 0.17, 0.1, 0, Math.PI * 2);
    ctx.fill();
  }
  // Pillars.
  for (const [x, w] of [[-0.32, 0.075], [-1.25, 0.06], [0.52, 0.02]]) path(ctx, [[x - w, 0.9], [x + w, 0.9], [x + w - 0.03, 1.5], [x - w - 0.03, 1.5]], { fill: '#030404' });
  ctx.restore();
}

function drawTop(ctx) {
  // Here y is distance behind the axle midpoint, so the bonnet is at the bottom.
  write(ctx, 'POLICE', 0, -1.6, 0.17, BLUE, { width: 0.95, spacing: 4 });
  // The roof code reads from behind, where the helicopter and the player are.
  ctx.save();
  ctx.translate(0, 0.72);
  ctx.rotate(Math.PI);
  write(ctx, 'HB 47', 0, 0, 0.32, '#0b0b0c', { width: 0.95, spacing: 6 });
  ctx.restore();
  for (const line of both([[0.7, -1.12], [0.76, -1.5], [0.7, -1.95], [0.58, -2.14]])) path(ctx, line, { stroke: GAP, width: 0.007, close: false });
  path(ctx, [[-0.58, -2.14], [0, -2.19], [0.58, -2.14]], { stroke: GAP, width: 0.007, close: false });
  // Creases in the bonnet.
  for (const line of both([[0.42, -1.15], [0.36, -2.0]])) {
    path(ctx, line, { stroke: 'rgba(0,0,0,0.16)', width: 0.012, close: false });
    path(ctx, line.map(([x, y]) => [x * 0.97, y]), { stroke: 'rgba(255,255,255,0.35)', width: 0.008, close: false });
  }
  path(ctx, WINDSCREEN, { stroke: '#060707', width: 0.05, radius: 0.06 });
  // Black scuttle under the wipers.
  path(ctx, [[-0.72, -1.04], [0.72, -1.04], [0.7, -1.115], [0, -1.15], [-0.7, -1.115]], { fill: '#08090a' });
}

const WINDSCREEN = [[-0.705, -1.04], [0.705, -1.04], [0.545, -0.235], [0, -0.2], [-0.545, -0.235]];

function drawWindscreen(ctx) {
  path(ctx, WINDSCREEN, { fill: '#0c1114', radius: 0.05 });
  ctx.save();
  ctx.clip();
  ctx.fillStyle = 'rgba(48,54,58,0.6)';
  for (const x of [-0.34, 0.34]) {
    ctx.beginPath();
    ctx.ellipse(x, -0.5, 0.11, 0.09, 0, 0, Math.PI * 2);
    ctx.fill();
  }
  path(ctx, [[-0.8, -1.1], [0.8, -1.1], [0.72, -0.9], [-0.72, -0.9]], { fill: 'rgba(30,32,34,0.8)' });
  path(ctx, [[-0.12, -0.33], [0.12, -0.33], [0.1, -0.26], [-0.1, -0.26]], { fill: '#020202' }); // mirror
  ctx.restore();
}

const HEADLAMP = [[0.44, 0.625], [0.6, 0.607], [0.8, 0.645], [0.835, 0.735], [0.66, 0.722], [0.46, 0.69]];

function drawNose(ctx) {
  // Grille with fine bars, and the air intakes below.
  const grille = [[-0.38, 0.69], [0.38, 0.69], [0.41, 0.63], [0.3, 0.475], [-0.3, 0.475], [-0.41, 0.63]];
  path(ctx, grille, { fill: '#030303', stroke: '#24272a', width: 0.016, radius: 0.02 });
  ctx.save();
  path(ctx, grille, { radius: 0.02 });
  ctx.clip();
  for (let y = 0.48; y < 0.7; y += 0.022) path(ctx, [[-0.45, y], [0.45, y]], { stroke: '#1c1e20', width: 0.007, close: false });
  ctx.restore();
  const lower = [[-0.62, 0.36], [0.62, 0.36], [0.56, 0.235], [-0.56, 0.235]];
  path(ctx, lower, { fill: '#050506', radius: 0.02 });
  for (let y = 0.25; y < 0.36; y += 0.024) path(ctx, [[-0.55, y], [0.55, y]], { stroke: '#17191b', width: 0.006, close: false });
  for (const side of both([[0.6, 0.53], [0.8, 0.55], [0.83, 0.4], [0.66, 0.39]])) path(ctx, side, { fill: '#08090a', radius: 0.02 });
  path(ctx, [[-0.95, 0.15], [0.95, 0.15], [0.95, 0.225], [-0.95, 0.225]], { fill: '#0a0b0c' });
  for (const lamp of both(HEADLAMP)) path(ctx, lamp, { stroke: '#050505', width: 0.02, radius: 0.015 });
  numberPlate(ctx, 0, 0.425, '#d8d8d2', 'WX76 QIB', write);
  // A plain round badge, not a real maker's.
  ctx.beginPath();
  ctx.arc(0, 0.655, 0.03, 0, Math.PI * 2);
  ctx.fillStyle = '#8f9498';
  ctx.fill();
  // Stone chips.
  let n = 11;
  const next = () => (n = (n * 16807) % 2147483647) / 2147483647;
  for (let i = 0; i < 90; i++) {
    ctx.fillStyle = `rgba(25,22,20,${0.3 + next() * 0.4})`;
    ctx.fillRect(next() * 1.7 - 0.85, 0.38 + next() * 0.42, 0.003 + next() * 0.004, 0.003 + next() * 0.003);
  }
}

function drawHeadlampGlass(ctx) {
  for (const lamp of both(HEADLAMP)) path(ctx, lamp, { fill: '#101418', radius: 0.012 });
  for (const side of [-1, 1]) {
    for (const [x, y, r] of [[0.57, 0.657, 0.03], [0.69, 0.672, 0.033]]) {
      ctx.beginPath();
      ctx.arc(side * x, y, r, 0, Math.PI * 2);
      ctx.fillStyle = '#59636a';
      ctx.fill();
    }
  }
}

function drawRunningLights(ctx) {
  for (const line of both([[0.47, 0.634], [0.6, 0.62], [0.79, 0.656], [0.82, 0.72]])) path(ctx, line, { stroke: '#f3f7ff', width: 0.011, close: false });
  for (const side of [-1, 1]) {
    for (const [x, y] of [[0.57, 0.657], [0.69, 0.672]]) {
      ctx.beginPath();
      ctx.arc(side * x, y, 0.019, 0, Math.PI * 2);
      ctx.fillStyle = '#fff8ea';
      ctx.fill();
    }
  }
}

function drawTail(ctx) {
  // Red and yellow chevrons pointing up and in.
  ctx.save();
  ctx.beginPath();
  ctx.rect(-0.95, 0.47, 1.9, 0.52);
  ctx.clip();
  ctx.fillStyle = YELLOW;
  ctx.fillRect(-0.95, 0.4, 1.9, 0.7);
  const stripe = 0.17;
  for (const side of [-1, 1]) {
    ctx.save();
    ctx.beginPath();
    ctx.rect(side < 0 ? -1 : 0, 0.4, 1, 0.7);
    ctx.clip();
    for (let i = -1; i < 9; i += 2) {
      const x = i * stripe;
      path(ctx, [[side * x, 1.0], [side * (x + stripe), 1.0], [side * (x + stripe + 0.6), 0.4], [side * (x + 0.6), 0.4]], { fill: RED });
    }
    ctx.restore();
  }
  ctx.restore();
  path(ctx, [[-0.43, 0.755], [0.43, 0.755], [0.43, 0.925], [-0.43, 0.925]], { fill: WHITE });
  write(ctx, 'POLICE', 0, 0.84, 0.125, BLUE, { width: 0.76, spacing: 4 });
  for (const lamp of both(TAIL_LAMP)) path(ctx, lamp, { fill: '#2b0507', stroke: '#080303', width: 0.016, radius: 0.015 });
  path(ctx, [[-0.95, 0.25], [0.95, 0.25], [0.95, 0.44], [-0.95, 0.44]], { fill: '#0c0d0e' });
  // Tailgate and bumper gaps.
  path(ctx, [[-0.62, 1.0], [-0.6, 0.63], [0.6, 0.63], [0.62, 1.0]], { stroke: GAP, width: 0.008, close: false });
  path(ctx, [[-0.92, 0.61], [-0.62, 0.61], [0.62, 0.61], [0.92, 0.61]], { stroke: GAP, width: 0.007, close: false });
  path(ctx, [[-0.33, 0.63], [0.33, 0.63], [0.33, 0.765], [-0.33, 0.765]], { fill: '#090a0b', radius: 0.02 });
  numberPlate(ctx, 0, 0.692, '#d9a800', 'WX76 QIB', write);
  path(ctx, REAR_GLASS, { stroke: '#070808', width: 0.05, radius: 0.04 });
  for (const lamp of both([[0.56, 0.36], [0.72, 0.36], [0.72, 0.395], [0.56, 0.395]])) path(ctx, lamp, { fill: '#7c0f12' });
}

const TAIL_LAMP = [[0.56, 0.79], [0.88, 0.775], [0.88, 0.935], [0.7, 0.945], [0.57, 0.88]];
const REAR_GLASS = [[-0.64, 1.055], [0.64, 1.055], [0.55, 1.385], [-0.55, 1.385]];

function drawRearGlass(ctx) {
  path(ctx, REAR_GLASS, { fill: '#0a0e11', radius: 0.035 });
  for (let y = 1.1; y < 1.36; y += 0.03) path(ctx, [[-0.56, y], [0.56, y]], { stroke: 'rgba(60,42,30,0.5)', width: 0.002, close: false }); // heater
  path(ctx, [[-0.05, 1.075], [0.36, 1.13]], { stroke: '#020202', width: 0.014, close: false }); // wiper
}

function drawTailLamps(ctx) {
  for (const line of both([[0.6, 0.86], [0.7, 0.915], [0.86, 0.905], [0.86, 0.805]])) path(ctx, line, { stroke: '#ff1410', width: 0.02, close: false });
}

function drawBrakeLamps(ctx) {
  for (const lamp of both([[0.62, 0.81], [0.83, 0.8], [0.83, 0.875], [0.7, 0.88]])) path(ctx, lamp, { fill: '#ff2014', radius: 0.01 });
  path(ctx, [[-0.16, 1.4], [0.16, 1.4], [0.16, 1.417], [-0.16, 1.417]], { fill: '#ff2014' });
}
