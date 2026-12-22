import * as THREE from 'three';

// A made-up test circuit: two straights joined by two half-circle bends. Not a real place.

const HALF_STRAIGHT = 200;
const BEND_RADIUS = 60;
const HALF_WIDTH = 4;

/** On the west straight, in the left-hand lane, facing north. */
export const START = { x: -BEND_RADIUS - 2, z: 150, heading: 0 };

export function createTestRoad() {
  const world = new THREE.Group();

  const grass = new THREE.Mesh(
    new THREE.PlaneGeometry(4000, 4000).rotateX(-Math.PI / 2),
    new THREE.MeshStandardMaterial({ map: speckle('#66794f', '#4f6340', '#7f8f62', 500), roughness: 1 }),
  );
  grass.receiveShadow = true;
  addFlat(world, grass, 0);

  const path = circuit(2);
  const tarmac = new THREE.MeshStandardMaterial({ color: 0x4a4d50, roughness: 0.95 });
  const white = new THREE.MeshStandardMaterial({ color: 0xe9ebe6, roughness: 0.8 });
  const kerb = new THREE.MeshStandardMaterial({ color: 0x9a9a94, roughness: 0.9 });
  addFlat(world, strip(path, -HALF_WIDTH - 0.35, HALF_WIDTH + 0.35, kerb), 1);
  addFlat(world, strip(path, -HALF_WIDTH, HALF_WIDTH, tarmac), 2);
  addFlat(world, strip(path, -HALF_WIDTH + 0.2, -HALF_WIDTH + 0.32, white), 3);
  addFlat(world, strip(path, HALF_WIDTH - 0.32, HALF_WIDTH - 0.2, white), 3);
  addFlat(world, strip(path, -0.06, 0.06, white, (i) => i % 4 < 2), 3); // 4 m dashes, 4 m gaps

  addPosts(world, path);
  addTrees(world);
  return world;
}

/**
 * Everything flat lies at Y = 0 and is painted in layer order before the rest of the scene.
 * Stacking the layers a few millimetres apart instead makes them flicker through each other.
 */
function addFlat(world, mesh, layer) {
  mesh.renderOrder = layer - 10;
  mesh.material.depthWrite = false;
  world.add(mesh);
}

/** Points round the centre line, about `spacing` metres apart, each with its outward direction. */
function circuit(spacing) {
  const points = [];
  const straightSteps = Math.round((2 * HALF_STRAIGHT) / spacing);
  const bendSteps = Math.round((Math.PI * BEND_RADIUS) / spacing);
  for (const side of [-1, 1]) {
    for (let i = 0; i < straightSteps; i++) {
      const z = side * (-HALF_STRAIGHT + i * spacing);
      points.push({ x: side * BEND_RADIUS, z, outX: side, outZ: 0 });
    }
    for (let i = 0; i < bendSteps; i++) {
      const angle = (i / bendSteps) * Math.PI;
      const outX = side * Math.cos(angle);
      const outZ = side * Math.sin(angle);
      points.push({ x: outX * BEND_RADIUS, z: side * HALF_STRAIGHT + outZ * BEND_RADIUS, outX, outZ });
    }
  }
  return points;
}

/** A flat band along the path, between two offsets from its centre. */
function strip(path, inner, outer, material, include = () => true) {
  const positions = [];
  const index = [];
  for (const { x, z, outX, outZ } of path) {
    positions.push(x + outX * inner, 0, z + outZ * inner, x + outX * outer, 0, z + outZ * outer);
  }
  for (let i = 0; i < path.length; i++) {
    if (!include(i)) continue;
    const a = i * 2;
    const b = ((i + 1) % path.length) * 2;
    index.push(a, b, a + 1, a + 1, b, b + 1);
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  geometry.setIndex(index);
  geometry.computeVertexNormals();
  const mesh = new THREE.Mesh(geometry, material);
  mesh.receiveShadow = true;
  return mesh;
}

/** Roadside posts, which make speed easy to judge. */
function addPosts(world, path) {
  const spots = path.filter((_, i) => i % 10 === 0);
  const posts = new THREE.InstancedMesh(
    new THREE.BoxGeometry(0.12, 1, 0.12),
    new THREE.MeshStandardMaterial({ color: 0xf0f0ea }),
    spots.length * 2,
  );
  const place = new THREE.Matrix4();
  spots.forEach(({ x, z, outX, outZ }, i) => {
    [-1, 1].forEach((side, j) => {
      const offset = side * (HALF_WIDTH + 1.2);
      place.makeTranslation(x + outX * offset, 0.5, z + outZ * offset);
      posts.setMatrixAt(i * 2 + j, place);
    });
  });
  posts.castShadow = true;
  world.add(posts);
}

function addTrees(world) {
  const random = seededRandom(7);
  const count = 160;
  const trunks = new THREE.InstancedMesh(
    new THREE.CylinderGeometry(0.2, 0.3, 3, 7).translate(0, 1.5, 0),
    new THREE.MeshStandardMaterial({ color: 0x5b4636, roughness: 1 }),
    count,
  );
  const crowns = new THREE.InstancedMesh(
    new THREE.IcosahedronGeometry(2.2, 1).translate(0, 4.4, 0),
    new THREE.MeshStandardMaterial({ color: 0x4c6b38, roughness: 1, flatShading: true }),
    count,
  );
  const place = new THREE.Matrix4();
  const turn = new THREE.Quaternion();
  for (let i = 0; i < count; i++) {
    let x;
    let z;
    do {
      x = (random() - 0.5) * 340;
      z = (random() - 0.5) * 700;
    } while (distanceFromCentreLine(x, z) < 12);
    const size = 0.8 + random() * 0.8;
    turn.setFromAxisAngle(THREE.Object3D.DEFAULT_UP, random() * Math.PI * 2);
    place.compose(new THREE.Vector3(x, 0, z), turn, new THREE.Vector3(size, size, size));
    trunks.setMatrixAt(i, place);
    crowns.setMatrixAt(i, place);
  }
  trunks.castShadow = crowns.castShadow = true;
  world.add(trunks, crowns);
}

function distanceFromCentreLine(x, z) {
  const beyondStraight = Math.max(Math.abs(z) - HALF_STRAIGHT, 0);
  return Math.abs(Math.hypot(x, beyondStraight) - BEND_RADIUS);
}

function speckle(base, dark, light, repeats) {
  const random = seededRandom(3);
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 256;
  const ctx = canvas.getContext('2d');
  ctx.fillStyle = base;
  ctx.fillRect(0, 0, 256, 256);
  for (let i = 0; i < 1400; i++) {
    ctx.fillStyle = random() < 0.5 ? dark : light;
    ctx.globalAlpha = 0.35;
    ctx.fillRect(random() * 256, random() * 256, 3, 3);
  }
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
  texture.repeat.set(repeats, repeats);
  texture.anisotropy = 8;
  return texture;
}

/** The same scenery on every visit (mulberry32). */
function seededRandom(seed) {
  let a = seed;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
