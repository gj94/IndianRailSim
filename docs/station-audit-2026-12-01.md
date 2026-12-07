# Station audit, 1 December 2026

Twelve principal stations were inspected for visual faults by four agents working in
parallel (numbers without a window first, then about 280 pictures taken by the game
itself and looked at). **Nothing was fixed.** The worst two or three claims of each
agent were checked against its pictures by the main session and hold. Ten of the
pictures are in `art/ui/station-audit`; the rest, with the probe scripts and their
output, are in `.local/station-audit/<region>/` on the main PC (622 MB, not committed).

Stations: Kozhikode, Shoranur Jn, Thrissur, Aluva (north); Ernakulam Jn, Alappuzha,
Kayamkulam Jn (coast); Kottayam, Kollam Jn (inland); Thiruvananthapuram North,
Thiruvananthapuram Central, Nagercoil Jn (south).

## Six causes behind most of the faults

1. **Rebuilt track lies on the real street map.** Wherever track was reconstructed or
   widened instead of surveyed (station yards rebuilt at uniform offsets, stabling fans,
   depot leads, the Kottayam-line curve out of Ernakulam), mapped streets now cross it at
   rail level with no crossing. `game/geographic_road_reservations.gd` only clears roads
   that are more than 0.52 m above rail level. Kollam yard, the Ernakulam curve (about
   24 streets), Ernakulam's yard strip, Kottayam north throat, the fans at Ernakulam,
   Alappuzha, Kayamkulam, Kozhikode and Nagercoil.
2. **Island platforms are drawn as two slabs with a trench between** (about 1.6 m at
   Ernakulam 4/5, Kottayam, Kozhikode, Shoranur, Thrissur, Aluva, Thiruvananthapuram
   North; a 0.22 m slot at Kollam). Each platform face is built on its own. At Shoranur
   the same data fault is worse: platforms 5 and 7 face into a 5.3 m gap and bury each
   other's tracks for their whole length.
3. **Footbridges and decks that do not connect.** Mapped steps are never drawn, so
   footbridges stand on piers with no stairs (Thiruvananthapuram Central west throat,
   Kottayam north, probably Kollam east). Kollam's station footbridge crosses at 56
   degrees and three stairways miss the deck by 3.5 to 5.7 m, because each landing is
   placed along its own curved track. At Kottayam a road deck stops in mid-air over an
   empty cutting; at Thiruvananthapuram Central two service ramps end 3 to 4.6 m above
   the ground and car-park aisles are lifted onto a 6.6 m deck in the forecourt.
4. **Mapped sidings drawn where the game now has platforms or buildings.** Old yard
   tracks from the map run under Thiruvananthapuram North's station building and
   forecourt, inside Kottayam's platform 6, and against platform walls at Shoranur and
   Kozhikode. `_mapped_rail()` keeps clear of the main line only.
5. **No cleared site round the four northern station buildings.** They have no station
   footprint, so nothing removes map buildings and roads from under the stand-in
   building: a two-storey house stands in the front of Thrissur's, a service road runs
   through Aluva's shed.
6. **Roads under or over the railway at the wrong height.** Kayamkulam: an underpass is
   drawn as a road across four tracks, and the state highway runs into the underside of
   a rail bridge. Nagercoil: a road crosses the depot leads only 3.7 to 4 m above the
   rails.

Smaller and scattered: saw-tooth faces on cuttings and bridge-ramp banks (Kottayam,
Aluva, Shoranur); depot sidings that stop in grass with no buffer stops (Kozhikode,
Nagercoil, where 25 of about 42 scenery tiles beyond the end are also missing);
buildings culled only against roads in their own 512 m tile (33 overlaps round the three
southern stations); a straight water edge on the Periyar north of Aluva; no level-crossing
gates anywhere (the game has no such model).

## Clean at every station checked

No tree, vehicle or building on a running line or inside a platform; nothing in the
loading gauge; the ground meets the track (worst difference 0.06 m); the main road
overbridges clear the wires by about 10 m and have complete approaches; no terrain above
a platform or the rail.

## Not looked at by anyone

Night views; trains standing at platforms; masts against canopies and footbridges; the
insides of station buildings; the last 3.2 km beyond Nagercoil and the running line
beyond Kozhikode's sidings.

## Also found while the audit ran

Two picture runs from source stopped responding when their script called quit (no CPU,
not responding), the same freeze seen once in the morning: three in roughly forty source
runs today, in three different scripts. Cause unknown. Never seen in a packaged build.

---

The four reports follow as written. Picture and file names are relative to
`.local/station-audit/<region>/`.

## North: Kozhikode, Shoranur Jn, Thrissur, Aluva

Method: headless numbers (`probe.gd` -> `probe.txt`, `probe2.gd` -> `probe2.txt`), then windowed pictures
(`capture.gd`, 1600x900, 11:30 daylight) in `shots/`, close crops in `crops/`. "Local (along, across)" =
metres from the middle of platform road P1, along its tangent / to its right (negative = building side).
Nothing tracked was changed.

### 1. SRR: platforms 5 and 7 bury each other's tracks (worst)
- Where: Shoranur Jn, platform roads SRR_P5 (offset +17.8) and SRR_P7 (+23.1), whole platform length (s 202-843).
- What: the two faces both point into the 5.3 m gap, each 2.02+3.43 = 5.45 m wide, so P5's slab covers the P7 track and P7's slab covers P5; trains on P7 (and P5) run under the platform.
- Evidence: probe2.txt (P5 face within 0.1 m of SRR_P7 centre, and vice versa; lateral P5->P7 = 5.3 m); shots/srr-plat-srr_p5r-up.png and srr-plat-srr_p7l-up.png (one track only, two yellow edge lines on one slab); srr-top.png.
- Sure: seen + proved.
- From: tools/maps/kozhikode_line.py `roads()` adds road 7 at 12.5+2*SPACING with platform_side -1 next to road 5 (kottayam_line.py `roads()` gives road 5 platform_side +1) -> data/routes/kerala_coast/lines/kozhikode.json station SRR.
- How bad: glaring from cab and platform.

### 2. All four: 1.6 m trench down the middle of every island platform
- Where: CLT, TCR, SRR (P2/P3, P1/P4, and P4/P1 pairs) and AWY (P2/P3); full platform length.
- What: an island is drawn as two separate 3.43 m faces 12.5 m apart, leaving a 1.6 m slot at ground level between two 1.26 m platform walls.
- Evidence: offsets 0/+12.5 and -5.3/-17.8 (probe.txt); shots/clt-plat-clt_p1L-up.png, clt-plat-clt_p2R-up.png, clt-footbridge.png, tcr-plat-tcr_p4R-up.png, srr-footbridge.png, awy-top.png.
- Sure: seen.
- From: same road templates (kottayam_line.py `roads()`), drawn per face in game/geographic_railway_chunk.gd `build_station`.
- How bad: glaring from platform.

### 3. CLT north end: stabling roads end in a field across a public road, no buffer stops
- Where: Kozhikode depot fan CLT_DEPOT_LD_ROAD1-4 / LU_ROAD1-4, ends near world (-57620, -143836), ~2.7 km north of the station.
- What: the stabling tracks run straight over a mapped residential road at rail level (road vanishes under one track; the other track's end sits on the road) and stop in grass with no stop blocks.
- Evidence: shots/clt-northend-top.png, clt-northend-beyond.png, clt-northend-air.png; probe.txt "north edge" lines.
- Sure: seen.
- From: synthetic depot fan (DEPOT_STATIONS, sim/layouts/kerala_coast.gd) laid without regard to mapped roads; game/geographic_road_reservations.gd lets a road at rail level through (floor rail+0.52 m).
- How bad: visible from the air and from a cab entering the sidings.

### 4. TCR: a mapped two-storey house stands inside the station building
- Where: Thrissur, building side, local (18, -57); OSM building a2613699786 (residential, 2 levels).
- What: the house occupies the road-side front of the generic 66 x 17 m station building.
- Evidence: probe.txt (overlaps generic station bldg, rail_d 62 m, veg_clear true -> drawn); shots/tcr-bldg-house-clash.png, tcr-bldg-close.png.
- Sure: seen + proved.
- From: north stations have no station site (no assets/models/ported/station_<code>_detail/provenance.json, so game/station_precinct_plan.gd `plans()` returns []), so game/geographic_scenery_chunk.gd `_building()` never clears OSM buildings round the generic building.
- How bad: glaring from the forecourt and road.

### 5. Roads through the station buildings (same cause as 4)
- AWY: service road w474152350 runs straight through the 18 x 8 m shed at local (5, -29); seen in shots/awy-top.png, awy-shed-road.png. Proved + seen.
- TCR: service road w803338902 enters the building footprint at local (-32, -42); proved only (picture inconclusive).
- From: no station-site reservation for north stations (geographic_road_reservations.gd only reserves site zones). How bad: visible from the road.

### 6. CLT west throat: Court Road / parallel road lies under the diverging tracks
- Where: Kozhikode west end, local (-410..-612, -8..+19): Oyitty Road w362587420 meets P4 at grade and stops; Court Road w362590991 runs at a shallow angle under CLT_XLD1/XLU0/XOVER_L0.
- What: asphalt with centre lines is visible beneath and beside the ballast of the outer diverging track, and a road stops dead at the track edge.
- Evidence: probe.txt (AT-GRADE, road 8 cm below rail); shots/clt-top-west-end.png, crops/clt-throat.png, clt-courtroad-lc.png.
- Sure: seen.
- From: reconstructed throat geometry vs OSM roads; at-grade roads pass the rail reservation (geographic_road_reservations.gd).
- How bad: visible if you look, from the air or the cab.

### 7. Decorative mapped sidings hard against platforms / building
- SRR west end: an unelectrified OSM siding runs with its sleepers against the outer platform wall (P6 side), local about (-300, -45). shots/srr-west-footways-eye.png, srr-west-footways-air.png. Seen.
- CLT: two OSM sidings run between the station building and platform 4, edge to edge with the building's veranda. shots/clt-top.png, crops/clt-top-bldg.png. Seen.
- From: game/geographic_scenery_chunk.gd `_mapped_rail()` keeps OSM rail more than 26 m from geo.nearest_rail, but platform loops with lateral < 24 m are not in geo segments (geographic_data.gd `install_railway`), so distances are taken from the main axis. Suspected cause, not proved.
- How bad: visible from platform.

### 8. Station building cut off from platform 1 (AWY; layout)
- AWY P1 has a continuous boundary fence along its whole back edge; the shed has no path to it. shots/awy-plat-awy_p1L-up.png, awy-shed-road.png. Seen. AWY is `major=false`, so it gets the 18 x 8 m box instead of a station building. From: game/geographic_railway_chunk.gd `build_station` and the station boundary code. How bad: visible from platform.
- At TCR the mapped Thrissur station building is at local (14, -19), on platform 4's position; the generic building is drawn 44 m out instead (probe.txt). Layout mismatch, not clipping.

### 9. Stepped (sawtooth) earth banks beside road ramps
- AWY Aluva Bypass ROB approach (local about -420, -60) and SRR west end: the bank edge is drawn as a row of saw-teeth. shots/awy-top-west-end.png, awy-bypass-rob.png, srr-obl-endA.png. Seen. Source suspected game/geographic_road_support.gd or earthworks skirts (not traced). How bad: only from the air, slightly from the road.

### 10. Periyar near Aluva: straight-edged water
- About 700 m north of AWY: the river polygon ends in a straight vertical edge over land. shots/awy-periyar-bridge-air.png. Seen; source not traced (water polygon or tile border, data/routes/kerala_north/tiles). Only from the air.

### Checked, no fault found
- Road overbridges at all four stations clear rail by 10.0-10.1 m and platforms by 8.7-8.8 m; none is clipped (probe.txt); approaches seen complete (clt-rob-first-air, tcr-overbridge-air, awy-south-rob, srr-kodungallur-rob).
- OSM footbridges over the platforms are deliberately not drawn (station_walkways); the station footbridge is drawn instead.
- Terrain never rises above a platform top or the rail along any platform face (probe.txt).
- Raw DEM under the CLT generic building is 1.2-2.2 m above its floor; it reads fine in pictures (no burying seen).

## Coast: Ernakulam Jn, Alappuzha, Kayamkulam Jn

Written down by the main session from the agent's report (the agent could not write this
file itself). Evidence: `shots/`, `probe3.txt` to `probe6.txt`, `instances.txt` in this
folder. "Along" is metres from the middle of the first platform road, + = south; platforms
sit at about along -320..+320. Items 1, 3 and 4 were checked against the pictures by the
main session.

1. **ERS, Kottayam-line curve, 1.5-2 km NE of the station: about 24 city streets cross
   the double line at rail level.** Edges ERS_TRTR_D0/U0/D1/U1. Example: Kaloor-Kadavanthra
   Road (w1214704144) at world (31, -1895); also Pipeline Road, Thammanam-Pulleppady Road.
   The asphalt stops at the ballast and resumes on the other side, no crossing of any kind.
   Seen: `shots/ers-kottayam-curve-kaloor-road.png`; `probe6.txt` (mapped railway 140-590 m
   away). Cause: the curve is reconstructed through mapped city blocks;
   `game/geographic_road_reservations.gd` reserves space only from rail+0.52 m upward, so
   every ground-level road survives as a level crossing. Glaring from the cab.
2. **All three stations: stabling fans and junction links laid over mapped streets,
   crossed at rail level.** About 30 streets at ERS, 15 at ALLP, 15 at KYJ. Example:
   Kizhavana Road crosses four roads of the ERS south fan at (-65, 1202). Seen at ERS
   (`shots/ers-south-fan-kizhavana.png`); proved by numbers at ALLP and KYJ. Cause: the
   reconstructed fan and lead geometry in `sim/layouts/kerala_coast.gd`, plus the same
   reservation rule. Visible from the cab.
3. **ERS: a strip of Parambithara Road runs down the middle of the yard between P3 and
   P2.** w1213287268, along +449..+850, about 400 m, 2.6-5 m from either track. Seen:
   `shots/ers-parambithara-between-p2-p3.png`. Cause: the game places P3 at offset -8
   where the map has it at -3.85 (`operations.json`); the clip removes only +-3.15 m
   around each track. Glaring.
4. **ERS: P4 and P5 platform faces are separate slabs with an open 1.6 m trench between
   them,** the full platform length. Seen: `shots/ers-plat-ers_p4L-b.png`,
   `shots/ers-plat-ers_p5R-a.png`. Cause: road offsets and platform sides in
   `operations.json`, via `platform_details`. Glaring from the platform.
5. **KYJ south throat (along about +425): the stubs either side of an underpass are drawn
   at rail level across all four tracks.** w1103589797 and w1417905151 cross P5, P2, P3,
   P4; the link between them on the map is the underpass w1103589796 (`tunnel=yes`),
   which the game skips. Proved by numbers (road 0.08 m below rail, nothing clipped);
   from above in `shots/kyj-end-plus.png`. Cab-visible.
6. **KYJ: SH5 (Kayamkulam-Pathanapuram Road) passes under the mapped rail bridge only
   0.73-0.95 m below rail head, so it runs into the deck.** Along +671..+677, world about
   (23920, 87391), bridge at chainage 101691-101716. Seen: `shots/kyj-sh5-crossing.png`,
   and in the numbers. Cause: the road is draped on the terrain, no cutting under the
   bridge. Visible if you look.
7. **ERS south throat: unmapped level crossings.** Under the SA Road overbridge,
   w1213287263 and w1311451870 cross P4-P6 at along +434 and +449; w1311451867 crosses P2;
   the alley w747360687 crosses four tracks at along +612. The mapped railway is 11-19 m
   away, so these do not exist in reality. Proved by numbers; partly seen. Visible if you
   look. Same cause as 3.
8. **Suspected, ERS:** a lone square of tarmac in a field about 230 m west of the tracks
   (service way w1357955923, near (-611, 168)); its road profile ends 3.9 m above the
   ground. Only from the air.

Checked and clean: ground meets every track edge within 2.5 km (worst +-0.06 m); no
surviving building within 4 m of a track; of about 400,000 placed instances none on track
or inside a platform; SA Road and AL Jacob overbridges at ERS clear the wires and do not
end abruptly; Alappuzha clean apart from its fans, its Beach Road level crossing is real;
no road over any platform at the three stations.

Not looked at: night views; cab-level views at the ALLP and KYJ fan crossings and the ERS
north end; the KYJ SH5 eye-level shot (it landed inside a building); masts against
canopies and footbridges.

## Inland: Kottayam, Kollam Jn

Written down by the main session from the agent's report (the agent could not write this
file itself). Evidence: `shots/`, `probe-QLN.json`, `probe-KTYM.json`, `probe3.log` in
this folder. Items 1, 5 and 11 were checked against the pictures by the main session.

1. **QLN: public roads run through the curved yard at rail level and cross yard tracks
   with no level crossing.** West yard and west throat around (33017, 119592), QLN_P1
   s 2167-2358 and P3/P5 s 2000-2190; between the bundles of roads 6-12 around
   (33200, 119318), P7/P9 s 976-1783; loose road fragments under the SP Office overbridge
   (33625, 119896). Evidence: `t-qln-throat-w-high`, `u-qln-wroad-high`,
   `t-qln-west-throat-high`, `t-qln-spob-high`; in one tile 3209 road and 4505 shoulder
   vertices lie within 3 m of a track centre at rail level (`probe-QLN.json`). Seen and
   proved. Glaring from the cab. Source: OSM ways in `tiles/64_233.json`, `65_234.json`,
   drawn by `geographic_road_surface.gd`; `geographic_road_reservations.gd` lets roads at
   rail level through; in `operations.json` the yard was rebuilt at uniform 8 m offsets
   and roads 3 and 5 moved from east to west, so mapped streets now land on it.
2. **QLN footbridge crosses at a 56 degree skew; three stairways land off the deck.**
   QLN_P1 s about 1671. The 130 m deck misses the P3, P2 and P4 stairs by 5.7, 4.5 and
   3.5 m (deck 3.2 m wide). Evidence: `probe3.log`, `t-qln-fob-top`. Proved by numbers,
   skew seen. Glaring from the platforms. Source: `station_platform_civil.gd` `bridge()`
   puts each landing at its own edge's length x 0.5 + 60; on the curve those points are
   up to 108 m apart along the track. Kottayam has the same mildly (9.3 degrees, 1.1 m).
3. **KTYM north footbridge floats over the throat with no stairs.** (25636-25658,
   40774-40802), about 10 m above the ladder. Evidence: `u-ktym-fobN-oblique`,
   `u-ktym-fobN-cab`. Seen and proved by data. Visible from the cab. Source: steps
   w666241626 and w122151399 have no entry in `road-surfaces.json`, and
   `geographic_road_surface.gd` (about line 70) skips bridge ways without one.
4. **KTYM: OSM yard sidings are drawn under and behind platform 6.** KTYM_P6 s 207-303
   and 609-695: bare-sleeper rails inside the platform body, coming out beside its back
   wall. Evidence: `u-ktym-p6-siding-eye`, `u-ktym-p6-siding-north`, INPLATFORM hits in
   `probe-KTYM.json`. Seen and proved. Source: `geographic_scenery_chunk.gd`
   `_mapped_rail()` draws OSM rail at least 26 m from the line; Kottayam's rebuilt roads
   have no `osm_way`, and the yard reaches 28.6 m.
5. **KTYM south end: a road deck stops in mid-air over an empty walled trench.**
   (26560-26590, 41320-41330), 15-25 m from the nearest track, where Tunnel No 2 was; a
   building's foundation block hangs into the trench. Evidence: `u-ktym-cutdeck-oblique`,
   `u-ktym-cutdeck-eye`. Seen; cause suspected (`cut_decks()` plus the earthworks).
6. **Island platforms are two separate platforms with a gap down the middle.** QLN P1/P3:
   a 0.22 m slot (`t-qln-bar-close`). KTYM P1/P4 and P2/P3: 1.6 m grass trenches
   (`t-ktym-midcross-eye2`). Seen and proved. Source: platform positions in the data,
   with `build_station` drawing each platform face separately.
7. **QLN: the P2 and P4 platforms have open backs onto 12-14 m of grass,** no track or
   fence (`t-qln-midxing-eye`). Seen. Source: the interim road set in `operations.json`.
8. **KTYM north throat: roads meet the line at rail level inside the crossover and the
   ladder, no crossing.** (25488, 40707) at XLD1/XLU0; (25632, 40765) at LADDER_LD0;
   KTYM_P4 s 0-25. Evidence: `t-ktym-throat-xing-high`. Seen and proved. Cab-visible.
9. **QLN east footbridge w100989351** (33946, 119264) appears to end on a bare pier with
   no stairs (`u-qln-fobE-oblique`). Suspected only; seen from a distance.
10. **KTYM: mapped footpaths drawn at rail level** inside the P2 and P4 platform bodies,
    and one crosses loops P3/P5 at s about 518. Proved by numbers; mostly hidden under
    the platforms.
11. **KTYM laterite cut faces are drawn as saw-tooth facets** (`t-ktym-midcross-high`,
    `t-ktym-bridge-top`). Seen; cause suspected. Visible from the platform.

Clean: nothing inside the loading gauge and no building or tree inside a platform at
either station; no flyover pier stands on a track at QLN.

Not looked at: night views, trains standing at the platforms, the inside of either
station building, anything beyond about 900 m. The Kottayam tunnels are not built, so
there are no portals to inspect.

## South: Thiruvananthapuram North and Central, Nagercoil Jn

Written down by the main session from the agent's report (the agent could not write this
file itself). Evidence: `shots/` (`plan-*.png` are plan views), `probe-log.txt`,
`probe2-log.txt`, `probe3-log.txt`, `bld_roads.txt` in this folder. Coordinates are world
x/z. Items 2 and 4 were checked against the pictures by the main session.

1. **TVCN, NE (building) side, about (66700-66850, 160750-160880): OSM yard sidings run
   through the forecourt and under the station building.** Ways w641627341, w641627345,
   w641627352, w427081233. The reconstructed loops P4 (offset -20.4) and P6 (-29.4), and
   the building outside P6, were laid where the real yard and the real platforms 4-6 are;
   the OSM platforms (a854162452, a854162462) sit on those same OSM tracks. Seen and
   proved: `plan-tvcn.png`, `tvcn-overhead.png`, `tvcn-forecourt-along.png`,
   `b2-tvcn-rails-building.png`; probe lines `IN_ZONE TVCN`. Source:
   `geographic_scenery_chunk._mapped_rail()` has no station-site check, plus the
   reconstructed TVCN roads in `operations.json`. Glaring.
2. **TVC forecourt, east half, (72937-73056, 163283-163339): ordinary car-park aisles are
   drawn as a raised deck and junction.** Ways w404118727/731/717/728 and w478308345;
   `road-surfaces.json` lifts them to 19.2 m, 6.6 m above the forecourt; the deck runs
   into the building front. Seen and proved: `b2-tvc-forecourt-ramps-high.png`,
   `tvc-building-ramps.png`, `b2-tvc-forecourt-ramps-e.png`. Glaring.
3. **NCJ depot leads, (127700-127747, 198406-198488): road w547520492 crosses the
   reconstructed NCJ_DEPOT_RD/RU_ACCESS tracks only 3.7-4.0 m above the rails;** its spur
   w803757423 crosses at 7.8 m. A hump ramp that ends at the tracks, plus a stub beyond.
   Seen and proved: `ncj-depot-road.png`, `ncj-depot-road-2.png`,
   `b2-ncj-depot-ramp-close.png`. Visible from trains.
4. **TVC west throat, (72062-72078, 163143-163170): the footway overbridge w701496884 is
   a 33 m deck 10.1 m up on one pier, with no stairs at either end.** OSM `steps` are
   never drawn. Seen and proved: `b2-tvc-footrob-2.png`. Visible from the cab.
5. **TVC west: raised service ramps w804194907 and w1207385837 end 3.2-4.6 m above the
   ground** (around (72514, 163325) and (72536-72580, 163341-163354)); building
   a2379341332 overlaps one of them. Proved by numbers; not clearly seen.
6. **NCJ beyond the station: the depot stabling fan (RD/RU_ROAD1-4) runs 1.2 km past the
   surveyed route** to about (128624-128788, 199734-200020). 25-27 of the roughly 42
   scenery tiles within 1.9 km of each road end are missing; the tracks stop abruptly in
   empty canopy with no buffer stops; the grey depot pad has stepped, jagged edges; OSM
   water a471859680 cuts into it beside NCJ_DEPOT_RD_LEAD. Seen and proved:
   `ncj-end-overhead.png`, `b2-ncj-end-high.png`, `b3-ncj-depot-ends-*.png`,
   `probe3-log.txt`.
7. **All three stations: buildings are culled only against roads in their own 512 m
   tile.** 33 buildings overlap roads stored in a neighbouring tile (9 TVCN, 18 TVC,
   6 NCJ), including on NH trunk w253293126 near NCJ. Source: `_register_occupied()`
   registers only the building's own tile. Proved by numbers; some may be genuine OSM
   overlaps.
8. **TVC east, about (73250-73300, 163440-163480): a 3-storey building stands on the
   flyover's lower loop road.** Seen once from the air (`tvc-overhead-east.png`); not
   tied to a building id.
9. **Level crossings with no gates or crossing furniture across station roads.** TVCN:
   Kochuveli Road w1218503341 crosses all six station roads, including the reconstructed
   P4-P6, at (66401-66427, 160523-160550) (`b2-tvcn-lc-close.png`). NCJ: service road
   w1302623384 crosses P1-P6 at (127477-127500, 198055-198064), and w96236066 crosses the
   SW crossovers (numbers only). The game has no level-crossing models at all.
10. **TVCN: platforms P1 and P4 stand back to back with a 1.5 m trench between them and
    two canopies** (`tvcn-plat-p1.png`).
11. **TVC east flyover: a triangular sliver or notch where two deck pieces merge,** around
    (73200-73260, 163420-163500) (`tvc-east-flyover-s.png`).

Clean: no terrain above the railhead, no floating track; the station buildings do not
clip any track or platform; the main TVC road bridges at both yard ends (Overbridge, MG
Road, the highway flyover) are continuous decks about 10 m above the rails with proper
approaches.

Not looked at: night views; the railway's last 3.2 km out to the network exit; an exact
id for the building in item 8; a clean close picture of the item 5 ramp ends.

