// Turns Queen Square, as the browser game draws it, into files that Godot can open.
// Run by run.mjs, which saves what this page returns.
import * as THREE from 'three';
import { GLTFExporter } from 'three/addons/exporters/GLTFExporter.js';
import { mergeGeometries, mergeVertices } from 'three/addons/utils/BufferGeometryUtils.js';
import { FullScreenQuad } from 'three/addons/postprocessing/Pass.js';
import { Chase } from '@game/chase/chase.js';
import { bakeSurface } from '@game/look/bake.js';
import { ASPHALT, FACADES, GRASS, GRAVEL, PAVING, SETTS, SLATE } from '@game/look/surfaces.js';
import { createBuildings } from '@game/world/buildings.js';
import { shipsIn } from '@game/world/dressing.js';
import { createGround } from '@game/world/ground.js';
import { createLamps } from '@game/world/lamps.js';
import { createLandmarks } from '@game/world/landmarks.js';
import { loadMap } from '@game/world/loadMap.js';
import { treePlaces } from '@game/world/mapView.js';
import { createProps } from '@game/world/props.js';
import { createSigns } from '@game/world/signs.js';
import { carParkBays } from '@game/world/solids.js';
import { createTrees } from '@game/world/trees.js';
import { createPoliceCar } from '@game/vehicle/model.js';
import { recorded } from './recordScatter.js';

const CENTRE = [438.9, -2.1]; // the statue in the middle of Queen Square
const REACH = 260; // metres kept round it
const LAWN = { x0: 340, z0: -100, size: 200, pixels: 1000 };

const renderer = new THREE.WebGLRenderer({ antialias: false });
const near = (x, z, reach = REACH) => Math.hypot(x - CENTRE[0], z - CENTRE[1]) < reach;

/** Reads a painted surface back from the graphics card as plain bytes, top row first. */
function readBack(texture, colour) {
  const { width, height } = texture.image;
  const target = new THREE.WebGLRenderTarget(width, height, { depthBuffer: false });
  const quad = new FullScreenQuad(new THREE.ShaderMaterial({
    uniforms: { map: { value: texture } },
    vertexShader: 'varying vec2 vUv; void main() { vUv = uv; gl_Position = vec4(position.xy, 0.0, 1.0); }',
    fragmentShader: `uniform sampler2D map; varying vec2 vUv; void main() {
      vec4 c = textureLod(map, vUv, 0.0);
      ${colour ? 'c.rgb = mix(12.92 * c.rgb, 1.055 * pow(max(c.rgb, 1e-5), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c.rgb));' : ''}
      gl_FragColor = c; }`,
    blending: THREE.NoBlending,
  }));
  renderer.setRenderTarget(target);
  quad.render(renderer);
  const raw = new Uint8Array(width * height * 4);
  renderer.readRenderTargetPixels(target, 0, 0, width, height, raw);
  renderer.setRenderTarget(null);
  const flipped = new Uint8Array(raw.length);
  for (let y = 0; y < height; y++) flipped.set(raw.subarray(y * width * 4, (y + 1) * width * 4), (height - 1 - y) * width * 4);
  target.dispose();
  return { width, height, bytes: base64(flipped) };
}

function base64(bytes) {
  let text = '';
  for (let i = 0; i < bytes.length; i += 32768) text += String.fromCharCode(...bytes.subarray(i, i + 32768));
  return btoa(text);
}

/** Keeps the triangles whose middle is near the square, and packs the extra values where glTF has room. */
function pack(geometry, matrix, reach) {
  const flat = (geometry.index ? geometry.toNonIndexed() : geometry.clone()).applyMatrix4(matrix);
  const { position } = flat.attributes;
  const keep = [];
  for (let i = 0; i < position.count; i += 3) {
    const x = (position.getX(i) + position.getX(i + 1) + position.getX(i + 2)) / 3;
    const z = (position.getZ(i) + position.getZ(i + 1) + position.getZ(i + 2)) / 3;
    if (near(x, z, reach)) keep.push(i, i + 1, i + 2);
  }
  if (!keep.length) return null;
  const out = new THREE.BufferGeometry();
  const take = (from, to, change = (v) => v) => {
    const source = flat.attributes[from];
    if (!source) return;
    const values = new Float32Array(keep.length * source.itemSize);
    keep.forEach((i, n) => {
      for (let k = 0; k < source.itemSize; k++) values[n * source.itemSize + k] = change(source.array[i * source.itemSize + k]);
    });
    out.setAttribute(to, new THREE.BufferAttribute(values, source.itemSize));
  };
  take('position', 'position');
  take('normal', 'normal');
  take('uv', 'uv');
  take('metres', 'uv');
  take('wall', 'uv1');
  take('tint', 'color', (v) => Math.sqrt(v / 4)); // Godot keeps vertex colours between 0 and 1
  if (flat.attributes.fade) {
    const { array } = flat.attributes.fade;
    out.setAttribute('uv', new THREE.BufferAttribute(new Float32Array(keep.flatMap((i) => [array[i], 0])), 2));
    out.setAttribute('normal', new THREE.BufferAttribute(new Float32Array(keep.flatMap(() => [0, 1, 0])), 3));
  }
  return mergeVertices(out, 1e-4);
}

/** A material glTF can describe. Lamps brighter than white become glowing ones. */
function plain(material, name) {
  if (material.isShaderMaterial) return new THREE.MeshStandardMaterial({ name });
  if (material.isMeshBasicMaterial) {
    const { r, g, b } = material.color;
    const most = Math.max(r, g, b);
    return new THREE.MeshStandardMaterial({ name, color: 0x000000, emissive: new THREE.Color(r / most, g / most, b / most), emissiveIntensity: most, map: null });
  }
  const copy = material.isMeshPhysicalMaterial ? new THREE.MeshPhysicalMaterial() : new THREE.MeshStandardMaterial();
  copy.copy(material);
  copy.onBeforeCompile = () => {};
  copy.name = name;
  return copy;
}

const glb = async (object) => {
  object.updateMatrixWorld(true);
  return base64(new Uint8Array(await new GLTFExporter().parseAsync(object, { binary: true, onlyVisible: false })));
};

/** Collects every mesh in a group into one per name. */
function gather(group, nameOf, reach = REACH) {
  group.updateMatrixWorld(true);
  const sets = new Map();
  group.traverse((mesh) => {
    if (!mesh.isMesh || mesh.isInstancedMesh) return;
    const name = nameOf(mesh);
    if (!name) return;
    const packed = pack(mesh.geometry, mesh.matrixWorld, reach);
    if (!packed) return;
    if (!sets.has(name)) sets.set(name, { material: plain(mesh.material, name), parts: [] });
    sets.get(name).parts.push(packed);
  });
  const out = new THREE.Group();
  for (const [name, { material, parts }] of sets) {
    const mesh = new THREE.Mesh(parts.length > 1 ? mergeGeometries(parts) : parts[0], material);
    mesh.name = name;
    out.add(mesh);
  }
  return out;
}

const exportCar = async (files) => {
  const police = createPoliceCar();
  const off = { strobes: [0, 0], heads: [0, 0], left: 0, right: 0, leftGlow: 0, rightGlow: 0 };
  const still = { x: 0, z: 0, heading: 0, steer: 0, wheelAngle: 0, braking: false, leftAccel: 0, forwardAccel: 0, vx: 0, vz: 0 };
  const names = new Map();
  const glowing = () => {
    const found = new Map();
    police.object.traverse((o) => o.isMesh && found.set(o.material, o.material.emissiveIntensity));
    return found;
  };
  police.update(still, 0, off, 0.001);
  const before = glowing();
  // Switch each set of lamps on in turn to find out which material it is.
  for (const [name, on] of Object.entries({
    lamp_left: { left: 1 }, lamp_right: { right: 1 }, strobe_0: { strobes: [1, 0] }, strobe_1: { strobes: [0, 1] }, head_0: { heads: [1, 0] }, head_1: { heads: [0, 1] },
  })) {
    police.update(still, 0, { ...off, ...on }, 0.001);
    for (const [material, value] of glowing()) {
      if (value > (before.get(material) ?? 0)) names.set(material, material.emissive.r > 0.8 && material.emissive.g < 0.3 ? name.replace('strobe', 'red') : name);
    }
  }
  police.update({ ...still, braking: true }, 0, off, 0.001);
  for (const [material, value] of glowing()) if (value > (before.get(material) ?? 0)) names.set(material, 'brake');
  police.update(still, 0, off, 0.001);

  const root = new THREE.Group();
  root.name = 'Police';
  let count = 0;
  const windows = {};
  const copies = new Map();
  const convert = (from, to) => {
    for (const child of from.children) {
      if (child.isPoints || child.isSprite || child.isLight) continue;
      if (child.isMesh && child.material.isShaderMaterial) continue;
      let made = new THREE.Group();
      if (child.isMesh) {
        const { material } = child;
        if (!copies.has(material)) {
          let name = names.get(material);
          const skinned = material.map && child.renderOrder > 0 && child.renderOrder < 60;
          if (skinned) name = `${name ?? 'skin'}@${child.renderOrder}`;
          else if (material.isMeshPhysicalMaterial) name = material.side === THREE.DoubleSide ? 'shell' : 'panel';
          copies.set(material, plain(material, name ?? `part_${count++}`));
          if (name === 'shell') {
            const shader = { uniforms: {}, vertexShader: '', fragmentShader: '' };
            material.onBeforeCompile(shader);
            for (const [key, { value }] of Object.entries(shader.uniforms)) {
              if (value?.isTexture) windows[key] = value.image.toDataURL('image/png').split(',')[1];
              else windows[key] = value.toArray();
            }
          }
        }
        made = new THREE.Mesh(child.geometry, copies.get(material));
      }
      made.name = child.name;
      made.position.copy(child.position);
      made.quaternion.copy(child.quaternion);
      made.scale.copy(child.scale);
      to.add(made);
      convert(child, made);
    }
  };
  convert(police.object, root);
  // Name the parts that move: the body leans, and each hub steers while its tyre rolls.
  const [body, ...hubs] = root.children;
  body.name = 'Body';
  hubs.forEach((hub, i) => {
    hub.name = `Hub${i}`;
    hub.children[0].name = `Tyre${i}`;
  });
  files['police.glb'] = await glb(root);
  for (const key of ['side', 'top', 'rear']) files[`window_${key}.png`] = windows[`${key}Window`];
  return Object.fromEntries(['side', 'top', 'rear'].map((key) => [key, windows[`${key}Box`]]));
};

const since = performance.now();
const note = (what) => console.info(`${((performance.now() - since) / 1000).toFixed(1)} s: ${what}`);

window.run = async () => {
  const files = {};
  const raw = {};
  const surfaces = { asphalt: ASPHALT, paving: PAVING, setts: SETTS, grass: GRASS, gravel: GRAVEL, slate: SLATE };
  FACADES.forEach(({ upper, ground }, i) => Object.assign(surfaces, { [`facade_${i}_upper`]: upper, [`facade_${i}_ground`]: ground }));
  const sizes = {};
  for (const [name, surface] of Object.entries(surfaces)) {
    const baked = bakeSurface(renderer, surface);
    raw[`${name}_colour`] = readBack(baked.colour, true);
    raw[`${name}_detail`] = readBack(baked.detail, false);
    sizes[name] = surface.metres;
  }

  note('surfaces');
  const map = await loadMap('harbourside');
  for (const building of shipsIn(map)) building.ship = true;
  const chase = new Chase(map);
  const isClear = (x, z) => !chase.buildings.pushCircle(x, z, 0.3) && !chase.water.pushCircle(x, z, 0.3) && !chase.roads.contains(x, z, 0.4);
  const bays = carParkBays(map, isClear);

  let layer = 0;
  const layers = [];
  const ground = createGround(renderer, map, bays);
  const heights = new Map();
  const groundParts = gather(ground, (mesh) => {
    const y = mesh.position.y.toFixed(4);
    if (!heights.has(y)) {
      const key = mesh.material.isShaderMaterial ? 'contact' : mesh.material.customProgramCacheKey().replace(/[^a-z]/g, '') || 'paint';
      heights.set(y, `ground_${String(layer++).padStart(2, '0')}_${key}${key === 'paint' && mesh.material.customProgramCacheKey().includes('0.31') ? 'yellow' : ''}`);
      layers.push(heights.get(y));
    }
    return heights.get(y);
  }, 420);

  note('ground');
  // Which texture each wall uses is found by painting a building set and reading its order.
  const near_ = map.buildings.filter((b) => b.outer.some(([x, z]) => near(x, z, 330)));
  const facadeNames = [];
  // Far buildings are emptied, not left out, because a building's look depends on its place in the list.
  const kept = new Set(near_);
  const buildings = createBuildings(renderer, map.buildings.map((b) => (kept.has(b) ? b : { outer: [[0, 0]], holes: [], height: 5 })));
  const textures = new Map();
  const buildingParts = gather(buildings, (mesh) => {
    const key = mesh.material.customProgramCacheKey();
    if (!textures.has(mesh.material)) textures.set(mesh.material, key === 'facade-ground' ? `facade_${facadeNames.at(-1)}_ground` : key === 'roof' ? 'slate' : `facade_${key.split('-')[1]}_upper`);
    if (/^facade-\d/.test(key)) facadeNames.push(key.split('-')[1]);
    return textures.get(mesh.material);
  }, Infinity);

  note('buildings');
  const lampSet = createLamps(map, isClear);
  const lamps = lampSet.lamps.filter(({ x, z }) => near(x, z));
  const lampModel = new THREE.Group();
  lampSet.group.children.filter((m) => m.isInstancedMesh && !m.material.isShaderMaterial).forEach((m, i) => {
    const mesh = new THREE.Mesh(m.geometry, plain(m.material, ['lamp_post', 'lamp_head'][i]));
    mesh.name = ['lamp_post', 'lamp_head'][i];
    lampModel.add(mesh);
  });

  // Things standing about: record each set of copies.
  recorded.length = 0;
  createTrees(treePlaces(map, isClear));
  const treeCount = recorded.length;
  createProps(map, isClear);
  const landmarks = gather(createLandmarks(map).group, (mesh) => `landmark_${mesh.material.uuid.slice(0, 8)}`, REACH);
  const signs = gather(createSigns(renderer, map), () => 'signs');
  const models = new THREE.Group();
  const places = [];
  recorded.forEach(({ levels, places: all }, i) => {
    const mine = all.filter(({ x, z }) => near(x, z));
    // One steady green stands in for the changing traffic lights.
    const glow = levels[0].parts[0].material;
    if (levels[0].until === 420 && !(glow.color.g > glow.color.r)) return;
    if (!mine.length) return;
    levels.forEach(({ parts }, l) => {
      const holder = new THREE.Group();
      holder.name = `set${i}_${l}`;
      parts.forEach(({ geometry, material }, p) => {
        const name = i < treeCount ? (material.map ? 'leaves' : 'bark') : `prop_${i}_${p}`;
        const mesh = new THREE.Mesh(geometry, plain(material, name));
        mesh.name = `set${i}_${l}_${p}`;
        holder.add(mesh);
      });
      models.add(holder);
    });
    places.push({
      set: i, tree: i < treeCount, levels: levels.map((l) => l.until),
      at: mine.map(({ x, y = 0, z, turn = 0, size = 1, colour }) => ({ x, y, z, turn, size, colour })),
    });
  });

  note('models');
  const { grass, pathAreas, planting, paths } = map.detail;
  // Where grass blades grow: painted as a plan, white on black.
  const plan = document.createElement('canvas');
  plan.width = plan.height = LAWN.pixels;
  const ctx = plan.getContext('2d');
  ctx.fillRect(0, 0, LAWN.pixels, LAWN.pixels);
  ctx.scale(LAWN.pixels / LAWN.size, LAWN.pixels / LAWN.size);
  ctx.translate(-LAWN.x0, -LAWN.z0);
  const line = (points) => points.forEach(([x, z], i) => (i ? ctx.lineTo(x, z) : ctx.moveTo(x, z)));
  const fill = (shapes, colour) => {
    ctx.fillStyle = colour;
    for (const { outer, holes = [] } of shapes) {
      ctx.beginPath();
      for (const ring of [outer, ...holes]) {
        line(ring);
        ctx.closePath();
      }
      ctx.fill('evenodd');
    }
  };
  fill(grass, '#fff');
  fill([...pathAreas, ...planting, ...map.buildings], '#000');
  for (const { points, width } of [...paths, ...map.roads.map((r) => ({ ...r, width: r.width + 0.8 }))]) {
    ctx.beginPath();
    line(points);
    ctx.lineWidth = width;
    ctx.stroke();
  }
  const lawn = new Uint8Array(ctx.getImageData(0, 0, LAWN.pixels, LAWN.pixels).data.filter((_, i) => i % 4 === 0));

  note('lawn');
  files['ground.glb'] = await glb(groundParts);
  files['buildings.glb'] = await glb(buildingParts);
  files['landmarks.glb'] = await glb(landmarks);
  files['signs.glb'] = await glb(signs);
  files['lamp.glb'] = await glb(lampModel);
  files['models.glb'] = await glb(models);
  const windowBoxes = await exportCar(files);

  note('files');
  const close = ({ points }) => points.some(([x, z]) => near(x, z));
  const street = {
    attribution: map.attribution,
    centre: CENTRE,
    layers,
    sizes,
    lawn: LAWN,
    windowBoxes,
    lamps: lamps.map(({ x, z, armX, armZ }) => ({ x, z, armX, armZ })),
    places,
    roads: map.roads.filter(close).map(({ name, points, width, cars }) => ({ name, points, width, cars })),
    water: map.water.filter(({ outer }) => outer.some(([x, z]) => near(x, z, 500))),
    walls: near_.map(({ outer, holes }) => ({ outer, holes })),
    solids: [...map.detail.trees, ...map.detail.guessedTrees].filter(([x, z]) => near(x, z)).map(([x, z]) => [x, z, 0.35]).concat([[...CENTRE, 2]]),
  };
  return { files, raw, lawn: base64(lawn), street };
};
