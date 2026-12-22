// Draws a map in the format described in map/README.md.
import * as THREE from 'three';

const DECK = 0.05; // road surface, just above the ground so that the two do not flicker
const BUILDING_COLOURS = [0xb5694d, 0xd9c7a0, 0x8fa9b8, 0xc98f8f, 0xa8a89a, 0xe0d5c0];

function toShape({ outer, holes = [] }) {
  const ring = (points) => points.map(([x, z]) => new THREE.Vector2(x, -z));
  const shape = new THREE.Shape(ring(outer));
  shape.holes = holes.map((hole) => new THREE.Path(ring(hole)));
  return shape;
}

// One strip of triangles per straight, with a disc at each point to fill the outside of bends.
function roadGeometry(roads) {
  const positions = [];
  const triangle = (...points) => {
    for (const [x, z] of points) positions.push(x, 0, z);
  };
  for (const { points, width } of roads) {
    const half = width / 2;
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
      const corner = (k) => [x + Math.sin((k * Math.PI) / 6) * half, z + Math.cos((k * Math.PI) / 6) * half];
      for (let k = 0; k < 12; k++) triangle([x, z], corner(k), corner(k + 1));
    }
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  geometry.computeVertexNormals();
  return geometry;
}

function centreLines(roads) {
  const lines = [];
  for (const { points } of roads) {
    for (let i = 1; i < points.length; i++) {
      const [ax, az] = points[i - 1];
      const [bx, bz] = points[i];
      const length = Math.hypot(bx - ax, bz - az);
      for (let d = 6; d + 3 < length - 3; d += 8) {
        const at = (m) => [ax + ((bx - ax) * m) / length, az + ((bz - az) * m) / length];
        lines.push({ points: [at(d), at(d + 3)], width: 0.15 });
      }
    }
  }
  return lines;
}

export function createMapView(map) {
  const group = new THREE.Group();
  const flat = (geometry, material, y) => {
    const mesh = new THREE.Mesh(geometry, material);
    mesh.position.y = y;
    mesh.receiveShadow = true;
    group.add(mesh);
    return mesh;
  };
  const matte = (color) => new THREE.MeshStandardMaterial({ color, roughness: 0.95, side: THREE.DoubleSide });

  const { minX, minZ, maxX, maxZ } = map.bounds;
  const beyond = 600; // carries the ground on into the fog
  const ground = new THREE.PlaneGeometry(maxX - minX + beyond * 2, maxZ - minZ + beyond * 2);
  ground.rotateX(-Math.PI / 2).translate((minX + maxX) / 2, 0, (minZ + maxZ) / 2);
  flat(ground, matte(0x7b8076), 0);

  const forCars = map.roads.filter((r) => r.cars !== 'none');
  const onFoot = map.roads.filter((r) => r.cars === 'none');
  if (onFoot.length) flat(roadGeometry(onFoot), matte(0x9a958a), DECK - 0.01);
  flat(roadGeometry(forCars), matte(0x3b3e42), DECK);
  flat(roadGeometry(centreLines(forCars)), matte(0xd8d8d0), DECK + 0.02);

  if (map.water.length) {
    const water = new THREE.ShapeGeometry(map.water.map(toShape)).rotateX(-Math.PI / 2);
    flat(water, new THREE.MeshStandardMaterial({ color: 0x2f6f8f, roughness: 0.15 }), DECK - 0.03);
  }

  // One mesh for each colour keeps thousands of buildings quick to draw.
  BUILDING_COLOURS.forEach((color, i) => {
    const mine = map.buildings.filter((_, index) => index % BUILDING_COLOURS.length === i);
    if (!mine.length) return;
    const positions = [];
    const normals = [];
    for (const building of mine) {
      const geometry = new THREE.ExtrudeGeometry(toShape(building), {
        depth: building.height,
        bevelEnabled: false,
      }).rotateX(-Math.PI / 2);
      const plain = geometry.index ? geometry.toNonIndexed() : geometry;
      for (const value of plain.attributes.position.array) positions.push(value);
      for (const value of plain.attributes.normal.array) normals.push(value);
      geometry.dispose();
    }
    const merged = new THREE.BufferGeometry();
    merged.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
    merged.setAttribute('normal', new THREE.Float32BufferAttribute(normals, 3));
    const mesh = new THREE.Mesh(merged, matte(color));
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    group.add(mesh);
  });
  return group;
}

/** Shows the map's credit on screen. OpenStreetMap's licence requires this. */
export function showAttribution({ attribution }, parent = document.body) {
  const credit = document.createElement(attribution.url ? 'a' : 'div');
  if (attribution.url) Object.assign(credit, { href: attribution.url, target: '_blank', rel: 'noopener' });
  credit.textContent = attribution.text;
  credit.className = 'map-credit';
  parent.append(credit);
}
