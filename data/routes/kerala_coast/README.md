# Kerala Coast map database

Map data **© OpenStreetMap contributors**, available under the
[Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
See [OpenStreetMap copyright and attribution](https://www.openstreetmap.org/copyright).

The OSM-derived alignment, station locations, source identifiers, land classes,
building footprints, roads, railways and water geometry in `route.json`, `operations.json` and
`tiles/*.json` are an adapted database made available under ODbL 1.0. This
licence applies to that database, independently of the game code and artwork.
The editable database is distributed in this repository, including with the
source for each build, at [Train-Game](https://github.com/gj94/Train-Game/tree/codex/port-indian-rail-assets/data/routes/kerala_coast).
Redistributors must retain attribution and comply with ODbL's share-alike terms
for adapted databases. The database is provided without warranty.

Source: [Geofabrik Southern Zone extract](https://download.geofabrik.de/asia/india/southern-zone.html),
dated [6 October 2026](https://download.geofabrik.de/asia/india/southern-zone-261006.osm.pbf),
OSM snapshot 2026-10-06 20:21:06 UTC. PBF MD5:
`3abbf0e71cd2e79efbc8ed58d85c4468`, 557,975,955 bytes.
Raw PBF and temporary conversion files stay outside the distribution.

`elevation/*.bin` contains resampled NASA/USGS **SRTM GL1** elevations,
downloaded from the public OpenTopography SRTM_GL1 archive. Source tiles:
N08E076, N08E077, N09E076, N09E077. SRTM is US Government public-domain data;
[USGS description and use](https://www.usgs.gov/centers/eros/science/usgs-eros-archive-digital-elevation-shuttle-radar-topography-mission-srtm).
Source observations date to February 2000; nominal resolution is one arc second.
The 32 m runtime grid and smoothed railway profile are derived approximations.
Missing source coverage beyond the route corridor is zero elevation.

Coordinates: WGS84 / UTM zone 43N (EPSG:32643), origin easting 642000 m,
northing 1102000 m. Game X = easting − origin; Z = origin − northing;
Y is approximate elevation in metres. Station-to-station distance is measured
along the selected mapped alignment, **not official railway kilometre posts**.

Reproduce with `tools/maps/kerala_route.py` and `tools/maps/requirements.txt`.
Then run `tools/maps/railway_structures.py` to regenerate `structures.json`.
Its bridge envelopes combine tagged OSM bridges and mapped water crossings,
with a small overlap onto each bank. Additional crossings and the rendered
decks/piers are reconstructions, not verified engineering plans. This derivative
uses the same ODbL attribution as the route's other OSM data.
The pipeline preserves source IDs, polygon holes and unrounded metric geometry.
See `docs/kerala-coast.md` for operation, reconstruction limits and commands.

The 8 October station review is recorded in `station-audit.json` and
`docs/kerala-station-browser-audit.md`. Browser-read evidence is retained in the two
`station-*-evidence.tsv` files; regenerate the audit and multilingual signs with
`tools/maps/audit_stations.py`. Published platform faces and total yard tracks
are not interchangeable with the operating through roads in `operations.json`.
Unresolved differences remain explicit in the audit.

The user's original 56-row `station-register.csv` is preserved verbatim, including
its source links, revision dates and uncertainty notes. The user selected its
reported platform totals for gameplay on 9 October; Veli uses its CSV IRI count
of one where the CSV does not resolve the dispute. `station-register-decisions.json`
records the choices. `tools/maps/apply_station_register.py` applies the counts,
names and Tirunettur closure after base operations/sign generation, and
`tools/maps/verify_station_register.py` produces the comparison in
`docs/kerala-station-audit.md`. Track totals, running roads, storage, platform
bodies and numbered positions remain distinct. The user-provided reference does
not establish new licences for linked sources or certify current yard diagrams.

`tools/maps/station_corrections.py` applies dated commissioning corrections to
the OSM-derived operations, including Eraniel–Nagercoil Town–Nagercoil Junction
doubling, and distinguishes goods roads from passenger platforms. It runs as
part of `tools/maps/station_operations.py`; rerunning the pipeline preserves
these corrections. Source way/polygon IDs and reconstruction notes accompany
the corrected roads. Exact terminal bays still require current station plans.

The 11 October geometry revision `continuous-curves-lht-v1` smooths horizontal
alignment within 4.908 m, keeps original station/bridge chainage and elevations,
and normalizes running-line sides. Run `tools/maps/rail_geometry.py` last, after
raw operations and the CSV register. It records source-alignment provenance and
is idempotent; applying the CSV again to normalized operations is refused.
Yard ladders and platform-to-road assignments remain reconstructed geometry.
See `docs/map-corrections.md` for methods, checks and save compatibility.

`lines/kottayam.json` (R71, 30 November 2026) is the Ernakulam–Kottayam–Kayamkulam line
from the same OSM extract and SRTM tiles: alignment, stations, sections, mapped bridge and
tunnel spans, and reconstructed station roads from the route-research platform counts. It is
part of this adapted database under ODbL 1.0. Its scenery is in `../kerala_inland`.
Reproduce with `tools/maps/kottayam_line.py plan`; see `docs/kottayam-line.md`.
