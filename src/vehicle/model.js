import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { curve, paintSkin, path, write } from './bodywork.js';
import { createCar, numberPlate } from './car.js';
import { createSpray } from './spray.js';

// A BMW X5 (G05) in UK police trim, modelled by eye to the real car's size: 4.94 m long, 2.00 m
// wide, 1.75 m high, with 2.98 m between the axles. It carries no maker's badge. The force named
// on it and its number plate are invented.

const YELLOW = '#cfdc1c';
const BLUE = '#123a92';
const RED = '#b3151b';
const WHITE = '#d9dcdd';
const GAP = '#07080a';
const CLADDING = '#0d0e0f';

const AXLE = 1.488; // for looks only; the handling in physics.js has its own figure
const WHEEL = 0.385;

const X5 = {
  nose: 2.36,
  tail: -2.5,
  top: curve([[-2.5, 1.13], [-2.44, 1.24], [-2.28, 1.5], [-2.17, 1.625], [-1.75, 1.685], [-0.7, 1.72], [-0.1, 1.705], [0.2, 1.65], [0.6, 1.435], [1.0, 1.205], [1.14, 1.145], [1.5, 1.125], [1.9, 1.095], [2.2, 1.04], [2.36, 0.965]]),
  belt: curve([[-2.5, 1.06], [-2, 1.125], [-1, 1.1], [0, 1.075], [0.95, 1.06], [1.6, 1.025], [2.36, 0.875]]),
  half: curve([[-2.5, 0.85], [-2.4, 0.915], [-2.1, 0.965], [-1.5, 0.988], [-0.8, 0.962], [0, 0.957], [0.9, 0.965], [1.5, 0.988], [1.95, 0.955], [2.2, 0.88], [2.36, 0.75]]),
  roofHalf: curve([[-2.5, 0.78], [-2.2, 0.68], [-1.8, 0.655], [0, 0.65], [0.25, 0.67], [1, 0.82], [1.15, 0.87], [1.8, 0.84], [2.36, 0.67]]),
  sill: curve([[-2.5, 0.42], [-2.2, 0.31], [-1.8, 0.27], [1.9, 0.26], [2.2, 0.28], [2.36, 0.32]]),
  lean: (() => {
    const front = curve([[0.28, -0.05], [0.42, 0.03], [0.6, 0.035], [0.8, 0.02], [0.92, -0.045]]);
    const back = curve([[0.4, 0.05], [0.5, -0.04], [0.68, -0.05], [0.76, 0], [1.13, 0.02]]);
    const near = (d) => Math.max(0, 1 - d / 0.38) ** 2;
    return (s, y, x) => near(2.36 - s) * (front(y) + 0.08 * (1 - (x / 0.85) ** 2)) + near(s + 2.5) * (back(y) - 0.045 * (1 - (x / 0.9) ** 2));
  })(),
};

const both = (points) => [points, points.map(([x, y]) => [-x, y])];

// Window openings. The body is cut to these, and the glass is drawn in them.
const SIDE_GLASS = [[0.89, 1.1], [0.6, 1.275], [0.12, 1.565], [-0.5, 1.61], [-1.3, 1.592], [-1.85, 1.525], [-2.1, 1.385], [-1.98, 1.2], [-1.74, 1.14]];
const WINDSCREEN = [[-0.76, -1.03], [0.76, -1.03], [0.6, -0.19], [0, -0.15], [-0.6, -0.19]];
const REAR_GLASS = [[-0.68, 1.2], [0.68, 1.2], [0.58, 1.565], [-0.58, 1.565]];
const WINDOWS = {
  side: { box: [-2.3, 1.02, 1.05, 1.68], outline: SIDE_GLASS, radius: 0.035 },
  top: { box: [-0.95, -1.15, 0.95, -0.05], outline: WINDSCREEN, radius: 0.05 },
  rear: { box: [-0.95, 1.1, 0.95, 1.65], outline: REAR_GLASS, radius: 0.04 },
};

const HEADLAMP = [[0.44, 0.875], [0.62, 0.855], [0.8, 0.868], [0.9, 0.9], [0.9, 0.975], [0.7, 0.965], [0.45, 0.94]];
const TAIL_LAMP = [[0.44, 1.02], [0.72, 1.03], [0.76, 0.93], [0.885, 0.925], [0.885, 1.092], [0.7, 1.115], [0.44, 1.085]];
const KIDNEY = [[0.035, 0.935], [0.26, 0.94], [0.37, 0.905], [0.385, 0.8], [0.33, 0.635], [0.26, 0.605], [0.06, 0.605], [0.03, 0.64]];

/** Returns { object, update }. The object's origin is on the ground, midway between the axles. */
export function createPoliceCar() {
  const windows = {};
  for (const [name, { box, outline, radius }] of Object.entries(WINDOWS)) {
    windows[name] = { box, map: paintSkin(box, 420, (ctx) => path(ctx, outline, { fill: '#fff', radius }), { colour: false }) };
  }
  const car = createCar(X5, {
    paint: { color: 0xc9cccd },
    dirt: 0.8,
    axle: AXLE,
    wheelRadius: WHEEL,
    wheelTrack: 0.838,
    spokes: 5,
    rim: 0.268,
    tyreWidth: 0.275,
    archGap: 0.055,
    caliper: new THREE.MeshStandardMaterial({ color: 0x12306e, roughness: 0.4 }),
    windows,
  });
  const { object, body, add, addSkin, addSides, addTrim, onBody, trim } = car;
  const VINYL = { roughness: 0.38 };
  const CLEAR = { roughness: 0.05, metalness: 0, clear: true };

  addSides([-2.62, 0.2, 2.5, 1.72], 800, drawSide, VINYL, (ctx, side) => {
    write(ctx, 'POLICE', side * 0.23, 0.875, 0.22, BLUE, { width: 1.1, spacing: 4 });
    write(ctx, 'HARBOURSIDE CONSTABULARY', side * 0.23, 0.68, 0.052, BLUE, { width: 1.06, spacing: 4 });
    write(ctx, 'INTERCEPTOR', side * -1.79, 1.09, 0.042, BLUE, { width: 0.42, spacing: 8 });
  });
  addSkin('top', [-0.98, -2.45, 0.98, 2.4], 480, drawTop, VINYL);
  addSkin('front', [-1, 0.22, 1, 1.02], 850, drawNose, { roughness: 0.55 });
  addSkin('front', [-1, 0.8, 1, 1.02], 850, drawHeadlampGlass, car.GLASS);
  addSkin('front', [-1, 0.8, 1, 1.02], 850, drawRunningLights, { glow: 4.5 });
  addSkin('rear', [-1, 0.35, 1, 1.68], 850, drawTail, VINYL);
  addSkin('rear', [-1, 0.85, 1, 1.15], 850, drawTailLamps, { glow: 1.5 });
  const brakeLamps = addSkin('rear', [-1, 0.85, 1, 1.68], 700, drawBrakeLamps, { glow: 0.001 });

  addCabin(add);
  addSides(WINDOWS.side.box, 500, drawSideGlass, CLEAR);
  addSkin('top', WINDOWS.top.box, 480, drawWindscreen, CLEAR);
  addSkin('rear', WINDOWS.rear.box, 500, drawRearGlass, CLEAR);

  addBrightwork({ add, addTrim, onBody, trim });
  car.addMirrors(0.8, 1.13, trim, 1.15);
  const handle = new THREE.MeshStandardMaterial({ color: 0x18191b, roughness: 0.4 });
  car.addHandles([[-0.12, 0.985], [-1.08, 1.0]], handle);

  // Roof rails, spoiler and aerials.
  for (const side of [-1, 1]) {
    const x = side * 0.6;
    const rail = new THREE.CatmullRomCurve3([[0.12, 1.655], [0.02, 1.715], [-0.7, 1.745], [-1.6, 1.725], [-1.82, 1.66]].map(([s, y]) => new THREE.Vector3(x, y, -s)));
    add(new THREE.TubeGeometry(rail, 40, 0.016, 8), trim).castShadow = true;
  }
  const spoiler = add(new RoundedBoxGeometry(1.02, 0.026, 0.17, 3, 0.012), new THREE.MeshPhysicalMaterial({ color: 0xc9cccd, roughness: 0.42, clearcoat: 1, clearcoatRoughness: 0.13 }), [0, 1.632, 2.13]);
  spoiler.rotation.x = 0.2;
  spoiler.castShadow = true;
  add(new THREE.CylinderGeometry(0.003, 0.005, 0.42, 6).rotateX(0.35), trim, [0.2, 1.91, 1.5]);
  add(new THREE.CylinderGeometry(0.035, 0.045, 0.03, 16), trim, [0.2, 1.712, 1.43]);
  add(new THREE.CylinderGeometry(0.06, 0.07, 0.035, 20), trim, [-0.22, 1.718, 1.32]);
  for (const x of [-0.42, 0.22]) {
    const wiper = add(new THREE.BoxGeometry(0.66, 0.012, 0.018), trim, [x + 0.1, 1.222, -0.985]);
    wiper.rotation.set(0.5, 0.05, 0.02);
  }

  const beacons = addBeacons(body, add, trim, onBody);

  // Dipped headlights on the road ahead. The low decay stops the near edge of the pool of light
  // from burning out into a hard curve.
  const beam = new THREE.SpotLight(0xe8f0ff, 15, 52, 0.66, 1, 0.65);
  beam.position.set(0, 0.92, -2.3);
  beam.target.position.set(0, -0.6, -18);
  body.add(beam, beam.target);
  const spray = createSpray({ track: 0.84, axle: AXLE });

  /** Matches the model to the physics state. `pattern` comes from beaconPattern, or null when off. */
  function update(state, speed, pattern, dt) {
    car.pose(state, speed, dt);
    brakeLamps.emissiveIntensity = state.braking ? 9 : 0;
    brakeLamps.opacity = state.braking ? 1 : 0;
    beacons.update(pattern);
    spray.update(state, speed, dt);
  }

  // Spray hangs in the air behind the car, so it belongs to the street and not to the car.
  return { object, update, spray: spray.object, mist: [spray.object] };
}

/** Seats, dashboard, wheel and an officer driving, seen through the glass. */
function addCabin(add) {
  const make = (color, roughness = 0.9) => new THREE.MeshStandardMaterial({ color, roughness, envMapIntensity: 0.35 });
  const [cloth, plastic, black, skin, vest] = [make(0x24262a), make(0x15161a, 0.7), make(0x0a0b0e), make(0x8a5f49, 0.7), make(0x8f9a1c, 0.8)];
  const block = (w, h, d, material, position, tilt = 0, radius = 0.04) => {
    const mesh = add(new RoundedBoxGeometry(w, h, d, 3, radius), material, position);
    mesh.rotation.x = tilt;
    return mesh;
  };
  block(1.66, 0.05, 3.3, black, [0, 0.8, 0.55], 0, 0.02);
  block(1.6, 0.26, 0.42, plastic, [0, 1.03, -0.82], 0.08, 0.09);
  block(0.42, 0.05, 0.2, black, [0.38, 1.19, -0.72], 0.1, 0.02); // instrument hood
  block(0.3, 0.17, 0.02, make(0x0c1a2a, 0.2), [0, 1.23, -0.66], -0.15, 0.008); // screen
  for (const x of [-0.38, 0.38]) {
    block(0.52, 0.17, 0.52, cloth, [x, 0.88, 0.12]);
    block(0.5, 0.66, 0.14, cloth, [x, 1.17, 0.42], 0.2);
    block(0.27, 0.18, 0.1, cloth, [x, 1.535, 0.5], 0.12);
  }
  block(1.4, 0.17, 0.5, cloth, [0, 0.9, 1.05]);
  block(1.4, 0.58, 0.14, cloth, [0, 1.15, 1.35], 0.22);
  for (const x of [-0.45, 0.45]) block(0.25, 0.16, 0.09, cloth, [x, 1.46, 1.42]);
  // Load-bay cage and kit.
  for (let x = -0.6; x <= 0.6; x += 0.12) block(0.012, 0.6, 0.012, plastic, [x, 1.36, 1.58], 0.1, 0.004);
  block(1.2, 0.3, 0.5, black, [0, 1.0, 1.9]);
  const wheel = add(new THREE.TorusGeometry(0.18, 0.016, 10, 32), black, [0.38, 1.16, -0.42]);
  wheel.rotation.x = -0.35;
  block(0.32, 0.05, 0.03, black, [0.38, 1.16, -0.42], -0.35, 0.012);
  // The officer.
  block(0.42, 0.5, 0.24, black, [0.38, 1.2, 0.24], 0.16, 0.1);
  block(0.34, 0.36, 0.26, vest, [0.38, 1.21, 0.225], 0.16, 0.08);
  add(new THREE.SphereGeometry(0.098, 20, 16).scale(0.85, 1.18, 1), skin, [0.38, 1.525, 0.2]);
  add(new THREE.SphereGeometry(0.107, 20, 10, 0, Math.PI * 2, 0, Math.PI * 0.45).scale(0.88, 1.05, 1), black, [0.38, 1.54, 0.215]);
  for (const side of [-1, 1]) {
    const arm = add(new THREE.CapsuleGeometry(0.05, 0.42, 4, 10), black, [0.38 + side * 0.19, 1.2, -0.08]);
    arm.rotation.x = 1.3;
    add(new THREE.SphereGeometry(0.045, 12, 8), skin, [0.38 + side * 0.17, 1.2, -0.38]);
  }
}

/** Grille frames and bars, window surrounds and other raised trim. */
function addBrightwork({ add, addTrim, onBody, trim }) {
  const chrome = new THREE.MeshStandardMaterial({ color: 0x9a9fa4, roughness: 0.18, metalness: 1 });
  const gloss = new THREE.MeshStandardMaterial({ color: 0x050506, roughness: 0.15 });
  const slat = new THREE.MeshStandardMaterial({ color: 0x3b3e41, roughness: 0.3, metalness: 0.7 });
  // A plain round badge on the front edge of the bonnet.
  const badge = add(new THREE.CylinderGeometry(0.036, 0.036, 0.008, 28), chrome, onBody('top', [0, -2.33], 0.002).toArray());
  badge.rotation.x = -0.5;
  for (const kidney of both(KIDNEY)) {
    addTrim('front', kidney, 0.013, chrome, { closed: true, out: 0.008, detail: 8 });
    const side = Math.sign(kidney[1][0]);
    for (let i = 0; i < 8; i++) {
      const x = side * (0.068 + i * 0.038);
      const lean = i > 5 ? 0.03 * (i - 5) : 0; // the outer corners are cut away
      const top = onBody('front', [x, 0.92 - lean * 0.4], 0.004);
      const bottom = onBody('front', [x, 0.622 + lean * 1.4], 0.004);
      const bar = add(new THREE.BoxGeometry(0.009, top.distanceTo(bottom), 0.022), slat, top.clone().lerp(bottom, 0.5).toArray());
      bar.rotation.x = Math.atan2(top.z - bottom.z, top.y - bottom.y);
    }
  }
  for (const view of ['left', 'right']) {
    addTrim(view, SIDE_GLASS, 0.0095, gloss, { closed: true, out: 0.002, detail: 6 });
    // Rubbing strip low on the doors.
    addTrim(view, [[0.98, 0.475], [0.3, 0.465], [-0.95, 0.475]], 0.016, trim, { out: 0.002 });
  }
  // Exhausts and rear diffuser.
  for (const side of [-1, 1]) {
    const pipe = add(new THREE.TorusGeometry(0.05, 0.011, 8, 24).scale(1.5, 0.75, 1), chrome, [side * 0.62, 0.47, 2.5]);
    pipe.renderOrder = 1;
  }
  // Bonnet creases.
  for (const line of both([[0.3, -2.2], [0.44, -1.8], [0.55, -1.2]])) addTrim('top', line, 0.006, new THREE.MeshStandardMaterial({ color: 0xb9bcbd, roughness: 0.35 }), { out: -0.003 });
}

function addBeacons(body, add, trim, onBody) {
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
  const z = 0.28;
  const y = 1.8;
  add(slab(1.34, 0.29, 0.012), trim, [0, y - 0.04, z]).castShadow = true;
  add(slab(1.32, 0.27, 0.012), trim, [0, y + 0.046, z]);
  const lens = new THREE.MeshStandardMaterial({ color: 0x0a2c9c, roughness: 0.08, transparent: true, opacity: 0.5, depthWrite: false });
  add(slab(1.31, 0.265, 0.055), lens, [0, y + 0.03, z]).renderOrder = 60;
  add(new THREE.BoxGeometry(0.18, 0.06, 0.22), trim, [0, y, z]);
  for (const x of [-0.56, 0.56]) add(new THREE.BoxGeometry(0.06, 0.07, 0.12), trim, [x, y - 0.075, z]);

  const lamp = () => new THREE.MeshStandardMaterial({ color: 0x10182c, emissive: 0x1238ff, emissiveIntensity: 0, roughness: 0.3 });
  const [left, right] = [lamp(), lamp()];
  const glows = [];
  for (const [side, blue] of [[-1, left], [1, right]]) {
    for (let i = 0; i < 4; i++) {
      for (const face of [-1, 1]) add(new THREE.BoxGeometry(0.105, 0.036, 0.02), blue, [side * (0.17 + i * 0.125), y, z + face * 0.1]);
    }
    add(new THREE.BoxGeometry(0.02, 0.036, 0.1), blue, [side * 0.635, y, z]).rotation.y = side * 0.1;
    add(new THREE.BoxGeometry(0.2, 0.03, 0.02), blue, [side * 0.38, 1.53, 2.1]);
    const glow = new THREE.PointLight(0x1f4bff, 0, 34, 1.5);
    glow.position.set(side * 1.15, 2.2, z);
    body.add(glow);
    glows.push(glow);
  }

  // Smaller lamps all round, flashing in two groups. Each sits in a black surround on the bodywork.
  const red = () => new THREE.MeshStandardMaterial({ color: 0x2a0605, emissive: 0xff1206, emissiveIntensity: 0, roughness: 0.3 });
  const white = () => new THREE.MeshStandardMaterial({ color: 0x8e979c, emissive: 0xeaf2ff, emissiveIntensity: 0, roughness: 0.2 });
  const strobes = [lamp(), lamp()];
  const rears = [red(), red()];
  const heads = [white(), white()];
  const place = (view, at, [w, h], material) => {
    const spin = { front: 0, rear: 0, left: Math.PI / 2, right: Math.PI / 2 }[view];
    const box = (grow, out, skin) => {
      const mesh = add(new THREE.BoxGeometry(w + grow, h + grow, 0.022), skin, onBody(view, at, out).toArray());
      mesh.rotation.y = spin;
    };
    box(0.018, 0, trim);
    box(0, 0.008, material);
  };
  for (const [index, side] of [-1, 1].entries()) {
    const [a, b] = [strobes[index], strobes[1 - index]];
    const flank = side < 0 ? 'left' : 'right';
    place('front', [side * 0.19, 0.84], [0.15, 0.036], a); // grille
    place('front', [side * 0.19, 0.7], [0.15, 0.036], b);
    place('front', [side * 0.56, 0.47], [0.16, 0.036], b); // bumper
    place(flank, [2.02, 0.72], [0.13, 0.036], a); // wings and sills
    place(flank, [0.7, 0.42], [0.18, 0.032], b);
    place(flank, [-0.7, 0.42], [0.18, 0.032], a);
    place(flank, [-2.1, 0.62], [0.13, 0.036], b);
    place('rear', [side * 0.36, 0.78], [0.13, 0.036], a); // either side of the number plate
    place('rear', [side * 0.66, 0.56], [0.2, 0.036], b); // rear bumper
    place('rear', [side * 0.5, 0.56], [0.09, 0.036], rears[index]);
    add(new THREE.BoxGeometry(0.16, 0.03, 0.02), rears[1 - index], [side * 0.2, 1.53, 2.1]);
    // Under the mirrors, facing forwards.
    const [x, , ahead] = onBody(flank, [0.8, 1.0], 0.1).toArray();
    add(new THREE.BoxGeometry(0.12, 0.026, 0.02), a, [x, 1.065, ahead - 0.07]);
    // The outer headlamps flash in turn.
    const [lensX, lensY, radius] = LENSES[LENSES.length - 1];
    const lens = add(new THREE.CylinderGeometry(radius * 0.8, radius * 0.8, 0.012, 24).rotateX(Math.PI / 2), heads[index], onBody('front', [side * lensX, lensY], 0.004).toArray());
    lens.rotation.y = -side * 0.35;
  }

  return {
    update(pattern) {
      for (const i of [0, 1]) {
        const on = pattern?.strobes[i] ?? 0;
        strobes[i].emissiveIntensity = on * 24;
        rears[i].emissiveIntensity = on * 14;
        heads[i].emissiveIntensity = (pattern?.heads[i] ?? 0) * 12;
      }
      left.emissiveIntensity = (pattern?.left ?? 0) * 26;
      right.emissiveIntensity = (pattern?.right ?? 0) * 26;
      glows[0].intensity = (pattern?.leftGlow ?? 0) * 48;
      glows[1].intensity = (pattern?.rightGlow ?? 0) * 48;
    },
  };
}

// The drawings below are in metres; see VIEWS in car.js for which way each one faces.

function drawSide(ctx) {
  // Two rows of checks.
  const [bottom, rowHeight, columnWidth] = [0.52, 0.255, 0.545];
  for (let row = 0; row < 2; row++) {
    for (let column = 0; column < 9; column++) {
      ctx.fillStyle = (row + column) % 2 ? BLUE : YELLOW;
      ctx.fillRect(-2.5 + column * columnWidth, bottom + row * rowHeight, columnWidth + 0.002, rowHeight + 0.002);
    }
  }
  path(ctx, [[-0.5, 0.615], [0.955, 0.615], [0.955, 1.02], [-0.5, 1.02]], { fill: WHITE });
  // Black cladding round the arches and along the sill.
  for (const s of [-AXLE, AXLE]) {
    ctx.beginPath();
    ctx.arc(s, WHEEL, WHEEL + 0.115, 0, Math.PI * 2);
    ctx.fillStyle = CLADDING;
    ctx.fill();
  }
  path(ctx, [[-2.62, 0.2], [2.5, 0.2], [2.5, 0.37], [-2.62, 0.37]], { fill: CLADDING });
  path(ctx, [[-2.62, 0.2], [-1.8, 0.2], [-1.8, 0.56], [-2.62, 0.56]], { fill: CLADDING });
  path(ctx, [[1.05, 0.36], [-1.05, 0.36]], { stroke: '#26282a', width: 0.006, close: false });
  // Gaps between the panels, with a thin worn edge beside each.
  const gaps = [
    [[1.0, 0.4], [1.02, 0.75], [0.97, 1.08]],
    [[-0.22, 0.38], [-0.23, 0.9], [-0.25, 1.1]],
    [[-0.98, 0.38], [-1.0, 0.52], [-1.17, 0.82], [-1.3, 0.94], [-1.33, 1.12]],
    [[-0.98, 0.38], [1.0, 0.38]],
    [[1.98, 0.55], [2.03, 0.82], [2.2, 0.86]],
    [[-1.98, 0.56], [-2.1, 0.72], [-2.5, 0.76]],
    [[-2.3, 0.78], [-2.32, 1.1]],
    [[2.1, 1.0], [1.5, 1.035], [1.1, 1.08]],
  ];
  for (const line of gaps) {
    path(ctx, line.map(([x, y]) => [x + 0.004, y - 0.002]), { stroke: 'rgba(255,255,255,0.28)', width: 0.004, close: false });
    path(ctx, line, { stroke: GAP, width: 0.0065, close: false });
  }
  path(ctx, [[-1.9, 0.86], [-1.7, 0.86], [-1.7, 1.03], [-1.9, 1.03]], { stroke: GAP, width: 0.004, radius: 0.025 }); // fuel flap
  path(ctx, [[1.06, 0.62], [1.1, 0.8], [1.04, 0.8], [1.03, 0.62]], { fill: '#0a0a0b' }); // wing vent
  // Shade under the crease that runs through the handles.
  const fall = ctx.createLinearGradient(0, 0.955, 0, 0.88);
  fall.addColorStop(0, 'rgba(0,0,10,0.24)');
  fall.addColorStop(1, 'rgba(0,0,10,0)');
  path(ctx, [[1.9, 0.955], [-2.4, 0.955], [-2.4, 0.88], [1.9, 0.88]], { fill: fall });
  for (const x of [-0.12, -1.08]) {
    ctx.fillStyle = 'rgba(5,5,8,0.5)';
    ctx.beginPath();
    ctx.ellipse(x, 0.985, 0.115, 0.028, 0, 0, Math.PI * 2);
    ctx.fill();
  }
  // A yellow spot marks an armed response car.
  for (const x of [-1.44]) {
    ctx.beginPath();
    ctx.arc(x, 1.07, 0.045, 0, Math.PI * 2);
    ctx.fillStyle = '#f0c400';
    ctx.fill();
  }
  // Scuffs and scratches.
  let n = 7;
  const next = () => (n = (n * 16807) % 2147483647) / 2147483647;
  for (let i = 0; i < 60; i++) {
    const [x, y] = [next() * 4.6 - 2.3, 0.38 + next() * 0.55];
    path(ctx, [[x, y], [x + next() * 0.14 - 0.03, y + next() * 0.02 - 0.01]], { stroke: `rgba(${next() > 0.5 ? '240,240,240' : '20,20,20'},${0.08 + next() * 0.18})`, width: 0.0015, close: false });
  }
  path(ctx, SIDE_GLASS, { stroke: '#060607', width: 0.05, radius: 0.035 });
}

function drawSideGlass(ctx) {
  // Clear in front, dark privacy glass behind.
  const tint = ctx.createLinearGradient(-0.2, 0, -0.3, 0);
  tint.addColorStop(0, 'rgba(10,16,18,0.34)');
  tint.addColorStop(1, 'rgba(6,8,10,0.8)');
  path(ctx, SIDE_GLASS, { fill: tint, radius: 0.035 });
  ctx.save();
  ctx.clip();
  for (const [x, w] of [[-0.24, 0.065], [-1.3, 0.05]]) path(ctx, [[x - w, 1], [x + w, 1], [x + w - 0.04, 1.7], [x - w - 0.04, 1.7]], { fill: '#050606' });
  path(ctx, [[0.66, 1], [0.69, 1], [0.6, 1.4], [0.57, 1.4]], { fill: '#050606' });
  ctx.restore();
}

function drawTop(ctx) {
  // Here y is distance behind the axle midpoint, so the bonnet is at the bottom.
  write(ctx, 'POLICE', 0, -1.72, 0.18, BLUE, { width: 0.98, spacing: 4 });
  // The roof code reads from behind, where the helicopter and the player are.
  ctx.save();
  ctx.translate(0, 0.86);
  ctx.rotate(Math.PI);
  write(ctx, 'HB 47', 0, 0, 0.32, '#0b0b0c', { width: 0.95, spacing: 6 });
  ctx.restore();
  // Panoramic roof panel seam.
  for (const line of both([[0.78, -1.16], [0.83, -1.6], [0.77, -2.05], [0.66, -2.26]])) path(ctx, line, { stroke: GAP, width: 0.007, close: false });
  path(ctx, [[-0.66, -2.26], [0, -2.32], [0.66, -2.26]], { stroke: GAP, width: 0.007, close: false });
  path(ctx, WINDSCREEN, { stroke: '#060707', width: 0.07, radius: 0.05 });
  path(ctx, [[-0.78, -1.03], [0.78, -1.03], [0.76, -1.13], [0, -1.17], [-0.76, -1.13]], { fill: '#08090a' });
}

function drawWindscreen(ctx) {
  const tint = ctx.createLinearGradient(0, -1.03, 0, -0.15);
  tint.addColorStop(0, 'rgba(10,15,17,0.36)');
  tint.addColorStop(0.8, 'rgba(8,12,14,0.42)');
  tint.addColorStop(1, 'rgba(4,6,8,0.85)');
  path(ctx, WINDSCREEN, { fill: tint, radius: 0.05 });
  path(ctx, [[-0.13, -0.36], [0.13, -0.36], [0.1, -0.2], [-0.1, -0.2]], { fill: '#040404', radius: 0.02 }); // mirror and sensors
}

function drawNose(ctx) {
  for (const kidney of both(KIDNEY)) path(ctx, kidney, { fill: '#020202', stroke: '#050505', width: 0.03, radius: 0.025 });
  // Wide lower intake and corner ducts.
  const lower = [[-0.6, 0.5], [0.6, 0.5], [0.66, 0.4], [0.52, 0.33], [-0.52, 0.33], [-0.66, 0.4]];
  path(ctx, lower, { fill: '#040405', radius: 0.02 });
  for (let y = 0.345; y < 0.5; y += 0.024) path(ctx, [[-0.58, y], [0.58, y]], { stroke: '#17191b', width: 0.006, close: false });
  for (const duct of both([[0.66, 0.75], [0.88, 0.77], [0.9, 0.5], [0.76, 0.47]])) path(ctx, duct, { fill: '#070809', radius: 0.025 });
  path(ctx, [[-1, 0.22], [1, 0.22], [1, 0.33], [-1, 0.33]], { fill: '#0a0b0c' });
  path(ctx, [[-0.45, 0.3], [0.45, 0.3], [0.4, 0.345], [-0.4, 0.345]], { fill: '#5d6164' }); // skid plate
  for (const lamp of both(HEADLAMP)) path(ctx, lamp, { stroke: '#050505', width: 0.02, radius: 0.012 });
  numberPlate(ctx, 0, 0.55, '#d8d8d2', 'WX76 QIB', write);
  // Stone chips.
  let n = 11;
  const next = () => (n = (n * 16807) % 2147483647) / 2147483647;
  for (let i = 0; i < 90; i++) {
    ctx.fillStyle = `rgba(25,22,20,${0.3 + next() * 0.4})`;
    ctx.fillRect(next() * 1.8 - 0.9, 0.5 + next() * 0.48, 0.003 + next() * 0.004, 0.003 + next() * 0.003);
  }
}

const LENSES = [[0.58, 0.905, 0.027], [0.745, 0.916, 0.029]];

function drawHeadlampGlass(ctx) {
  for (const lamp of both(HEADLAMP)) path(ctx, lamp, { fill: '#0d1114', radius: 0.01 });
  for (const side of [-1, 1]) {
    for (const [x, y, r] of LENSES) {
      ctx.beginPath();
      ctx.arc(side * x, y, r, 0, Math.PI * 2);
      ctx.fillStyle = '#59636a';
      ctx.fill();
    }
  }
}

function drawRunningLights(ctx) {
  // An angular bracket round each lens.
  for (const [x, y] of LENSES) {
    for (const line of both([[x + 0.03, y + 0.037], [x - 0.036, y + 0.032], [x - 0.052, y - 0.006], [x - 0.03, y - 0.036], [x + 0.034, y - 0.034]])) path(ctx, line, { stroke: '#f3f7ff', width: 0.009, close: false });
  }
  for (const side of [-1, 1]) {
    for (const [x, y] of LENSES) {
      ctx.beginPath();
      ctx.arc(side * x, y, 0.015, 0, Math.PI * 2);
      ctx.fillStyle = '#fff8ea';
      ctx.fill();
    }
  }
}

function drawTail(ctx) {
  // Red and yellow chevrons pointing up and in.
  ctx.save();
  ctx.beginPath();
  ctx.rect(-0.895, 0.58, 1.79, 0.6);
  ctx.clip();
  ctx.fillStyle = YELLOW;
  ctx.fillRect(-1, 0.5, 2, 0.75);
  const stripe = 0.18;
  for (const side of [-1, 1]) {
    ctx.save();
    ctx.beginPath();
    ctx.rect(side < 0 ? -1.1 : 0, 0.5, 1.1, 0.75);
    ctx.clip();
    for (let i = -1; i < 11; i += 2) {
      const x = i * stripe;
      path(ctx, [[side * x, 1.2], [side * (x + stripe), 1.2], [side * (x + stripe + 0.7), 0.5], [side * (x + 0.7), 0.5]], { fill: RED });
    }
    ctx.restore();
  }
  ctx.restore();
  path(ctx, [[-0.42, 1.0], [0.42, 1.0], [0.42, 1.165], [-0.42, 1.165]], { fill: WHITE });
  write(ctx, 'POLICE', 0, 1.082, 0.12, BLUE, { width: 0.74, spacing: 4 });
  for (const lamp of both(TAIL_LAMP)) path(ctx, lamp, { fill: '#2b0507', stroke: '#080303', width: 0.016, radius: 0.012 });
  path(ctx, [[-1, 0.35], [1, 0.35], [1, 0.57], [-1, 0.57]], { fill: '#0c0d0e' });
  path(ctx, [[-0.5, 0.37], [0.5, 0.37], [0.46, 0.44], [-0.46, 0.44]], { fill: '#4b4f52' });
  // Tailgate and bumper gaps.
  path(ctx, [[-0.7, 1.2], [-0.68, 0.76], [0.68, 0.76], [0.7, 1.2]], { stroke: GAP, width: 0.008, close: false });
  path(ctx, [[-0.98, 0.735], [0.98, 0.735]], { stroke: GAP, width: 0.007, close: false });
  path(ctx, [[-0.33, 0.8], [0.33, 0.8], [0.33, 0.965], [-0.33, 0.965]], { fill: '#090a0b', radius: 0.02 });
  numberPlate(ctx, 0, 0.872, '#d9a800', 'WX76 QIB', write);
  write(ctx, 'X5', 0.56, 0.86, 0.055, '#17181a', { width: 0.1 });
  path(ctx, REAR_GLASS, { stroke: '#070808', width: 0.06, radius: 0.04 });
  for (const lamp of both([[0.7, 0.6], [0.88, 0.6], [0.88, 0.63], [0.7, 0.63]])) path(ctx, lamp, { fill: '#7c0f12' });
}

function drawRearGlass(ctx) {
  path(ctx, REAR_GLASS, { fill: 'rgba(5,7,9,0.8)', radius: 0.04 });
  for (let y = 1.24; y < 1.55; y += 0.03) path(ctx, [[-0.6, y], [0.6, y]], { stroke: 'rgba(60,42,30,0.6)', width: 0.002, close: false }); // heater
  path(ctx, [[-0.05, 1.215], [0.4, 1.27]], { stroke: '#020202', width: 0.014, close: false }); // wiper
}

function drawTailLamps(ctx) {
  for (const line of both([[0.47, 1.062], [0.72, 1.075], [0.8, 0.965], [0.87, 0.958]])) path(ctx, line, { stroke: '#ff1410', width: 0.017, close: false });
  for (const line of both([[0.72, 1.092], [0.87, 1.075]])) path(ctx, line, { stroke: '#ff1410', width: 0.01, close: false });
}

function drawBrakeLamps(ctx) {
  for (const lamp of both([[0.79, 0.985], [0.87, 0.978], [0.87, 1.05], [0.77, 1.06]])) path(ctx, lamp, { fill: '#ff2014', radius: 0.01 });
  path(ctx, [[-0.2, 1.595], [0.2, 1.595], [0.2, 1.612], [-0.2, 1.612]], { fill: '#ff2014' });
}
