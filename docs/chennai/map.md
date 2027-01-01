# The railway into Chennai: map and first stage (agent `map`, from 29 December 2026)

Branch `next/chn-map`, cut from 68681b78. **Status: survey done; stage 1 is laid from Tamaraipadi to Chennai Beach (section 6), without scenery, sheds or a timetable.**
Everything new is behind one switch that is OFF.

## 1. Sources

| What | Source | Date | Licence |
|---|---|---|---|
| Tracks, stations, platforms, bridges, crossings | OpenStreetMap, Geofabrik `southern-zone-261001.osm.pbf` (sha256 7b4ce805...02b3), already on this PC | 1 October 2026 | ODbL 1.0, (c) OpenStreetMap contributors |
| Ground heights | SRTM GL1 (NASA/USGS), tiles N10E079, N11E078-079, N12E077-080, N13E078-080 from OpenTopography's public store, `https://opentopography.s3.sdsc.edu/raster/SRTM_GL1/SRTM_GL1_srtm/<tile>.tif`, 92 MB, fetched 29 December 2026 | 2000 | public domain |

N10E080 and N11E080 do not exist (sea). Tiles, with `SHA256SUMS`: `C:\w\appdata\chn-map\work\srtm`, not in the repository.
The OSM extract covers Chennai to Gummidipoondi; nothing newer was needed.

Made again with `tools/maps/chennai_survey.py extract`, then `survey` (1 minute). All figures below are in `docs/chennai/survey.json`:
per station the kilometre, position, tracks, platforms, English and mapped Tamil/Hindi name; per line the track counts, bridges, curves.

## 2. Size

Lengths on the ground, along the mapped track. "Track km" counts running tracks only (no loops, no yards).

| Line | km | Stations | Track km | Level crossings | Bridges |
|---|---|---|---|---|---|
| **Stage 1: Tamaraipadi - Trichy - Villupuram - Chengalpattu - Egmore - Beach** (all pairs) | 424.6 | 88 | 957 | 153 | 70 |
| MRTS Chintadripet - Velachery (Beach - Chintadripet, about 3.5 km, lies beside stage 1) | 15.9 | 15 | 32 | 0 | all viaduct |
| Chengalpattu - Kanchipuram - Arakkonam | 68.8 | 12 | 82 | 42 | 13 |
| Moore Market - Gummidipoondi | 49.2 | 17 | 145 | 18 | 8 |
| Chennai Central - Arakkonam - Katpadi - Salem - Erode - Coimbatore | 494.0 | 97 | 1106 | 112 | 251 |

Today's railway, counted from the game's own line files: 1,333 km, 2,184 track km, 194 stations. **Stage 1 alone adds about a third in length and
over 40 % in track; all five lines add 80 % in length and roughly double the track.** (A station on two lines is counted twice; level crossings and
bridges are counted as mapped, so a count is a lower limit. Bridges on the west line include many culverts.)

## 3. Tracks side by side, stage 1

Kilometres from Tamaraipadi. Dindigul is 8.5 km further south.

| From - to | Running tracks | What they are |
|---|---|---|
| 0 - 363.5 | 2 | double line. 19.9 - 23.2: the two tracks run apart, by up to 1.6 km (the other one is 5.0 km long against 3.3). 261.7 - 262.3, at Villupuram: apart by 57 m |
| 82.7 - 89.5 (Trichy Jn - Ponmalai) | 3 | the chord line pair and a single line beside it |
| 363.5 - 395 (Chengalpattu - Tambaram) | **3** | **three tracks, not four.** The map's own names, west to east: line 3, line 1, line 2. Lines 1 and 2 carry the suburban trains in the map |
| 395 - 419.3 (Tambaram - Egmore) | 4 | west pair suburban, east pair main line |
| 419.3 - 422 (Egmore - Park) | 4 | suburban pair west, main pair east |
| 422 - 424.6 (Park Town - Fort - Beach) | 6 | suburban pair, main pair, then the MRTS pair east |

So the track-mark "four tracks from Chengalpattu" of the task is not what is on the ground. The third line has no pair to belong to: engine.md has a
parallel line with one track worked both ways for it.

Tightest curves on stage 1: 202 m at Trichy (km 84.6), 214, 239 and 282 m between Park and Beach (422 - 423), 279 m at Chengalpattu (365.2),
366 m at Villupuram (261.5). Seven under 400 m, 49 from 400 to 800 m.
Longest bridges: Kollidam 907 m, Palar 711 m, Kaveri 605 m, Ponnaiyar 574 m, Vellar 425 m.
**No track of stage 1 carries a speed limit in the map.** Line speeds must come from published sources (agent `lines`).

## 4. Junctions of stage 1

"Leaves" is metres after the station's point, northward positive. The kilometre is from the junction to the first station on the branch.

| Junction | Branch | Leaves | Side | First station | Double? |
|---|---|---|---|---|---|
| Tiruchchirappalli | Thanjavur | +506 | right (east) | Manjattidal 6.4 km | yes |
| | Pudukkottai, Karaikkudi | -1,322 | right | Kumaramangalam 13.3 km | no |
| | Karur, Erode | +599 | left (west) | Trichy Palakarai 1.8 km | no |
| Vriddhachalam | Salem | +1,431 | left | Mukhasa Parur 22 km | no |
| | Neyveli, Cuddalore Port | in the station | right, see below | Uttangalmangalam 14.4 km | no |
| Villupuram | Cuddalore, Mayiladuthurai | -1,925 | right | Serndanur 8.2 km | no |
| | Puducherry | -535 | right | Valavanur 9.0 km | no |
| | Tiruvannamalai, Katpadi | +994 | left | Venkatesapuram 8.2 km | no |
| Chengalpattu | Kanchipuram, Arakkonam | +743 | left | Reddipalayam 4.9 km | no |
| Chennai Beach | Royapuram, Basin Bridge, Gudur | in the station | straight on | Royapuram 2.6 km | yes |

The Cuddalore branch leaves Vriddhachalam's roads inside the station; the survey's "side" for such a branch means nothing. The station has to be laid
whole from the map in any case.

## 5. What the map cannot tell, and scale

- Platforms are mapped at 31 of the 88 stations only. Elsewhere platform lengths and road use need another source or the game's standard.
- Tamil names are mapped for 44 of 88 stations, Hindi for 9. For the others agent `lines` gives the usual Tamil name as a draft; both are in
  `official_km.json`, marked. The drafts must be checked before boards are shown.
- **Scale.** The game's plan is UTM zone 43, true at Kerala. It draws the chord line 0.23 % too long on average, 0.36 % at Chennai: 1.0 km over
  stage 1. A distance shown to the player would be that much too long. Kilometre posts can be right (they are data); the plan is not corrected.

### The map against the official kilometres

Official figures: `docs/chennai/lines.md` part A1 (agent `lines`, 3ff50614). Station by station in `docs/chennai/official_km.json`.

- Tamaraipadi - Beach: **424.57 km mapped, 424.44 official.** At the 67 stations with an official figure to two decimals the two differ by
  0.12 km on average, 0.40 at most (Palavanthangal). No station is out of place. A shift of 0.1 - 0.2 km that stays the same over many stations
  comes from where "Beach" is measured.
- **Trichy - Dindigul, 92.61 km by chainage but 94.31 in the Kavach list: both are right.** Between Ayyalur and Kalpattichatram the second track runs on
  its own way and is 4,974 m long against 3,272 m, 1.70 km more, which is exactly the difference. The map measures 92.66 by the short track.
- Three rounded official figures are off by 0.4 - 0.6 km against the map: Ponmalai (337, mapped 337.56), Melmaruvathur (95, 95.43), Punggudi (349, 349.40).
  The map is followed.
- Ichchangadu Halt, "not mapped" in lines.md, is in the map (code ICHG, 241.01). Meppuliyur and Mandurai are not, nor are the closed stations.
- Tirumani, Karasangal, Panchalam and Nedimolyanur are mapped but marked closed in the IRFCA guide. They will be laid as halts without booked calls.

## 6. Building stage 1

A line may be 380 km long at most, so stage 1 is two line files, cut at Villupuram: `villupuram` (Tamaraipadi - Villupuram, about 262 km) and a second to
Chennai Beach (about 163 km). Both are made by `tools/maps/chennai_line.py` with line A's tools.

**The switch** is `Kerala.chennai_line`, off by default and in every railway tests build; `TRAIN_GAME_CHENNAI_LINE=1` turns it on. It needs line A.
Off, the railway is today's to the bit: `tools/railway_digest.gd` hashes every node, track, switch, signal, depot, station and the scenery data, and
its output was the same before any change to `sim/` and after (with portals and without). The branch of agent `engine` has a tool for the same purpose
(`tools/railway_print.gd`); one of the two can go when the branches meet.

**The join at Tamaraipadi** (junction kind `continues`, `_continue_line`): Tamaraipadi's two running lines go on, Down as Down and Up as Up, 60 m past its
last points, where the new line's axis begins; its portal is then not built. Line A's file is not changed. **With the switch on, the trains of today's
timetable booked to the portal `@TMP` have nowhere to end: the line needs a timetable of its own before it can be on.**

**Slots** (400 km each on the chainage axis): 23 `villupuram`, 24 its split Ayyalur - Kalpattichatram, 25 third line, 26 - 33 the branches. Slot 22 is taken by line A's
Vadipatti - Kodaikanal Road split (`line_overrides/`), which the line files do not show; a test now holds every axis to a slot of its own.

### Tiruchchirappalli Jn and Ponmalai, laid whole

- Trichy: 11 tracks, 10 crossovers, all 8 mapped platform faces. Roads 1 (through), 2 - 8 and 10 with a platform, 9 without. The game numbers its roads by itself.
- Every platform road takes a train of 24 coaches (532 to 708 m between signals).
- **All turns the research asks for work**: between any two of chord, Thanjavur and Karur, and Dindigul - Pudukkottai, each by two roads or more.
- **Karur line**: two legs, one from platform 1, one from the Down main by which platforms 1A, 2 and 3 reach it. On the map they meet 773 m out, where the line
  has turned 63 degrees; here they meet 121 m sooner, so the second leg lies up to about 5 m off the map there.
- **Third running line** Trichy - Ponmalai: worked both ways (assumed; the map gives no direction). At Trichy it is reached from the five easternmost roads (game roads 4, 5, 8, 9, 10) only, as mapped.
- **Not built**: the single curve from the Thanjavur side to the chord north of Ponmalai, and the track Ponmalai - Palakkarai by which goods trains pass Trichy; goods
  yard, workshop and sheds.
- Ponmalai's platforms are not on the map: 3 assumed.
- The sharpest running curve is 177 m; 175 m is broad gauge's least. Line A's rule of 200 m would have moved Trichy's throats up to 37 m off the map.

### Tiruchchirappalli - Villupuram, with Vriddhachalam Jn and Villupuram Jn laid whole

- **Vriddhachalam**: 8 roads, 4 of them with a platform. No platform is on the map; Wikipedia counts four, and the tracks leave room for two islands (assumed).
- **The map has no link at all there between the Down and the Up side**, yet trains Chennai - Salem, Chennai - Cuddalore and Salem - Cuddalore (16529/30) turn
  there (`lines.md` A3). **Six crossovers are therefore assumed**: a pair between the running lines at each end, and before the Salem line leaves one from the Up
  to the Down line and one from the Up line to the Cuddalore line beside it. Where they really lie is not known.
- **Villupuram**: 8 roads, all 7 mapped platform faces. Turns between any two of chord, Cuddalore and Puducherry, and Chennai - Katpadi, each by two platform roads or more.
  The Up main is the straight pair by platforms 1 and 2 (assumed; the map tags a road 57 m aside as main). Two mapped diamonds are laid as double slips. The Katpadi
  line's turnout lies 20 m earlier than mapped. One short road (4) is left out. Tracks lie up to 13 m off the map at the Katpadi turnout, elsewhere 3 m at most.
- **Room at platforms.** A turnout used to block a flat 70 m of the road beside it. Where a mapped platform reaches into that, the distance is now taken from where the two
  tracks are 4.9 m apart, or, where a crossover leads away from the platform,
  20 m before its points (new field `standing` of a plan: nothing runs over them without running over that road). `station_plan(as_apart=True)`, these lines only. Nothing of the
  interlocking changes: it measures close tracks itself (`sim/track_fouling.gd`). The longest train, an LHB express of 548.6 m, is what the tests ask every platform road of the big stations to hold.
- The two running lines are held on their own mapped tracks; Trichy - Villupuram comes out within 1 km of the official 177.53 km.
- `END_GAP` in the builder is doubled more than 262 km from the origin, where single precision is half as fine; the railway with the switch off is the same with and without that.

**Checked** (29 December, before the engine branch came in): 10 of 10 tests of `tests/test_chennai_line.gd`: 19 trains through and round every portal, Trichy, Vriddhachalam and Villupuram,
none stuck; no turn over the limits (1 degree on running lines, 1.5 at points), no running curve under 170 m. 61 of 61 tests of lines A and B, kinks, berths and close tracks. Switch off: the 24
fingerprints of `tools/railway_digest.gd` are the ones of 68681b78.

### Villupuram - Chengalpattu - Tambaram, with the third line

Built 29 December. File `chennai` (slot 34, 29 stations), the third line in three files (slots 39 - 41), the Arakkonam branch to its first station with a portal (slot 38). `villupuram`
brings `chennai` in as a companion, and `chennai` its own: companions of companions are loaded now (`kerala_coast.gd`; no older line has any).

- **Chengalpattu**: 9 tracks, 7 of its 8 platform roads (the eighth reaches nothing at its south end on the map). Tambaram - Arakkonam turns there both ways. Road 7 takes 539 m, 10 m less than the longest express.
- **Third line** Chengalpattu - Singaperumal Koil - Guduvancheri - Tambaram, west of the pair, one track worked both ways, reached at each of the four stations. The dispatcher sends an express round a
  stopping EMU over it by itself, in either direction (tested). At Tambaram it leads into the westernmost road (game road 11) and on into the suburban pair, as mapped; it does **not** reach the express platforms.
- **Tambaram**: 11 tracks, 10 roads, 9 mapped crossovers (7 until the yards were laid, see there). One road (3) is left out: it reaches nothing at its south end on the map.
- Kattangulathur's goods loop is laid, with its real length. Kilambakkam (built, not open) is left out; it stands 36.65 km from Beach.
- Halts from Chengalpattu on have roads of 320 m, the length of the mapped platforms and a little more.
- **Singaperumal Koil's loop leaves 439 m between points on the Up line; an express is 549 m.** The game already lets such a train stand back over its own points, but only on a line without a platform. A
  station's file can now say `stands_back` of a road with one (`sim/berth_clearance.gd`); no older station does, and trains that call are held to the platform as before.

Checked with this piece: line tests 14 of 14 (an express each way Tamaraipadi - Tambaram's end, expresses passing EMUs over the third line both ways, trains turning at Chengalpattu and Tambaram, no kink
over the limits, room for the longest train); neighbouring tests 78 of 78. **With the switch off:** 24 of 24 fingerprints of the railway, its whole print, and ten minutes of the 08:30 traffic (122 trains) are equal
to those before. Not run: the full suite and the recorded day.

An engine limit met here: a halt with `starters` and a road shorter than the train holds that train back one signal early (`dispatch_planner.gd`), so the shared stretch has halts without starters.

### Tambaram - Egmore - Beach, with the suburban pair

Built 29 December. `chennai` now ends 3 km beyond Beach in a portal towards Royapuram (32 stations, 163.37 km). The suburban pair is a file of its own, `beach_suburban` (slot 42, 26.1 km, 16 stations), beside it.

- **Main pair:** from Tambaram on the Up line is followed way by way, and is the axis. Only Mambalam (an island), Egmore and Beach are stations on it; no booked train calls at the others. Automatic signals at most
  500 m apart (assumed) on both pairs.
- **The fourth track Egmore - Beach** (open since 1 March 2026) is drawn in the map with loose ends, and between Fort and Beach on top of the track beside it. It is joined up and laid 4.6 m beside that one.
- **Egmore**: the express yard whole, 9 roads as in life. Roads 1, 2, 3, 6, 7 and 9 take trains from either side and send them either way (1, 2, 3, 6 and 9 the longest express; 7 holds 545 m).
  4, 5 and 8 are bays of 350 - 380 m (all nine roads of the station hold an EMU): on the map their lead leaves the southbound line south of every crossover, so a train can start there but none can arrive the right way round. **Nothing should be booked to end on them.** No points to the suburban pair, as mapped.
- **Beach**: both pairs in one station with 6 roads. Suburban trains turn on roads 6, 7 and 9 (each reaches both suburban tracks) over the points just south of them; road 4 is a bay for southbound trains of the main pair;
  1 and 2 lead through to Royapuram. From the main pair a train can go back by either pair (road 1); a train from the suburban pair can only go back on it. Road numbers are the game's, not the platform numbers.
  - **Road 9 is the real platform 1.** It is way 1529861878, drawn as a siding, 414 m long, along the western edge of the big platform outline; it leaves the same points as roads 6 and 7. The platform edges from the west then fit the published use
    (`suburban.md` 5.4): 1 = road 9 (27 southbound trains start there), 2 = road 7, 3 = road 4 or 6 (48 start), 4 and 5 = roads 1 and 2 (through trains, trains to the west and north), 6 and up the MRTS. That an empty rake comes to platform 1 from the yard,
    and that this road ends at buffers, is on record: [DT Next, 24 April 2022](https://www.dtnext.in/amp/story/news/chennai/city/2022/04/24/electric-train-loses-control-crashed-on-a-platform-in-chennai-beach-station),
    [Deccan Herald](https://www.deccanherald.com/india/empty-emu-train-overshoots-buffer-end-of-platform-no-injuries-1103545.html).
  - **Road 4 can only be left.** On the map it is the end of the fourth track (way 1529861874) and joined to nothing else; published trains start from the real platform 3 and none arrives there. No link was added. How a rake gets there in life is not published.
    A train may start there in the game (it appears on the road), none may be booked to end there.
  - **Towards Royapuram** the map has a third, electrified track beside the pair ("siding", way 9102545509) and goods sidings, but no siding for passenger rakes. The portal behind Beach stands for all of it.
- **Suburban pair:** each track at its own mapped distance, an island between them at every station, 270 - 380 m long. `XMBM` and `XMS` are its parts of Mambalam and Egmore (own codes, since a code names one station).
  Park has platforms on both sides of the Up side's track, as `suburban.md` says. TBMS is Tambaram Sanatorium's real code.
- **Pairs meet only at Tambaram and Beach** (tested).
- **At Tambaram the third line leads to the western road and the suburban pair only**, as mapped. A train booked to Egmore cannot come from it, so the dispatcher uses the third line for it as far as Guduvancheri and no further, and
  southbound not before Guduvancheri. Nothing had to be told to it: a route from which the next call is not reached is never set (tested both ways).
- 50 km/h through Tambaram's yard (assumed, from the coordinator).

**Lines side by side keep 4.3 m.** Between stations the game's Down track runs at one distance from the Up track, while the mapped one wanders by some metres. Beside it the third line and the suburban pair, laid exactly as mapped,
came as near as 0 - 3 m in 20 places, and two trains near Chengalpattu then waited for each other for good. Now they stand as mapped except where that would be nearer than 4.3 m; there they swing west by as much as is missing:
  - Third line Chengalpattu - Singaperumal Koil (km from its south end, and by how much at most): 2.8-3.1 km 1.1 m, 3.2-3.7 km 8.3 m.
  - Singaperumal Koil - Guduvancheri (km from its south end, and by how much at most): 2.7-3.1 km 5.0 m, 5.8-6.4 km 7.7 m, 6.5-6.9 km 2.4 m.
  - Guduvancheri - Tambaram (km from its south end, and by how much at most): 0.1 km 0.6 m, 1.3-1.8 km 6.6 m, 1.9-2.4 km 4.6 m, 3.4-3.6 km 0.7 m, 6.3-6.8 km 1.6 m, 8.7-9.3 km 1.8 m.
  - Suburban pair, both tracks together (km from its south end, and by how much at most): 0.5-1.6 km 2.0 m, 3.2-4.1 km 1.3 m, 4.2-4.5 km 2.0 m, 8.6-8.8 km 0.6 m, 11.1-11.6 km 2.6 m, 13.4-14.4 km 2.9 m, 15.4-17.0 km 5.0 m, 19.4-19.8 km 1.6 m, 20.0-20.2 km 0.8 m, 21.1-21.5 km 1.4 m, 23.1-23.3 km 1.8 m, 25.2-25.4 km 1.6 m, 25.9-26.1 km 0.7 m.

Two platform roads at Chengalpattu (5 and 6) and two bays at Egmore (4 and 5), drawn 3.4 and 3.6 m apart, are laid 4.6 m apart. And where two roads come together before their points, the signals now stand back to where
a waiting train is clear of the other road (Egmore 2 and 3: 133 m in the south, 141 and 298 m in the north; Beach 4: 529 m, behind the crossover it lies across: an EMU has room there, nothing longer). They count a track as clear from 4.1 m on, enough for two EMUs, and stand 8 m farther: before, an EMU on road 2 at Egmore
would have shut road 3, and one on 6 road 9 (measured by `emu`). The longest express (548.6 m) still stands on 1, 2, 3, 6 and 9.

**Inside the stations they keep 4.3 m too** (`widen` and `ends_apart` in `chennai_line.py`). The new EMU is 3.66 m wide and two of them need 3.96 m between track centres. Where two tracks of a station laid whole run side by side
for 20 m and more at less than 4.3 m, both are moved apart, by 0.1 to 0.9 m each, and the curves are eased again. Points, crossovers and platforms stay on their places. Metres are from the station point, north positive:
  - Tambaram: roads 1 and 7 all along the platform, -126 to 119 m (3.73 -> 4.30 m apart, 0.3 m each); 7 and 8, -296 to -271 m; 10 and 11, 528 to 638 m (0.4 and 0.8 m).
  - Egmore: roads 4 and 5, -293 to -143 m (3.70 -> 4.30); 2 and 3, -298 to -158 m and 492 to 872 m (0.5 m each); 1 and 6, -327 to -277 m (0.6 and 0.9 m); the Up and Down line where they leave for Beach (3.93 -> 4.30, the Down line, over 150 m).
  - Beach: the lines into roads 1, 4, 6 and 7 between -985 and -245 m (at most 1 m); on the curve before the station 4.35 m, because trains swing out there; the suburban pair's last 60 m before the station (0.4 m).
  - Chengalpattu: roads 1 and 4, 5 and 3, 1 and 2 in the south (-794 to -439 m), 2 and 6, 1 and 2 in the north (571 to 774 m), 0.2 m each. Guduvancheri: roads 2 and 3, -596 to -556 m; the third line's first 60 m and the last 150 m before it (0.4 m).
  - The same rule holds at Tiruchchirappalli (roads 1 and 7, 8 and 9, 2 and 4, 4 and 5), Vriddhachalam (1 and 3, 6 and 7, 5 and 6, 3 and 4) and Villupuram (1 and 5): 0.1 to 0.7 m each.

What is still nearer than 3.96 m on the new lines lies at points or in a yard: the third line at Ponmalai where it leaves its points
(3.73 m, 55 m); Chengalpattu roads 1 and 4 and Vriddhachalam roads 7 and 8 for the first 15 m (3.90, 3.85 m); the ends of yard tracks for 10 to 17 m (Beach siding 3.87 m, Egmore yard 3.75 m, Tambaram coaching yard 3.87 m). The fouling list
holds them all, so no train is let in beside another there. No curve is sharper than before (0 places over the game's limit).

**Level crossings under platforms.** A platform the map does not draw is assumed 600 m long, 300 m to each side of the station point (320 m for a halt north of Chengalpattu). At 24 places a mapped level crossing lay under one. Of all these stations
the map draws the platform only at Manaparai (MPA) and Punggudi (PUG); no published length was found. In life a platform does not lie across a road, so the station is moved along until its platform ends up to 12 m before the crossing, to the side where
the map has the station point. The length is kept: expresses are 549 m long and call at some of them. Moved (north positive):
  - Dindigul to Villupuram: Vadamadurai +18 m, Ayyalur -129, Manaparai -31 (its mapped platform reached to 4 m before the crossing), Samudram +155, Kolatur -175, Tiruchchirappalli Town -162, Uttamar Kovil -100, Kattur +155, Pullampadi +85, Ichchangadu +252, Pennadam +91.
  - Villupuram to Tambaram: Perani -22 m, Nedimolyanur -147, Otivakkam +238, Karunguzhi +29, Padalam -191, Karasangal +213, Tirumani +238 (some of these are closed halts); and Perungalattur +14, which stood 298 m from one.
Left as they are: PUG (its mapped platform, 460 m, does reach over the crossing at 214 m); Vaiyampatti (VPJ: crossings at -364 and +219 m leave 583 m, too little for 600); MCJ, TPE and VKM, the last stations of short branches that end there in the game (not looked into).

### Standing clear: the sweep of the whole line

Two faults were looked for from Tamaraipadi to Beach, with the branches and yards. 1: a train that stands at a platform or waits at a signal lies in a place where another track comes too close, by the list for ordinary trains or the one for
suburban EMUs, so that it shuts that track for as long as it stands. 2: points that count farther than the signal before them stands, so that a waiting train holds them. `test_trains_stand_and_wait_clear_of_every_other_track` holds the result; it fails on
the tracks of 63b05601.

**Mended:**
- Villupuram roads 7 and 8 (2.7 m apart over 68 m) by moving both, at most 1.3 m; the south signals of 3, 8 and 9 8 - 15 m back.
- Signals set back: Punggudi road 1 (286 and 290 m from the road's ends), Mundiyampakkam road 2 (295), Olakur road 2 (252): a train at the main line's signal stood across the way into a loop. Vriddhachalam roads 2, 3, 4, 6, 7 and 8 (5 - 35 m), Trichy 1, 4, 5, 6, 7 and 8 (1 - 8 m), Egmore road 6 (0.5 m).
- Yard signals: Egmore's roads 2, 5 and 6, Tambaram's shed roads 4 and 5, both sidings at Beach, Chengalpattu's. The lengths in the table below are the new ones.
- Two sets of shed points at Trichy (below).

**Known, and left:**

| Where | Why |
|---|---|
| Trichy roads 1 and 7 | so on the map: road 1 has no platform and joins 7 beside platform 1. The game takes one train between them |
| Ayyalur - Kalpattichatram, two crossings of the Up and the Down line | the two lines cross on the map; only running trains, which wait for each other in turn |
| Trichy, the third line's block of 347 m beside the shed way `RU` | an express does not fit clear of it; while a train waits there the shed way is shut |
| Beach roads 4 and 7 | only for a train of express length; EMU roads |
| Only beside a suburban EMU: Egmore's yard 1/4, 2/5, 3/4 and 6/8; Tambaram's coaching yard 1/2; Olakur and Melmaruvattur 2/3; the third line at Trichy | no suburban EMU comes there, or not to both roads |

**Villupuram's track `VM_TM4_2` beside roads 1 and 5** is not named in the list of close tracks, though the slow search of `test_track_fouling.gd` reports it: that track ends 2.8 m before the two roads begin, 3 m beside them. It is no gap. A train at its end is on road 2 or 3 as well, or bound
for one of them, and those are in the list. Tried with standing trains and with routes, both ways round: nobody is let in, and without the list they are. All close places of the whole map were compared with both lists; the only others are three such ends
in the list for wide trains (Trichy roads 4/5 and 4/8, Dindigul's crossovers M3 and M7), and there two EMU coaches do not touch:
0.35 - 0.58 m between the bodies at Trichy, 0.26 m at Dindigul (`test_two_wide_trains_have_room_where_a_track_ends`). A wide train standing exactly at the end does not stop a route over the other track; one that is 3 m over it does. No suburban EMU gets to either place.

**Roads that come together before their points for more than 100 m** (Olakur 2/4, Punggudi 1/4, Egmore 2/3): natural, and no train stands there. They are named in `test_track_fouling.gd`.

### Mambalam, Kodambakkam, Guduvancheri

Found by `scenery`'s question about two platforms without room, and by laying every track of the new line beside the map's. **Mambalam and Kodambakkam were laid wrong**, as the only places where one running track lay on another's place:
- **Mambalam**: the express pair ran one track too far west for 1.3 km, on the suburban Up track, pushed the suburban pair off its place and left the eastern express track as a loop (road 3). The map has four tracks: the suburban pair round a wide island, the express pair round a narrow one.
  An aerial picture (looked at only) shows the two roofed islands; [Wikipedia](https://en.wikipedia.org/wiki/Mambalam_railway_station) gives 4 tracks and 4 platforms, 3 and 4 for expresses. It is laid whole now: road 1 towards Egmore, road 2 from it, no road 3, no crossovers, so nothing overtakes there.
- **Kodambakkam**: the map leaves a gap of 57 m in the eastern express track. The trace went round by a siding, 9 m to the east, for 850 m, and the Down track lay on the Up's place. The gap is joined.
- **Guduvancheri**: the loop (road 3) had its platform on the east, where the next track is 4.4 - 6 m away. The aerial picture shows a wide roofed island west of it. Road 4's western face went to the east side of road 1. Five faces, as [published](https://en.wikipedia.org/wiki/Guduvancheri_railway_station).

`test_every_platform_has_room_beside_it` holds these.

### Yards and sheds

Laid 29 December, with the same switch, off by default. `yards` in the line file, made by `yards()` in `tools/maps/chennai_line.py` from the mapped ways; built by `_yard` and `_shunt_yard` like the depots of lines A and B.

**What is there.** OpenStreetMap has the tracks, and at Tambaram two sheds ("Tambaram EMU Car shed", 46 - 218 m north of the station point, and a workshop at 844 - 1,129 m) **west** of the line. `suburban.md` puts them north-east;
aerial pictures (looked at only, nothing taken from them) show the shed's label and many standing EMUs west, and the coaching depot with its washing plant east. The map was followed.

| Yard | Roads | Usable length (m) | EMUs | Expresses of 549 m | Reached from (the game's road numbers) |
|---|---|---|---|---|---|
| Egmore coaching yard, 0.7 - 1.6 km south, east of the line | 8 | 603, 598, 585, 487, 588, 413, 411, 351 | - | 4, and 4 shorter rakes | all nine roads, after changing ends |
| Tambaram EMU shed, west | 9 | 307, 311, 306, 307, 326, 647, 616, 563, 512 | 9 | - | 10 and 11, after changing ends; straight on from Chengalpattu |
| Tambaram coaching yard, east | 4 and a neck of 610 | 588, 589, 609, 610 | - | 4 | 2, 4 and 6, through the neck |
| Beach siding, between the pairs | 1 | 308 | 1 | - | 6, 7 and 9, after changing ends |
| Beach western siding | 1 | 466 | 1 | - | 9, after changing ends |
| Chengalpattu siding, south | 1 | 373 | 1 | - | 5 and 6, straight on |
| **Together** | **24** | | **12** | **8, and 4 shorter** | |

**The game keeps one rake a road.** Three roads of the EMU shed are long enough for two (12 instead of 9 there).

**Roads left out** (tracks mapped, not laid):
- Egmore: 4 short roads that are reached only from the yard's south end.
- Tambaram west: 12 (11 workshop roads reached only from the north ladder, and one 1 m from road 1), 2 necks, and the way out at the north end.
- Tambaram east: 7 (a loop of 221 m, four stubs of about 95 m, two sidings) and a second neck.
- Beach: the 4 of the MRTS. The yards at Royapuram are for goods, locomotives and a printing works, not for passenger rakes.
- Chengalpattu: 3 (380, 327 and 364 m).

**Too small for the real day**, by `suburban.md` and `lines.md`; how many rakes really stand where is not published:

| | needed in life (worked out: first in, first out) | room here |
|---|---|---|
| EMUs as the day begins | 31 at least: Tambaram 12, Chengalpattu 7, Beach 6, Arakkonam 3, three others 1 each | 12: Tambaram 9, Beach 2, Chengalpattu 1; and road 9 at Beach, where one can stand |
| Expresses, Egmore | at most 13 - 14 at once (14:35, trains of all days together), none at midnight | 8, of which 4 of full length |
| Expresses, Tambaram | at most 14 at once (12:50; 8 with the daily trains alone), 2 at midnight | 4 |

The rest must stand in platforms or have its next train (`forms`). No road was added that is not on the map.

**How rakes go in and out** (`sim/yard_turn.gd`, `sim/shunt.gd`, `sim/depot_workings.gd`; only where a station has such a yard, so no older line is touched, and no rule names a place):
- A rake that has ended goes to a yard for its own kind of stock (`stock` in the line file: `emu`, `hauled+sets`, `units`; `yard_turn.kind` says which a rake is), to the free road the fewest other platforms and kinds of stock can use, and of those the shortest that holds it (an EMU on Beach's road 9 leaves the siding that road 7 needs), changing ends at its platform where the yard lies behind it. A road from which it can do so is preferred.
- A rake that starts comes out of the yard, changes ends at the platform and leaves on time (new; the older yards had only the way through a neck or straight out).
- Where the station has no yard for it, or none free, it runs empty to the nearest yard, changing ends at up to two platforms on the way. **An EMU that ends at Egmore has only one such way: by Beach road 1 and Tambaram road 10 or 11, 34 km.** Better to give it a train back.
- It waits up to 15 minutes for a neck in use before it makes such a run.
- **When no yard road is free, or the only free one is more than 100 km off** (`REACH`): it stands in its platform while no train is booked onto that road within 20 minutes; with a far yard only while two other
  platform roads there are free. When the road is needed it goes to the nearest platform road that nobody needs for an hour and a half: at a station with a yard, or on a loop of a station with four roads or more, never one of the last two
  free roads there and at most 100 km away. If there is none either, it runs to the far yard as before. It looks again every ten minutes (far: every hour) and at once when a yard road within reach falls free.
- An empty rake that only passes a platform does not wait there for the time its own slow timing gives it (it was timed at 36 km/h and stood up to 132 minutes; Villupuram - Egmore took 266).
- A starting rake takes the shortest free road that holds it, long ones among them; it does not look ahead to rakes that are due. If none is free five minutes before it leaves, it begins at its platform.
- A rake stops 7 m from a buffer, as before. The room at a buffer end is now counted with the same 7 m, so a rake that fills its road counts as put away (a Humsafar of 475 m on Egmore's road 4 never did and shut the yard).
  Only for yards with `buffer_stops` in the line file, so the older ones take and refuse the rakes they always did; there the fault remains for a rake that leaves less than about 12 m.

**Two trains that waited for each other over the third line** (Singaperumal Koil, 140 minutes in a trial of the Friday plan). An express stood on road 4 at its signal and wanted the third line; an empty MEMU came off that line, found
road 4 taken and could have gone round by the crossover, but the express counted as standing on its points. The points of the crossovers added at Singaperumal Koil and Guduvancheri had the builder's flat 195 m; the signals stand 80 and 95 m
before them. They now count from where the two tracks are 4.9 m apart (52 to 117 m), and each signal stands 10 m farther back than that (`points_clear` in `tools/maps/chennai_line.py`). No rule was loosened: close tracks are still
measured (`sim/track_fouling.gd`). Two sets of shed points at Trichy had the same fault (60 m before points that counted 195 m) and count 60 m now, enough: the ways are 5.3 m apart there. 28 signals on the older lines have it too. Whether trains ever jam there was not looked into; not touched.

**Two faults of the piece before (8980bbb5), found here and put right:**
- At Beach's south end the western suburban track followed the siding, up to 7.5 m west of its mapped place over 440 m. Now within 0.5 m.
- At Tambaram game road 8 had no platform though it is the real platform 4, and roads 10 and 11 had platforms across the shed's points, 11 on the wrong side. They follow the mapped outlines now, and two more mapped crossovers are laid.

**A rake sent aside, and the road the dispatcher refused it** (30 December, after `2911040b`; found by `timetable`, evening of plan hG).
The empty rake of 56112 had to leave Villupuram road 5 at 02:09. Mundiyampakkam's road 5, the loop on its own side, held another rake
that had been sent aside (`L392`, Tambaram-Villupuram), so the yard rule took road 6, free and long enough, but on the other
line's side. The dispatcher lets no train end there (`Turnround.ends_on`: the road must lead on along its own line), so the rake stood
at the home signal for good, three expresses behind it. The length named in its status was that of road 1, which has no platform.
On the other days road 5 was free.
- A rake is sent only to a road that passes the dispatcher's own two questions, room and way out, for the way it comes in (`_may_end`).
- Held outside the station it was sent to, it goes on to another, or to a depot when there is none: after 2 minutes when no road there
  that it may end on is free, after 10 in any case (`aside_held`, asked once a second in `service_lifecycle.update`).
- The same evening carried on from its state of 02:00: the rake changes ends and stands at Parikkal road 3 (25 km), the longest wait to
  04:30 is 3.9 min (before: 45 min and stopped at 03:16), the three expresses wait 6 s at most.
- With the line off no yard has exit signals (`turn_starts` is empty) and none of this runs.
- Not solved: a rake that stands on a platform road until its yard has room still stands there; only the plan can spare it that.
- No pause in play: the signals before a road are found back along the tracks from it, not among all signals of the map, the cheap
  question comes before the distances, and what the stations with a yard and the two with a fan junction ask of the tracks is worked
  out before play (`yard_turn.warm`, 34 ms of loading). The longest choice of 5,076 (every platform road, both ways, three kinds of
  stock) takes 4.5 ms, before 40 ms; the choices and all 1,692 ways in are the same.

### Assumed, not on the map

To be looked at together. Each is needed for trains that really run; where the points really lie is not known.

| Where | What | Why |
|---|---|---|
| Vriddhachalam | 6 crossovers: a pair between the running lines at each end; one from the Up to the Down line and one to the Cuddalore line before the Salem line leaves | the map joins the Down and the Up side nowhere, and trains turn there between Salem, Cuddalore and Chennai |
| Singaperumal Koil | 8 crossovers: at each end a pair between the running lines and a pair between Down and third line. The northern ones lie 720 - 1,250 m out so that an express has room | the third line is of no use without; the map has only the goods loop's points there |
| Guduvancheri | 8 crossovers, the same | the same |
| Third lines (Ponmalai, Chengalpattu - Tambaram) | worked both ways | the map gives no direction |
| Signals, Chengalpattu - Tambaram | automatic, at most 500 m apart | automatic signals are published for this stretch, their spacing is not |
| Signals, Tambaram - Beach, both pairs | the same | the same |
| Egmore, north end | 2 crossovers between the two main tracks, 560 - 755 m out | the new fourth track is joined to the older one nowhere on the map; with them trains from and to Beach use all six through roads |
| Beach, north end | the Up line from Royapuram straight on into road 2 (169 m), and a link from there to the Down line | the map leads both through a siding drawn on top of the Down line |
| Beach | which face lies at which of the three western roads | the map has one outline round all three |
| Chengalpattu roads 5 and 6, Egmore bays 4 and 5 | 4.3 - 4.6 m apart | mapped 3.4 and 3.6 m apart: too near for two trains |
| Signals at roads that come together before their points | stood back until a waiting train is clear of the next road | no signal is mapped |
| Chromepet | an island between the suburban tracks | none is mapped |
| Tambaram | 50 km/h in the yard; two turnouts of the last crossover 20 and 27 m nearer than mapped | no published figure; else the suburban pair would swing 3 m too sharply before its first platform |
| Egmore, south end | a crossover between the two running lines, 535 - 627 m south (92 m long) | on the map the coaching yard is reached from bays 4, 5 and 8 only; with it from all nine roads |
| Egmore coaching yard | the three eastern roads joined to the way in over 30 m | the map leaves their north end loose, 97 m from that way and heading for it |
| Tambaram, south end | a crossover between the two running lines, 575 - 665 m south (90 m long) | without it no train from the south that ends there comes to roads 2, 4 and 6, the only ones that lead to the coaching yard |
| Yards | every road is a dead end, also the ones the map joins at both ends; 15 km/h; exit signals where a waiting rake is clear of the next track | the game's yards are so; no speed or signal is mapped |
| Yards | tracks bend at 115 m and more and leave their points without a corner: at most 2.4 m off the map | drawn on the map as straight pieces that meet at up to 17 degrees |
| Tambaram coaching yard | the roads leave the neck 30 m farther on than mapped | the same |
| Beach | two of the points before roads 6, 7 and 9 lie 14.5 and 22 m from their place on the map; the western siding joins road 9 70 m farther on | the map draws a double turnout and links of 11 and 14 degrees |
| Kodambakkam | 57 m of the eastern express track | the map's way ends short of its next piece |
| Guduvancheri | five platform faces, their sides from an aerial picture | none is mapped |
| Yards | an EMU changes ends in 5 minutes, a locomotive runs round in 15 | the game's usual times |
| Which rakes a yard takes | Tambaram's shed and Beach: suburban EMUs. Egmore's and Tambaram's coaching yards: hauled rakes, MEMUs and Vande Bharats. Chengalpattu: all that run without a locomotive | by length and wires. The sheds for EMUs and the coaching yards for expresses are published; no source was found for MEMUs |
| Vande Bharat 20627/28 | stands at Egmore by night | its maintenance is at Chennai Central by a Railway Board circular (CC 300/2024, seen only as an excerpt); that yard is not on this map |
| Wires in the yards | over every road | the map says nothing road by road |
| Potheri, Urapakkam, Vandalur | an island platform between the two tracks of the pair | none is mapped; the mapped ones on this stretch are so, and `suburban.md` says it of Vandalur |
| Kattangulathur | a platform on the outer side of each track | none is mapped; the tracks leave no room between them |
| Ponmalai, Vriddhachalam | 3 and 4 platforms | none is mapped |

**Against `suburban.md` 1.6:** between Chengalpattu + 1.2 km and Tambaram the map has 14 joints, all of goods loops on the pair; no crossover between lines 1, 2 and 3 at any station. And at Egmore no joint between
the suburban pair and the main yard: pairs change only at Tambaram and Beach (settled with the coordinator).

### The dispatcher where two pairs run side by side

`sim/side_line.gd` `other_pair`, asked in `priority_dispatch.gd` beside `_ways_part`: a train is not held at a station for a faster one behind it when the two go on by different pairs, that is when the next call of just one of them is on
a double line with `parallel`. No railway without such a line is touched (it returns at once). Without it an EMU for the suburban pair stood up to 17 minutes at Tambaram for an express to Egmore (tested; the test fails without the rule).

### The traffic trial

`tools/chennai_trial.gd`: made-up trains at the published density (`suburban.md` 2.3) on the real track, Chengalpattu - Beach; no train is a real one. Expresses are assumed, more than really run in the EMUs' peak.

Trains start from the half hour after the trial begins, so that rakes have time to come out of the yards. Nothing is taken away by the trial any more. `--yards=off` runs it without the yards, `--forms=off|all|emu` says which
rakes go out again as another train, `--starts=free` books no fixed starting roads, `--fast=70` books the fast EMUs at 70 km/h instead of the all-stations 40.

**The peak, two hours of departures, the same 48 trains each time (29 December, one run each):**

| | never arrived | sent away over the map | worst late at the end, minutes: all stations to the city / from it | Tambaram EMUs to / from | fast EMUs | expresses to / from |
|---|---|---|---|---|---|---|
| rakes stay, 11 form another train | **19** | 12 | - | - | - | - |
| rakes stay, none does | **31** | 11 | - | - | - | - |
| **rakes work to the yards**, none forms another | 0 | 9 | 32.2 / -3.1 | 26.0 / 6.7 | -2.3 | 1.3 / 7.2 |
| yards, starting roads free | 0 | 11 | 41.8 / -0.8 | 29.1 / 4.0 | -0.2 | 5.0 / 7.2 |
| yards, fast EMUs at 70 km/h | 0 | 10 | 30.4 / -0.3 | 31.4 / 15.4 | 13.7 | 6.4 / 5.7 |
| yards, both | 0 | 10 | 26.6 / 5.0 | 20.7 / 22.5 | 9.4 | 8.4 / 5.6 |
| **yards, EMUs go out again** (8 do) | 0 | 7 | 9.5 / -3.1 | 10.4 / 1.6 | -2.7 | 1.2 / 18.8 |
| the same with both | 0 | 7 | 9.1 / -3.2 | 7.7 / 1.7 | 13.0 | 8.0 / 5.5 |
| **with Beach's road 9 and western siding**, EMUs go out again | 0 | 6 | 11.5 / -3.1 | 9.0 / 1.6 | -4.1 | 1.2 / 18.8 |
| with them, no rake goes out again | 0 | 8 | 46.5 / -3.1 | 47.6 / 1.1 | 1.6 | 1.3 / 5.7 |

Middle values: Tambaram EMUs to the city 9.7 minutes with the yards alone, 1.9 with free starting roads, 12.5 with fast EMUs at 70, 1.6 when EMUs go out again; all stations to the city 16.9, 17.1, 28.7, 8.9. Unsafe events: none in any run.

- **The yards cured the jam.** Without them the trains queue behind full platforms from Egmore back past Mambalam.
- **The starting roads and the fast EMUs' booking were not what made the worst delays**, as these notes said before. Free roads help the middle, not the worst; a tighter booking of the fast EMUs only makes them count as late and hold others more.
  One run each: differences of a few minutes may be chance.
- **Beach's third turning road** halves the wait before Beach when EMUs go out again (31 to 15 minutes in all; Tambaram EMUs to the city 1.6 to 0.1 minutes late in the middle).
  Where no rake goes out again it does not help the worst (47.6 minutes instead of 26.0): every EMU road at Beach and Tambaram is then taken, and rakes stand on roads 6, 7 and 9 for want of a yard road, up to 20 minutes and more.
- **What held the peak before was Beach**: two roads (6 and 7) turn every suburban train, and a rake stands there 5 minutes to change ends besides unloading. Trains waited 99 minutes in all before Beach, 31 when EMUs go out again.

**The yards are far too small, and the game hides it.** Ten minutes after it was stabled the game takes a rake off the map, and it lets one appear on any free yard road when a train starts. Counted as if neither happened:

| | roads | rakes that must stand there as the trial begins | with EMUs going out again |
|---|---|---|---|
| Beach siding | 1 | 10 | 9 |
| Tambaram EMU shed | 9 | 12 | 9 (11 at most later) |
| Chengalpattu siding | 1 | 10 | 12 |
| Egmore coaching yard | 8 | 4 (8 at most later) | 4 (7 at most later) |

And 12 trains (6 with EMUs going out again) began on their platform out of no yard, 6 of them expresses that come from beyond Chengalpattu in life. The trial has no trains before 08:05, so more rakes stand at the ends at its beginning than would on a real morning.

**Sent away**: with no yard road free or kept for it, a rake ran empty to Tiruchchirappalli or Madurai, 200 km and more: 5 of the 9 were Chengalpattu EMUs. No real rake would.

13 - 17 trains used the third line. No express or fast train got onto the suburban pair with passengers; empty EMUs do on their way to the shed. Queues elsewhere: Guindy to Tambaram and Guduvancheri towards the city 32 - 38 minutes in all, where slower trains stand for a faster one behind.

**Friday of `timetable`'s plan** (step 4's code, plan of 29 December; trains that touch the new line, those under way put in where they are; an hour or half an hour run on at the end):

| | Trains | Most at once | Worst late | Over 15 min | Unsafe events |
|---|---|---|---|---|---|
| 15:00 - 23:59 | 145 | 46 | 13 min (E49008 at Tambaram) | 0 | 0 |
| 04:30 - 10:30 | 104 | 42 | 1 min | 0 | 0 |

No rake was sent to a far yard. Egmore's yard: MEMUs 66046 and 66052 on road 8, 20628 on road 6, the Humsafar in and out of road 4. Two EMUs that ended at Beach and Tambaram stood there because the sheds were full, and kept nobody waiting.
The two trains that had jammed at Singaperumal Koil went through. This is the new line alone: the rest of the railway was empty.

The same two runs on the final tracks (30 December; one train moved from Mambalam's old road 3 to road 1): the same figures, 46 and 42 trains at once, worst 13 and 1 minutes, none over 15, nothing unsafe.

**With the switch off nothing changed**: the railway's digest, ten minutes and nine single hours of the recorded day are equal to the last bit. The line tests (37), `test_chennai_emu`, `test_wide_trains`, `test_fouling`, `test_track_fouling` (also on the whole map with the line on) and `test_full_terminus` pass. The full suite and the whole recorded day were not run here.

`sim/side_line.gd` is the version of `next/chennai` (its tables are finished before other threads see them).

**Quiet hours** (run with 8980bbb5, before the yards, rakes taken away after 40 s): 20 trains, all arrived, worst 30.7 minutes. Not run again.

**The rule `other_pair`** (peak of 8980bbb5): without it the worst for the Tambaram EMUs was 92.6 / 83.3 minutes instead of 53.9 / 22.5.

### Not there yet

- **A second look at the open line.** The Down track is laid at a fixed distance from the Up. Where the map's pair widens it is up to about 9 m off its place, and it is off by more than 2 m in many places. No other running track lies on its place there.
- **Stations not laid whole** have roads 1,040 m long whose ends are rebuilt. Ariyalur's outer roads (5, 6, 7) are up to 20, 43 and 48 m off at their south end: the map's loops are shorter.
- **The stub behind the Thanjavur branch's last station** (`TPE_END`) seems to lie one track too far east, over some 840 m.
- **Two rakes on one shed road.** An exit signal in the middle of each of the three long roads of Tambaram's shed would make room for 12 EMUs instead of 9, as data alone. As a rule for every depot it would need a change of the interlocking for an occupied road, and would change the recorded day.
- **The words "waiting for a reachable depot berth"** stand beside a rake that stands where it ended while its yards are full. The compiled core writes them anew every step; the rake does the right thing.
- Platforms at Kallakkudi Palanganatham (`KKPM`) road 4 and Ariyalur road 6 are 2.0 and 2.4 m wide: no more room to the next track.

- The yards hold 12 EMUs and 12 hauled rakes; the real day needs far more (above). A timetable needs a next train for most rakes (`forms`).
- Tambaram's and Beach's platform numbers: the game shows its road numbers.
- A timetable of its own with the switch on: line A's trains end at Tamaraipadi's portal, which is gone then.
- The full suite and the recorded day were run at 8980bbb5 by another agent (no failure from this code, the day the same); not since the yards.

### Names

- The map writes "Chengalpattu" with a slip; corrected. `ICHG` is the halt 2 km from Ichchangadu (`ICG`): "Ichchangadu Halt", as published with the code ICGH ([RailYatri](https://www.railyatri.in/stations/ichchangadu-halt-icgh), [erail](https://erail.in/ichchangadu-halt-icgh?view_mode=m)); the map's code is kept, the Tamil name is a draft.
- Kept as they are: Punggudi (so on Southern Railway's Trichy division map of 2024, seen as an excerpt) and Palavanthangal (so on the station's board; Wikipedia has Pazhavanthangal).
- Not settled, kept: Chennai Chetpet (board; lists have Chetpat, Wikipedia Chetput) and Nedimolyanur (lists have Nedi Mollyanur).

### Rules for the piece Chengalpattu - Beach (from the coordinator, with agents `lines` and `suburban`)

- Tambaram - Beach: suburban pair on the west and main pair on the east, **laid together** with all platforms, in agent `engine`'s form (the suburban pair a line of its own
  with `parallel`). Chengalpattu - Tambaram: a pair and a third track worked both ways, room kept for the fourth. No trains on the suburban pair in stage 1.
- Crossovers between the pairs only where the map has them: Beach (0.3 - 0.65 km south) and Tambaram (Egmore was named first and is taken back). Two counts on the map, this agent's and
  `suburban`'s, found none between Chetpet and Tambaram Sanatorium. None is to be added.
- Kilambakkam (36.65 km from Beach, island between lines 1 and 2 and a side platform) and Adambakkam (MRTS) stand built but not open: no stops.
- 110 km/h, 50 through Tambaram yard. A portal behind Beach (Royapuram).
- The MRTS is not laid. Its viaduct runs beside the line from Beach to Park Town and again 50 - 60 m north-east of St Thomas Mount: a thing for the scenery.
- Tamil names: OpenStreetMap's `name:ta` first; the ones marked * by the other agents are drafts.

## 7. Scenery, not made yet

Line A's scenery is 91 MB for about 300 km (terrain 72, elevation 19 and horizon 5 are its parts as noted when it was made) and took 14 minutes to make.
At the same rate stage 1 needs about **130 MB** and 20 minutes, all five lines about 320 MB. Chennai itself will be heavier: buildings and roads are
far denser than anywhere on today's map. That is an estimate from length alone.
