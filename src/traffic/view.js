// Draws the traffic: every car of a kind in a handful of draw calls.
import * as THREE from 'three';
import { createScatter } from '../world/scatter.js';
import { createModel, paintFor } from './models.js';

const KINDS = ['hatch', 'suv', 'taxi', 'van', 'bus'];
const OFF = [0, 0, 0];

function groundMaterial(fragment, blending) {
  return new THREE.ShaderMaterial({
    vertexShader: `varying vec2 vUv; varying float vFar; varying float vOn;
      void main() { vUv = uv * 2.0 - 1.0; vOn = 1.0;
        #ifdef USE_INSTANCING_COLOR
          vOn = instanceColor.r;
        #endif
        vec4 eye = modelViewMatrix * instanceMatrix * vec4(position, 1.0); vFar = -eye.z; gl_Position = projectionMatrix * eye; }`,
    fragmentShader: `varying vec2 vUv; varying float vFar; varying float vOn; void main() { ${fragment} }`,
    transparent: true,
    depthWrite: false,
    ...blending,
  });
}
const SHADE = () =>
  groundMaterial(
    `vec2 d = max(abs(vUv) - vec2(0.42, 0.62), 0.0) / vec2(0.58, 0.38);
     float dark = pow(max(0.0, 1.0 - length(d)), 1.6) * exp(-vFar * 0.008);
     gl_FragColor = vec4(vec3(1.0 - 0.85 * dark), 1.0);`,
    { blending: THREE.MultiplyBlending, premultipliedAlpha: true },
  );
// The headlamps' light on the road: brightens what is there, as the street lamps do.
const BEAM = () =>
  groundMaterial(
    `float ahead = vUv.y * 0.5 + 0.5;
     float across = abs(vUv.x) / (0.35 + 0.65 * ahead);
     float l = smoothstep(1.0, 0.1, across) * smoothstep(0.0, 0.12, ahead) * pow(1.0 - ahead, 1.4) * exp(-vFar * 0.006) * vOn;
     gl_FragColor = vec4(vec3(1.0, 0.93, 0.8) * l * 3.2, 1.0);`,
    { blending: THREE.CustomBlending, blendSrc: THREE.DstColorFactor, blendDst: THREE.OneFactor },
  );

const shadeUnder = (model) => new THREE.PlaneGeometry(model.wide * 2 + 1.3, model.half * 2 + 1.2).rotateX(-Math.PI / 2).translate(0, 0.043, 0);

export function createTrafficView(traffic, parked = []) {
  const group = new THREE.Group();
  const flat = new THREE.Group(); // on the ground, so left out of the mirror image
  group.add(flat);
  const [shade, beam] = [SHADE(), BEAM()];
  const glow = new THREE.MeshBasicMaterial({ color: 0xffffff });
  const models = Object.fromEntries(KINDS.map((kind) => [kind, createModel(kind)]));
  const most = traffic.rules.count;

  const kinds = Object.fromEntries(
    KINDS.map((kind) => {
      const model = models[kind];
      const add = (geometry, material, parent = group) => {
        const mesh = new THREE.InstancedMesh(geometry, material, most);
        mesh.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(most * 3).fill(1), 3);
        mesh.frustumCulled = false;
        mesh.count = 0;
        parent.add(mesh);
        return mesh;
      };
      const body = add(model.body.geometry, model.body.material);
      body.castShadow = body.receiveShadow = true;
      const parts = {
        body,
        wheels: add(model.wheels.geometry, model.wheels.material),
        head: add(model.head, glow),
        tail: add(model.tail, glow),
        under: add(shadeUnder(model), shade, flat),
        beam: add(new THREE.PlaneGeometry(7.5, 13).rotateX(-Math.PI / 2).translate(0, 0.045, -model.half - 6.2), beam, flat),
      };
      if (model.sign) parts.sign = add(model.sign, glow);
      return [kind, parts];
    }),
  );

  // Cars left in car parks, with no lights on.
  const scatters = ['hatch', 'suv', 'van'].flatMap((kind) => {
    const places = parked.filter((p) => p.kind === kind).map((p) => ({ ...p, colour: paintFor(kind, p.id) }));
    if (!places.length) return [];
    const model = models[kind];
    const solid = createScatter([{ until: 210, parts: [model.body, { ...model.wheels, tinted: false, shadow: false }] }], places);
    const under = createScatter([{ until: 120, parts: [{ geometry: shadeUnder(model), material: shade, tinted: false, shadow: false }] }], places);
    group.add(solid.group);
    flat.add(under.group);
    return [solid, under];
  });

  const matrix = new THREE.Matrix4();
  const paint = new Map();
  return {
    group,
    flat,
    update(camera, time) {
      for (const scatter of scatters) scatter.update(camera);
      const counts = Object.fromEntries(KINDS.map((k) => [k, 0]));
      for (const car of traffic.cars) {
        const kind = car.kind.name;
        const i = counts[kind]++;
        matrix.makeRotationY(car.heading).setPosition(car.x, 0, car.z);
        if (!paint.has(car.id)) paint.set(car.id, paintFor(kind, car.id));
        const flash = car.loose && time % 0.8 < 0.4; // hazard lights
        const parts = kinds[kind];
        for (const mesh of Object.values(parts)) mesh.setMatrixAt(i, matrix);
        const colour = (mesh, value) => mesh.instanceColor.array.set(value, i * 3);
        colour(parts.body, paint.get(car.id));
        colour(parts.head, car.loose ? (flash ? [6, 2.2, 0.1] : [0.4, 0.4, 0.4]) : [7, 6.4, 5.4]);
        colour(parts.tail, car.loose ? (flash ? [6, 2.2, 0.1] : [0.12, 0.01, 0.01]) : car.braking ? [6.5, 0.16, 0.1] : [1.5, 0.05, 0.03]);
        colour(parts.beam, car.loose ? OFF : [1, 1, 1]);
        if (parts.sign) colour(parts.sign, [2.6, 1.7, 0.6]);
      }
      if (paint.size > 400) paint.clear();
      for (const kind of KINDS) {
        for (const mesh of Object.values(kinds[kind])) {
          mesh.count = counts[kind];
          mesh.visible = counts[kind] > 0;
          mesh.instanceMatrix.needsUpdate = mesh.instanceColor.needsUpdate = true;
        }
      }
    },
  };
}
