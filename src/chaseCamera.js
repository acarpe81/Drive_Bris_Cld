import * as THREE from 'three';

/**
 * Follows behind a car, swinging round gently and pulling back as it speeds up.
 * `blocked(ax, az, bx, bz)` says whether a wall stands between two points; the camera then moves
 * in closer instead of looking at the inside of a building.
 */
export function createChaseCamera(camera, { blocked = () => false } = {}) {
  const target = new THREE.Vector3();
  let yaw = 0;
  let pull = 0; // 0 when still, 1 at motorway speed

  function place(car) {
    let distance = 6.7 + 2.6 * pull;
    // Test a little beyond the camera, so it does not touch the wall either.
    const behind = (d) => [car.x + Math.sin(yaw) * (d + 0.5), car.z + Math.cos(yaw) * (d + 0.5)];
    while (distance > 1.5 && blocked(car.x, car.z, ...behind(distance))) distance -= 0.3;
    const height = 2.75 + 0.5 * pull;
    camera.position.set(car.x + Math.sin(yaw) * distance, height, car.z + Math.cos(yaw) * distance);
    target.set(car.x - Math.sin(yaw) * 3, 1.25, car.z - Math.cos(yaw) * 3);
    camera.lookAt(target);
    camera.fov = 58 + 14 * pull;
    camera.updateProjectionMatrix();
  }

  return {
    /** Jumps straight behind the car, for the start and after a reset. */
    snap(car) {
      yaw = car.heading;
      pull = 0;
      place(car);
    },
    update(car, speed, dt) {
      const turn = car.heading - yaw;
      const shortest = Math.atan2(Math.sin(turn), Math.cos(turn));
      yaw += shortest * (1 - Math.exp(-4.5 * dt));
      const wanted = Math.min(Math.max(speed, 0) / 32, 1);
      pull += (wanted - pull) * (1 - Math.exp(-2 * dt));
      place(car);
    },
  };
}
