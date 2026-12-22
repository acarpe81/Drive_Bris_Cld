import * as THREE from 'three';
import { SPEC } from './physics.js';

// An original patrol estate built from simple shapes. The yellow and blue checks follow the
// general UK style; the force named on it is invented.

const HALF_WIDTH = 0.9;
const WHEEL_RADIUS = 0.34;
const COLOURS = { white: '#f2f4f5', yellow: '#e4f222', blue: '#1746a8', red: '#d8232a' };

/** Returns { object, update }. The object's origin is on the ground, midway between the axles. */
export function createPoliceCar() {
  const object = new THREE.Group();
  const body = new THREE.Group(); // leans on its springs; the wheels do not
  object.add(body);

  const paint = new THREE.MeshStandardMaterial({ color: COLOURS.white, roughness: 0.35, metalness: 0.1 });
  const glass = new THREE.MeshStandardMaterial({ color: 0x141b22, roughness: 0.12, metalness: 0.4 });
  const trim = new THREE.MeshStandardMaterial({ color: 0x1c1f22, roughness: 0.8 });

  addShell(body, paint, glass, trim);
  addMarkings(body);
  const lamps = addLamps(body, trim);
  const wheels = addWheels(object);

  object.traverse((part) => {
    if (part.isMesh) part.castShadow = true;
  });

  let roll = 0;
  let pitch = 0;

  /** Matches the model to the physics state. `beacons` comes from beaconPattern, or null when off. */
  function update(car, speed, beacons, dt) {
    object.position.set(car.x, 0, car.z);
    object.rotation.y = car.heading;

    // Lean out of bends, dip under braking.
    const ease = 1 - Math.exp(-8 * dt);
    roll += (-car.leftAccel * 0.005 - roll) * ease;
    pitch += (car.forwardAccel * 0.0045 - pitch) * ease;
    body.rotation.set(pitch, 0, roll);

    for (const wheel of wheels) {
      if (wheel.steers) wheel.hub.rotation.y = car.wheelAngle;
      wheel.tyre.rotation.x -= (speed * dt) / WHEEL_RADIUS;
    }

    lamps.brake.emissiveIntensity = car.braking ? 3 : 0.35;
    lamps.left.emissiveIntensity = (beacons?.left ?? 0) * 5;
    lamps.right.emissiveIntensity = (beacons?.right ?? 0) * 5;
    lamps.leftGlow.intensity = (beacons?.leftGlow ?? 0) * 45;
    lamps.rightGlow.intensity = (beacons?.rightGlow ?? 0) * 45;
  }

  return { object, update };
}

/** Side outline with wheel arches: x runs towards the nose, y up. */
function bodyOutline() {
  const axle = SPEC.axleDistance;
  const arch = WHEEL_RADIUS + 0.07;
  const sill = 0.27;
  // Angle at which the round arch meets the flat sill.
  const cut = Math.asin((sill - WHEEL_RADIUS) / arch);
  const shape = new THREE.Shape();
  shape.moveTo(-2.22, 0.36);
  shape.lineTo(-2.12, sill);
  shape.absarc(-axle, WHEEL_RADIUS, arch, Math.PI - cut, cut, true);
  shape.absarc(axle, WHEEL_RADIUS, arch, Math.PI - cut, cut, true);
  shape.lineTo(2.2, sill);
  shape.lineTo(2.3, 0.4);
  shape.lineTo(2.26, 0.7);
  shape.lineTo(2.05, 0.82);
  shape.lineTo(0.95, 0.97);
  shape.lineTo(-2.2, 1.0);
  shape.closePath();
  return shape;
}

/** Pushes a side outline out to a width, centred, with the outline's +x turned to the car's nose. */
function extrudeAcross(shape, halfWidth, bevel) {
  const geometry = new THREE.ExtrudeGeometry(shape, {
    depth: 2 * (halfWidth - bevel),
    bevelThickness: bevel,
    bevelSize: bevel,
    bevelSegments: 3,
    curveSegments: 16,
  });
  geometry.translate(0, 0, -(halfWidth - bevel));
  geometry.rotateY(Math.PI / 2);
  return geometry;
}

/** Narrows everything above the window line so that the sides lean in. */
function leanIn(geometry) {
  const p = geometry.attributes.position;
  for (let i = 0; i < p.count; i++) {
    p.setX(i, p.getX(i) * (1 - 0.3 * Math.max(0, p.getY(i) - 0.95)));
  }
  geometry.computeVertexNormals();
  return geometry;
}

function polygon(points) {
  return new THREE.Shape(points.map(([x, y]) => new THREE.Vector2(x, y)));
}

function addShell(body, paint, glass, trim) {
  body.add(new THREE.Mesh(extrudeAcross(bodyOutline(), HALF_WIDTH, 0.05), paint));

  const cabin = polygon([[1.0, 0.95], [0.2, 1.42], [-1.75, 1.42], [-2.12, 0.98]]);
  body.add(new THREE.Mesh(leanIn(extrudeAcross(cabin, 0.82, 0.03)), glass));

  const roof = polygon([[0.22, 1.42], [0.05, 1.48], [-1.7, 1.48], [-1.85, 1.42]]);
  body.add(new THREE.Mesh(leanIn(extrudeAcross(roof, 0.84, 0.02)), paint));

  // Pillars between the windows: [bottom, top] positions along the car.
  for (const [bottom, top] of [[-0.12, -0.2], [-1.12, -1.15], [-2.05, -1.78]]) {
    const pillar = polygon([[bottom + 0.06, 0.97], [top + 0.05, 1.44], [top - 0.05, 1.44], [bottom - 0.06, 0.97]]);
    body.add(new THREE.Mesh(leanIn(extrudeAcross(pillar, 0.835, 0.005)), paint));
  }

  const rearWindow = polygon([[-2.07, 1.06], [-1.875, 1.39], [-1.8, 1.39], [-2.0, 1.06]]);
  body.add(new THREE.Mesh(leanIn(extrudeAcross(rearWindow, 0.7, 0.005)), glass));

  box(body, trim, [1.5, 0.2, 0.06], [0, 0.45, -2.33]); // grille
  box(body, trim, [1.7, 0.12, 0.08], [0, 0.36, 2.25]); // rear bumper
  for (const side of [-1, 1]) box(body, trim, [0.2, 0.13, 0.1], [side * 1.0, 1.02, -0.72]); // mirrors
}

function box(parent, material, size, position) {
  const mesh = new THREE.Mesh(new THREE.BoxGeometry(...size), material);
  mesh.position.set(...position);
  parent.add(mesh);
  return mesh;
}

function canvasTexture(width, height, draw) {
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  draw(canvas.getContext('2d'), width, height);
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = 8;
  return texture;
}

function writeSign(ctx, text, x, y, size, colour) {
  ctx.fillStyle = colour;
  ctx.font = `bold ${size}px Arial, Helvetica, sans-serif`;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(text, x, y);
}

function addMarkings(body) {
  // Sides: two rows of checks painted onto the same outline as the bodywork.
  const back = -2.35;
  const length = 4.7;
  const sideTexture = canvasTexture(2048, 512, (ctx, w, h) => {
    ctx.fillStyle = COLOURS.white;
    ctx.fillRect(0, 0, w, h);
    const rowHeight = h * 0.24;
    const columns = 9;
    for (let row = 0; row < 2; row++) {
      for (let column = 0; column < columns; column++) {
        ctx.fillStyle = (row + column) % 2 ? COLOURS.blue : COLOURS.yellow;
        ctx.fillRect((column * w) / columns, h * 0.2 + row * rowHeight, w / columns + 1, rowHeight + 1);
      }
    }
    ctx.fillStyle = COLOURS.white;
    ctx.fillRect(w * 0.37, h * 0.29, w * 0.26, h * 0.3);
    writeSign(ctx, 'POLICE', w * 0.5, h * 0.41, h * 0.21, COLOURS.blue);
    writeSign(ctx, 'HARBOURSIDE CONSTABULARY', w * 0.5, h * 0.54, h * 0.065, COLOURS.blue);
  });
  const sideMaterial = new THREE.MeshStandardMaterial({ map: sideTexture, roughness: 0.4 });
  for (const side of [-1, 1]) {
    const geometry = new THREE.ShapeGeometry(bodyOutline(), 16);
    const { position, uv } = geometry.attributes;
    for (let i = 0; i < position.count; i++) {
      // Run the texture in opposite directions so that the lettering reads correctly on both sides.
      const along = (position.getX(i) - back) / length;
      uv.setXY(i, side > 0 ? along : 1 - along, position.getY(i));
    }
    if (side < 0) geometry.index.array.reverse(); // face outwards
    geometry.rotateY(Math.PI / 2);
    if (side < 0) geometry.computeVertexNormals();
    const panel = new THREE.Mesh(geometry, sideMaterial);
    panel.position.x = side * (HALF_WIDTH + 0.003);
    body.add(panel);
  }

  // Bonnet lettering lies along the slope and reads from the front.
  const bonnetTexture = canvasTexture(512, 128, (ctx, w, h) => writeSign(ctx, 'POLICE', w / 2, h / 2, 110, COLOURS.blue));
  const bonnet = new THREE.Mesh(
    new THREE.PlaneGeometry(1.2, 0.3),
    new THREE.MeshStandardMaterial({ map: bonnetTexture, transparent: true, polygonOffset: true, polygonOffsetFactor: -2 }),
  );
  const slope = Math.atan2(0.97 - 0.82, 2.05 - 0.95);
  bonnet.rotation.set(-Math.PI / 2 - slope, 0, Math.PI);
  bonnet.position.set(0, 0.965, -1.45);
  body.add(bonnet);

  // Tail: red and yellow chevrons with a sign across the middle.
  const tailTexture = canvasTexture(1024, 384, (ctx, w, h) => {
    ctx.fillStyle = COLOURS.yellow;
    ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = COLOURS.red;
    const stripe = 90;
    for (const side of [-1, 1]) {
      for (let i = 0; i < 12; i += 2) {
        const x = w / 2 + side * i * stripe;
        ctx.beginPath();
        ctx.moveTo(x, 0);
        ctx.lineTo(x + side * stripe, 0);
        ctx.lineTo(x + side * (stripe - h), h);
        ctx.lineTo(x - side * h, h);
        ctx.save();
        ctx.clip();
        ctx.fillRect(side < 0 ? 0 : w / 2, 0, w / 2, h);
        ctx.restore();
      }
    }
    ctx.fillStyle = COLOURS.white;
    ctx.fillRect(w * 0.27, h * 0.12, w * 0.46, h * 0.42);
    writeSign(ctx, 'POLICE', w / 2, h * 0.34, h * 0.32, COLOURS.blue);
  });
  const tail = new THREE.Mesh(
    new THREE.PlaneGeometry(1.7, 0.52),
    new THREE.MeshStandardMaterial({ map: tailTexture, roughness: 0.5 }),
  );
  tail.position.set(0, 0.7, 2.275);
  body.add(tail);
}

function addLamps(body, trim) {
  const lamp = (colour, intensity) =>
    new THREE.MeshStandardMaterial({ color: colour, emissive: colour, emissiveIntensity: intensity, roughness: 0.3 });
  const head = lamp(0xfff6dd, 0.9);
  const brake = lamp(0xa80f12, 0.35);
  const left = lamp(0x0b3cff, 0);
  const right = lamp(0x0b3cff, 0);

  box(body, trim, [1.24, 0.05, 0.3], [0, 1.525, -0.05]);
  const glows = [];
  for (const [side, blue] of [[-1, left], [1, right]]) {
    box(body, blue, [0.52, 0.11, 0.26], [side * 0.32, 1.6, -0.05]); // roof bar
    box(body, blue, [0.16, 0.06, 0.04], [side * 0.3, 0.5, -2.37]); // grille
    box(body, blue, [0.16, 0.05, 0.04], [side * 0.45, 1.34, 1.92]); // rear window
    box(body, head, [0.36, 0.13, 0.12], [side * 0.68, 0.68, -2.28]);
    box(body, brake, [0.14, 0.34, 0.06], [side * 0.8, 0.8, 2.27]);

    const glow = new THREE.PointLight(0x2a55ff, 0, 22, 1.6);
    glow.position.set(side * 1.6, 1.9, -0.05);
    body.add(glow);
    glows.push(glow);
  }
  return { brake, left, right, leftGlow: glows[0], rightGlow: glows[1] };
}

function addWheels(object) {
  const rubber = new THREE.MeshStandardMaterial({ color: 0x17181a, roughness: 0.9 });
  const alloy = new THREE.MeshStandardMaterial({ color: 0xaeb4ba, roughness: 0.4, metalness: 0.6 });
  const tyreShape = new THREE.CylinderGeometry(WHEEL_RADIUS, WHEEL_RADIUS, 0.23, 28).rotateZ(Math.PI / 2);
  const discShape = new THREE.CylinderGeometry(0.1, 0.1, 0.245, 16).rotateZ(Math.PI / 2);
  const spokeShape = new THREE.BoxGeometry(0.24, 0.44, 0.055);

  const wheels = [];
  for (const end of [-1, 1]) {
    for (const side of [-1, 1]) {
      const hub = new THREE.Group();
      hub.position.set(side * 0.79, WHEEL_RADIUS, end * SPEC.axleDistance);
      const tyre = new THREE.Mesh(tyreShape, rubber);
      tyre.add(new THREE.Mesh(discShape, alloy));
      for (let i = 0; i < 5; i++) {
        const spoke = new THREE.Mesh(spokeShape, alloy);
        spoke.rotation.x = (i * Math.PI) / 5;
        tyre.add(spoke);
      }
      hub.add(tyre);
      object.add(hub);
      wheels.push({ hub, tyre, steers: end < 0 });
    }
  }
  return wheels;
}
