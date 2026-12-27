# Kerala Dindigul scenery database (line A: Nagercoil Jn – Tirunelveli – Madurai – Dindigul, with the Nagercoil bypass and the five stubs)

Map data **© OpenStreetMap contributors**, available under the
[Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
See [OpenStreetMap copyright and attribution](https://www.openstreetmap.org/copyright).

`tiles/*.json` holds OSM-derived land classes, building footprints, roads, railways and water
for the corridor of line A, its two split legs, the Nagercoil bypass and the Karur,
Manamadurai, Tuticorin, Tiruchendur and Tenkasi stubs (1.8 km either side), from the Geofabrik
Southern Zone extract of 1 October 2026 (`southern-zone-261001.osm.pbf`). It is an adapted
database under ODbL 1.0. The railway itself is in `../kerala_coast/lines/dindigul.json` and its
companions, under the same licence.

`elevation/*.bin`: resampled NASA/USGS **SRTM GL1** (public domain) from the tiles listed in
`index.json` (`source.srtm`, OpenTopography), same format and grid as the coast's; only keys no
other root holds.

Near Nagercoil a tile here replaces kerala_coast's tile of the same key and holds the coast's
corridor too (`index.json` `replaces_kerala_coast_tiles`). Read only when line A is built
(`Kerala.dindigul_line`). Reproduce with `tools/maps/dindigul_line.py` (`terrain`, `features`,
`tiles`, `index`, `horizon`, `scenery-check`; docs/extension-plan.md 9e, 9h). Provided without
warranty.
