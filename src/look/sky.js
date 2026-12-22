// A low, broken overcast just after sunset.
import * as THREE from 'three';
import { NOISE } from './bake.js';

export const HAZE = new THREE.Color(0.2, 0.225, 0.26);

export function createSky() {
  const sky = new THREE.Mesh(
    new THREE.SphereGeometry(900, 48, 24),
    new THREE.ShaderMaterial({
      side: THREE.BackSide,
      depthWrite: false,
      fog: false,
      uniforms: { haze: { value: HAZE } },
      vertexShader: `varying vec3 vDir; void main() {
        vDir = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }`,
      fragmentShader: /* glsl */ `
        varying vec3 vDir;
        uniform vec3 haze;
        ${NOISE}
        void main() {
          vec3 d = normalize(vDir);
          float h = max(d.y, 0.0);
          vec2 p = d.xz / (h + 0.18) * 1.6 + 40.0;
          vec2 warp = vec2(fbm(p * 0.8, vec2(512.0)), fbm(p * 0.8 + 9.0, vec2(512.0)));
          float cloud = fbm(p + warp * 1.6, vec2(512.0));
          float wisps = fbm(p * vec2(2.0, 3.4) + warp * 2.0, vec2(512.0));
          float thick = smoothstep(0.32, 0.72, cloud * 0.75 + wisps * 0.25);
          vec3 gap = mix(vec3(0.50, 0.50, 0.50), vec3(0.27, 0.35, 0.46), smoothstep(0.05, 0.6, h));
          vec3 c = mix(gap, vec3(0.115, 0.13, 0.155) * (0.7 + 0.7 * wisps), thick);
          // The last of the light in the west.
          float west = pow(max(dot(normalize(vec3(d.x, 0.0, d.z)), normalize(vec3(-1.0, 0.0, 0.25))), 0.0), 3.0);
          c += vec3(0.62, 0.30, 0.13) * west * exp(-h * 7.0) * (1.0 - 0.55 * thick);
          c = mix(haze + vec3(0.30, 0.14, 0.05) * west * 0.6, c, smoothstep(0.0, 0.22, h));
          gl_FragColor = vec4(c, 1.0);
        }`,
    }),
  );
  sky.renderOrder = -10;
  sky.frustumCulled = false;
  return sky;
}
