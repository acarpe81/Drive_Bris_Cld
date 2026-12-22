// Things in the street that stop a car, apart from buildings and water.

/** [{ x, z, radius }] for every tree trunk and monument. */
export function solidPlaces({ detail }) {
  if (!detail) return [];
  return [...detail.trees, ...detail.guessedTrees].map(([x, z]) => ({ x, z, radius: 0.35 })).concat(MONUMENTS);
}

/** The statue of William III in the middle of Queen Square. */
export const KING_WILLIAM = [438.9, -2.1];
const MONUMENTS = [{ x: KING_WILLIAM[0], z: KING_WILLIAM[1], radius: 2 }];
