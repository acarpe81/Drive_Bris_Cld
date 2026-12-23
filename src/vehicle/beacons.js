/**
 * Brightness (0 to 1) of the left and right blue lights at a time in seconds.
 * Each side gives a double flash in turn. `glow` is the steadier light thrown on the road.
 * `strobes` are the two groups of smaller lamps round the body, which give quicker triple flashes.
 * `heads` are the two headlamps, which flash slowly in turn.
 */
export function beaconPattern(time) {
  const cycle = 0.8;
  const phase = (((time % cycle) + cycle) % cycle) / cycle;
  const leftTurn = phase < 0.5;
  const p = (phase * 2) % 1;
  const lamp = p < 0.3 || (p > 0.45 && p < 0.75) ? 1 : 0;
  const glow = Math.sin(Math.PI * p);
  const beat = (((time % 0.56) + 0.56) % 0.56) / 0.56;
  const t = (beat * 2) % 1;
  const strobe = t < 0.18 || (t > 0.28 && t < 0.46) || (t > 0.56 && t < 0.74) ? 1 : 0;
  return {
    strobes: beat < 0.5 ? [strobe, 0] : [0, strobe],
    heads: leftTurn ? [1, 0] : [0, 1],
    left: leftTurn ? lamp : 0,
    right: leftTurn ? 0 : lamp,
    leftGlow: leftTurn ? glow : 0,
    rightGlow: leftTurn ? 0 : glow,
  };
}
