# Map data

Turns [OpenStreetMap](https://www.openstreetmap.org) data into map files the game loads.

| Path | Holds |
| --- | --- |
| `area.json` | The box of Bristol to use |
| `extract.mjs` | Cuts that box out of an OpenStreetMap download |
| `convert.mjs` | Turns the box into a game map |
| `build.mjs` | Runs both and writes the file in `data/` |
| `detail.mjs` | Adds what stands between the buildings |
| `bristol.mjs`, `areas/bristol.json` | Builds the larger map with hills: Harbourside, Clifton, the Suspension Bridge and Redland |
| `overture.mjs`, `heights.mjs` | Its streets and buildings from Overture Maps, and its ground heights |
| `data/bristol.json`, `bristol-ground.bin`, `bristol-detail.json` | The larger map, which the Godot game uses |
| `data/harbourside.json` | Bristol Harbourside, made by `npm run map` |
| `data/harbourside-detail.json` | Its trees, grass and street furniture, made by `npm run map:detail` |
| `data/sample.json` | A small **made-up** town for tests. It is not Bristol |
| `sample/` | The script and input that make the sample |
| `view.html` | A plain view of a map, for checking it by eye |

To rebuild Harbourside, download `bristol-latest.osm.pbf` (about 13 MB) from
[Geofabrik](https://download.geofabrik.de/europe/united-kingdom/england/bristol.html), then:

```sh
npm run map -- path/to/bristol-latest.osm.pbf
npm run map:sample  # rebuilds the made-up sample
npm run dev         # then open /map/view.html or /map/view.html?map=sample
```

The detail comes from [Overture Maps](https://overturemaps.org), which republishes OpenStreetMap and
adds building heights from other sources. To rebuild it, install its
[download tool](https://docs.overturemaps.org/getting-data/overturemaps-py/) and run:

```sh
mkdir -p overture
for type in land land_use infrastructure segment building building_part; do
  overturemaps download --bbox=-2.614,51.445,-2.588,51.456 -f geojson --type=$type -o overture/$type.geojson
done
npm run map:detail -- overture
```

The file in the repository uses release 2026-12-16.0.

## The larger map

The Godot game uses `data/bristol.json`. It needs the Overture downloads above for
`--bbox=-2.65,51.44,-2.57,51.506`, with `water` as an extra type, and ground heights: the zoom 15 PNGs of the
[Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) in the "terrarium" form, from
`https://s3.amazonaws.com/elevation-tiles-prod/terrarium/15/{x}/{y}.png`, saved as `{x}_{y}.png`
for x 16142 to 16150 and y 10896 to 10906. In Bristol these hold the Environment Agency's laser survey.

```sh
npm run map:bristol -- overture heights
npm run map:detail -- overture areas/bristol.json
```

`outline` in `areas/bristol.json` keeps the map to the city centre, Clifton and Redland, and a strip north along
Gloucester Road to Southmead Hospital.

`heights.mjs` levels the ground across each street, keeps the slope along it even, fills the docks up to
their quays and works out the height of every bridge.

In the browser game, use `loadMap('harbourside')` from `src/world/loadMap.js`.

## Format

Distances are metres from the centre of the area. `x` grows east and `z` grows south, matching
the game's axes. Every point is `[x, z]`. Harbourside is flat. The larger map has a height for the ground every 5 m.

| Field | Meaning |
| --- | --- |
| `format`, `version` | `drive-bristol-map`, `1` |
| `madeUp` | `true` when the data is not a real place |
| `attribution` | `text`, `url` and `licence`. **Show the text on screen wherever the map is used** |
| `dataTimestamp` | How recent the OpenStreetMap data is |
| `origin` | Latitude and longitude of `[0, 0]` |
| `bounds` | `minX`, `minZ`, `maxX`, `maxZ`. Everything is cut to fit |
| `outline` | Larger map only: the edge of the map, as a ring of points |
| `nodes` | Where road pieces meet or end: `x`, `z`, and `edge`, true where the area cuts a road |
| `roads` | Road pieces, see below |
| `water`, `buildings` | Shapes: an `outer` ring and `holes`. The last point is not a repeat of the first |
| `ground` | Larger map only: `file` holds a grid of 16-bit heights, `across` × `down`, `step` metres apart, row by row from the north-west. Multiply by `metres` |

Roads are split at junctions, so `roads` and `nodes` form a graph for route finding:

| Road field | Meaning |
| --- | --- |
| `from`, `to` | Positions in `nodes` |
| `points` | The centre line, from `from` to `to` |
| `width`, `lanes`, `speedMph` | `lanes` is `null` when unknown |
| `oneway` | `true` when traffic runs only from `from` to `to` |
| `cars` | `open`, `restricted` (private or buses only) or `none` (pedestrian street) |
| `bridge`, `tunnel`, `layer` | Bridges cross water, so check roads before stopping a car at a water edge |
| `heights` | Larger map only: the height of each point of a road on a bridge |
| `name`, `ref`, `class`, `osm` | From OpenStreetMap |

Footpaths, cycle paths and steps are left out.

Some roads pass through building outlines, where the real road uses an archway or a covered yard.
A few small lanes and about 40 service roads do this in Harbourside. Buildings are drawn from the
ground up, so a car would hit them there. No street on the Queen Square loop is affected.

## Detail

`map.detail` holds these, in the same metres. Shapes have `outer` and `holes`, as above.

| Field | Meaning |
| --- | --- |
| `grass`, `planting`, `pathAreas`, `carParks`, `piers` | Shapes on the ground |
| `paths`, `footbridges`, `walls`, `fences` | Lines |
| `trees`, `lamps`, `benches`, `bins`, `bollards`, `postBoxes`, `busStops`, `signals`, `bikeStands` | Places |
| `guessedTrees` | Trees made up by `detail.mjs` to finish the rows in Queen Square, where the map has gaps |
| `buildings` | Better `height`, `kind`, `roof`, `material` and `parts` for a building, by its `osm` id |

## Guesses

`guessed` on each road and building lists the values that OpenStreetMap did not give:

- `width`: lanes × 3.2 m, or else a typical width for the class of road.
- `speedMph`: 20 mph.
- `height`: storeys × 3 m + 1 m, or else 9 m.

## Licence

`data/harbourside.json` and `data/harbourside-detail.json` are made from OpenStreetMap data, © OpenStreetMap contributors, and are
available under the [Open Database Licence](https://opendatacommons.org/licenses/odbl/1-0/). The detail file also uses data from the Overture
Maps Foundation. See
<https://www.openstreetmap.org/copyright>. The game must show “© OpenStreetMap contributors” with
that link. The larger map's files come from the same sources, and its ground heights contain Environment Agency information © Environment
Agency and database right, under the [Open Government Licence](https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/). The made-up sample contains no OpenStreetMap data.
