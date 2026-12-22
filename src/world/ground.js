// Roads, pavements, kerbs, painted lines, the harbour and the dirt between them.
//
// Each road is drawn as a stack of ribbons, wide to narrow: kerb, tarmac, yellow lines, tarmac.
// Where two roads meet, the upper ribbons of one cover the lower ribbons of the other, so kerbs
// and lines stop at junctions by themselves.
import * as THREE from 'three';
import { bakeSurface } from '../look/bake.js';
import { ASPHALT, GRASS, GRAVEL, PAVING, SETTS } from '../look/surfaces.js';
import { worldMaterial } from '../look/worldMaterial.js';
import { cutIntoTiles } from './tiles.js';

const LAYER = 0.006; // height between ribbons
const TILE = 260;
const TOP_LEVEL = 5;

/** A strip along each road, `extra` metres wider than it, with round joints. */
function ribbons(roads, extra) {
  const positions = [];
  const triangle = (...points) => {
    for (const [x, z] of points) positions.push(x, 0, z);
  };
  for (const { points, width } of roads) {
    const half = width / 2 + extra;
    for (let i = 1; i < points.length; i++) {
      const [ax, az] = points[i - 1];
      const [bx, bz] = points[i];
      const length = Math.hypot(bx - ax, bz - az);
      if (!length) continue;
      const sx = (-(bz - az) / length) * half;
      const sz = ((bx - ax) / length) * half;
      triangle([ax - sx, az - sz], [ax + sx, az + sz], [bx - sx, bz - sz]);
      triangle([bx - sx, bz - sz], [ax + sx, az + sz], [bx + sx, bz + sz]);
    }
    for (const [x, z] of points) {
      const corner = (k) => [x + Math.sin((k * Math.PI) / 5) * half, z + Math.cos((k * Math.PI) / 5) * half];
      for (let k = 0; k < 10; k++) triangle([x, z], corner(k), corner(k + 1));
    }
  }
  return flatGeometry(positions);
}

function flatGeometry(positions) {
  const geometry = new THREE.BufferGeometry();
  const normals = new Float32Array(positions.length);
  for (let i = 1; i < normals.length; i += 3) normals[i] = 1;
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  geometry.setAttribute('normal', new THREE.BufferAttribute(normals, 3));
  return geometry;
}

/** Dashes down the middle of two-way streets, kept clear of the junctions. */
function centreDashes(roads) {
  const dashes = [];
  for (const { points, width, oneway } of roads) {
    if (oneway || width < 5.4) continue;
    const lengths = points.slice(1).map(([x, z], i) => Math.hypot(x - points[i][0], z - points[i][1]));
    const total = lengths.reduce((a, b) => a + b, 0);
    const at = (d) => {
      let i = 0;
      while (i < lengths.length - 1 && d > lengths[i]) d -= lengths[i++];
      const t = lengths[i] ? d / lengths[i] : 0;
      return [points[i][0] + (points[i + 1][0] - points[i][0]) * t, points[i][1] + (points[i + 1][1] - points[i][1]) * t];
    };
    for (let d = 7; d + 2 < total - 7; d += 6) dashes.push({ points: [at(d), at(d + 2)], width: 0.1 });
  }
  return dashes;
}

/** A dark, soft strip on the ground along the foot of every wall. */
function contactShade(buildings, reach) {
  const position = [];
  const fade = [];
  for (const { outer, holes = [] } of buildings) {
    for (const ring of [outer, ...holes]) {
      let area = 0;
      ring.forEach(([x, z], i) => {
        const [nx, nz] = ring[(i + 1) % ring.length];
        area += x * nz - nx * z;
      });
      const out = (area > 0 ? 1 : -1) * (ring === outer ? 1 : -1);
      ring.forEach(([ax, az], i) => {
        const [bx, bz] = ring[(i + 1) % ring.length];
        const length = Math.hypot(bx - ax, bz - az);
        if (length < 0.1) return;
        const ox = ((out * (bz - az)) / length) * reach;
        const oz = ((-out * (bx - ax)) / length) * reach;
        const corners = [[ax, az, 1], [bx, bz, 1], [bx + ox, bz + oz, 0], [ax, az, 1], [bx + ox, bz + oz, 0], [ax + ox, az + oz, 0]];
        for (const [x, z, f] of corners) {
          position.push(x, 0, z);
          fade.push(f);
        }
      });
    }
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(position, 3));
  geometry.setAttribute('fade', new THREE.Float32BufferAttribute(fade, 1));
  return geometry;
}

/** The painted lines down both sides of each car park bay. */
const bayLines = (bays) =>
  bays.flatMap(({ x, z, turn }) => {
    const [cos, sin] = [Math.cos(turn), Math.sin(turn)];
    return [-1.325, 1.325].map((a) => ({ points: [-2.4, 2.4].map((b) => [x + a * cos + b * sin, z - a * sin + b * cos]), width: 0.1 }));
  });

const outlineOf = (shapes, width) =>
  shapes.flatMap(({ outer, holes = [] }) => [outer, ...holes].map((ring) => ({ points: [...ring, ring[0]], width })));
const shapeGeometry = (shapes) => new THREE.ShapeGeometry(shapes.map(toShape)).toNonIndexed().rotateX(-Math.PI / 2);

function toShape({ outer, holes = [] }) {
  const ring = (points) => points.map(([x, z]) => new THREE.Vector2(x, -z));
  const shape = new THREE.Shape(ring(outer));
  shape.holes = holes.map((hole) => new THREE.Path(ring(hole)));
  return shape;
}

// Rain has just stopped: everything is damp, with puddles in the low places.
const WET = /* glsl */ `
  vec2 w = vWorld.xz;
  float low = fbm(w * 0.16, WIDE) * 0.7 + fbm(w * 0.7 + 50.0, WIDE) * 0.3;
  float puddle = smoothstep(PUDDLE, PUDDLE + 0.055, low);
  wetness = max(puddle, DAMP * (0.55 + 0.75 * fbm(w * 1.7 + 9.0, WIDE)));
  base *= mix(1.0, 0.55, wetness);
  rough = mix(rough, 0.32, DAMP) * (1.0 - puddle) + 0.04 * puddle;
  vec2 grainBump = bump;
  bump *= 1.0 - 0.96 * puddle;
  shade = mix(shade, 1.0, puddle);
  float shiver = noise(w * 9.0 + time * 0.8, WIDE) - 0.5;
  ripple = mix(grainBump * 0.035, vec2(shiver * 0.0025), puddle);
`;

const TARMAC = /* glsl */ `
  vec2 v = vWorld.xz;
  float broad = fbm(v * 0.22 + 7.0, WIDE);
  base *= 0.7 + 0.75 * broad;
  // Square-cut repairs where the road has been dug up.
  vec2 plot = floor(v / vec2(7.0, 9.0));
  vec2 inPlot = v - plot * vec2(7.0, 9.0);
  vec2 corner = vec2(hash(plot), hash(plot + 4.0)) * 3.5 + 0.4;
  vec2 cut = vec2(0.6, 0.9) + vec2(hash(plot + 7.0), hash(plot + 9.0)) * vec2(1.5, 3.0);
  vec2 e = min(inPlot - corner, corner + cut - inPlot);
  float dug = step(0.62, hash(plot + 2.0));
  float patch_ = smoothstep(0.0, 0.03, min(e.x, e.y)) * dug;
  base *= mix(1.0, 0.55 + 0.5 * hash(plot + 12.0), patch_);
  float seam = smoothstep(0.05, 0.0, abs(min(e.x, e.y))) * dug;
  // Cracks.
  float a = fbm(v * 0.9 + fbm(v * 2.3, WIDE) * 1.2, WIDE);
  float crack = smoothstep(0.010, 0.0, abs(a - 0.47)) * smoothstep(0.45, 0.6, broad);
  float dark = max(seam * 0.7, crack);
  base *= 1.0 - 0.75 * dark;
  bump *= 1.0 - 0.5 * dark;
  // Oil.
  float oil = smoothstep(0.66, 0.78, fbm(v * 0.8 + 31.0, WIDE));
  base *= 1.0 - 0.45 * oil;
`;

const defines = (puddle, damp) => `const float PUDDLE = ${puddle.toFixed(3)}; const float DAMP = ${damp.toFixed(2)};`;

export function createGround(renderer, map, bays = []) {
  const group = new THREE.Group();
  const asphalt = bakeSurface(renderer, ASPHALT);
  const paving = bakeSurface(renderer, PAVING);
  const setts = bakeSurface(renderer, SETTS);
  let level = -14;
  const flat = (geometry, material) => {
    for (const tile of cutIntoTiles(geometry, TILE)) {
      const mesh = new THREE.Mesh(tile, material);
      mesh.userData.tile = true;
      mesh.position.y = level * LAYER;
      mesh.receiveShadow = true;
      mesh.renderOrder = -level; // nearest layer first, so that hidden ones cost nothing
      const behind = TOP_LEVEL - level;
      // The layers are too close together for the depth buffer to tell apart far away.
      mesh.onBeforeRender = () => {
        material.polygonOffset = true;
        material.polygonOffsetFactor = behind * 0.15;
        material.polygonOffsetUnits = behind * 5;
      };
      group.add(mesh);
    }
    level += 1;
  };
  const wet = (surface, options) => worldMaterial(surface, { uvs: 'vWorld.xz', mirror: true, side: THREE.DoubleSide, envMapIntensity: 0.55, ...options });

  const { minX, minZ, maxX, maxZ } = map.bounds;
  const beyond = 600; // carries the ground on into the haze
  // Small squares: one huge triangle is not placed precisely enough to stay under the layers above.
  const [across, down] = [maxX - minX + beyond * 2, maxZ - minZ + beyond * 2];
  const plane = new THREE.PlaneGeometry(across, down, Math.ceil(across / 50), Math.ceil(down / 50));
  plane.rotateX(-Math.PI / 2).translate((minX + maxX) / 2, 0, (minZ + maxZ) / 2);
  flat(
    plane.toNonIndexed(),
    wet(paving, {
      key: 'paving',
      pars: defines(0.605, 0.42),
      colour: `base *= 0.55 + 0.75 * fbm(vWorld.xz * 0.3, WIDE);
        base = mix(base, vec3(0.05, 0.055, 0.03), 0.6 * smoothstep(0.6, 0.75, fbm(vWorld.xz * 1.1 + 3.0, WIDE)));
        ${WET}`,
    }),
  );

  const { grass = [], planting = [], pathAreas = [], paths = [] } = map.detail ?? {};
  if (grass.length) {
    const lawn = `float broad = fbm(vWorld.xz * 0.09, WIDE);
      base *= 0.8 + 1.1 * broad;
      base = mix(base, base * vec3(1.5, 1.2, 0.7), smoothstep(0.45, 0.7, fbm(vWorld.xz * 0.5 + 20.0, WIDE)));`;
    flat(ribbons(outlineOf(grass, 0.3), 0), wet(paving, { key: 'edging', mirror: false, colour: 'base *= 0.7;' }));
    flat(shapeGeometry(grass), wet(bakeSurface(renderer, GRASS), { key: 'grass', mirror: false, envMapIntensity: 0.18, colour: `${lawn} rough = 0.85;` }));
    const gravel = wet(bakeSurface(renderer, GRAVEL), { key: 'gravel', pars: defines(0.6, 0.35), colour: `base *= 0.7 + 0.6 * fbm(vWorld.xz * 0.4, WIDE); ${WET}` });
    // The paths, then the wider walks and squares they lead to.
    if (paths.length + pathAreas.length) flat(ribbons(paths, 0), gravel);
    if (pathAreas.length) flat(shapeGeometry(pathAreas), gravel);
    if (planting.length) {
      flat(shapeGeometry(planting), wet(bakeSurface(renderer, GRASS), { key: 'bed', mirror: false, envMapIntensity: 0.18, colour: 'base = mix(vec3(0.03, 0.021, 0.014), base, 0.35) * (0.5 + fbm(vWorld.xz * 2.0, WIDE));' }));
    }
  }

  const road = wet(asphalt, { key: 'road', pars: defines(0.552, 0.62), colour: TARMAC + WET });
  const paint = (colour, wear) =>
    wet(asphalt, {
      key: `paint${colour}`,
      pars: defines(0.6, 0.55),
      colour: `float worn = smoothstep(${wear}, ${wear} + 0.16, fbm(vWorld.xz * 3.5, WIDE) * 0.65 + fbm(vWorld.xz * 19.0, WIDE) * 0.35);
        ${TARMAC} base = mix(base, vec3(${colour}) * (0.55 + 0.4 * shade), worn); ${WET}`,
    });
  const white = paint('0.50, 0.50, 0.47', 0.37);
  const { carParks = [] } = map.detail ?? {};
  if (carParks.length) flat(shapeGeometry(carParks), road);
  if (bays.length) flat(ribbons(bayLines(bays), 0), white);

  if (map.water.length) {
    flat(
      shapeGeometry(map.water),
      wet(paving, {
        key: 'water',
        colour: `base = vec3(0.012, 0.02, 0.018); rough = 0.07; shade = 1.0; wetness = 1.0;
          vec2 w = vWorld.xz;
          vec2 wave = vec2(fbm(w * 0.9 + time * 0.35, WIDE), fbm(w * 0.9 + 40.0 - time * 0.3, WIDE)) - 0.48;
          wave += (vec2(noise(w * 4.0 + time, WIDE), noise(w * 4.0 + 9.0 - time, WIDE)) - 0.5) * 0.25;
          bump = wave * 0.22; ripple = wave * vec2(0.02, 0.075);`,
      }),
    );
    // Worn stone along the quayside.
    flat(ribbons(outlineOf(map.water, 0.5), 0), wet(setts, { key: 'quay', pars: defines(0.62, 0.4), colour: `base *= 1.35; ${WET}` }));
  }

  const forCars = map.roads.filter((r) => r.cars !== 'none');
  const onFoot = map.roads.filter((r) => r.cars === 'none');
  const streets = forCars.filter((r) => r.class !== 'service');
  if (onFoot.length) flat(ribbons(onFoot, 0), wet(setts, { key: 'setts', pars: defines(0.6, 0.6), colour: WET }));

  // Kerbstones: granite, a joint every metre or so.
  flat(
    ribbons(streets, 0.16),
    wet(paving, {
      key: 'kerb',
      pars: defines(0.7, 0.35),
      colour: `float lump = fbm(vWorld.xz * 5.0, WIDE);
        base = vec3(0.21, 0.205, 0.195) * (0.45 + 0.9 * lump); bump *= 0.3; ${WET}`,
    }),
  );
  // The gutter holds water and dirt.
  flat(ribbons(streets, 0), wet(asphalt, { key: 'gutter', pars: defines(0.47, 0.75), colour: `${TARMAC} base *= 0.5; ${WET}` }));
  flat(ribbons(forCars, -0.14), road);
  // Double yellow lines.
  const yellow = paint('0.50, 0.31, 0.035', 0.36);
  flat(ribbons(streets, -0.28), yellow);
  flat(ribbons(streets, -0.35), road);
  flat(ribbons(streets, -0.45), yellow);
  flat(ribbons(forCars, -0.52), road);
  flat(ribbons(centreDashes(streets), 0), white);

  const shadeMaterial = new THREE.ShaderMaterial({
    vertexShader: `attribute float fade; varying float vFade;
      void main() { vFade = fade; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }`,
    fragmentShader: 'varying float vFade; void main() { float f = clamp(vFade, 0.0, 1.0); gl_FragColor = vec4(vec3(1.0 - 0.68 * f * f), 1.0); }',
    blending: THREE.MultiplyBlending,
    premultipliedAlpha: true,
    transparent: true,
    depthWrite: false,
    side: THREE.DoubleSide,
  });
  for (const tile of cutIntoTiles(contactShade(map.buildings, 1.7), TILE)) {
    const shadeMesh = new THREE.Mesh(tile, shadeMaterial);
    shadeMesh.userData.tile = true;
    shadeMesh.position.y = level * LAYER + 0.004;
    group.add(shadeMesh);
  }
  return group;
}
