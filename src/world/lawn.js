// Tufts of real grass blades on the lawns close to the camera. Further off, the painted grass does.
import * as THREE from 'three';
import { wetUniforms } from '../look/worldMaterial.js';
import { random } from './plan.js';

const REACH = 34;
const CELL = 3; // metres
const TUFTS = 60; // in each cell
const BLADES = 7;

function tuft() {
  const position = [];
  const normal = [];
  const color = [];
  for (let i = 0; i < BLADES; i++) {
    const r = (n) => random(i * 7.3 + n);
    const [x, z] = [(r(1) - 0.5) * 0.3, (r(2) - 0.5) * 0.3];
    const angle = r(3) * Math.PI * 2;
    const high = 0.06 + 0.07 * r(4);
    const [ux, uz] = [Math.cos(angle) * 0.006, Math.sin(angle) * 0.006];
    const [lx, lz] = [(r(5) - 0.5) * 0.08, (r(6) - 0.5) * 0.08];
    position.push(x - ux, 0, z - uz, x + ux, 0, z + uz, x + lx, high, z + lz);
    normal.push(0, 1, 0, 0, 1, 0, 0, 1, 0);
    color.push(0.35, 0.35, 0.35, 0.35, 0.35, 0.35, 1.2, 1.2, 1.0);
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(position, 3));
  geometry.setAttribute('normal', new THREE.Float32BufferAttribute(normal, 3));
  geometry.setAttribute('color', new THREE.Float32BufferAttribute(color, 3));
  return geometry;
}

/** `isLawn(x, z)` says whether grass grows at a point. */
export function createLawn(isLawn) {
  const most = Math.ceil((Math.PI * REACH ** 2) / CELL ** 2) * TUFTS;
  const material = new THREE.MeshStandardMaterial({ color: 0x5c6f30, vertexColors: true, roughness: 0.6, side: THREE.DoubleSide, envMapIntensity: 0.8 });
  material.onBeforeCompile = (shader) => {
    shader.uniforms.time = wetUniforms.time;
    shader.vertexShader = shader.vertexShader.replace('#include <common>', '#include <common>\nuniform float time;').replace(
      '#include <begin_vertex>',
      `#include <begin_vertex>
      vec2 where = instanceMatrix[3].xz;
      transformed.xz += transformed.y * 0.35 * sin(time * 1.7 + where * 0.6);
      transformed.y *= 1.0 - smoothstep(${(REACH * 0.6).toFixed(1)}, ${REACH.toFixed(1)}, distance(where, cameraPosition.xz));`,
    );
  };
  const mesh = new THREE.InstancedMesh(tuft(), material, most);
  mesh.count = 0;
  mesh.frustumCulled = false;
  mesh.receiveShadow = true;
  const cells = new Map(); // each cell's tufts, worked out once
  const grown = (i, j) => {
    const key = `${i},${j}`;
    if (!cells.has(key)) {
      const values = [];
      const middle = [[0.1, 0.1], [0.9, 0.1], [0.1, 0.9], [0.9, 0.9], [0.5, 0.5]].some(([a, b]) => isLawn((i + a) * CELL, (j + b) * CELL));
      for (let k = 0; middle && k < TUFTS; k++) {
        const n = i * 131.7 + j * 71.3 + k * 1.37;
        const [x, z] = [(i + random(n)) * CELL, (j + random(n + 0.5)) * CELL];
        if (!isLawn(x, z)) continue;
        const a = random(n + 0.9) * Math.PI * 2;
        const size = 0.7 + 0.8 * random(n + 0.2);
        const [c, s] = [Math.cos(a) * size, Math.sin(a) * size];
        values.push(c, 0, -s, 0, 0, size, 0, 0, s, 0, c, 0, x, 0, z, 1);
      }
      cells.set(key, new Float32Array(values));
    }
    return cells.get(key);
  };
  let from = null;
  return {
    object: mesh,
    update({ position: { x, z } }) {
      if (from && Math.hypot(x - from[0], z - from[1]) < CELL) return;
      from = [x, z];
      let filled = 0;
      for (let i = Math.floor((x - REACH) / CELL); i <= (x + REACH) / CELL; i++) {
        for (let j = Math.floor((z - REACH) / CELL); j <= (z + REACH) / CELL; j++) {
          if (Math.hypot((i + 0.5) * CELL - x, (j + 0.5) * CELL - z) > REACH) continue;
          const values = grown(i, j);
          if (filled + values.length > mesh.instanceMatrix.array.length) break;
          mesh.instanceMatrix.array.set(values, filled);
          filled += values.length;
        }
      }
      mesh.count = filled / 16;
      mesh.visible = filled > 0;
      mesh.instanceMatrix.clearUpdateRanges();
      mesh.instanceMatrix.addUpdateRange(0, filled);
      mesh.instanceMatrix.needsUpdate = true;
      if (cells.size > 4000) cells.clear();
    },
  };
}
