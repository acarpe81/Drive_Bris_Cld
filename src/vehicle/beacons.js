/**
 * Brightness (0 to 1) of the left and right blue lights at a time in seconds.
 * Each side gives a double flash in turn. `glow` is the steadier light thrown on the road.
 */
export function beaconPattern(time) {
  const cycle = 0.8;
  const phase = (((time % cycle) + cycle) % cycle) / cycle;
  const leftTurn = phase < 0.5;
  const p = (phase * 2) % 1;
  const lamp = p < 0.3 || (p > 0.45 && p < 0.75) ? 1 : 0;
  const glow = Math.sin(Math.PI * p);
  return {
    left: leftTurn ? lamp : 0,
    right: leftTurn ? 0 : lamp,
    leftGlow: leftTurn ? glow : 0,
    rightGlow: leftTurn ? 0 : glow,
  };
}
