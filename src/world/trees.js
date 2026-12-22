// Broad-leaved street trees, grown from random numbers: a trunk, limbs, twigs and clusters of leaves.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { wetUniforms } from '../look/worldMaterial.js';
import { random } from './plan.js';
import { createScatter } from './scatter.js';
import { HAZE_ENDS } from './tiles.js';

const VARIANTS = 4;

function sequence(seed) {
  let n = seed * 1000;
  return (from = 0, to = 1) => from + (to - from) * random(n++);
}

/** One tapering branch, bent a little on its way. */
function limb(from, to, thick, thin, sides, next) {
  const middle = from.clone().lerp(to, 0.5);
  const bend = from.distanceTo(to) * 0.09;
  middle.add(new THREE.Vector3(next(-bend, bend), next(-bend, bend) * 0.4, next(-bend, bend)));
  const curve = new THREE.QuadraticBezierCurve3(from, middle, to);
  const steps = sides > 5 ? 5 : 2;
  const geometry = new THREE.TubeGeometry(curve, steps, 1, sides, false);
  const { position, uv } = geometry.attributes;
  const centre = new THREE.Vector3();
  for (let i = 0; i < position.count; i++) {
    const t = uv.getX(i);
    curve.getPointAt(t, centre);
    const flare = sides > 5 ? 0.5 * Math.max(0, 1 - t * 7) ** 2 : 0; // the trunk spreads at its foot
    const r = thick + (thin - thick) * t + thick * flare;
    position.setXYZ(
      i,
      centre.x + (position.getX(i) - centre.x) * r,
      centre.y + (position.getY(i) - centre.y) * r,
      centre.z + (position.getZ(i) - centre.z) * r,
    );
  }
  return geometry;
}

function grow(seed) {
  const next = sequence(seed);
  const near = [];
  const far = [];
  const tips = [];
  const height = next(15.5, 18.5);
  const fork = height * next(0.24, 0.3);
  const top = new THREE.Vector3(next(-0.5, 0.5), fork, next(-0.5, 0.5));
  const trunk = limb(new THREE.Vector3(0, -0.1, 0), top, 0.42, 0.31, 9, next);
  near.push(trunk);
  far.push(limb(new THREE.Vector3(0, -0.1, 0), top, 0.42, 0.31, 5, next));
  const limbs = 6;
  for (let i = 0; i < limbs; i++) {
    const leader = i === 0;
    const angle = (i / (limbs - 1)) * Math.PI * 2 + next(-0.3, 0.3);
    const out = leader ? next(0, 1) : next(3.2, 4.6);
    const end = new THREE.Vector3(Math.cos(angle) * out, height * (leader ? 0.86 : next(0.55, 0.76)), Math.sin(angle) * out);
    const branch = limb(top, end, 0.2, 0.06, 5, next);
    near.push(branch);
    far.push(limb(top, end, 0.2, 0.06, 3, next));
    for (let k = 0; k < 6; k++) {
      const start = top.clone().lerp(end, next(0.4, 1));
      const a = next(0, Math.PI * 2);
      const tip = start.clone().add(new THREE.Vector3(Math.cos(a) * next(1, 2.7), next(-0.4, 2.2), Math.sin(a) * next(1, 2.7)));
      near.push(limb(start, tip, 0.05, 0.015, 3, next));
      tips.push(tip);
    }
  }
  const middle = new THREE.Vector3(0, height * 0.66, 0);
  const leaves = (perTip, side) => {
    const position = [];
    const normal = [];
    const uv = [];
    const colour = [];
    const u = new THREE.Vector3();
    const v = new THREE.Vector3();
    const n = new THREE.Vector3();
    const p = new THREE.Vector3();
    for (const tip of tips) {
      for (let k = 0; k < perTip; k++) {
        const centre = tip.clone().add(new THREE.Vector3(next(-1.2, 1.2), next(-0.8, 0.9), next(-1.2, 1.2)));
        u.set(next(-1, 1), next(-0.5, 0.5), next(-1, 1)).normalize();
        v.set(next(-1, 1), next(-1, 1), next(-1, 1)).cross(u).normalize();
        const half = (side / 2) * next(0.8, 1.2);
        const corners = [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]];
        const deep = Math.min(1, centre.distanceTo(middle) / 5.2);
        const shade = (0.3 + 0.7 * deep * deep) * next(0.8, 1.15) * (0.75 + 0.25 * Math.min(1, Math.max(0, (centre.y - fork) / 6)));
        for (const [s, t] of corners) {
          p.copy(centre).addScaledVector(u, s * half).addScaledVector(v, t * half);
          // Lit as one round crown, not as separate cards.
          n.copy(p).sub(middle).normalize();
          n.y += 0.35;
          n.normalize();
          position.push(...p.toArray());
          normal.push(...n.toArray());
          uv.push(s * 0.5 + 0.5, t * 0.5 + 0.5);
          colour.push(shade, shade, shade);
        }
      }
    }
    const geometry = new THREE.BufferGeometry();
    geometry.setAttribute('position', new THREE.Float32BufferAttribute(position, 3));
    geometry.setAttribute('normal', new THREE.Float32BufferAttribute(normal, 3));
    geometry.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    geometry.setAttribute('color', new THREE.Float32BufferAttribute(colour, 3));
    return geometry;
  };
  return { wood: mergeGeometries(near), farWood: mergeGeometries(far), leaves: leaves(8, 1.75), farLeaves: leaves(2, 3.1) };
}

/** A spray of leaves on a clear background. */
function leafPicture() {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 512;
  const ctx = canvas.getContext('2d');
  const next = sequence(77);
  ctx.translate(256, 256);
  for (let i = 0; i < 150; i++) {
    const angle = next(0, Math.PI * 2);
    const out = Math.sqrt(next()) * 205;
    const long = next(26, 44);
    ctx.save();
    ctx.translate(Math.cos(angle) * out, Math.sin(angle) * out);
    ctx.rotate(next(0, Math.PI * 2));
    const light = 24 + 22 * (i / 150) + next(-5, 5);
    ctx.fillStyle = `hsl(${next(62, 96)} ${next(32, 50)}% ${light}%)`;
    // Five pointed lobes, like a plane or maple leaf.
    ctx.beginPath();
    for (let k = 0; k <= 10; k++) {
      const a = -2.3 + (4.6 * k) / 10;
      const r = k % 2 ? long * 0.42 : long * (0.62 + 0.38 * Math.cos(a * 0.75));
      ctx.lineTo(Math.cos(a) * r, Math.sin(a) * r);
    }
    ctx.closePath();
    ctx.fill();
    ctx.strokeStyle = `hsl(70 30% ${light + 12}%)`;
    ctx.lineWidth = 1.2;
    ctx.beginPath();
    ctx.moveTo(-long * 0.4, 0);
    ctx.lineTo(long * 0.8, 0);
    ctx.stroke();
    ctx.restore();
  }
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = 4;
  return texture;
}

function sway(material) {
  material.onBeforeCompile = (shader) => {
    shader.uniforms.time = wetUniforms.time;
    shader.vertexShader = shader.vertexShader
      .replace('#include <common>', '#include <common>\nuniform float time;')
      .replace(
        '#include <begin_vertex>',
        `#include <begin_vertex>
        #ifdef USE_INSTANCING
          float gust = time * 1.1 + instanceMatrix[3].x * 0.05 + instanceMatrix[3].z * 0.04;
          transformed.xz += (sin(gust + position.y * 0.35) + 0.4 * sin(gust * 2.7 + position.x)) * 0.006 * position.y;
          transformed.y += sin(time * 3.1 + position.x * 2.0 + position.z * 2.3) * 0.02;
        #endif`,
      );
  };
  return material;
}

/** `places` is [{ x, z, size }], where size 1 is a full-grown plane tree about 17 m high. */
export function createTrees(places) {
  const group = new THREE.Group();
  const bark = new THREE.MeshStandardMaterial({ color: 0x4a4438, roughness: 0.95 });
  bark.onBeforeCompile = (shader) => {
    shader.vertexShader = shader.vertexShader
      .replace('#include <common>', '#include <common>\nvarying vec3 vBark;')
      .replace('#include <begin_vertex>', '#include <begin_vertex>\nvBark = position;');
    // Plane trees shed their bark in pale plates.
    shader.fragmentShader = shader.fragmentShader.replace('#include <common>', '#include <common>\nvarying vec3 vBark;').replace(
      '#include <map_fragment>',
      `vec3 b = vBark * vec3(5.0, 2.6, 5.0);
       float plate = sin(b.x + 2.0 * sin(b.y)) * sin(b.z + 1.7 * sin(b.y * 1.3 + 2.0)) + 0.35 * sin(b.y * 6.0 + b.x * 3.0);
       diffuseColor.rgb *= mix(0.55, 1.75, smoothstep(0.1, 0.45, plate));
       diffuseColor.rgb = mix(diffuseColor.rgb, vec3(0.05, 0.065, 0.03), 0.6 * smoothstep(1.4, 0.0, vBark.y));`,
    );
  };
  const foliage = sway(
    new THREE.MeshStandardMaterial({ map: leafPicture(), vertexColors: true, alphaTest: 0.4, side: THREE.DoubleSide, roughness: 0.62, envMapIntensity: 0.75 }),
  );
  const parts = [];
  for (let v = 0; v < VARIANTS; v++) {
    const mine = places
      .map((p, i) => {
        const r = random(i + 3.7);
        // Mostly green, some already turning.
        const turned = random(i + 9.1) > 0.8 ? 1 : 0;
        const tone = 0.8 + 0.4 * random(i + 5.3);
        return { ...p, turn: r * Math.PI * 2, size: p.size * (0.88 + 0.24 * random(i + 1.3)), colour: turned ? [tone * 1.45, tone * 1.0, tone * 0.5] : [tone, tone, tone * 0.9] };
      })
      .filter((_, i) => i % VARIANTS === v);
    const { wood, farWood, leaves, farLeaves } = grow(v + 1);
    const scatter = createScatter(
      [
        { until: 75, parts: [{ geometry: wood, material: bark }, { geometry: leaves, material: foliage }] },
        { until: HAZE_ENDS * 0.85, parts: [{ geometry: farWood, material: bark, shadow: false }, { geometry: farLeaves, material: foliage, shadow: false }] },
      ],
      mine,
    );
    parts.push(scatter);
    group.add(scatter.group);
  }
  return { group, update: (camera) => parts.forEach((part) => part.update(camera)) };
}
