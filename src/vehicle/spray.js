import * as THREE from 'three';

const COUNT = 140;
const LIFE = 0.85; // seconds

/** Water thrown up behind the wheels on a wet road. Add `object` to the scene, not to the car. */
export function createSpray({ track, axle }) {
  const drops = Array.from({ length: COUNT }, () => ({ age: LIFE, x: 0, y: -5, z: 0, vx: 0, vy: 0, vz: 0, strength: 0 }));
  const place = new THREE.BufferAttribute(new Float32Array(COUNT * 3), 3);
  const look = new THREE.BufferAttribute(new Float32Array(COUNT * 2), 2); // age 0 to 1, strength
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', place);
  geometry.setAttribute('look', look);
  const object = new THREE.Points(
    geometry,
    new THREE.ShaderMaterial({
      uniforms: { height: { value: 720 } },
      vertexShader: `attribute vec2 look; uniform float height; varying vec2 vLook;
        void main() { vLook = look; vec4 eye = modelViewMatrix * vec4(position, 1.0); gl_Position = projectionMatrix * eye;
          gl_PointSize = min(260.0, height * (0.35 + 1.5 * look.x) / max(1.0, -eye.z)); }`,
      fragmentShader: `varying vec2 vLook;
        void main() { float d = length(gl_PointCoord - 0.5) * 2.0; float soft = max(0.0, 1.0 - d); 
          gl_FragColor = vec4(vec3(0.23, 0.25, 0.28), soft * soft * vLook.y * (1.0 - vLook.x) * min(1.0, vLook.x * 8.0) * 0.3); }`,
      transparent: true,
      depthWrite: false,
    }),
  );
  object.frustumCulled = false;
  object.renderOrder = 70;
  object.onBeforeRender = (renderer) => {
    object.material.uniforms.height.value = renderer.getRenderTarget()?.height ?? renderer.domElement.height;
  };

  let next = 0;
  let owed = 0;
  return {
    object,
    update(car, speed, dt) {
      const strength = Math.min(1, Math.max(0, (Math.abs(speed) - 6) / 18));
      const [sin, cos] = [Math.sin(car.heading), Math.cos(car.heading)];
      owed = strength ? Math.min(owed + (COUNT / LIFE) * 0.95 * dt, 40) : 0;
      while (owed >= 1) {
        owed -= 1;
        const drop = drops[next];
        next = (next + 1) % COUNT;
        const side = next % 2 ? 1 : -1;
        const back = next % 3 ? axle + 0.3 : -axle + 0.35; // mostly the rear wheels
        const across = side * (track + (Math.random() - 0.5) * 0.25);
        Object.assign(drop, {
          age: Math.random() * dt,
          strength,
          x: car.x + cos * across + sin * back,
          y: 0.12 + Math.random() * 0.15,
          z: car.z - sin * across + cos * back,
          // Carried along behind the car, slower than it.
          vx: car.vx * 0.45 + (Math.random() - 0.5) * 1.6 + cos * side * 0.6,
          vy: 0.8 + Math.random() * 1.5,
          vz: car.vz * 0.45 + (Math.random() - 0.5) * 1.6 - sin * side * 0.6,
        });
      }
      drops.forEach((drop, i) => {
        drop.age += dt;
        const alive = drop.age < LIFE;
        if (alive) {
          const slow = Math.exp(-2.2 * dt);
          drop.vx *= slow;
          drop.vz *= slow;
          drop.vy -= 2.4 * dt;
          drop.x += drop.vx * dt;
          drop.y = Math.max(0.06, drop.y + drop.vy * dt);
          drop.z += drop.vz * dt;
        }
        place.setXYZ(i, drop.x, alive ? drop.y : -5, drop.z);
        look.setXY(i, Math.min(1, drop.age / LIFE), alive ? drop.strength : 0);
      });
      place.needsUpdate = true;
      look.needsUpdate = true;
    },
  };
}
