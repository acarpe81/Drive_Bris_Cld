// Cuts one area out of an OpenStreetMap download (.osm.pbf), in the same shape
// as an Overpass API "out body geom" response, which is what convert.mjs reads.
import { createOSMStream } from 'osm-pbf-parser-node';

const wanted = ({ highway, building, natural, waterway }) =>
  highway || building || natural === 'water' || waterway === 'dock' || waterway === 'riverbank';

export async function extract(file, area) {
  let timestamp = null;
  const position = new Map();
  const ways = new Map();
  const relations = [];
  for await (const item of createOSMStream(file)) {
    if (item.type === 'node') position.set(item.id, { lat: +item.lat.toFixed(7), lon: +item.lon.toFixed(7) });
    else if (item.type === 'way') ways.set(item.id, item);
    else if (item.type === 'relation') {
      if (item.tags?.type === 'multipolygon' && wanted(item.tags)) relations.push(item);
    } else if (item.osmosis_replication_timestamp) {
      timestamp = new Date(item.osmosis_replication_timestamp * 1000).toISOString();
    }
  }

  // The download is itself cut from a bigger map, so a way at its edge can
  // refer to nodes that are not in the file.
  const geometry = (way) => {
    const points = way?.refs.map((ref) => position.get(ref));
    return points?.every(Boolean) ? points : null;
  };
  const touchesArea = (points) => {
    const lats = points.map((p) => p.lat);
    const lons = points.map((p) => p.lon);
    return Math.max(...lats) >= area.south && Math.min(...lats) <= area.north &&
      Math.max(...lons) >= area.west && Math.min(...lons) <= area.east;
  };

  const elements = [];
  for (const way of ways.values()) {
    if (!way.tags || !wanted(way.tags)) continue;
    const points = geometry(way);
    if (points && touchesArea(points)) {
      elements.push({ type: 'way', id: way.id, nodes: way.refs, geometry: points, tags: way.tags });
    }
  }
  for (const { id, tags, members } of relations) {
    const drawn = members
      .filter((m) => m.type === 'way')
      .map((m) => ({ ...m, geometry: geometry(ways.get(m.ref)) }));
    const points = drawn.flatMap((m) => m.geometry ?? []);
    if (points.length && touchesArea(points)) elements.push({ type: 'relation', id, tags, members: drawn });
  }
  return { osm3s: { timestamp_osm_base: timestamp }, elements };
}
