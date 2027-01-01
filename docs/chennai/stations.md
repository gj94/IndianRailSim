# The stations into Chennai: ways between platforms, wide platforms

What the features of R137 (docs/walking.md, docs/platform-width.md, docs/track-edges.md) needed for the 96 stations between Dindigul and Chennai Beach. Made on
29 December 2026 on R137. Everything here is read for that railway alone; with its switch off R137's tables and results are as they were.

## Ways between platforms

`game/station_walk_links_chennai.gd` holds the rows beside those of `station_walk_links.gd` (HALTS) and `station_platform_civil.gd` (PLACES). To change a halt, edit its row.

**Halts with a footbridge**
- **Shown on the open map (8):** Urappakkam (UPM), Pallavaram (PV), Meenambakkam (MN), Saint Thomas Mount (STM), Guindy (GDY), Mambalam (XMBM), Kodambakkam (MKK), Chennai Park (MPK).
- **A guess, because an express of the day calls there (5):** Tiruchchirappalli Town (TPTN: 12653/54, 16867/68), Pichchandar Kovil (BXS: 16867/68), Pennadam (PNDM: ten expresses),
  Vriddhachalam Town (VRT: 16867/68), Tozhuppedu (TZD: 16112). From the public timetable as it stood on 29 December 2026.

**Halts with a foot crossing, all a guess (15):** Ayyalur (AYR), Chettiyapatti (CII), Samudram (SMDM), Uttamar Kovil (UKV), Kattur (KTTR), Vellur (VER), Ichchangadu (ICHG), Nedimolyanur (NMO),
Panchalam (PCLM), Karasangal (KSGL), Acharapakkam (ACK), Pakkam (PQM), Padalam (PTM), Otivakkam (OV), Tirumani (TRX).

**Halts that are one island between two tracks (14), without a row:** Paranur (PWU), Maraimalai Nagar (MMNK), Potheri (POTI), Vandalur (VDR), Perungalattur (PRGL), Tambaram Sanatorium (TBMS), Chromepet (CMP),
Tirusulam (TLM), Pazhavanthangal (PZA), Saidapet (SP), Nungambakkam (NBK), Chetpet (MSC), Chennai Egmore suburban (XMS), Chennai Fort (MSF). There is no second platform to go to, and R137 makes a station bridge
only between two stairs. The map has a footbridge at twelve of them (all but Vandalur and Perungalattur), which leads from the island over the tracks to the street. Those near a platform's end at
Pazhavanthangal, Nungambakkam and Chetpet are drawn as mapped footbridges (`road_bridges-chennai.json`). **The other nine are missing in the game**, and nobody can leave these islands on foot.

**Where the bridges stand.** At a station where the map shows one, the bridge stands there and not at the usual 60 m past the middle, if all its stairs land on platforms (PLACES). Tambaram got no bridge at all at
the usual place, because its islands are 300 m apart along the line; at the mapped place it has one with all its stairs. Moved from the mapped place, because the bridge hid a signal in the last 300 m:
Villupuram 45 m, Mambalam (both halves) 45 m, Singaperumal Koil 30 m, Chennai Park 45 m; Tambaram's stands 67 m aside, where both halves of every island are under its stairs and no mast comes up through one; Pallavaram's is mapped just past the platform's end and stands 33 m nearer.

Saint Thomas Mount's stands 9 m from its place, so that the middle of the platform is not under the stair. Egmore's stands at the mapped place, though platform 8 ends 15 m before that stair does.

**No second bridge.** Pallavaram's mapped footbridge (way 30747652) is no longer drawn: the station's own stands for it. Mambalam's lands on the main line's island since the tracks were laid anew, so it counts as
the stations' own and is not drawn either; the suburban station has its bridge 90 m from the middle. The other seven drawn from the map are other bridges, at least 45 m from the station's. Mambalam's main line station is one island now and has none.

**Signals.** The rule of docs/walking.md (no new bridge hides a signal for 20 m or more in its last 300 m) holds at every station here but Singaperumal Koil, where no place within 110 m of the mapped one does: SKL-S3 38 m, S2 42 m,
N2 28 m. `tools/check_station_walk_sight.gd -- --all` with `TRAIN_GAME_CHENNAI_LINE=1` lists all.

## Walked and looked at

- **Every station walked** with `tools/check_station_walk.gd` on the final tracks (30 December 2026, all 295 of the map with the switch on). Of the new ones everything is reached but three platform ends: Villupuram 8 (nobody can stand on its first
  15 m, where the next track comes up to it), Ponmalai 2 (last 29 m) and Chengalpattu 1 (its last 10 m are a strip .6 m wide). The tool also reports "platform 2 not reached" at the 14 one-island halts and Mambalam, because it goes round by the
  bridge that they do not have; one can walk straight across. Kinathukadavu 3, Dindigul 2 and `NCJ` 1 have ends that are not reached with the switch off either.
- **The track edges:** `tools/check_track_edges.gd -- --all`, both halves of the map with the switch on: no fault at 9,169 signals, boards and gates and 1.93 million plants, on the final tracks.
- **Seven suburban halts are one wide island in life, two platforms in the game:** Urappakkam, Pallavaram, Meenambakkam, Saint Thomas Mount, Guindy, Mambalam, Kodambakkam. Their tracks lie 18 to 23 m apart, and the game makes two
  platforms back to back with 7 to 12 m between. The way out used to lead over the tracks to a building beyond another line; `station_walk_front.gd` now leaves out a way that crosses a track, so they have no way to the street
  but none over the rails either. (The rule holds everywhere; on the older lines no way was lost by it.)

## To look at on the main PC

`look.gd --at=<code>` with `TRAIN_GAME_CHENNAI_LINE=1`, a camera on or over the platforms.

| Place | What should be there |
|---|---|
| Mambalam (MBM and XMBM) | two wide islands under roofs, four tracks; houses clear of the tracks; the suburban bridge 90 m from the middle; no way off the main line's island |
| Kodambakkam (MKK), north and south end | the tracks laid anew, houses and trees beside them |
| Guduvancheri (GI) | platform 3 on its west side; platform 1 narrowing over 16 m beside the next track |
| Chengalpattu 1, north end | the floor narrows to a strip beside the ladder, no slab over its rails |
| Villupuram 8, its low end | no floor for the first 12 m; the bridge without a mast in its stair |
| Beach 6 | the platform tapers over 208 m, no roof or bench over the next track |
| Egmore | the station's bridge: half its stair hangs beside platform 8, which ends 15 m before it |
| Tambaram | the bridge over nine platforms, 260 m from the middle |
| Kattangulathur | the building beyond the third line, not on it |
| Urappakkam or Guindy | two platforms back to back with a gap of 7 to 12 m where life has one wide island: how bad does it look? |

## The floors end where the next track begins

**These rules hold only with the line switched on** (`station_platform_bands.gd` `chennai()`); without it every platform is as in R137. They are general, and would mend the same faults on older lines: with the line on they also take
0.4 m off the last 2 m of floor at Tuticorin 1, keep things off a floor that is not there at Tuticorin 1, Tirunelveli 1 and Chengannur 2, and put the nameboards right where a road has an island on each side (`DAVM` platform 1).
To have them always, let `chennai()` return true.

- **Islands** (`station_platform_civil.gd` `width_at`): past the end of the road opposite, the track it runs on into now counts. The slab lay up to 4.8 m past the coping at Chengalpattu 1 (144 m long), Trichy 2 (56 m) and Guduvancheri 4 (18 m).
  At the last metres of Chengalpattu 1 (north end) and Ponmalai 2 the floor is then too narrow to stand on.
- **Outer platforms** (`game/platform_cut_table_chennai.gd`, made by `tools/bake_platform_cuts.gd`): the game asks the station's own roads only, so a track of another line was not seen. Now cut at Ponmalai 2 (92 m), Kattangulathur 1 and 2,
  Guduvancheri 1 (16 m) and Beach 6 (208 m). No shed, bench, wall or waiting passenger stands where the floor is cut. (Mambalam 1 and Guduvancheri 3 had no room at all: they had their platforms on the wrong side, mended in the map.)
- **No floor at all** on the first 12 m of Villupuram 8, where the next track has come up to it.
- **On an older line, not changed:** Madurai platform 5 lies 2.3 m past the coping over 28 m (`bake_platform_cuts.gd -- --list` shows it).
- **Station buildings keep off other lines' tracks** (`game/station_building_places.gd`, with the switch on only): Kattangulathur's stood on the third line and is 7 m further out. `station_precinct_plan.gd` itself is unchanged, since the
  heights of the roads are fingerprinted with it.

## Other rules that this line brought to light (with the switch on only, too)

- **Nameboards:** a road with an island on each side has a board on each; the drawing took two of the three for one and set it between them. The walker's map now has the legs where they are drawn (`platform_navigation.gd` `_board_legs`): all of them,
  but those where no way past would be left.
- **Shed roofs** follow the coping where it bends between two of the roof's sections (Beach 7).

## The floor behind the outer platforms

`tools/bake_platform_backs.gd -- --chennai` writes `game/platform_back_table_chennai.gd` and the list below. For these stations it reads roads (as the game lays them), waters, houses and
platform outlines from the game's own tiles, and leaves out the paths on the platforms themselves, which are not drawn. 136 platforms at 70 stations have it, 67.5 of their 88.0 km deeper. To correct a width: `tools/platform_widths.json`, as for the others.

**The older lines have a gap here.** Without `--chennai` the tool reads `data/routes/kerala_coast/tiles` alone, but the stations of the lines that came later have their roads, houses and outlines in tiles of
their own (kerala_north, kerala_inland, kerala_dindigul and so on). A run on all tiles (29 December 2026, nothing written) changes 185 of the 342 rows. Examples: at Idappally (IPL) platform 4 the floor
lies 1.1 m deep where a mapped road (way 798506776) runs for 183 m; Ambaturai (ABI) has a surveyed outline 5.7 m wide and the table has a guess of 5.1; 19 platforms in all have an outline that is not used.
A part of the difference is mapped footpaths on the platforms (Madurai), which are not drawn and should not count. **Not changed**: it is today's table, for the main PC to decide.

<!-- list -->

| Station | Platform | Width m | From | Deeper over |
|---|---|---|---|---|
| PUG Punggudi | 2 | 6.6 | survey | 92 % |
| TVNL Tiruvennainallur Road | 2 | 5.6 | survey | 93 % |
| VDM Vadamadurai | 1 | 4.9 | guess | 82 % |
| VDM Vadamadurai | 3 | 4.9 | guess | 90 % |
| AYR Ayyalur | 1 | 4.1 | guess | 0 % |
| AYR Ayyalur | 2 | 4.1 | guess | 0 % |
| KFC Kalpattichatram | 3 | 5.3 | guess | 94 % |
| KFC Kalpattichatram | 4 | 5.3 | guess | 86 % |
| VPJ Vaiyampatti | 3 | 4.7 | guess | 66 % |
| VPJ Vaiyampatti | 4 | 4.7 | guess | 86 % |
| CII Chettiyapatti | 1 | 4.1 | guess | 0 % |
| CII Chettiyapatti | 2 | 4.1 | guess | 0 % |
| MPA Manaparai | 3 | 5.8 | guess | 86 % |
| SMDM Samudram | 1 | 4.8 | guess | 90 % |
| SMDM Samudram | 2 | 4.8 | guess | 95 % |
| KLS Kolatur | 1 | 5.3 | guess | 85 % |
| PUG Punggudi | 4 | 5.1 | guess | 26 % |
| TPJ Tiruchchirappalli Junction | 7 | 6.1 | guess | 77 % |
| TPJ Tiruchchirappalli Junction | 10 | 6.1 | guess | 93 % |
| GOC Ponmalai (Golden Rock) | 4 | 6.4 | guess | 75 % |
| TPTN Tiruchchirappalli Town | 1 | 4.8 | guess | 82 % |
| TPTN Tiruchchirappalli Town | 2 | 4.8 | guess | 85 % |
| SRGM Srirangam | 3 | 5.2 | guess | 75 % |
| SRGM Srirangam | 4 | 5.2 | guess | 84 % |
| UKV Uttamar Kovil | 1 | 4.8 | guess | 64 % |
| UKV Uttamar Kovil | 2 | 4.8 | guess | 69 % |
| BXS Pichchandar Kovil | 1 | 4.8 | guess | 81 % |
| BXS Pichchandar Kovil | 2 | 4.8 | guess | 85 % |
| VLDE Valadi | 3 | 4.8 | guess | 94 % |
| VLDE Valadi | 4 | 4.8 | guess | 86 % |
| KTTR Kattur | 1 | 4.1 | guess | 0 % |
| KTTR Kattur | 2 | 4.1 | guess | 0 % |
| PMB Pullampadi | 3 | 4.6 | guess | 94 % |
| PMB Pullampadi | 4 | 4.6 | guess | 86 % |
| KKPM Kallakkudi Palanganatham | 2 | 5.6 | guess | 94 % |
| KKPM Kallakkudi Palanganatham | 5 | 5.6 | guess | 86 % |
| KLGM Kallagam | 3 | 5.2 | guess | 86 % |
| KLGM Kallagam | 4 | 5.2 | guess | 94 % |
| SLTH Sillakkudi | 3 | 5.0 | guess | 92 % |
| SLTH Sillakkudi | 5 | 5.0 | guess | 86 % |
| ALU Ariyalur | 7 | 5.6 | guess | 83 % |
| OTK Ottakovil | 3 | 4.7 | guess | 94 % |
| OTK Ottakovil | 4 | 4.7 | guess | 86 % |
| VER Vellur | 1 | 4.7 | guess | 84 % |
| VER Vellur | 2 | 4.7 | guess | 88 % |
| SNDI Sendurai | 3 | 4.9 | guess | 94 % |
| SNDI Sendurai | 4 | 4.9 | guess | 86 % |
| MTUR Mathur | 3 | 5.3 | guess | 94 % |
| MTUR Mathur | 5 | 5.3 | guess | 86 % |
| ICHG Ichchangadu Halt | 1 | 4.9 | guess | 94 % |
| ICHG Ichchangadu Halt | 2 | 4.9 | guess | 98 % |
| ICG Ichchangadu | 3 | 5.0 | guess | 86 % |
| ICG Ichchangadu | 4 | 5.0 | guess | 94 % |
| PNDM Pennadam | 1 | 4.1 | guess | 0 % |
| PNDM Pennadam | 2 | 4.1 | guess | 0 % |
| TLNR Talanallur | 1 | 4.9 | guess | 81 % |
| TLNR Talanallur | 3 | 4.9 | guess | 89 % |
| VRT Vriddhachalam Town | 1 | 4.4 | guess | 76 % |
| VRT Vriddhachalam Town | 2 | 4.4 | guess | 83 % |
| VRI Vriddhachalam Junction | 2 | 6.4 | guess | 94 % |
| VRI Vriddhachalam Junction | 5 | 6.4 | guess | 93 % |
| PVN Pavunur | 3 | 4.8 | guess | 94 % |
| PVN Pavunur | 4 | 4.8 | guess | 86 % |
| ULU Ulundurpet | 3 | 4.5 | guess | 94 % |
| ULU Ulundurpet | 4 | 4.5 | guess | 86 % |
| PRKL Parikkal | 3 | 5.2 | guess | 94 % |
| PRKL Parikkal | 4 | 5.2 | guess | 86 % |
| TVNL Tiruvennainallur Road | 1 | 5.3 | guess | 83 % |
| KDMD Kandambakkam | 3 | 5.2 | guess | 94 % |
| KDMD Kandambakkam | 4 | 5.2 | guess | 86 % |
| VM Viluppuram Junction | 1 | 5.9 | guess | 75 % |
| VM Viluppuram Junction | 5 | 5.9 | guess | 68 % |
| VM Viluppuram Junction | 6 | 5.9 | guess | 72 % |
| KRMG Kumaramangalam | 1 | 4.9 | guess | 76 % |
| KRMG Kumaramangalam | 2 | 4.9 | guess | 87 % |
| TPE Tiruchchirappalli Palakarai | 1 | 4.6 | guess | 65 % |
| TPE Tiruchchirappalli Palakarai | 2 | 4.6 | guess | 70 % |
| MCJ Manjattidal | 1 | 5.1 | guess | 87 % |
| MCJ Manjattidal | 2 | 5.1 | guess | 93 % |
| MKSP Mukhasa Parur | 1 | 5.2 | guess | 94 % |
| MKSP Mukhasa Parur | 2 | 5.2 | guess | 87 % |
| UMG Uttangalmangalam | 1 | 5.0 | guess | 94 % |
| UMG Uttangalmangalam | 2 | 5.0 | guess | 87 % |
| SXR Serndanur | 1 | 5.3 | guess | 87 % |
| SXR Serndanur | 2 | 5.3 | guess | 94 % |
| VKM Venkatesapuram | 1 | 4.8 | guess | 78 % |
| VKM Venkatesapuram | 2 | 4.8 | guess | 86 % |
| VRA Valavanur | 1 | 4.9 | guess | 79 % |
| VRA Valavanur | 2 | 4.9 | guess | 87 % |
| MYP Mundiyampakkam | 5 | 5.3 | guess | 86 % |
| MYP Mundiyampakkam | 6 | 5.3 | guess | 94 % |
| VVN Vikravandi | 3 | 5.3 | guess | 91 % |
| VVN Vikravandi | 4 | 5.3 | guess | 87 % |
| PEI Perani | 3 | 4.5 | guess | 94 % |
| PEI Perani | 4 | 4.5 | guess | 86 % |
| NMO Nedimolyanur | 1 | 4.9 | guess | 94 % |
| NMO Nedimolyanur | 2 | 4.9 | guess | 98 % |
| MTL Mailam | 3 | 4.6 | guess | 91 % |
| MTL Mailam | 4 | 4.6 | guess | 82 % |
| TMV Tindivanam | 1 | 5.3 | guess | 82 % |
| TMV Tindivanam | 3 | 5.3 | guess | 89 % |
| PCLM Panchalam | 1 | 4.2 | guess | 0 % |
| PCLM Panchalam | 2 | 4.2 | guess | 0 % |
| OLA Olakur | 4 | 4.9 | guess | 91 % |
| OLA Olakur | 5 | 4.9 | guess | 84 % |
| KSGL Karasangal | 1 | 4.9 | guess | 91 % |
| KSGL Karasangal | 2 | 4.9 | guess | 95 % |
| TZD Tozhuppedu | 1 | 4.2 | guess | 0 % |
| TZD Tozhuppedu | 2 | 4.2 | guess | 0 % |
| ACK Acharapakkam | 1 | 4.9 | guess | 93 % |
| ACK Acharapakkam | 2 | 4.9 | guess | 98 % |
| MLMR Melmaruvattur | 1 | 5.8 | guess | 86 % |
| PQM Pakkam | 1 | 4.5 | guess | 85 % |
| PQM Pakkam | 2 | 4.5 | guess | 90 % |
| MMK Madurantakam | 3 | 4.6 | guess | 84 % |
| MMK Madurantakam | 4 | 4.6 | guess | 92 % |
| KGZ Karunguzhi | 3 | 5.3 | guess | 94 % |
| KGZ Karunguzhi | 4 | 5.3 | guess | 83 % |
| PTM Padalam | 1 | 4.6 | guess | 93 % |
| PTM Padalam | 2 | 4.6 | guess | 90 % |
| OV Otivakkam | 1 | 4.1 | guess | 0 % |
| OV Otivakkam | 2 | 4.1 | guess | 0 % |
| TRX Tirumani | 1 | 4.3 | guess | 86 % |
| TRX Tirumani | 2 | 4.3 | guess | 90 % |
| CGL Chengalpattu Junction | 4 | 6.3 | guess | 62 % |
| SKL Singaperumal Koil | 1 | 5.1 | guess | 85 % |
| SKL Singaperumal Koil | 2 | 5.1 | guess | 87 % |
| SKL Singaperumal Koil | 3 | 5.1 | guess | 79 % |
| SKL Singaperumal Koil | 4 | 5.1 | guess | 60 % |
| SKL Singaperumal Koil | 4 | 5.1 | guess | 79 % |
| GI Guduvancheri | 2 | 5.8 | guess | 85 % |
| GI Guduvancheri | 3 | 5.8 | guess | 94 % |
| UPM Urappakkam | 1 | 4.4 | guess | 74 % |
| UPM Urappakkam | 2 | 4.4 | guess | 87 % |
| TBM Tambaram | 5 | 6.2 | guess | 77 % |
| MSB Chennai Beach | 2 | 6.4 | guess | 69 % |
| RDY Reddipalayam | 1 | 5.2 | guess | 84 % |
| RDY Reddipalayam | 2 | 5.2 | guess | 91 % |
| PV Pallavaram | 1 | 4.8 | guess | 85 % |
| PV Pallavaram | 2 | 4.8 | guess | 81 % |
| MN Meenambakkam | 1 | 4.8 | guess | 87 % |
| MN Meenambakkam | 2 | 4.8 | guess | 83 % |
| STM Saint Thomas Mount | 1 | 4.9 | guess | 87 % |
| STM Saint Thomas Mount | 2 | 4.9 | guess | 84 % |
| GDY Guindy | 1 | 4.6 | guess | 58 % |
| GDY Guindy | 2 | 4.6 | guess | 73 % |
| XMBM Mambalam | 1 | 4.9 | guess | 53 % |
| XMBM Mambalam | 2 | 4.9 | guess | 68 % |
| MKK Kodambakkam | 1 | 4.9 | guess | 46 % |
| MKK Kodambakkam | 2 | 4.9 | guess | 69 % |
| MPK Chennai Park | 1 | 4.1 | guess | 0 % |
