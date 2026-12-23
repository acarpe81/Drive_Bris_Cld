// Street lamps, with a pool of light under each. Only the lamps nearest the player are real
// lights, because each real light slows down everything on screen.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { nearestOnLines } from './plan.js';

const SPACING = 27;
const HEIGHT = 6.6;
const REAL_LIGHTS = 3;
const SODIUM = new THREE.Color(1, 0.56, 0.22);

function placeLamps(map, isClear) {
  const lamps = [];
  const grid = new Set(); // keeps lamps on neighbouring roads from bunching up
  const cell = (x, z) => `${Math.floor(x / 13)},${Math.floor(z / 13)}`;
  // Lamps whose real places are known come first. The rest are spaced out along the streets.
  const roads = map.roads.filter((r) => r.cars !== 'none');
  const footpaths = map.detail?.paths ?? [];
  for (const [x, z] of map.detail?.lamps ?? []) {
    if (!isClear(x, z)) continue;
    const near = nearestOnLines(x, z, roads, 14) ?? nearestOnLines(x, z, footpaths, 14) ?? { x: x + 1, z, distance: 1 };
    const d = near.distance || 1;
    for (const dx of [-13, 0, 13]) for (const dz of [-13, 0, 13]) grid.add(cell(x + dx, z + dz));
    lamps.push({ x, z, armX: (near.x - x) / d, armZ: (near.z - z) / d });
  }
  for (const { points, width, cars, class: kind, heights } of map.roads) {
    if (cars === 'none' || kind === 'service' || heights) continue; // bridges on hilly maps bring their own
    let next = 9;
    let side = 1;
    for (let i = 1; i < points.length; i++) {
      const [ax, az] = points[i - 1];
      const [bx, bz] = points[i];
      const length = Math.hypot(bx - ax, bz - az);
      while (next < length) {
        const [ux, uz] = [(bx - ax) / length, (bz - az) / length];
        const off = width / 2 + 0.75;
        for (const s of [side, -side]) {
          const x = ax + ux * next - uz * s * off;
          const z = az + uz * next + ux * s * off;
          if (grid.has(cell(x, z)) || !isClear(x, z)) continue;
          grid.add(cell(x, z));
          // The arm reaches over the road.
          lamps.push({ x, z, armX: uz * s, armZ: -ux * s });
          break;
        }
        side = -side;
        next += SPACING;
      }
      next -= length;
    }
  }
  return lamps;
}

export function createLamps(map, isClear) {
  const group = new THREE.Group();
  const lamps = placeLamps(map, isClear);
  const count = lamps.length;
  const post = mergeGeometries([
    new THREE.CylinderGeometry(0.09, 0.11, 1.2, 10).translate(0, 0.6, 0),
    new THREE.CylinderGeometry(0.045, 0.075, HEIGHT - 1.2, 10).translate(0, 1.2 + (HEIGHT - 1.2) / 2, 0),
    new THREE.CylinderGeometry(0.03, 0.035, 1.3, 8).rotateZ(Math.PI / 2 - 0.1).translate(0.62, HEIGHT, 0),
    new THREE.BoxGeometry(0.62, 0.1, 0.24).translate(1.35, HEIGHT + 0.08, 0),
  ]);
  const posts = new THREE.InstancedMesh(post, new THREE.MeshStandardMaterial({ color: 0x24282a, roughness: 0.5, metalness: 0.6 }), count);
  const heads = new THREE.InstancedMesh(
    new THREE.BoxGeometry(0.5, 0.03, 0.18).translate(1.36, HEIGHT + 0.02, 0),
    new THREE.MeshBasicMaterial({ color: SODIUM.clone().multiplyScalar(9), fog: false }),
    count,
  );
  // Brightens what is already there, so the tarmac keeps its texture.
  const pools = new THREE.InstancedMesh(
    new THREE.PlaneGeometry(19, 19).rotateX(-Math.PI / 2).translate(1.36, 0.045, 0),
    new THREE.ShaderMaterial({
      vertexShader: `varying vec2 vUv; varying float vFar; void main() { vUv = uv * 2.0 - 1.0;
        vec4 eye = modelViewMatrix * instanceMatrix * vec4(position, 1.0); vFar = -eye.z; gl_Position = projectionMatrix * eye; }`,
      fragmentShader: `varying vec2 vUv; varying float vFar; void main() {
        float d = length(vUv); float l = pow(max(0.0, 1.0 - d), 1.7) * exp(-vFar * 0.006);
        gl_FragColor = vec4(vec3(1.0, 0.52, 0.2) * l * 3.4, 1.0); }`,
      blending: THREE.CustomBlending,
      blendSrc: THREE.DstColorFactor,
      blendDst: THREE.OneFactor,
      transparent: true,
      depthWrite: false,
    }),
    count,
  );
  const matrix = new THREE.Matrix4();
  lamps.forEach(({ x, z, armX, armZ }, i) => {
    matrix.makeRotationY(Math.atan2(-armZ, armX)).setPosition(x, 0, z);
    for (const mesh of [posts, heads, pools]) mesh.setMatrixAt(i, matrix);
  });
  posts.castShadow = true;
  for (const mesh of [posts, heads, pools]) mesh.frustumCulled = false;
  group.add(posts, heads, pools);

  const lights = Array.from({ length: REAL_LIGHTS }, () => {
    const light = new THREE.PointLight(SODIUM, 0, 26, 1.7);
    group.add(light);
    return light;
  });

  return {
    group,
    pools,
    lamps,
    update(x, z) {
      const near = lamps
        .map((lamp) => ({ lamp, d: Math.hypot(lamp.x - x, lamp.z - z) }))
        .filter(({ d }) => d < 45)
        .sort((a, b) => a.d - b.d);
      // Fade each light out before the next lamp takes its place.
      const limit = Math.min(45, near[REAL_LIGHTS]?.d ?? 45);
      lights.forEach((light, i) => {
        const found = near[i];
        light.intensity = found ? 30 * Math.min(1, Math.max(0, (limit - found.d) / 8)) : 0;
        if (found) light.position.set(found.lamp.x + found.lamp.armX * 1.36, HEIGHT - 0.3, found.lamp.z + found.lamp.armZ * 1.36);
      });
    },
  };
}
