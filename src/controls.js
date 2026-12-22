const KEYS = {
  throttle: ['KeyW', 'ArrowUp'],
  brake: ['KeyS', 'ArrowDown'],
  left: ['KeyA', 'ArrowLeft'],
  right: ['KeyD', 'ArrowRight'],
  handbrake: ['Space'],
};
// Button numbers of the browser's "standard" gamepad layout, given here by their Xbox names.
const PAD = { handbrake: 0 /* A */, brake: 6 /* left trigger */, throttle: 7 /* right trigger */ };
const PAD_ACTIONS = { 1: 'KeyN' /* B */, 2: 'KeyQ' /* X */, 3: 'KeyE' /* Y */, 9: 'KeyR' /* menu */ };
const STICK_DEAD_ZONE = 0.12;
const DRIVING = new Set(Object.values(KEYS).flat());

/** Keyboard and gamepad input. `actions` maps a key code to a function to run once per press. */
export function createControls(actions) {
  const held = new Set();
  const pressed = (name) => KEYS[name].some((code) => held.has(code));

  window.addEventListener('keydown', (event) => {
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    if (DRIVING.has(event.code)) {
      held.add(event.code);
      event.preventDefault(); // no page scrolling, and Space must not press a focused button
    } else if (actions[event.code] && !event.repeat) {
      actions[event.code]();
    }
  });
  window.addEventListener('keyup', (event) => {
    held.delete(event.code);
    if (DRIVING.has(event.code)) event.preventDefault();
  });
  // Otherwise a key released in another window would stay stuck down.
  window.addEventListener('blur', () => held.clear());

  let padHeld = new Set();

  function readPad() {
    const pad = navigator.getGamepads().find((p) => p?.connected && p.mapping === 'standard');
    if (!pad) return { throttle: 0, brake: 0, steer: 0, handbrake: false };

    const nowHeld = new Set(Object.keys(PAD_ACTIONS).filter((button) => pad.buttons[button].pressed));
    for (const button of nowHeld) {
      if (!padHeld.has(button)) actions[PAD_ACTIONS[button]]?.();
    }
    padHeld = nowHeld;

    const stick = pad.axes[0];
    return {
      throttle: pad.buttons[PAD.throttle].value,
      brake: pad.buttons[PAD.brake].value,
      steer: Math.abs(stick) > STICK_DEAD_ZONE ? -stick : 0,
      handbrake: pad.buttons[PAD.handbrake].pressed,
    };
  }

  return {
    /** Call once per frame. Returns the input that stepVehicle expects. */
    read() {
      const pad = readPad();
      const keySteer = (pressed('left') ? 1 : 0) - (pressed('right') ? 1 : 0);
      return {
        throttle: pressed('throttle') ? 1 : pad.throttle,
        brake: pressed('brake') ? 1 : pad.brake,
        steer: keySteer || pad.steer,
        handbrake: pressed('handbrake') || pad.handbrake,
      };
    },
  };
}
