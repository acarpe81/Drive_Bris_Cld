import { createScene } from './scene.js';
import { createChaseCamera } from './chaseCamera.js';
import { createControls } from './controls.js';
import { Chase } from './chase/chase.js';
import { createChaseView } from './chase/view.js';
import { hasMap, loadMap } from './world/loadMap.js';
import { createMapView, showAttribution } from './world/mapView.js';
import { solidPlaces } from './world/solids.js';
import { createTestTown } from './world/testTown.js';
import { createVehicle, forwardSpeed, stepVehicle } from './vehicle/physics.js';
import { createPoliceCar } from './vehicle/model.js';
import { beaconPattern } from './vehicle/beacons.js';
import { createSiren } from './vehicle/siren.js';

const PRINCE_STREET = [310, 0]; // on the Queen Square loop, in metres from the middle of the map
const METRES_PER_SECOND_TO_MPH = 2.23694;

const view = createScene(document.getElementById('game'));
const { renderer, scene, camera } = view;

// A made-up town stands in if the real map file has not been built.
const real = hasMap('harbourside');
const map = real ? await loadMap('harbourside') : createTestTown();
map.solids = solidPlaces(map);
const chase = new Chase(map);
const street = createMapView(
  renderer,
  map,
  (x, z) => !chase.buildings.pushCircle(x, z, 0.3) && !chase.water.pushCircle(x, z, 0.3) && !chase.roads.contains(x, z, 0.4),
);
scene.add(street.group);
view.hide.push(...street.flat);
showAttribution(map);
const chaseView = createChaseView({ chase, scene });
// #at=x,z,degrees goes somewhere else, for looking at one part of the map.
function askedPlace() {
  const [x, z, degrees = 0] = window.location.hash.replace('#at=', '').split(',').map(Number);
  return Number.isFinite(x + z + degrees) && window.location.hash ? { x, z, heading: (degrees * Math.PI) / 180 } : null;
}
const start = askedPlace() ??
  chase.roads.startNear(...(real ? PRINCE_STREET : [0, 0]));

const police = createPoliceCar();
scene.add(police.object, police.spray);
view.hide.push(...police.mist, ...chaseView.mist); // too faint to matter in a puddle

const chaseCamera = createChaseCamera(camera, {
  blocked: (...line) => chase.buildings.blocksLine(...line),
});
const siren = createSiren();
const speedText = document.getElementById('speed');
const lightsButton = document.getElementById('lights');
const sirenButton = document.getElementById('siren');

let car;
let lightsOn = false;
let sirenOn = false;

function reset() {
  car = createVehicle(start);
  chaseCamera.snap(car);
  if (chase.phase !== 'waiting') chase.start(car);
}

function setLights(on) {
  lightsOn = on;
  lightsButton.setAttribute('aria-pressed', on);
}

function setSiren(on) {
  sirenOn = on;
  siren.set(on);
  sirenButton.setAttribute('aria-pressed', on);
}

const frameRate = document.getElementById('frame-rate');
let framesDrawn = 0;
let countedFrom = 0;
function toggleFrameRate() {
  frameRate.hidden = !frameRate.hidden;
}
function countFrame(now) {
  framesDrawn += 1;
  if (now - countedFrom < 1000) return;
  frameRate.textContent = `${Math.round((framesDrawn * 1000) / (now - countedFrom))} frames a second, detail level ${4 - view.quality} of 4`;
  framesDrawn = 0;
  countedFrom = now;
}

const toggleLights = () => setLights(!lightsOn);
const toggleSiren = () => setSiren(!sirenOn);
const controls = createControls({ KeyE: toggleLights, KeyQ: toggleSiren, KeyR: reset, KeyN: () => chase.start(car), KeyF: toggleFrameRate });
lightsButton.addEventListener('click', toggleLights);
sirenButton.addEventListener('click', toggleSiren);

window.addEventListener('hashchange', () => {
  Object.assign(start, askedPlace());
  reset();
});

reset();

let last = performance.now();
renderer.setAnimationLoop((now) => {
  // After a stall, slow down briefly instead of jumping ahead.
  view.watchSpeed((now - last) / 1000);
  const dt = Math.min(Math.max(now - last, 0) / 1000, 0.1);
  last = now;

  const input = controls.read();
  // Short steps, so that a fast car cannot jump through a wall on a slow computer.
  const steps = Math.ceil(dt * 60);
  for (let i = 0; i < steps; i++) {
    stepVehicle(car, input, dt / steps);
    chase.update(dt / steps, car);
  }
  const speed = forwardSpeed(car);

  police.update(car, speed, lightsOn ? beaconPattern(now / 1000) : null, dt);
  chaseView.update(car, dt);
  chaseCamera.update(car, speed, dt);
  street.update(camera, car.x, car.z);
  speedText.textContent = Math.round(Math.abs(speed) * METRES_PER_SECOND_TO_MPH);

  view.render({ time: now / 1000, x: car.x, z: car.z, own: [police.object, chaseView.object, ...police.mist, ...chaseView.mist] });
  countFrame(now);
  document.getElementById('loading')?.remove();
});
