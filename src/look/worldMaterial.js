// A standard three.js material that takes its colour, bumps and roughness from a baked surface,
// placed in world space. `options.colour` is GLSL that may adjust the surface before lighting.
import * as THREE from 'three';
import { NOISE } from './bake.js';

/** Shared by everything that shines: filled in by reflection.js. */
export const wetUniforms = {
  reflectionMap: { value: null },
  reflectionMatrix: { value: new THREE.Matrix4() },
  reflectionOn: { value: 0 },
  time: { value: 0 },
};

const PARS = /* glsl */ `
  varying vec3 vWorld;
  varying vec3 vWorldNormal;
  uniform sampler2D surfaceColour;
  uniform sampler2D surfaceDetail;
  uniform vec2 surfaceSize;
  uniform sampler2D reflectionMap;
  uniform mat4 reflectionMatrix;
  uniform float reflectionOn;
  uniform float time;
  float wetness;      // 0 dry, 1 standing water
  vec2 ripple;        // bends the mirror image
  float shade;        // darkening in cracks and corners
  vec3 glow;
  const vec2 WIDE = vec2(4096.0);
  ${NOISE}
`;

export function worldMaterial(surface, { uvs = 'vUvMetres', pars = '', colour = '', mirror = false, lift = 1, key, vertexPars = '', vertex = '', ...settings }) {
  const material = new THREE.MeshStandardMaterial(settings);
  const uniforms = {
    ...wetUniforms,
    surfaceColour: { value: surface.colour },
    surfaceDetail: { value: surface.detail },
    surfaceSize: { value: new THREE.Vector2(...surface.metres) },
  };
  material.customProgramCacheKey = () => key;
  material.onBeforeCompile = (shader) => {
    Object.assign(shader.uniforms, uniforms);
    shader.vertexShader = shader.vertexShader
      .replace('#include <common>', `#include <common>\n varying vec3 vWorld; varying vec3 vWorldNormal;\n${vertexPars}`)
      .replace(
        '#include <project_vertex>',
        `#include <project_vertex>
        vWorld = (modelMatrix * vec4(transformed, 1.0)).xyz;
        vWorldNormal = normalize(mat3(modelMatrix) * objectNormal);
        ${vertex}`,
      );
    shader.fragmentShader = shader.fragmentShader
      .replace('#include <common>', `#include <common>\n${PARS}\n${pars}`)
      .replace(
        '#include <map_fragment>',
        `vec2 at = ${uvs};
        vec4 texel = texture2D(surfaceColour, at / surfaceSize);
        vec4 detail = texture2D(surfaceDetail, at / surfaceSize);
        vec3 base = texel.rgb;
        float glass = texel.a;
        vec2 bump = (detail.xy * 2.0 - 1.0) * ${lift.toFixed(2)};
        float rough = detail.z;
        shade = detail.w; wetness = 0.0; ripple = vec2(0.0); glow = vec3(0.0);
        ${colour}
        diffuseColor.rgb *= base;`,
      )
      .replace('#include <roughnessmap_fragment>', 'float roughnessFactor = clamp(rough, 0.03, 1.0);')
      .replace(
        '#include <normal_fragment_maps>',
        `{
          vec3 n = normalize(vWorldNormal);
          vec3 across = abs(n.y) > 0.99 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), n));
          vec3 up = cross(n, across);
          vec3 bent = normalize(across * bump.x + up * bump.y + n * sqrt(max(0.05, 1.0 - dot(bump, bump))));
          normal = normalize(mat3(viewMatrix) * bent);
        }`,
      )
      .replace('#include <emissivemap_fragment>', 'totalEmissiveRadiance += glow;')
      .replace(
        '#include <aomap_fragment>',
        `reflectedLight.indirectDiffuse *= shade;
        reflectedLight.indirectSpecular *= shade;`,
      )
      .replace(
        '#include <opaque_fragment>',
        `${
          mirror
            ? `if (reflectionOn > 0.0) {
          vec4 screen = reflectionMatrix * vec4(vWorld, 1.0);
          vec2 at2 = screen.xy / screen.w + ripple;
          // Wet but uneven tarmac smears lights towards the viewer.
          float smear = mix(0.075, 0.004, smoothstep(0.55, 1.0, wetness));
          float jitter = hash(gl_FragCoord.xy) - 0.5;
          vec3 seen = vec3(0.0);
          for (int i = 0; i < 6; i++) {
            float k = (float(i) + jitter - 2.0) / 3.0;
            seen += min(texture2D(reflectionMap, at2 + vec2(k * smear * 0.12, k * smear)).rgb, vec3(6.0));
          }
          seen /= 6.0;
          float facing = clamp(dot(normalize(cameraPosition - vWorld), vec3(0.0, 1.0, 0.0)), 0.0, 1.0);
          float mirrorShare = mix(0.03, 1.0, pow(1.0 - facing, 4.0)) * wetness;
          outgoingLight = mix(outgoingLight, seen, clamp(mirrorShare, 0.0, 0.85) * reflectionOn);
        }`
            : ''
        }
        #include <opaque_fragment>`,
      );
  };
  return material;
}
