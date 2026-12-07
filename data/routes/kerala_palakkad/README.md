# Kerala Palakkad scenery database (Shoranur Jn – Palakkad Jn – Coimbatore Jn)

Map data **© OpenStreetMap contributors**, available under the
[Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
See [OpenStreetMap copyright and attribution](https://www.openstreetmap.org/copyright).

`tiles/*.json` holds OSM-derived land classes, building footprints, roads, railways and water
for the corridor of the Palakkad line and of each Walayar-ghat line-B leg (1.8 km either side), from
the Geofabrik Southern Zone extract of 1 October 2026 (`southern-zone-261001.osm.pbf`). It is an
adapted database under ODbL 1.0. `ghat.json` adds research-based scenery (forest kinds, cut
materials, elephant structures, boards; see `docs/palakkad-line.md`). The railway itself is in
`../kerala_coast/lines/palakkad.json`, under the same licence.

`elevation/*.bin`: resampled NASA/USGS **SRTM GL1** (public domain) from N10E076, N10E077, N11E076
and N11E077 (OpenTopography), same format and grid as the coast's; only keys no other root holds.

Near Shoranur a tile here replaces kerala_north's tile of the same key and holds the Kozhikode
line's corridor too (`index.json` `replaces_kerala_north_tiles`). Reproduce with
`tools/maps/palakkad_line.py` (`terrain`, `features`, `extras`, `tiles`). Provided without warranty.
