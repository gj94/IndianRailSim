# Scenery database of the railway into Chennai (Tamaraipadi – Trichy – Villupuram – Chengalpattu – Tambaram – Egmore – Beach)

Map data **© OpenStreetMap contributors**, available under the
[Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
See [OpenStreetMap copyright and attribution](https://www.openstreetmap.org/copyright).

`tiles/*.json` holds OSM-derived land classes, building footprints, roads, railways and water 1.7 km either side of
every track of these lines, from the Geofabrik Southern Zone extract of 1 October 2026
(`southern-zone-261001.osm.pbf`). It is an adapted database under ODbL 1.0. The railway itself is in
`../kerala_coast/lines/villupuram.json`, `chennai.json` and their companions, under the same licence.

`elevation/*.bin`: resampled NASA/USGS **SRTM GL1** (public domain) from the tiles listed in `index.json`
(`source.srtm`, OpenTopography), same format and grid as the coast's; only keys no other root holds. **Changed:** where
the land is built up the survey's roofs are taken off, with the footprints of Google
[Open Buildings v3](https://sites.research.google/gr/open-buildings/) saying where that is
([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)).

Near Tamaraipadi a tile here takes the place of another line's tile of the same key and holds all of its features
(`index.json` `replaces`). Read only when these lines are built (`Kerala.chennai_line`). Reproduce with
`tools/maps/chennai_scenery.py` (docs/chennai/scenery.md). Provided without warranty.
