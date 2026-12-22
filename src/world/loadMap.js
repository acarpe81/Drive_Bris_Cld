// Loads a map made by map/convert.mjs. The format is described in map/README.md.
const files = import.meta.glob('../../map/data/*.json', { query: '?url', import: 'default' });

/** @param {string} id 'harbourside', or 'sample' for the made-up test town */
export async function loadMap(id) {
  const findUrl = files[`../../map/data/${id}.json`];
  if (!findUrl) throw new Error(`There is no map called "${id}"`);
  const response = await fetch(await findUrl());
  if (!response.ok) throw new Error(`Map "${id}" did not load (${response.status})`);
  const map = await response.json();
  if (map.format !== 'drive-bristol-map' || map.version !== 1) {
    throw new Error(`Map "${id}" is not in a format this game can read`);
  }
  const detailUrl = files[`../../map/data/${id}-detail.json`];
  if (detailUrl) {
    const extra = await fetch(await detailUrl());
    if (extra.ok) addDetail(map, await extra.json());
  }
  return map;
}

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

export const hasMap = (id) => `../../map/data/${id}.json` in files;
