# Kerala Nilambur scenery database (Shoranur–Nilambur Road and the Shoranur chord)

Map data **© OpenStreetMap contributors**, available under the
[Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
See [OpenStreetMap copyright and attribution](https://www.openstreetmap.org/copyright).

`tiles/*.json` holds OSM-derived land classes, building footprints, roads, railways and water
geometry for the corridor of the Nilambur branch and the Shoranur B-cabin chord. It is an adapted
database under ODbL 1.0, like `../kerala_coast`, from the Geofabrik Southern Zone extract of
1 October 2026 (`southern-zone-261001.osm.pbf`, MD5 `ee478a7d5581b887625f8fc792c23fd4`). The
railway itself (alignment, stations, sections, bridges) is in
`../kerala_coast/lines/nilambur.json` and `../kerala_coast/lines/shoranur_chord.json`, under the
same licence.

`elevation/*.bin` contains resampled NASA/USGS **SRTM GL1** elevations (public domain) from source
tiles N10E076 and N11E076 (OpenTopography's public SRTM archive), in the coast's format. Only tiles
not already held by `kerala_coast`, `kerala_inland` or `kerala_north` are written.

Coordinates and tile grids are the coast's: WGS84 / UTM zone 43N, origin easting 642000 m, northing
1102000 m; 512 m scenery tiles and 4096 m elevation tiles. Near Shoranur this corridor meets the
coast continuation's (`kerala_north`) and the Palakkad line's (`kerala_palakkad`): a tile here
replaces their tile of the same key and holds every corridor's features (keys in `index.json` ->
`overlaps`).

Reproduce with `tools/maps/shoranur_lines.py` (steps `nilambur`, `chord`, `terrain`, `features`,
`tiles`). See `docs/nilambur-line.md` and `docs/shoranur-junction.md` for what is mapped and what
is reconstructed. Redistributors must retain attribution and comply with ODbL's share-alike terms.
The database is provided without warranty.
