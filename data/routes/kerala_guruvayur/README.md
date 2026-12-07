# Kerala Guruvayur branch scenery database (Punkunnam–Guruvayur)

Map data **© OpenStreetMap contributors**, available under the
[Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
`tiles/*.json` holds OSM-derived land classes, building footprints, roads, railways and water
for the corridor (1.8 km) of the Guruvayur branch, from the Geofabrik Southern Zone extract of
1 October 2026 (`southern-zone-261001.osm.pbf`). The railway itself is in
`../kerala_coast/lines/guruvayur.json`, under the same licence.

`elevation/*.bin` holds resampled NASA/USGS **SRTM GL1** elevations (public domain), only for
4096 m keys no earlier root has.

Coordinates and grids are the coast's (UTM 43N, origin E 642000, N 1102000; 512 m scenery
tiles, 4096 m elevation tiles). Near Punkunnam a tile here **replaces the `kerala_north` tile
of the same key** and also holds the main line's corridor features; those keys are listed in
`index.json` under `replaces_north_tiles`.

Reproduce with `tools/maps/guruvayur_line.py` (`plan`, `terrain`, `features`, `tiles`); see
`docs/guruvayur-line.md`. Redistributors must keep attribution and ODbL share-alike terms.
