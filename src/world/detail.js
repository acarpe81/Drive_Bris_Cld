/** Joins the file made by map/detail.mjs to its map, and uses its better building heights. */
export function addDetail(map, detail) {
  map.detail = detail;
  map.attribution = detail.attribution;
  for (const building of map.buildings) {
    const { height, ...better } = detail.buildings[building.osm] ?? {};
    Object.assign(building, better);
    if (height) Object.assign(building, { height, guessed: building.guessed.filter((g) => g !== 'height') });
  }
}
