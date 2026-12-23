// Names over the doors of pubs, shops and public buildings, on the wall that faces the street.
import * as THREE from 'three';
import { insideShape } from '../chase/collision.js';
import { nearestOnLines } from './plan.js';

const BIG = {
  'way/397358060': ['M SHED', 3], 'way/123982876': ['ARNOLFINI', 1.7], 'way/541580046': ['WE THE CURIOUS', 1.6],
  'way/123964058': ['BRISTOL OLD VIC', 1.1], 'way/15444893': ['BRISTOL AQUARIUM', 1.1], 'way/24389708': ['L SHED', 1.8],
};
const COLUMNS = 4;
const ROW = 56; // pixels
const MOST = Math.floor(16384 / ROW) * COLUMNS; // the tallest picture a graphics card takes
const COLOURS = [['#10261d', '#e9d9a6'], ['#141414', '#f1efe8'], ['#2a0f12', '#f0dfc0'], ['#101c33', '#ece7d6'], ['#d9d3c2', '#1c1a17']];

export function createSigns(renderer, map) {
  const roads = map.roads.filter((r) => !r.tunnel);
  const signs = [];
  const boxes = map.buildings.map((building) => {
    const [xs, zs] = [0, 1].map((k) => building.outer.map((p) => p[k]));
    return { building, x0: Math.min(...xs), x1: Math.max(...xs), z0: Math.min(...zs), z1: Math.max(...zs) };
  });
  const isBuilt = (x, z, own) => boxes.some((b) => x > b.x0 && x < b.x1 && z > b.z0 && z < b.z1 && b.building.outer !== own && insideShape(x, z, b.building));
  for (const { osm, name, outer, kind, ship } of map.buildings) {
    if (ship) continue;
    const big = BIG[osm];
    if (!big && (!name || name.length > 26 || ['house', 'apartments', 'residential', 'terrace'].includes(kind))) continue;
    let best = null;
    const around = roads.filter(({ points }) => points.some((p, i) => i && [0, 1].every((k) => Math.min(p[k], points[i - 1][k]) < outer[0][k] + 160 && Math.max(p[k], points[i - 1][k]) > outer[0][k] - 160)));
    outer.forEach((a, i) => {
      const b = outer[(i + 1) % outer.length];
      const long = Math.hypot(b[0] - a[0], b[1] - a[1]);
      if (long < 3.2) return;
      const [x, z] = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
      let [nx, nz] = [(b[1] - a[1]) / long, -(b[0] - a[0]) / long];
      if (insideShape(x + nx * 0.2, z + nz * 0.2, { outer })) [nx, nz] = [-nx, -nz];
      const blocked = (d) => isBuilt(x + nx * d, z + nz * d, outer);
      if (big) {
        // Big letters go on every long open side.
        if (long > 20 && !blocked(1) && !blocked(6)) signs.push({ x, z, nx, nz, long, text: big[0], big: big[1] });
        return;
      }
      const near = nearestOnLines(x, z, around, 45);
      if (!near) return;
      const faces = ((near.x - x) * nx + (near.z - z) * nz) / (near.distance || 1);
      if (faces < 0.4) return;
      // A wall right against another building cannot be seen.
      if (blocked(1)) return;
      const score = near.distance - Math.min(long, 12) * 0.8;
      if (!best || score < best.score) best = { score, x, z, nx, nz, long };
    });
    if (best) signs.push({ ...best, text: name });
  }
  if (!signs.length) return new THREE.Group();
  signs.length = Math.min(signs.length, MOST);

  const canvas = document.createElement('canvas');
  canvas.width = 2048;
  canvas.height = Math.ceil(signs.length / COLUMNS) * ROW;
  const ctx = canvas.getContext('2d');
  ctx.textBaseline = 'middle';
  ctx.textAlign = 'center';
  const position = [];
  const uv = [];
  const cell = canvas.width / COLUMNS;
  signs.forEach(({ x, z, nx, nz, long, text, big }, i) => {
    const [cx, cy] = [(i % COLUMNS) * cell, Math.floor(i / COLUMNS) * ROW];
    const [back, front] = big ? ['#17191b', '#f4f1e8'] : COLOURS[i % COLOURS.length];
    ctx.fillStyle = back;
    ctx.fillRect(cx, cy, cell, ROW);
    ctx.font = `${big || i % 3 ? '600 32px Arial, sans-serif' : '600 33px Georgia, serif'}`;
    ctx.fillStyle = front;
    const wide = Math.min(cell - 28, ctx.measureText(text).width);
    ctx.fillText(text, cx + cell / 2, cy + ROW / 2 + 1, cell - 28);
    const high = big ?? 0.44;
    const share = (wide + 28) / cell; // the part of the cell that is used
    let w = ((share * cell) / ROW) * high;
    const fit = Math.min(1, (long - 0.4) / w);
    w *= fit;
    const h = high * fit;
    const y = (big ? 6.6 : 2.72) + (map.heightAt?.(x, z) ?? 0);
    const [px, pz] = [x + nx * 0.14, z + nz * 0.14];
    const [rx, rz] = [nz, -nx]; // to the right as you read it
    const corner = (s, t) => [px + (rx * s * w) / 2, y + (t * h) / 2, pz + (rz * s * w) / 2];
    position.push(...corner(-1, -1), ...corner(1, -1), ...corner(1, 1), ...corner(-1, -1), ...corner(1, 1), ...corner(-1, 1));
    const [u0, u1] = [(cx + (cell * (1 - share)) / 2) / canvas.width, (cx + (cell * (1 + share)) / 2) / canvas.width];
    const [v0, v1] = [1 - (cy + ROW - 1) / canvas.height, 1 - (cy + 1) / canvas.height];
    uv.push(u0, v0, u1, v0, u1, v1, u0, v0, u1, v1, u0, v1);
  });
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = Math.min(8, renderer.capabilities.getMaxAnisotropy());
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(position, 3));
  geometry.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  geometry.computeVertexNormals();
  const group = new THREE.Group();
  group.add(new THREE.Mesh(geometry, new THREE.MeshStandardMaterial({ map: texture, emissiveMap: texture, emissive: 0xffffff, emissiveIntensity: 0.35, roughness: 0.5, side: THREE.DoubleSide })));
  return group;
}
