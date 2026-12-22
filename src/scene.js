import * as THREE from 'three';
import { createCamera } from './look/post.js';
import { createReflection } from './look/reflection.js';
import { createSky, HAZE } from './look/sky.js';
import { wetUniforms } from './look/worldMaterial.js';

// From best looking to fastest. The game steps down by itself on a slow computer.
const QUALITY = [
  { ratio: 1.5, mirror: 0.6, corners: true, bloom: true, shadow: 2048 },
  { ratio: 1, mirror: 0.5, corners: true, bloom: true, shadow: 2048 },
  { ratio: 0.8, mirror: 0.35, bloom: true, shadow: 1024 },
  { ratio: 0.65, mirror: 0, bloom: false, shadow: 1024 },
];
const TOO_SLOW = 1 / 40; // seconds for one frame

/** Renderer, camera, sky, evening light and the finished picture. */
export function createScene(canvas) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: false, powerPreference: 'high-performance' });
  renderer.shadowMap.enabled = true;

  const scene = new THREE.Scene();
  scene.fog = new THREE.FogExp2(HAZE, 0.0042);
  scene.environmentIntensity = 1.35;
  const sky = createSky();
  scene.add(sky);

  const camera = new THREE.PerspectiveCamera(60, 1, 0.3, 1400);
  camera.position.set(0, 4, 10);

  const sun = new THREE.DirectionalLight(0xffc79a, 0.75);
  sun.castShadow = true;
  Object.assign(sun.shadow.camera, { left: -45, right: 45, top: 45, bottom: -45, near: 1, far: 200 });
  sun.shadow.normalBias = 0.05;
  sun.shadow.radius = 5;
  scene.add(sun, sun.target);

  const picture = createCamera({ renderer, scene, camera });
  const hide = [];
  const reflection = createReflection({ renderer, scene, camera, hide });

  // What shiny things show: the street around the player, looked at again after each move.
  const around = new THREE.WebGLCubeRenderTarget(128, { type: THREE.HalfFloatType, generateMipmaps: true, minFilter: THREE.LinearMipmapLinearFilter });
  const lookAround = new THREE.CubeCamera(0.5, 900, around);
  const blur = new THREE.PMREMGenerator(renderer);
  let surroundings = null;
  const seenFrom = new THREE.Vector2(Infinity, Infinity);

  function refreshSurroundings(x, z, hidden) {
    if (Math.hypot(x - seenFrom.x, z - seenFrom.y) < 14) return;
    seenFrom.set(x, z);
    const shown = hidden.filter((object) => object.visible);
    for (const object of shown) object.visible = false;
    const mirrorWas = wetUniforms.reflectionOn.value;
    wetUniforms.reflectionOn.value = 0;
    sky.position.set(x, 0, z);
    lookAround.position.set(x, 1.6, z);
    lookAround.update(renderer, scene);
    wetUniforms.reflectionOn.value = mirrorWas;
    for (const object of shown) object.visible = true;
    const next = blur.fromCubemap(around.texture);
    surroundings?.dispose();
    surroundings = next;
    scene.environment = next.texture;
  }

  let quality = 1;
  function applyQuality() {
    const { ratio, mirror, corners = false, bloom, shadow } = QUALITY[quality];
    const pixels = Math.min(window.devicePixelRatio * Math.min(ratio, 1), ratio);
    const { innerWidth: w, innerHeight: h } = window;
    renderer.setPixelRatio(pixels);
    renderer.setSize(w, h, false);
    picture.resize(w, h, pixels);
    picture.bloom = bloom;
    picture.corners = corners;
    reflection.enabled = mirror > 0;
    if (mirror) reflection.resize(w * pixels, h * pixels, mirror);
    if (sun.shadow.mapSize.x !== shadow) {
      sun.shadow.mapSize.set(shadow, shadow);
      sun.shadow.map?.dispose();
      sun.shadow.map = null;
    }
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
  }
  window.addEventListener('resize', applyQuality);

  const asked = Number(new URLSearchParams(window.location.search).get('quality') ?? NaN);
  const fixed = Number.isInteger(asked) && asked >= 0 && asked < QUALITY.length;
  if (fixed) quality = asked;
  applyQuality();

  // Watches the frame rate over a couple of seconds at a time, ignoring stalls such as loading.
  let frames = 0;
  let spent = 0;
  let settling = 2;
  function watchSpeed(dt) {
    if (fixed || quality === QUALITY.length - 1 || dt > 0.25) return;
    if (settling > 0) {
      settling -= dt;
      return;
    }
    frames += 1;
    spent += dt;
    if (spent < 2) return;
    if (spent / frames > TOO_SLOW) {
      quality += 1;
      applyQuality();
      settling = 1;
    }
    frames = 0;
    spent = 0;
  }

  return {
    renderer,
    scene,
    /** Things to leave out of the mirror image, such as the ground itself. */
    hide,
    camera,
    get quality() {
      return quality;
    },
    watchSpeed,
    /** Draws one frame. `own` is left out of its own reflections. */
    render({ time, x, z, own }) {
      wetUniforms.time.value = time;
      sun.position.set(x - 60, 42, z + 22);
      sun.target.position.set(x, 0, z);
      refreshSurroundings(x, z, own);
      sky.position.copy(camera.position);
      reflection.render();
      picture.render(time);
    },
  };
}
