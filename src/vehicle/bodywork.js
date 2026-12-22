// Smooth car bodies. A body is a row of cross-sections from tail to nose, each a curve from the
// sill, over the shoulder and window line, to the middle of the roof. Glass, lamps and livery are
// painted on see-through "skins" that follow the same surface.
import * as THREE from 'three';

const lerp = (a, b, t) => a + (b - a) * t;

/** A smooth curve through [x, y] points in order of x, which never overshoots them. */
export function curve(points) {
  const n = points.length;
  const slope = points.slice(1).map((p, i) => (p[1] - points[i][1]) / (p[0] - points[i][0]));
  const tangent = points.map((_, i) => {
    if (i === 0) return slope[0];
    if (i === n - 1) return slope[n - 2];
    return slope[i - 1] * slope[i] <= 0 ? 0 : (2 * slope[i - 1] * slope[i]) / (slope[i - 1] + slope[i]);
  });
  return (x) => {
    if (x <= points[0][0]) return points[0][1];
    if (x >= points[n - 1][0]) return points[n - 1][1];
    let i = 0;
    while (x > points[i + 1][0]) i++;
    const [x0, y0] = points[i];
    const [x1, y1] = points[i + 1];
    const h = x1 - x0;
    const t = (x - x0) / h;
    const u = 1 - t;
    return y0 * (1 + 2 * t) * u * u + tangent[i] * h * t * u * u + y1 * t * t * (3 - 2 * t) - tangent[i + 1] * h * t * t * u;
  };
}

function smooth(points, times) {
  let line = points;
  for (let k = 0; k < times; k++) {
    const next = [line[0]];
    for (let i = 0; i < line.length - 1; i++) {
      const [a, b] = [line[i], line[i + 1]];
      if (i > 0) next.push([lerp(a[0], b[0], 0.25), lerp(a[1], b[1], 0.25)]);
      if (i < line.length - 2) next.push([lerp(a[0], b[0], 0.75), lerp(a[1], b[1], 0.75)]);
    }
    next.push(line[line.length - 1]);
    line = next;
  }
  return line;
}

/**
 * shape: { nose, tail, top, belt, half, roofHalf, sill } where the last five are functions of the
 * distance s ahead of the car's origin. Returns the body as one smooth mesh geometry, nose at −Z.
 */
export function bodyGeometry(shape) {
  const stations = [];
  const count = 150;
  for (let i = 0; i <= count; i++) {
    // Closer together at both ends, where the body curves most.
    const t = i / count;
    const eased = lerp(t, 0.5 - 0.5 * Math.cos(Math.PI * t), 0.75);
    stations.push(lerp(shape.tail, shape.nose, eased));
  }
  const position = [];
  const index = [];
  let across = 0;
  const section = (s) => {
    const w = shape.half(s);
    const top = shape.top(s);
    const belt = Math.min(shape.belt(s), top - 0.035);
    const sill = shape.sill(s);
    const r = Math.min(shape.roofHalf(s), w - 0.05);
    const crown = 0.035;
    const waist = lerp(sill, belt, 0.66);
    const right = smooth(
      [
        [0, sill], [w - 0.16, sill], [w - 0.05, sill + 0.01], [w - 0.012, sill + 0.09], [w - 0.004, lerp(sill, belt, 0.4)],
        [w, waist - 0.03], [w - 0.004, waist + 0.03], [w - 0.03, belt - 0.035], [w - 0.045, belt],
        [lerp(w - 0.06, r, 0.12), lerp(belt, top, 0.1)], [lerp(w - 0.06, r, 0.55), lerp(belt, top - crown, 0.55)],
        [r + 0.015, lerp(belt, top - crown, 0.93)], [r - 0.06, top - crown * 0.75], [r * 0.55, top - crown * 0.22], [0, top],
      ],
      3,
    );
    // Right-hand side from the bottom up, then left-hand side from the top down.
    return [...right, ...right.slice(1, -1).reverse().map(([x, y]) => [-x, y])];
  };
  for (const s of stations) {
    const ring = section(s);
    across = ring.length;
    for (const [x, y] of ring) {
      // The nose and tail lean and bulge instead of ending in a flat slice.
      const lean = shape.lean(s, y, x);
      position.push(x, y, -(s + lean));
    }
  }
  for (let i = 0; i < stations.length - 1; i++) {
    for (let j = 0; j < across; j++) {
      const a = i * across + j;
      const b = i * across + ((j + 1) % across);
      index.push(a, a + across, b, b, a + across, b + across);
    }
  }
  // Close both ends with rows of points that join the two sides at each height.
  const half = Math.floor(across / 2);
  for (const end of [0, stations.length - 1]) {
    const ringStart = end * across;
    const rows = [];
    const columns = 16;
    for (let j = 0; j <= half; j++) {
      const right = ringStart + j;
      const left = ringStart + ((across - j) % across);
      if (j === 0 || j === half) {
        rows.push(Array(columns + 1).fill(right));
        continue;
      }
      const at = (k) => position.slice(k * 3, k * 3 + 3);
      const [xr, y] = at(right);
      const row = [right];
      for (let c = 1; c < columns; c++) {
        const x = lerp(xr, -xr, c / columns);
        row.push(position.length / 3);
        position.push(x, y, -(stations[end] + shape.lean(stations[end], y, x)));
      }
      row.push(left);
      rows.push(row);
    }
    for (let j = 0; j < half; j++) {
      for (let c = 0; c < columns; c++) {
        const [a, b, d, e] = [rows[j][c], rows[j][c + 1], rows[j + 1][c], rows[j + 1][c + 1]];
        if (end === 0) index.push(a, d, b, b, d, e);
        else index.push(a, b, d, b, e, d);
      }
    }
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(position, 3));
  geometry.setIndex(index);
  geometry.computeVertexNormals();
  return geometry;
}

/**
 * Copies the part of a body that faces one way, with a picture projected straight onto it.
 * `keep(normal, x, y, z)` picks the triangles; `project(x, y, z)` returns the picture position, 0 to 1.
 */
export function skin(body, keep, project, lift = 0.0015) {
  const { position, normal } = body.attributes;
  const p = [];
  const n = [];
  const uv = [];
  const idx = body.index.array;
  const at = (attribute, i) => [attribute.getX(i), attribute.getY(i), attribute.getZ(i)];
  for (let t = 0; t < idx.length; t += 3) {
    const corners = [idx[t], idx[t + 1], idx[t + 2]];
    const normals = corners.map((i) => at(normal, i));
    const points = corners.map((i) => at(position, i));
    const mean = [0, 1, 2].map((k) => (normals[0][k] + normals[1][k] + normals[2][k]) / 3);
    const middle = [0, 1, 2].map((k) => (points[0][k] + points[1][k] + points[2][k]) / 3);
    if (!keep(mean, ...middle)) continue;
    points.forEach((point, i) => {
      p.push(...point.map((v, k) => v + normals[i][k] * lift));
      n.push(...normals[i]);
      uv.push(...project(...point));
    });
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(p, 3));
  geometry.setAttribute('normal', new THREE.Float32BufferAttribute(n, 3));
  geometry.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  return geometry;
}

// Openings for the windows, looked up in the same pictures that the glass is drawn from.
const WINDOW_PARS = /* glsl */ `
  uniform sampler2D sideWindow, topWindow, rearWindow;
  uniform vec4 sideBox, topBox, rearBox;
  float opening(sampler2D map, vec4 box, vec2 p) {
    vec2 at = (p - box.xy) / (box.zw - box.xy);
    return all(greaterThan(at, vec2(0.0))) && all(lessThan(at, vec2(1.0))) ? texture2D(map, at).a : 0.0;
  }`;
const WINDOW_CUT = /* glsl */ `
  float open_ = 0.0;
  if (abs(vCarNormal.x) > 0.3) open_ = opening(sideWindow, sideBox, vec2(-vOnCar.z, vOnCar.y));
  if (vCarNormal.y > 0.35) open_ = max(open_, opening(topWindow, topBox, vec2(-vOnCar.x, vOnCar.z)));
  if (vCarNormal.z > 0.12 && vOnCar.z > 1.4) open_ = max(open_, opening(rearWindow, rearBox, vOnCar.xy));
  if (open_ > 0.5) discard;`;

/** Cuts round wheel arches out of a material, and lays road dirt over the lower body. */
export function withArches(material, { axle, wheelRadius, arch, dirt = 1, windows = null }) {
  material.customProgramCacheKey = () => `arches${axle}${arch}${dirt}${Boolean(windows)}`;
  material.onBeforeCompile = (shader) => {
    for (const [name, { map, box }] of Object.entries(windows ?? {})) {
      shader.uniforms[`${name}Window`] = { value: map };
      shader.uniforms[`${name}Box`] = { value: new THREE.Vector4(...box) };
    }
    shader.vertexShader = shader.vertexShader
      .replace('#include <common>', '#include <common>\nvarying vec3 vOnCar; varying vec3 vCarNormal;')
      .replace('#include <begin_vertex>', '#include <begin_vertex>\nvOnCar = position; vCarNormal = normal;');
    shader.fragmentShader = shader.fragmentShader
      .replace(
        '#include <common>',
        `#include <common>
        varying vec3 vOnCar; varying vec3 vCarNormal;
        ${windows ? WINDOW_PARS : ''}
        float dirtHash(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
        float dirtNoise(vec3 p) {
          vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
          return mix(
            mix(mix(dirtHash(i), dirtHash(i + vec3(1, 0, 0)), f.x), mix(dirtHash(i + vec3(0, 1, 0)), dirtHash(i + vec3(1, 1, 0)), f.x), f.y),
            mix(mix(dirtHash(i + vec3(0, 0, 1)), dirtHash(i + vec3(1, 0, 1)), f.x), mix(dirtHash(i + vec3(0, 1, 1)), dirtHash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
        }`,
      )
      .replace(
        '#include <map_fragment>',
        `#include <map_fragment>
        float fromAxle = length(vec2(abs(vOnCar.z) - ${axle.toFixed(3)}, vOnCar.y - ${wheelRadius.toFixed(3)}));
        if (fromAxle < ${arch.toFixed(3)} && abs(vOnCar.x) > 0.55) discard;
        ${windows ? WINDOW_CUT : ''}`,
      )
      .replace(
        '#include <roughnessmap_fragment>',
        `#include <roughnessmap_fragment>
        float mud = dirtNoise(vOnCar * vec3(5.0, 9.0, 5.0)) * 0.6 + dirtNoise(vOnCar * 34.0) * 0.4;
        float low = smoothstep(0.72, 0.16, vOnCar.y) + 0.45 * smoothstep(${(arch + 0.3).toFixed(3)}, ${arch.toFixed(3)}, fromAxle);
        float grime = ${dirt.toFixed(2)} * clamp(low * (0.25 + mud) + smoothstep(0.62, 0.9, mud) * 0.18, 0.0, 0.85);
        diffuseColor.rgb = mix(diffuseColor.rgb, vec3(0.045, 0.038, 0.03), grime);
        roughnessFactor = mix(roughnessFactor, 0.8, grime);
        ${windows ? 'if (!gl_FrontFacing) { diffuseColor.rgb = vec3(0.016); roughnessFactor = 1.0; }' : ''}`,
      )
      .replace(
        '#include <lights_physical_fragment>',
        `#include <lights_physical_fragment>
        #ifdef USE_CLEARCOAT
          material.clearcoat *= 1.0 - grime;
        #endif`,
      );
  };
  return material;
}

/** Tyre, alloy wheel, disc and nuts, axle along X. `side` is 1 for the right of the car. */
export function createWheel(radius, side, materials, { spokes = 5, rim = 0.225, width = 0.23 } = {}) {
  const wheel = new THREE.Group(); // turns
  const w = width / 2;
  const profile = [
    [rim, -w * 0.86], [rim + 0.012, -w * 0.95], [radius - 0.055, -w * 1.02], [radius - 0.018, -w * 0.9], [radius - 0.003, -w * 0.74],
    [radius, -w * 0.5], [radius, w * 0.5], [radius - 0.003, w * 0.74], [radius - 0.018, w * 0.9], [radius - 0.055, w * 1.02],
    [rim + 0.012, w * 0.95], [rim, w * 0.86],
  ].map(([r, y]) => new THREE.Vector2(r, y));
  const spin = (points) => new THREE.LatheGeometry(points, 48).rotateZ(-Math.PI / 2);
  const add = (geometry, material, parent = wheel) => {
    const mesh = new THREE.Mesh(geometry, material);
    parent.add(mesh);
    return mesh;
  };
  add(spin(profile), materials.rubber);
  // Grooves round the tread.
  for (const x of [-0.045, 0, 0.045]) add(new THREE.TorusGeometry(radius, 0.004, 6, 48).rotateY(Math.PI / 2).translate(x, 0, 0), materials.dark);
  const out = side * w;
  add(
    spin([[rim + 0.004, w * 0.93], [rim - 0.012, w * 0.9], [rim - 0.02, w * 0.6], [rim - 0.035, -w * 0.8]].map(([r, y]) => new THREE.Vector2(r, y * side))),
    materials.alloyBack,
  );
  const spoke = new THREE.Shape();
  spoke.moveTo(-0.034, 0.03);
  spoke.lineTo(-0.021, rim * 0.62);
  spoke.lineTo(-0.036, rim - 0.008);
  spoke.lineTo(-0.012, rim - 0.008);
  spoke.lineTo(0, rim * 0.7);
  spoke.lineTo(0.012, rim - 0.008);
  spoke.lineTo(0.036, rim - 0.008);
  spoke.lineTo(0.021, rim * 0.62);
  spoke.lineTo(0.034, 0.03);
  const blade = new THREE.ExtrudeGeometry(spoke, { depth: 0.016, bevelThickness: 0.006, bevelSize: 0.005, bevelSegments: 2 });
  blade.rotateY((side * Math.PI) / 2).translate(out * 0.62, 0, 0);
  for (let i = 0; i < spokes; i++) add(blade.clone().rotateX((i * Math.PI * 2) / spokes), materials.alloy);
  const disc = (r, x, thick, material, parent) => add(new THREE.CylinderGeometry(r, r, thick, 32).rotateZ(Math.PI / 2).translate(x, 0, 0), material, parent);
  disc(0.062, out * 0.7, 0.035, materials.alloy);
  disc(0.03, out * 0.78, 0.035, materials.dark);
  for (let i = 0; i < 5; i++) {
    const a = ((i + 0.5) * Math.PI * 2) / 5;
    add(new THREE.CylinderGeometry(0.008, 0.008, 0.02, 6).rotateZ(Math.PI / 2).translate(out * 0.88, Math.cos(a) * 0.044, Math.sin(a) * 0.044), materials.dark);
  }
  disc(0.165, out * 0.15, 0.02, materials.disc);
  disc(rim - 0.02, -out * 0.3, 0.01, materials.dark);
  return wheel;
}

export const wheelMaterials = () => ({
  rubber: new THREE.MeshStandardMaterial({ color: 0x0f1011, roughness: 0.88 }),
  dark: new THREE.MeshStandardMaterial({ color: 0x060606, roughness: 0.9 }),
  alloy: new THREE.MeshStandardMaterial({ color: 0x8d9196, roughness: 0.32, metalness: 0.9 }),
  alloyBack: new THREE.MeshStandardMaterial({ color: 0x3a3c3f, roughness: 0.5, metalness: 0.8, side: THREE.DoubleSide }),
  disc: new THREE.MeshStandardMaterial({ color: 0x77706a, roughness: 0.35, metalness: 0.95 }),
});

/** Draws on a canvas in metres. `draw(ctx)` sees x to the right and y up, from [x0, y0]. */
export function paintSkin([x0, y0, x1, y1], pixelsPerMetre, draw, { colour = true } = {}) {
  const canvas = document.createElement('canvas');
  canvas.width = Math.round((x1 - x0) * pixelsPerMetre);
  canvas.height = Math.round((y1 - y0) * pixelsPerMetre);
  const ctx = canvas.getContext('2d');
  ctx.setTransform(pixelsPerMetre, 0, 0, -pixelsPerMetre, -x0 * pixelsPerMetre, y1 * pixelsPerMetre);
  draw(ctx);
  const texture = new THREE.CanvasTexture(canvas);
  if (colour) texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = 8;
  return texture;
}

/** Writes text upright in a canvas whose y axis points up. */
export function write(ctx, text, x, y, height, colour, { width, font = 'Arial, Helvetica, sans-serif', weight = 'bold', spacing = 0 } = {}) {
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(1, -1);
  ctx.font = `${weight} 100px ${font}`;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'alphabetic';
  if ('letterSpacing' in ctx) ctx.letterSpacing = `${spacing}px`;
  const k = height / 72; // capital letters are about 0.72 of the font size
  ctx.scale(width ? Math.min(k * 1.4, width / ctx.measureText(text).width) : k, k);
  ctx.translate(0, 36);
  ctx.fillStyle = colour;
  ctx.fillText(text, 0, 0);
  ctx.restore();
}

export function path(ctx, points, { fill, stroke, width = 0.004, close = true, radius = 0 } = {}) {
  ctx.beginPath();
  if (radius && close) {
    const n = points.length;
    const mid = (a, b) => [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
    ctx.moveTo(...mid(points[n - 1], points[0]));
    points.forEach((p, i) => ctx.arcTo(...p, ...mid(p, points[(i + 1) % n]), radius));
  } else points.forEach((p, i) => (i ? ctx.lineTo(...p) : ctx.moveTo(...p)));
  if (close) ctx.closePath();
  if (fill) {
    ctx.fillStyle = fill;
    ctx.fill();
  }
  if (stroke) {
    ctx.strokeStyle = stroke;
    ctx.lineWidth = width;
    ctx.lineJoin = 'round';
    ctx.stroke();
  }
}
