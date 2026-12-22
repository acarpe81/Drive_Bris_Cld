// Cuts large meshes into square tiles, so that streets behind the player or lost in the haze are
// not drawn at all.
import * as THREE from 'three';

export const HAZE_ENDS = 520; // metres: beyond this the haze hides everything

/** Splits a geometry without an index into one geometry per tile, by where each triangle's middle is. */
export function cutIntoTiles(geometry, size) {
  const { position } = geometry.attributes;
  const tiles = new Map();
  for (let i = 0; i < position.count; i += 3) {
    const x = (position.getX(i) + position.getX(i + 1) + position.getX(i + 2)) / 3;
    const z = (position.getZ(i) + position.getZ(i + 1) + position.getZ(i + 2)) / 3;
    const key = `${Math.floor(x / size)},${Math.floor(z / size)}`;
    if (!tiles.has(key)) tiles.set(key, []);
    tiles.get(key).push(i);
  }
  return [...tiles.values()].map((triangles) => {
    const tile = new THREE.BufferGeometry();
    for (const [name, { array, itemSize }] of Object.entries(geometry.attributes)) {
      const values = new array.constructor(triangles.length * 3 * itemSize);
      triangles.forEach((first, t) => {
        values.set(array.subarray(first * itemSize, (first + 3) * itemSize), t * 3 * itemSize);
      });
      tile.setAttribute(name, new THREE.BufferAttribute(values, itemSize));
    }
    tile.computeBoundingSphere();
    return tile;
  });
}

/** Hides each tile that is too far from the player to see. */
export function hideFarTiles(group, x, z) {
  group.traverse((mesh) => {
    if (!mesh.userData.tile) return;
    const { center, radius } = mesh.geometry.boundingSphere;
    mesh.visible = Math.hypot(center.x - x, center.z - z) - radius < HAZE_ENDS;
  });
}
