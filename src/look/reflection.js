// The world mirrored in the wet ground. The map is flat, so one mirrored view serves every
// puddle, road and the harbour.
import * as THREE from 'three';
import { wetUniforms } from './worldMaterial.js';

export function createReflection({ renderer, scene, camera, hide }) {
  const target = new THREE.WebGLRenderTarget(64, 64, { type: THREE.HalfFloatType });
  wetUniforms.reflectionMap.value = target.texture;
  const mirrored = new THREE.PerspectiveCamera();
  const plane = new THREE.Plane();
  const clip = new THREE.Vector4();
  const q = new THREE.Vector4();
  const eye = new THREE.Vector3();
  const look = new THREE.Vector3();
  const up = new THREE.Vector3();
  const forward = new THREE.Vector3();

  return {
    resize(width, height, scale) {
      target.setSize(Math.max(1, Math.round(width * scale)), Math.max(1, Math.round(height * scale)));
    },
    set enabled(on) {
      wetUniforms.reflectionOn.value = on ? 1 : 0;
    },
    render() {
      if (!wetUniforms.reflectionOn.value) return;
      camera.updateMatrixWorld();
      eye.setFromMatrixPosition(camera.matrixWorld);
      camera.getWorldDirection(forward);
      look.copy(eye).add(forward);
      up.set(0, 1, 0).applyQuaternion(camera.quaternion);
      mirrored.position.set(eye.x, -eye.y, eye.z);
      mirrored.up.set(up.x, -up.y, up.z);
      mirrored.lookAt(look.x, -look.y, look.z);
      mirrored.updateMatrixWorld();
      mirrored.projectionMatrix.copy(camera.projectionMatrix);

      wetUniforms.reflectionMatrix.value
        .set(0.5, 0, 0, 0.5, 0, 0.5, 0, 0.5, 0, 0, 0.5, 0.5, 0, 0, 0, 1)
        .multiply(mirrored.projectionMatrix)
        .multiply(mirrored.matrixWorldInverse);

      // Tilt the near plane onto the ground, so that nothing below it is drawn.
      plane.set(new THREE.Vector3(0, 1, 0), 0).applyMatrix4(mirrored.matrixWorldInverse);
      clip.set(plane.normal.x, plane.normal.y, plane.normal.z, plane.constant);
      const p = mirrored.projectionMatrix.elements;
      q.set((Math.sign(clip.x) + p[8]) / p[0], (Math.sign(clip.y) + p[9]) / p[5], -1, (1 + p[10]) / p[14]);
      clip.multiplyScalar(2 / clip.dot(q));
      p[2] = clip.x;
      p[6] = clip.y;
      p[10] = clip.z + 1;
      p[14] = clip.w;

      const shown = hide.filter((object) => object.visible);
      for (const object of shown) object.visible = false;
      const shadows = renderer.shadowMap.autoUpdate;
      renderer.shadowMap.autoUpdate = false;
      renderer.setRenderTarget(target);
      renderer.clear();
      renderer.render(scene, mirrored);
      renderer.setRenderTarget(null);
      renderer.shadowMap.autoUpdate = shadows;
      for (const object of shown) object.visible = true;
    },
  };
}
