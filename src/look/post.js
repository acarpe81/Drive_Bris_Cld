// The camera: glare round bright lights, film response, muted colour, grain and a dark edge.
import * as THREE from 'three';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { ShaderPass } from 'three/addons/postprocessing/ShaderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';

const GRADE = {
  uniforms: { tDiffuse: { value: null }, time: { value: 0 }, exposure: { value: 1.75 }, aspect: { value: 1 } },
  vertexShader: 'varying vec2 vUv; void main() { vUv = uv; gl_Position = vec4(position.xy, 0.0, 1.0); }',
  fragmentShader: /* glsl */ `
    varying vec2 vUv;
    uniform sampler2D tDiffuse;
    uniform float time, exposure, aspect;
    float hash(vec2 p) {
      vec3 q = fract(vec3(p.xyx) * 0.1031);
      q += dot(q, q.yzx + 33.33);
      return fract((q.x + q.y) * q.z);
    }
    // Narkowicz's fit of the ACES film curve.
    vec3 film(vec3 x) { return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0); }
    void main() {
      vec2 off = vUv - 0.5;
      float edge = dot(off * vec2(min(aspect, 1.8) / 1.8, 1.0), off);
      vec2 split = off * edge * 0.006;
      vec3 c = vec3(texture2D(tDiffuse, vUv + split).r, texture2D(tDiffuse, vUv).g, texture2D(tDiffuse, vUv - split).b);
      c *= exposure * (1.0 - 0.85 * edge);
      c = film(c * 0.82);
      float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
      c = mix(vec3(l), c, 0.86);
      c *= mix(vec3(0.93, 1.0, 1.06), vec3(1.05, 1.0, 0.94), smoothstep(0.05, 0.6, l)); // cool shadows, warm lights
      c = mix(12.92 * c, 1.055 * pow(max(c, 1e-5), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
      float grain = hash(gl_FragCoord.xy + fract(time) * 517.0) - 0.5;
      c += grain * mix(0.05, 0.018, l);
      gl_FragColor = vec4(c, 1.0);
    }`,
};

export function createCamera({ renderer, scene, camera }) {
  const target = new THREE.WebGLRenderTarget(1, 1, { type: THREE.HalfFloatType, samples: 4 });
  const composer = new EffectComposer(renderer, target);
  composer.addPass(new RenderPass(scene, camera));
  const bloom = new UnrealBloomPass(new THREE.Vector2(1, 1), 0.32, 0.55, 1.1);
  // Limit how much one glinting pixel can flare.
  bloom.materialHighPassFilter.fragmentShader = bloom.materialHighPassFilter.fragmentShader.replace(
    'texture2D( tDiffuse, vUv )',
    'min( texture2D( tDiffuse, vUv ), vec4( 9.0 ) )',
  );
  composer.addPass(bloom);
  const grade = new ShaderPass(GRADE);
  composer.addPass(grade);
  return {
    resize(width, height, ratio) {
      composer.setPixelRatio(ratio);
      composer.setSize(width, height);
      grade.uniforms.aspect.value = width / height;
    },
    set bloom(on) {
      bloom.enabled = on;
    },
    render(time) {
      grade.uniforms.time.value = time;
      composer.render();
    },
  };
}
