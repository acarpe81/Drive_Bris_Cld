// Paints surface textures on the graphics card when the game starts, so there are no image files
// to download or license. Each surface is a small GLSL function; see surfaces.js.
import * as THREE from 'three';
import { FullScreenQuad } from 'three/addons/postprocessing/Pass.js';

/** Noise whose pattern repeats every `per` cells, so that the textures tile without seams. */
export const NOISE = /* glsl */ `
  float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
  }
  float noise(vec2 p, vec2 per) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    vec2 a = mod(i, per), b = mod(i + 1.0, per);
    return mix(mix(hash(a), hash(vec2(b.x, a.y)), f.x), mix(hash(vec2(a.x, b.y)), hash(b), f.x), f.y);
  }
  float fbm(vec2 p, vec2 per) {
    float sum = 0.0, size = 0.5;
    for (int i = 0; i < 5; i++) { sum += size * noise(p, per); p *= 2.0; per *= 2.0; size *= 0.5; }
    return sum;
  }
  // Distance to the nearest scattered point (x), and that cell's random value (y).
  vec2 cells(vec2 p, vec2 per) {
    vec2 i = floor(p), f = fract(p);
    vec2 best = vec2(9.0, 0.0);
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
      vec2 o = vec2(x, y), id = mod(i + o, per);
      vec2 d = o + vec2(hash(id), hash(id + 71.7)) - f;
      float l = dot(d, d);
      if (l < best.x) best = vec2(l, hash(id + 13.1));
    }
    return vec2(sqrt(best.x), best.y);
  }
`;

const vertexShader = /* glsl */ `
  varying vec2 vUv;
  void main() { vUv = uv; gl_Position = vec4(position.xy, 0.0, 1.0); }
`;

/**
 * Paints one surface. `code` defines \`void surface(vec2 p, out Surface s)\`, where p is in metres.
 * Returns { colour, detail }: colour holds the colour and, in alpha, where there is window glass;
 * detail holds the normal in x and y, then roughness and shading in cracks. With `withMask` there is also a mask:
 * where the
 * bare wall shows, how far the surface is set back, as a share of 0.2 m, and what each owner paints their own colour.
 */
export function bakeSurface(renderer, { code, metres, pixels, defines = {} }, withMask = false) {
  const paint = (target, what) => {
    const material = new THREE.ShaderMaterial({
      defines: { ...defines, [what]: 1 },
      uniforms: { size: { value: new THREE.Vector2(...metres) }, texel: { value: metres[0] / pixels[0] } },
      vertexShader,
      fragmentShader: /* glsl */ `
        varying vec2 vUv;
        uniform vec2 size;
        uniform float texel;
        struct Surface { vec3 colour; float height; float rough; float glass; float shade; float wall; float deep; float own; };
        ${NOISE}
        ${code}
        void main() {
          vec2 p = vUv * size;
          Surface s; s.shade = 1.0; s.glass = 0.0; s.wall = 0.0; s.deep = 0.0; s.own = 0.0;
          surface(p, s);
          #ifdef DETAIL
            Surface a, b;
            surface(p + vec2(texel, 0.0), a);
            surface(p + vec2(0.0, texel), b);
            vec2 slope = clamp(vec2(s.height - a.height, s.height - b.height) / texel, -1.6, 1.6);
            vec3 n = normalize(vec3(slope, 1.0));
            gl_FragColor = vec4(n.xy * 0.5 + 0.5, s.rough, s.shade);
          #elif defined(MASK)
            gl_FragColor = vec4(s.wall, s.deep / 0.2, s.own, 1.0);
          #else
            gl_FragColor = vec4(max(s.colour, 0.0), s.glass);
          #endif
        }`,
      depthTest: false,
      blending: THREE.NoBlending,
    });
    const quad = new FullScreenQuad(material);
    renderer.setRenderTarget(target);
    quad.render(renderer);
    renderer.setRenderTarget(null);
    quad.dispose();
    material.dispose();
  };
  const make = (colorSpace) => {
    const target = new THREE.WebGLRenderTarget(...pixels, {
      depthBuffer: false,
      generateMipmaps: true,
      minFilter: THREE.LinearMipmapLinearFilter,
      wrapS: THREE.RepeatWrapping,
      wrapT: THREE.RepeatWrapping,
      anisotropy: 8,
      colorSpace,
    });
    return target;
  };
  const colour = make(THREE.SRGBColorSpace);
  const detail = make(THREE.NoColorSpace);
  paint(colour, 'COLOUR');
  paint(detail, 'DETAIL');
  const mask = withMask ? make(THREE.NoColorSpace) : null;
  if (mask) paint(mask, 'MASK');
  return { colour: colour.texture, detail: detail.texture, mask: mask?.texture, metres };
}
