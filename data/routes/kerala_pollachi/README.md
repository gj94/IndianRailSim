# Kerala Pollachi scenery database (line B: Palakkad Jn – Pollachi – Palani – Dindigul, with the Pollachi – Podanur line)

Map data **© OpenStreetMap contributors**, available under the
[Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
See [OpenStreetMap copyright and attribution](https://www.openstreetmap.org/copyright).

`tiles/*.json` holds OSM-derived land classes, building footprints, roads, railways and water
for the corridor of line B and the Pollachi - Podanur line (1.8 km either side), from the Geofabrik
Southern Zone extract of 1 October 2026 (`southern-zone-261001.osm.pbf`). It is an adapted
database under ODbL 1.0. The railway itself is in `../kerala_coast/lines/pollachi.json` and its
companions, under the same licence.

`elevation/*.bin`: resampled NASA/USGS **SRTM GL1** (public domain) from the tiles listed in
`index.json` (`source.srtm`, OpenTopography), same format and grid as the coast's; only keys no
other root holds.

Near Palakkad Jn and Podanur Jn a tile here replaces kerala_palakkad's tile of the same key and holds the Palakkad line's
corridor too (`index.json` `replaces_kerala_palakkad_tiles`). Read only when line B is built
(`Kerala.pollachi_line`). Reproduce with `tools/maps/pollachi_line.py` (`terrain`, `features`,
`tiles`, `index`, `horizon`, `scenery-check`; docs/extension-plan.md 9l). Provided without
warranty.
