// Draws many copies of a few small models, such as trees and benches. Each frame only the copies in
// view are sent to the graphics card, with a simpler model for those further away.
import * as THREE from 'three';

const ALWAYS = 48; // metres: near things can throw a shadow into view, so they are kept all round

/**
 * `levels` is [{ until, parts: [{ geometry, material, shadow, tinted }] }], nearest first; `until` is the
 * distance in metres at which the next level takes over. `places` is [{ x, y?, z, turn, size?, colour? }].
 */
export function createScatter(levels, places) {
  const group = new THREE.Group();
  const matrix = new THREE.Matrix4();
  const turn = new THREE.Quaternion();
  const up = new THREE.Vector3(0, 1, 0);
  const spot = new THREE.Vector3();
  const size = new THREE.Vector3();
  const matrices = places.map((p) => {
    turn.setFromAxisAngle(up, p.turn ?? 0);
    size.setScalar(p.size ?? 1);
    return matrix.compose(spot.set(p.x, p.y ?? 0, p.z), turn, size).toArray();
  });
  const coloured = places.some((p) => p.colour);
  const drawn = levels.map(({ until, parts }) => ({
    until,
    meshes: parts.map(({ geometry, material, shadow = true, tinted = true }) => {
      const mesh = new THREE.InstancedMesh(geometry, material, Math.max(1, places.length));
      mesh.frustumCulled = false;
      mesh.castShadow = shadow;
      mesh.receiveShadow = true;
      if (coloured && tinted) mesh.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(places.length * 3), 3);
      group.add(mesh);
      return mesh;
    }),
  }));
  const forward = new THREE.Vector3();
  const reach = levels.at(-1).until;

  return {
    group,
    update(camera) {
      camera.getWorldDirection(forward);
      const flat = Math.hypot(forward.x, forward.z) || 1;
      const [fx, fz] = [forward.x / flat, forward.z / flat];
      const { x: cx, z: cz } = camera.position;
      const halfView = Math.atan(Math.tan((camera.fov * Math.PI) / 360) * camera.aspect) + 0.08;
      const [cos, sin] = [Math.cos(halfView), Math.sin(halfView)];
      const counts = drawn.map(() => 0);
      places.forEach((p, i) => {
        const dx = p.x - cx;
        const dz = p.z - cz;
        const distance = Math.hypot(dx, dz);
        if (distance > reach) return;
        if (distance > ALWAYS) {
          const ahead = dx * fx + dz * fz;
          const across = Math.abs(dx * fz - dz * fx);
          if (across * cos - ahead * sin > 12) return; // 12 m of slack for wide things
        }
        const level = drawn.findIndex(({ until }) => distance < until);
        const n = counts[level]++;
        for (const mesh of drawn[level].meshes) {
          mesh.instanceMatrix.array.set(matrices[i], n * 16);
          if (mesh.instanceColor) mesh.instanceColor.array.set(p.colour ?? [1, 1, 1], n * 3);
        }
      });
      drawn.forEach(({ meshes }, level) => {
        for (const mesh of meshes) {
          mesh.count = counts[level];
          mesh.visible = counts[level] > 0;
          for (const attribute of [mesh.instanceMatrix, mesh.instanceColor]) {
            if (!attribute) continue;
            attribute.clearUpdateRanges();
            attribute.addUpdateRange(0, counts[level] * attribute.itemSize);
            attribute.needsUpdate = true;
          }
        }
      });
    },
  };
}
