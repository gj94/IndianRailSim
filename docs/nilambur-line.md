# The Nilambur branch (M1): Shoranur–Nilambur Road

Line `nilambur`, slot 3, switch `nilambur_line`, requires the coast. 65.6 km of single line from
Shoranur's platform 1 road (its own track from there since 6 December: `docs/shoranur-junction.md`,
"The ends as mapped") to buffer stops beyond Nilambur Road, built from the OpenStreetMap
extract of 1 October 2026 by `tools/maps/shoranur_lines.py nilambur` into
`data/routes/kerala_coast/lines/nilambur.json`; scenery in `data/routes/kerala_nilambur/`.
Shoranur's end (the junction, its throat and stabling) is in `docs/shoranur-junction.md`.

**Nothing here has been looked at in the game.** This PC cannot render. Unchecked visually: every
station, the platforms' sides at the halts without a mapped platform, the bridges, the cuttings and
banks of the 1 in 100 profile, the teak and paddy land cover, the terminus.

## The line

- **Junction.** None on the Kozhikode line: the branch is the track of Shoranur's platform 1
  (OSM 57373433). From that road's west end (`SRR_NB`, 325 m west of the station) its own track
  (`SRR_BLEAD`, 896 m, 65 km/h) runs north of the Down side's ladder and from 890 m west on the
  mapped branch, 12 to 15 m north of the Kozhikode Down line, to the line's first point at coast
  s -107258.5 (1225.5 m west of SRR, 17.2 m north of the axis). The Down side's other roads reach
  it by a link off the Down main (`SRR_BLINK`, OSM 635768024). The line's first 430 m were re-laid
  on the mapped track by `tools/maps/shoranur_ends.py` (they eased out from the old junction, 6.9 m
  from the map at most); the alignment's chainage is unchanged. Until 6 December: a
  Kottayam-style single junction on the Down line beyond the west crossovers (`SRR_NS`,
  `SRR_NLEAD`, `SRR_NJ`, `SRR_NSTEM`), so that every Nilambur train crossed the west throat.
- **Chainage** is line-local from the line's first point (the old junction point); station `km` (= `km_from_srr`) adds the 1.23
  km from SRR. Mapped track: 65.3 km to the end of track at Nilambur Road (research: 66.1 km).
- **Plan.** Mapped track, 40 m Gaussian smoothing (none at the junction); the alignment is within
  7 m of the mapped track everywhere. 18 curves below the line speed; tightest 226 m at 37.7-38.3 km
  (60 km/h, before Melattur). Curve limits as on the coast (4.18 √R, 5 km/h steps).
- **Speed.** Line speed 85 km/h (English Wikipedia; Malayalam Wikipedia 90). The mapped OSM
  `maxspeed` is lower: **65 km/h from Shoranur to Melattur and 50 km/h from Melattur to Nilambur
  Road** (`speed_zones`). The published 1 h 30 - 1 h 50 for 66 km with ten stops and crossings fits
  the mapped limits better than 85. Recommended: apply the zones.
- **Profile.** SRTM GL1, 25th percentile over 800 m, 450 m Gaussian, capped at **1 in 100**
  (assumed: the ruling gradient was not found). The coast's own settings left the profile at the
  1.25 % cap in 50 places across the laterite hills. Rail 23-66 m; at the cap over 18 % of the line;
  deepest cutting 18 m, highest bank 14 m against the SRTM surface (which includes trees).
  Beside the coast line the coast's rail heights are used.
- **Bridges** (mapped, OSM `bridge=yes`): 9. Over 40 m, with the waterway OSM names under them:
  Kunthi (Kunthipuzha) 153 m at 14.6 km; Ramanchadi canal 49 m at 18.0; Cheriya Puzha 81 m at 27.0;
  63 m at 28.7 (Koodi Thodu, 400 m off); Velliyar 162 m at 38.0; Olippuzha 121 m at 42.7;
  Kuthirapuzha 151 m at 61.9 km. Types were not researched (none added to
  `data/terrain/bridge_types.json`).
- **Terminus.** `{kind: buffer, depot: true}` at Nilambur Road. The mapped track ends 647 m beyond the
  station node (platform 1 is 685 m long, the node at its south end); the builder's throat (620 m)
  and buffer stops 300 m beyond it need 273 m more: the alignment runs on 300 m as a reconstructed
  straight.
- **Capacity loops off.** The coast's rule gives every single-line halt a loop. The branch's halts are
  single-track halts: `capacity_loops: false` (needs core, see below).

## Stations

OSM: station node position, `railway=` tag, tracks and platforms from transects every 50 m over
±300 m and platform areas within 400 m (`station_operations.py` method; `station_evidence` in the
file). Research: `C:/w/shared/research/stations.md` section B (km, platforms/tracks, crossing).
Platform side: + is right (east when northbound).

| Code | Station | km (model) | km (research) | OSM | Mapped tracks / platforms | Research | Modelled | Class |
|---|---|---:|---:|---|---|---|---|---|
| VDKS | Vadanamkurissi | 4.31 | 4.3 | halt | 1 track; no platform mapped; node 9 m west | not found; level crossing | halt, platform west | halt |
| VPZ | Vallapuzha | 10.37 | 10.4 | halt | 1; no platform; node 9 m east | 1 PF / 1 track, no crossing | halt, platform east | halt |
| KZC | Kulukkallur | 13.93 | 14.0 | station | 1; no platform; node on the track | 1/1, 2nd PF being built | halt, side **not known** (west) | halt |
| CQA | Cherukara | 20.52 | 20.6 | halt | 1; no platform; node 17 m west | 1/1 | halt, platform west | halt |
| AAM | Angadippuram | 27.59 | 27.7 | station | **main + loop (405411472, +4.1 m) + goods siding (405411471, +14.2 m)**; PF1 west of the main (-7..-2), PF2 island (+6..+12) | 2/3, crossing (photo "trains crossing"); FCI godown | main (PF1 west), loop +5.3 (island PF2), goods siding +15.5 (storage) | roadside |
| PKQ | Pattikkad | 33.18 | 33.3 | station | 1; no platform; node on the track | 1/1 | halt, side **not known** (west) | halt |
| MLTR | Melattur | 40.31 | 40.5 | station | 1 (the loop is not mapped) | crossing station "due next month" (Oct 2026), new 24-coach PF | **reconstructed** loop +5.3 with its own platform | roadside |
| TUV | Tuvvur | 46.62 | 46.9 | halt | 1; no platform; node 19 m east | 1/1 | halt, platform east | halt |
| TDPM | Thodiyapulam | 50.98 | 51.2 | halt | 1; no platform; node 14 m east | not found | halt, platform east | halt |
| VNB | Vaniyambalam | 55.17 | 55.5 | station | 1; platform area 969244693 7 m west | 2/2, crossing station built 2025 | main (PF west), **reconstructed** loop +5.3 with PF | roadside |
| NIL | Nilambur Road | 65.89 | 66.1 | station | **main, sidings -3.5, -8.6, -14.0 m**; PF1 +2..+8 (685 m), PF2 -26..-20 | 2/4, terminus, run-round | main (PF1 east), run-round -5.3, siding -10.6, road -15.9 (PF2) | roadside |

- Positions agree with the research km within 0.33 km (the model is 0.0-0.3 km short towards
  Nilambur: the 40 m smoothing and the shortcut on the yard's west side).
- **Crossing loops:** AAM mapped; MLTR and VNB reconstructed from the research (reported built or
  being commissioned in 2025-26, after or not yet in the 1 October map); KZC left a halt (under
  construction). Loop sides and lengths are not surveyed.
- **Names.** Malayalam from Malayalam Wikipedia titles (research); Pattikkad's (പട്ടിക്കാട്) is a
  draft. **Every Hindi name is a draft transliteration** (no source found; `hindi_draft: true` in the
  signs): check against nameboard photos before texturing boards.
- **Class:** one-road stops are `halt` (the low single-storey office with a tiled roof the research
  describes); crossing stations and the terminus `roadside`.

## Scenery: `data/routes/kerala_nilambur`

Elevation tiles (4096 m) not already held by kerala_coast, kerala_inland or kerala_north; 512 m
scenery tiles from the OSM features within 1.8 km of the branch and the chord, plus, near Shoranur,
the coast continuation's and the mapped Palakkad line's corridors (within 4.5 km of the branch or
the chord), so a tile that replaces a kerala_north or kerala_palakkad tile of the same key holds
every corridor's features. The overlapping keys are listed in `index.json` -> `overlaps`.

Built 4 Dec: 90 elevation tiles (50 more are held by other roots), **1094 scenery tiles** (19 MB):
7,566 buildings, 6,644 road pieces, 469 water bodies, 389 streams, 1,036 land areas. **119 keys
overlap kerala_north** (x -14..-1, z -179..-167) and **60 overlap kerala_palakkad** (x -8..0,
z -175..-168): the lists are in `index.json` -> `overlaps`; ours must load after both.

The line is known for its shaded stations: teak and banyan, canopy over the platforms (Wikipedia via
the research). **OSM barely maps it**: in the corridor 268 farmland (paddy) areas, 171 residential,
only 15 `natural=wood`, 10 `landuse=forest`, 2 orchards, and no `landuse=plantation` or paddy tags
(the generator would class those as wood and paddy). Teak plantations are therefore not on the map
as such; the game's default for unmapped land (home-garden canopy: coconut, areca, jackfruit, mango)
covers most of the corridor. Getting real teak needs a land-cover source beyond OSM (not done).

## Code needed from core

- `capacity_loops: false` (per line) so the halts stay single-track.
- `line_speed` per line or section, and `speed_zones` (mapped OSM maxspeed) as limits.
- Station `class` (halt/roadside) for the building; `hindi_draft` is informational.
- Shade trees over the halts' platforms (the line's signature) need game code; nothing in the data
  draws them.

## Sources

- Map data © OpenStreetMap contributors, ODbL 1.0: Geofabrik Southern Zone, 1 October 2026
  (`southern-zone-261001.osm.pbf`, MD5 ee478a7d5581b887625f8fc792c23fd4).
- Terrain: NASA/USGS SRTM GL1 (N10E076, N11E076), public domain, via OpenTopography.
- Research: `C:/w/shared/research/stations.md` (Wikipedia English and Malayalam, Onmanorama,
  erail.in; confidence labels there), the user's `station-layouts.md` (66.1 km, Wikipedia table).
