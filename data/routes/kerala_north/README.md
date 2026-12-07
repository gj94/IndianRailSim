# Kerala north scenery database (Ernakulam–Thrissur–Shoranur–Kozhikode)

Map data **© OpenStreetMap contributors**, available under the
[Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
See [OpenStreetMap copyright and attribution](https://www.openstreetmap.org/copyright).

`tiles/*.json` holds OSM-derived land classes, building footprints, roads,
railways and water geometry for the corridor of the main line north of
Ernakulam Junction. It is an adapted database under ODbL 1.0, like
`../kerala_coast`, and comes from the same
[Geofabrik Southern Zone extract](https://download.geofabrik.de/asia/india/southern-zone-261006.osm.pbf)
of 6 October 2026 (PBF MD5 `3abbf0e71cd2e79efbc8ed58d85c4468`). The railway
itself (alignment, stations, sections, bridges) is in
`../kerala_coast/lines/kozhikode.json`, under the same licence.

`elevation/*.bin` contains resampled NASA/USGS **SRTM GL1** elevations (public
domain), from source tiles N09E076, N10E075, N10E076, N11E075 and N11E076
(OpenTopography's public SRTM archive), in the same format as the coast's.

Coordinates and tile grids are the coast's: WGS84 / UTM zone 43N, origin
easting 642000 m, northing 1102000 m; 512 m scenery tiles and 4096 m elevation
tiles. Near Ernakulam this corridor meets the coast's and the Kottayam line's:
a tile here replaces their tile of the same key and holds all three corridors'
features.

Reproduce with `tools/maps/kozhikode_line.py` (steps `extract`, `plan`,
`terrain`, `features`, `tiles`). See `docs/kozhikode-line.md` for what is mapped
and what is reconstructed. Redistributors must retain attribution and comply
with ODbL's share-alike terms. The database is provided without warranty.
