/** A two-tone "wail" made with Web Audio, so there is no recording to license. */
export function createSiren() {
  let context;
  let volume;

  function build() {
    context = new AudioContext();
    const tone = new OscillatorNode(context, { type: 'sawtooth', frequency: 950 });
    const sweep = new OscillatorNode(context, { type: 'triangle', frequency: 0.28 });
    const sweepRange = new GainNode(context, { gain: 380 });
    const horn = new BiquadFilterNode(context, { type: 'bandpass', frequency: 1200, Q: 0.8 });
    volume = new GainNode(context, { gain: 0 });
    sweep.connect(sweepRange).connect(tone.frequency);
    tone.connect(horn).connect(volume).connect(context.destination);
    tone.start();
    sweep.start();
    document.addEventListener('visibilitychange', () => {
      if (document.hidden) context.suspend();
      else context.resume();
    });
  }

  return {
    /** Browsers only allow sound after a key press or click, so call this from one. */
    set(on) {
      if (!context) {
        if (!on) return;
        build();
      }
      if (on) context.resume();
      volume.gain.setTargetAtTime(on ? 0.12 : 0, context.currentTime, 0.04);
    },
  };
}
