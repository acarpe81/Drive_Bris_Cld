// The parts every car shares: painted body, glass, lamps, trim, wheels and a shadow underneath.
import * as THREE from 'three';
import { bodyGeometry, createWheel, paintSkin, path, skin, wheelMaterials, withArches } from './bodywork.js';

// Which way each skin faces, and how its picture lies on the car. Pictures are drawn in metres:
// sides as [ahead, up], ends as [right as you look at them, up], top as seen from in front.
const VIEWS = {
  right: { keep: ([nx]) => nx > 0.3, flat: (x, y, z) => [-z, y] },
  left: { keep: ([nx]) => nx < -0.3, flat: (x, y, z) => [z, y] },
  front: { keep: ([, , nz], x, y, z) => nz < -0.12 && z < -1.4, flat: (x, y) => [-x, y] },
  rear: { keep: ([, , nz], x, y, z) => nz > 0.12 && z > 1.4, flat: (x, y) => [x, y] },
  top: { keep: ([, ny]) => ny > 0.35, flat: (x, y, z) => [-x, z] },
};

export function createCar(shape, { paint, dirt, axle, wheelRadius, wheelTrack, spokes, rim, tyreWidth, caliper, archGap = 0.068, windows = null }) {
  const object = new THREE.Group();
  const body = new THREE.Group(); // leans on its springs; the wheels do not
  object.add(body);
  const arches = { axle, wheelRadius, arch: wheelRadius + archGap, dirt };
  const shell = bodyGeometry(shape);

  const add = (geometry, material, position, parent = body) => {
    const mesh = new THREE.Mesh(geometry, material);
    if (position) mesh.position.set(...position);
    parent.add(mesh);
    return mesh;
  };

  const trim = new THREE.MeshStandardMaterial({ color: 0x0b0c0d, roughness: 0.55 });
  const painted = new THREE.MeshPhysicalMaterial({ roughness: 0.42, clearcoat: 1, clearcoatRoughness: 0.13, side: windows ? THREE.DoubleSide : THREE.FrontSide, ...paint });
  const shellMesh = add(shell, withArches(painted, { ...arches, windows }));
  shellMesh.castShadow = true;

  // Finds the point on the bodywork at a place in one of the pictures, so that solid parts can sit on it.
  const ray = new THREE.Raycaster();
  const probe = new THREE.Mesh(shell, new THREE.MeshBasicMaterial({ side: THREE.DoubleSide }));
  const FROM = {
    right: ([s, y]) => [[3, y, -s], [-1, 0, 0]],
    left: ([s, y]) => [[-3, y, -s], [1, 0, 0]],
    front: ([x, y]) => [[-x, y, -5], [0, 0, 1]],
    rear: ([x, y]) => [[x, y, 5], [0, 0, -1]],
    top: ([x, z]) => [[-x, 4, z], [0, -1, 0]],
  };
  function onBody(view, place, out = 0) {
    const [from, direction] = FROM[view](place).map((v) => new THREE.Vector3(...v));
    ray.set(from, direction);
    const [hit] = ray.intersectObject(probe);
    return (hit ? hit.point : from.addScaledVector(direction, 2)).addScaledVector(direction, -out);
  }
  /** A strip of trim that follows the bodywork through some points. */
  function addTrim(view, places, radius, material, { closed = false, out = 0, detail = 6 } = {}) {
    const points = places.map((place) => onBody(view, place, out));
    const path_ = new THREE.CatmullRomCurve3(points, closed, 'catmullrom', 0.25);
    return add(new THREE.TubeGeometry(path_, points.length * detail, radius, 6, closed), material);
  }

  // Fills the inside, so that nobody can see through the wheel arches.
  const dark = new THREE.MeshStandardMaterial({ color: 0x030303, roughness: 1, side: THREE.DoubleSide });
  add(new THREE.BoxGeometry(1.12, 0.5, shape.nose - shape.tail - 0.5), dark, [0, 0.52, -(shape.nose + shape.tail) / 2]);
  add(new THREE.BoxGeometry(1.3, 0.06, shape.nose - shape.tail - 0.8), dark, [0, 0.23, -(shape.nose + shape.tail) / 2]);
  // A dark lip round each arch, bent to follow the bodywork.
  for (const end of [-1, 1]) {
    for (const side of [-1, 1]) {
      const points = [];
      for (let i = 0; i <= 24; i++) {
        const angle = -0.12 + ((Math.PI + 0.24) * i) / 24;
        const ahead = end * axle + Math.cos(angle) * arches.arch;
        points.push(new THREE.Vector3(side * (shape.half(ahead) - 0.014), wheelRadius + Math.sin(angle) * arches.arch, -ahead));
      }
      const well = []; // the inside of the arch, from the lip in to the middle of the car
      for (let i = 0; i < 24; i++) {
        const [p, q] = [points[i], points[i + 1]];
        const inner = side * 0.5;
        well.push(...p.toArray(), ...q.toArray(), inner, p.y, p.z, inner, p.y, p.z, ...q.toArray(), inner, q.y, q.z);
      }
      const lining = new THREE.BufferGeometry();
      lining.setAttribute('position', new THREE.Float32BufferAttribute(well, 3));
      lining.computeVertexNormals();
      add(lining, dark);
      add(new THREE.TubeGeometry(new THREE.CatmullRomCurve3(points), 40, 0.011, 6), trim);
    }
  }

  let layer = 1;
  /** Paints one side of the car. `box` is [x0, y0, x1, y1] of the picture, in metres. */
  function addSkin(view, box, pixelsPerMetre, draw, settings) {
    const { keep, flat } = VIEWS[view];
    const [x0, y0, x1, y1] = box;
    const geometry = skin(
      shell,
      (normal, x, y, z) => {
        if (!keep(normal, x, y, z)) return false;
        const [u, v] = flat(x, y, z);
        return u > x0 && u < x1 && v > y0 && v < y1;
      },
      (x, y, z) => {
        const [u, v] = flat(x, y, z);
        return [(u - x0) / (x1 - x0), (v - y0) / (y1 - y0)];
      },
      0.001 + layer * 0.0004,
    );
    const texture = paintSkin(box, pixelsPerMetre, draw);
    const { glow, clear, ...rest } = settings;
    const material = glow
      ? new THREE.MeshStandardMaterial({ map: texture, emissiveMap: texture, emissive: 0xffffff, emissiveIntensity: glow, roughness: 0.25, transparent: true, depthWrite: false })
      : withArches(new THREE.MeshStandardMaterial({ map: texture, transparent: true, depthWrite: false, ...rest }), { ...arches, dirt: rest.roughness < 0.2 ? dirt * 0.45 : dirt });
    if (clear) clearGlass(material);
    const mesh = add(geometry, material);
    mesh.renderOrder = layer++;
    mesh.receiveShadow = false;
    return material;
  }
  const GLASS = { roughness: 0.075, metalness: 0.35 };

  /** Makes a skin's reflections solid even where the glass itself is clear. */
  function clearGlass(material) {
    const before = material.onBeforeCompile;
    const key = material.customProgramCacheKey();
    material.customProgramCacheKey = () => `${key}clear`;
    material.onBeforeCompile = (shader) => {
      before(shader);
      shader.fragmentShader = shader.fragmentShader.replace(
        '#include <opaque_fragment>',
        'diffuseColor.a = clamp(diffuseColor.a + 1.6 * dot(totalSpecular, vec3(0.333)), 0.0, 1.0);\n#include <opaque_fragment>',
      );
    };
    return material;
  }

  /** Both sides at once: the picture is mirrored, so lettering must be added with `text`. */
  function addSides(box, pixelsPerMetre, draw, settings, text) {
    addSkin('right', box, pixelsPerMetre, (ctx) => {
      draw(ctx);
      text?.(ctx, 1);
    }, settings);
    const [x0, y0, x1, y1] = box;
    addSkin('left', [-x1, y0, -x0, y1], pixelsPerMetre, (ctx) => {
      ctx.save();
      ctx.scale(-1, 1);
      draw(ctx);
      ctx.restore();
      text?.(ctx, -1);
    }, settings);
  }

  const materials = wheelMaterials();
  const wheels = [];
  for (const end of [1, -1]) {
    for (const side of [-1, 1]) {
      const hub = new THREE.Group();
      hub.position.set(side * wheelTrack, wheelRadius, -end * axle);
      const tyre = createWheel(wheelRadius, side, materials, { spokes, rim, width: tyreWidth });
      tyre.children[0].castShadow = true;
      hub.add(tyre);
      if (caliper) {
        const grip = new THREE.TorusGeometry((rim ?? 0.225) * 0.68, 0.034, 8, 14, 1.1).rotateZ(-0.55 + (end > 0 ? Math.PI : 0)).rotateY(Math.PI / 2);
        hub.add(new THREE.Mesh(grip, caliper).translateX(side * 0.035));
      }
      object.add(hub);
      wheels.push({ hub, tyre, steers: end > 0 });
    }
  }

  // The gap under a car is the darkest place in the street.
  const long = shape.nose - shape.tail;
  const under = new THREE.Mesh(
    new THREE.PlaneGeometry(3.1, long + 1.3).rotateX(-Math.PI / 2),
    new THREE.ShaderMaterial({
      vertexShader: 'varying vec2 vUv; void main() { vUv = uv * 2.0 - 1.0; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
      fragmentShader: `varying vec2 vUv; void main() {
        vec2 d = max(abs(vUv) - vec2(0.42, 0.6), 0.0) / vec2(0.58, 0.4);
        float dark = pow(max(0.0, 1.0 - length(d)), 1.6);
        gl_FragColor = vec4(vec3(1.0 - 0.88 * dark), 1.0); }`,
      blending: THREE.MultiplyBlending,
      premultipliedAlpha: true,
      transparent: true,
      depthWrite: false,
    }),
  );
  under.position.set(0, 0.022, -(shape.nose + shape.tail) / 2);
  under.renderOrder = -1;
  object.add(under);

  /** Door mirrors, one each side. */
  function addMirrors(ahead, up, cover, size = 1) {
    for (const side of [-1, 1]) {
      const x = side * (shape.half(ahead) + 0.02 + 0.07 * size);
      const housing = add(new THREE.SphereGeometry(1, 24, 16).scale(0.115 * size, 0.072 * size, 0.075 * size), cover, [x, up, -ahead]);
      housing.castShadow = true;
      add(new THREE.CircleGeometry(1, 24).scale(0.095 * size, 0.056 * size, 1), new THREE.MeshStandardMaterial({ color: 0x8c979e, roughness: 0.03, metalness: 1 }), [x, up, -ahead + 0.062 * size]);
      const arm = add(new THREE.BoxGeometry(0.14, 0.03, 0.06), trim, [side * (shape.half(ahead) - 0.01), up - 0.055, -ahead]);
      arm.rotation.z = side * 0.25;
    }
  }

  function addHandles(places, material) {
    for (const [ahead, up] of places) {
      for (const side of [-1, 1]) {
        const x = side * (shape.half(ahead) - 0.002);
        add(new THREE.CapsuleGeometry(0.0125, 0.17, 4, 10).rotateX(Math.PI / 2).scale(1.3, 1, 1), material, [x, up, -ahead]);
      }
    }
  }

  let roll = 0;
  let pitch = 0;
  function pose({ x, z, heading, leftAccel = 0, forwardAccel = 0, wheelAngle = 0 }, speed, dt) {
    object.position.set(x, 0, z);
    object.rotation.y = heading;
    // Lean out of bends, dip under braking.
    const ease = 1 - Math.exp(-8 * dt);
    roll += (-leftAccel * 0.005 - roll) * ease;
    pitch += (forwardAccel * 0.0045 - pitch) * ease;
    body.rotation.set(pitch, 0, roll);
    for (const wheel of wheels) {
      if (wheel.steers) wheel.hub.rotation.y = wheelAngle;
      wheel.tyre.rotation.x -= (speed * dt) / wheelRadius;
    }
  }

  return { object, body, add, addSkin, addSides, addTrim, onBody, addMirrors, addHandles, trim, GLASS, pose };
}

/** A UK number plate, 520 by 111 mm, drawn around (x, y). */
export function numberPlate(ctx, x, y, colour, text, write) {
  path(ctx, [[x - 0.27, y - 0.064], [x + 0.27, y - 0.064], [x + 0.27, y + 0.064], [x - 0.27, y + 0.064]], { fill: '#0a0a0a', radius: 0.012 });
  path(ctx, [[x - 0.26, y - 0.0555], [x + 0.26, y - 0.0555], [x + 0.26, y + 0.0555], [x - 0.26, y + 0.0555]], { fill: colour, radius: 0.01 });
  write(ctx, text, x, y, 0.079, '#0c0c0c', { width: 0.46, spacing: 6 });
}
