# Walking inside the train and on platforms

Press **E** on keyboard or **Y** with the default Xbox layout to get out of the
driver's or passenger's seat. Walk through the cab, machinery aisle, passenger
aisles and vestibules. Nearby seats and interior passages display an interaction
prompt. The WAP-7 has no passenger gangway: use a passenger camera preset to enter
its coaches, or step out onto a platform at a stop and board a coach doorway.
The Kerala route supports platform walking beside your assigned train.

Walk the whole length of a connected rake: gangways are crossed by simply
walking, and Vande Bharat saloon doors are opened and closed by hand (below).
On foot, D-pad Down/Up no longer jump-cuts between coaches that a gangway joins;
it only crosses gaps you cannot walk (a WAP-7 to its first coach). From a seat
or camera view, D-pad Down/Up still transfers to the next passenger carriage
toward the tail/loco, including while moving. You arrive standing, free to move with LS and look with RS.
AI drives whenever you get up or transfer to a carriage. Hold either vertical
D-pad direction to return to the loco standing; Y sits at the nearby controls,
then hold X to take over. Hold Left/Right to return directly to pilot, preserving AI.
The passenger-coach menu and keyboard presets remain available; press Y/E to stand
from those viewpoints. Left/right camera cycling includes exterior follow views only.

There is no walkable WAP end connection through the coupler. Use D-pad carriage
transfer, or stop beside a platform and use A/left click at the cab side door to
alight, walk along the platform, and board a passenger coach.

## Controls

| Action | Keyboard / mouse | Xbox |
| --- | --- | --- |
| Walk / strafe | WASD | Left stick |
| Look | Right-drag; direction stays on release | Right stick |
| Run | Hold Shift | L3 toggle |
| Crouch / stand | C | Camera & passengers menu |
| Sit in a passenger seat | E or left click | A interact |
| Stand / sit at nearby driver controls | E | Y |
| Use a private door / board / alight | Left click | A |
| Cross a passenger gangway | Keep walking | Keep walking |
| Open / close a VB saloon sliding door | Left click | A |
| Headlamp | L | RB |
| Dispatch / progress | 9 / F12 | View tap / hold |
| Return to pilot | 4 | Hold Left/Right D-pad |
| Return to loco standing | 4 then E | Hold Up/Down D-pad |
| Following exterior cameras | Camera menu | Left/Right D-pad |
| Next carriage toward loco / tail | PgUp / PgDn | Up/Down D-pad |
| External free camera | Tab, then pan to detach | Camera & passengers menu |

See [controllers.md](controllers.md) and the in-game Controller layout page for
driving, walking, camera and menu contexts. Standing and sitting preserve the
latched handle initially, but AI is responsible for operating it once you get up.
Triggers never take control on foot or from a passenger seat. Returning to the
driver's seat does not silently take over: hold X explicitly. Walking does not
pause the railway or the other services.

At a stand, walk up to an exterior door on the platform side and look toward it.
Use **A / left click** when **Step onto platform** appears. Walk along the
platform, face another doorway and use **Board coach…**. The train and dispatcher
keep running; AI may depart while you remain outside.
Boarding requires the train to be stopped beside you. Since 7 Dec 2026 stepping onto the
platform leaves you on no train, and **any** stopped train at your platform can be boarded:
you become its passenger with AI driving ([on-foot.md](on-foot.md)).

Station information TVs hang under the shelters: look at one and use **A / left
click** to open the interactive departure and arrival board
([station-boards.md](station-boards.md)).

Platform edges, columns, benches, signs and waiting passengers constrain walking.
Through roads without passenger faces cannot be used to alight. Exterior doorway
positions come from all 22 original Blender masters, including reversed VB cars.
Through roads without a platform cannot be walked on. The way from one platform to
another is below.

## The whole station on foot

Since December 2026 a person on foot can walk all of a station: each platform from
ramp to ramp, an island from edge to edge, the footbridge by every stair, and out
through a gate beside the station building to the paving at its front. Trains run
underneath as always. Keys and pad are the same as on a platform; stairs are walked
slower than the level (0.68 of the pace up, 0.8 down), and the view rises evenly, not
by steps. A stopped train is boarded from any platform or ramp you have walked to.
The panel at the top names the part you are on: FOOTBRIDGE, FOOT CROSSING, WAY OUT
or FORECOURT.

The buildings have no inside, so booking halls and waiting rooms stay closed.

**Foot crossing.** A small halt without a footbridge has a level way of concrete slabs
over the two tracks, past the foot of the ramps, with a board on each side (Malayalam,
or Tamil in Tamil Nadu, and English). The prompt warns when a train is due within
25 seconds. With less than 12 seconds left nobody steps onto a track. Somebody who is
still on it when a train is 3 seconds away steps off by themselves. A train standing
across the way closes it until it has gone.

**At night.** The tubes under the footbridge's roof and under each stair's roof light the
way for somebody within 45 m, and so do the lamp posts along the way out beside the building. A
lamp hangs under the bridge's deck over each platform. A halt's foot crossing has a lamp post at
each side where the platforms have lamps; elsewhere the torch (L) helps. All of them take their
light from the station's 48 lamps (`game/station_lighting.gd`), so the card draws no more lamps
than before; what they cost at Shoranur in the rain was lost in the noise (0.1 ms on the card).

**Saved games.** The save format is unchanged and can only name a place on a platform.
Saved on the bridge, the crossing or the forecourt, the game loads at the nearest place
on a platform. A saved place where something now stands moves beside it.

### Halts that got a footbridge

Every station with loops had a footbridge already. The 37 halts on plain double track
had nothing between their two platforms. Please correct any you know.

- **Shown on the open map (2):** Thiruvananthapuram Pettah (TVP), Valliyur (VLY).
- **A guess, because an express of the day calls there (14):** Punkunnam (PNQ), Divine
  Nagar (DINR), Iravipuram (IRP), Mayyanad (MYY), Kappil (KFI), Edavai (EVA),
  Chirayinkeezh (CRY), Kaniyapuram (KXP), Cheriyanad (CYN), Nanguneri (NNN), Sengulam
  (SGLM), Melappalaiyam (MP), Talaiyuthu (TAY), Kalligudi (KGD).

### Halts that got a foot crossing

- **The open map shows a path over the line (5):** Kaduturutti Halt (KDTY), Kumaranallur
  (KFQ), Kanjiramittam (KPTM), Ettimadai (ETMD), Munroturuttu (MQO). The map has the path
  part-way along the platforms; the game has it at the end of the ramps nearest to it.
- **A guess (16):** Mullurkara (MUC), Nellayi (NYI), Koratti Angadi (KRAN), Chovvara (CWR),
  Karuvatta (KVTA), Akathumuri (AMY), Perunguzhi (PGZ), Chottanikkara Road (KFE), Mankara
  (MNY), Tovalai (THX), Dalapatisamudram (DYS), Illavalengal (IVL), Nalli (NLL),
  Sivarakottai (SVK), Karupatti (KYR), Vellodu (VO).

To change one, edit its line in `game/station_walk_links.gd`; nothing else is needed but
`tools/prepare_railway.gd` (the overhead wire's masts keep clear of a bridge or crossing).

### Footbridges that hide a signal for a stretch

A look from the cab to a signal beyond the bridge meets a stair on a platform for some way.
Measured on 28 December 2026 from the bridge as it is drawn (stairs, rails, deck, roof), the
driver's eye 3 m over the rail, every 2 m from 600 m to 20 m before the signal. "Clear from":
nearer than this the signal is seen all the way.

Two were moved because of it, both new since R136 (`PLACES` in
`game/station_platform_civil.gd`):
- **Kadambur (KDU)**: platform 3 got a stair, and that hid KDU-S3 for 190 m. The bridge now
  stands on the other side of the station building, 60 m before the middle, its stairs running
  the other way. S3 is hidden for 36 m, from 598 to 564 m before it, and S1 for 26 m (196 m in
  R136).
- **Murukkampuzha (MQU)**: the station had no bridge, and the new one hides its six signals for 24
  to 46 m each. The stairs were turned round, so nothing nearer than 294 m is hidden: S1 is clear
  from 308 m, S2 from 406, S3 from 294, N1 from 398, N2 from 484, N3 from 388.

The rule, kept by `tests/test_station_walk.gd`: no new bridge or stair hides a signal for 20 m or
more within its last 300 m. Nine signals had 20 to 70 m there in R136 already. Six of them are
free of it since 29 December 2026: the bridge no longer stands at the usual 60 m from the
station's middle but at -60 m at Pattambi (PTB), -10 m at Walayar (WRA) and Kinathukadavu (CNV),
-20 m at Sholavandan (SDN), and 40 m with its stairs turned round at Palakkad Town (PGTN). What still hides a little there ends before the last 300 m:

| Station | Clear from, the nearest of its signals | Longest stretch hidden |
|---|---|---|
| Pattambi (PTB) | S2 314 m | 26 m |
| Walayar (WRA) | N3 318 m | 32 m (S1, clear from 374 m) |
| Sholavandan (SDN) | S3 362 m | 62 m (S1, clear from 370 m) |
| Palakkad Town (PGTN) | S2 302 m | 38 m (S1, clear from 352 m) |
| Kinathukadavu (CNV) | S3 332 m, N3 328 m | 22 m (S1, clear from 374 m) |

Three are left, all at Shoranur, where no place for the bridge frees them; they are as they were in
R136, within 4 m:

| Signal | Hidden | From ... to, before the signal | In R136 |
|---|---|---|---|
| SRR-N8 | 72 m | 276 to 206 m | 68 m |
| SRR-S6 | 66 m | 192 to 128 m, the nearest of all | 70 m |
| SRR-N6 | 30 m | 266 to 232 m | 30 m |

It is so in R136 too: 251 signals at 74 stations were hidden for more than 8 m there and about as many
now; for more than 60 m, 49 there and 38 now. The bridges of the 37 halts hide none.
Nearly always it is a stair that hides, not the deck, so a higher or lower signal head mends
nothing. What was tried on paper: the whole bridge 20, 40 or 60 m along the platforms (+ the way
its stairs go down, - the other way), and its stairs turned round.

| Signal | R136 | Now | Clear from | What would mend it |
|---|---|---|---|---|
| PUPR-S1 | 162 m | 120 m | 480 m | bridge 60 m back (-): none hidden; 40 m: 32 m left |
| MES-S1 | 160 m | 118 m | 482 m | bridge 60 m back: 56 m left; further back for all of it |
| TYT-N2 | 120 m | 54 m | 508 m | bridge 20 or 40 m on (+): none hidden |
| BRAM-S1, N2 | 138, 100 m | 102, 76 m | 402, 524 m | no one place: 60 m back leaves S1 46 m but N2 180 m; 40 m on frees N2 and gives S1 140 m. A repeating signal for S1 |
| SRR-N8 | 68 m | 72 m | 206 m | 60 m on: 48 m left, but S6 then 276 m. A repeating signal |
| SRR-S6 | 70 m | 66 m | 128 m | stairs turned round: 50 m left, N8 then 84 m. The nearest of all; look at this one first |
| STKT-S4 | 198 m | 228 m | 352 m | nothing tried does: 60 m back 162 m left. A repeating signal |
| MVLK-S3 | 194 m | 222 m | 334 m | the same: 60 m back 182 m left |
| VNB-S1 | 210 m | 208 m | 392 m | the same: 60 m back 170 m left |

Others over 60 m now, with "clear from" in brackets: GDN-S5 154 (322), SDN-S2
130 (462), POY-S3 130 (470), CIM-S2 110 (318), KTYM-S4 106 (342), GDN-N5 and N6 104 (494),
TRVL-S3 102 (498), MDU-S5 98 (298), DG-S3 98 (468), AROR-S1 90 (438), KTYM-S5 88 (282), PGT-N4 88
(368), TUVR-S2 84 (418), AMPA-N1 80 (432), PUM-N2 78 (468), TUVR-N2 76 (438), MAKM-S2 76 (520),
STKT-N4 76 (524), VPT-S4 74 (464), AWY-S2 72 (528), TMQ-S2 72 (528), AFK-S1 68 (354), KN-S1 66
(468), TMQ-S3 66 (310), ERN-S1 64 (534), EZP-S1 64 (402), NEM-N1 64 (446), LDY-S4 64 (532).
The stairs of side platforms stand nearer the rear edge than in R136, which makes a few longer
(STKT-S4, MVLK-S3, KTYM-S5, POY-S3 by 10 to 30 m) and 38 shorter.

An earlier list gave SRR-N8 340 m, TYT-N2 90 m, PUPR, MES and BRAM 86 m. That came from a rough
stand-in for the bridge that also took in walls near its stairs; the tool now uses the drawing.

### How it works

- `game/station_walk.gd` holds the surface of one station: floors and walls. It is made on
  a thread of its own when the player is first on foot there. No step is higher than 25 cm.
- The surface comes from the functions that draw the station. `station_walk_recorder.gd`
  stands in for the mesh builder and keeps what faces up as floor and what stands as wall.
- `game/station_walk_crossing.gd` is the foot crossing, `game/station_walk_front.gd` the way
  to the front, `game/station_walk_steps.gd` the footsteps. `game/platform_walk.gd` moves the
  walker; until the surface is ready it walks the platform face as before.
- `game/geographic_ohe_layout.gd` keeps the overhead wire's masts out of a footbridge where it
  really stands. It took every bridge to be 60 m from the station's middle; at Thrissur,
  Shoranur, Ollur and Kollam a mast came up through the floor or close beside it, and one at Walayar beside a road that has no stair.
- The legs of the yellow nameboards are in the way where they are drawn. Until 29 December the map had them at the platform's
  back edge: one walked through nearly every board and into legs that were not to be seen.
- An island that runs out between two tracks has floor only as far as `station_platform_civil.gd` `reach()` says
  ([platform-width.md](platform-width.md)). At Vanchi Maniyachchi P3/P4 it is .8 m wide; one passes the board's legs there.
- Houses of the open map that stood in a footbridge at eight stations are no longer drawn
  (`BUILDINGS_IN_THE_WAY`).

### How to check

- `tools/check_station_walk.gd` walks every station: both ends and ramps of each platform,
  every way across, the front and back (`--part=1/2`, `--stations=TCR,ERS`). Two halves side
  by side take 10 to 20 minutes. On 28 December 2026: 199 stations, 477 platform faces, every
  one reached; VRLR and VPT have no drawn front to walk to.
- `tools/check_station_walk_sight.gd` looks for signals hidden by the halts' bridges and
  crossings, and for road bridges and houses in them (`--all`: every station).
  On 28 December 2026 the 37 halts have none; with `--all` the list above, and at Varkala (VAK) the
  new deck's end is 20 cm inside the wall of a house on the map.
- `tools/look_walk.gd` takes pictures from eye height (`--at="walk:TCR:up;walk:TCR:deck"`);
  `--compare` measures the walked floor against the drawn meshes, `--marks` puts pegs on it.
- `tests/test_station_walk.gd`; it also reads every board of the ways: both languages, a glyph
  for each letter, inside its board and a centimetre before it.

R12 animates platform-side passenger doors during scheduled exchanges. Interior
doors and locomotive cab doors remain static artwork. Where a closed door or a
narrow doorway blocks the body, a prompt takes you through with a short fade.
Connected passenger gangways now support continuous walking without an interaction,
fade or viewpoint reset. ICF/LHB end doors are held open; the flexible floor
follows both moving coaches, including reversed VB cars. Private compartment and
WAP machinery doors retain their prompted transition. Jumping and clickable cab instruments are not
included. Cab controls remain available from the existing driving input/menu.

## Vande Bharat sliding doors

Each VB car has two touch-operated sliding glass doors between the saloon and the
vestibules (the DTC's second one is behind the driving cab). They start closed
and block you. Face one within about 1.5 m and use **A / left click**
("Touch to open sliding door"); the leaf slides into the bulkhead pocket in about
a second. Use it again to close it, but not while standing in the doorway. Doors
stay as you leave them for the rest of the session on that train; they are not
saved and do not move for animated passengers. WC doors are drawn closed again
(earlier builds erased them).

`game/passage_doors.gd` reads the doors from the baked passage boxes in
`walkways_open.json` and answers blocking/facing; `passenger_portals.gd` builds
the leaves; `train_walk.gd` keeps state, animation and the swept-step block.
`tools/check_walk_full_length.gd -- --fleet=vb16` (also `vb8`, `icf`, `lhb`)
walks a whole rake from the leading end with ordinary movement, opening every
door it is stopped by; run it windowed for screenshots in `.local/`.

## Gangway sound

Standing in the gangway between two coaches (`listening_space.gangway_weight`,
the last ~0.5 m before the coach join and the bridge itself) changes the mix on
top of the vestibule response:

| Stock | Own wheels/joints | Wind leak | Footplate clatter |
| --- | --- | --- | --- |
| ICF (open bellows) | about 2x the vestibule, up to 15 kHz | 40% of outside | full |
| LHB | about 1.65x, up to 12.5 kHz | 18% | 60% |
| VB (sealed) | about 1.3x, up to 10 kHz | 4% | 22% |

Joint clacks still come from every axle at its real distance, so mid-gangway you
hear the trailing bogie of one coach and the leading bogie of the next about
equally. Clatter reuses the original coach-rattle PCM (`coach_rattle/`, on the
Coach rattles mixer slider), faster and harder with speed and fired by body
jolts. The draught reuses the journey `rush` loop on the Train wind slider.
No new audio assets; the approved rolling/joint banks are unchanged.

## Implementation and source

`train_walk.gd` stores position inside the individual articulated vehicle. The
camera uses that car's interpolated transform, including reversed VB cars and
geographic origin shifts. The sound listener follows the walked position in the
same axle/joint coordinate system as seated views. No audio bank is regenerated.

`platform_navigation.gd` matches the geographic platform renderer in metre space;
the outside camera belongs to the platform, not to a moving car. It follows
floating-origin shifts. `platform_walk.gd` validates door side, platform extent,
speed, nearby standing clearance and boarding distance at interaction time.
`tools/blender/exterior_door_census.py` rebuilds `data/interiors/exterior_doors.json`
from hash-checked Blender masters in a separate background process.

`data/interiors/walkways.json` contains 8 cm floor and clearance grids for all
22 active detailed masters: WAP-7, fourteen ICF/LHB classes and seven VB car models.
`tools/blender/bake_interior_walkways.py` reads the pinned original masters in
background Blender, with embedded scripts disabled and source blob hashes checked.
It tests the evaluated visible geometry against a 16 cm body radius, 1.72 m
standing height and 1.08 m crouching height. Structural floors are two-sided,
including source slabs with reversed winding. LHB/ICF compartment side-door hints
come from the actual named door headers. Source hashes accompany each grid.

Runtime sweeps are shorter than one cell, block diagonal corner cuts and floor
steps over 21 cm, and slide along furniture. Disconnected room results are cached;
tiny isolated floor fragments cannot be standing or gangway destinations. Axial
room transitions join nearby clear spaces across the partition; lateral
compartment transitions require a source door header. Detailed meshes are not instantiated as triangle collision bodies. The 26 October
passage correction moves three LHB end partitions and one VB DTC accessible-room
assembly enough to admit the same 16 cm body radius. It preserves seats, stock
capacity, bogies and all pinned authoring masters. `passage_clearance.py` applies
the identical translation to rendered vertices and the bake.

`walkways_open.json` adds source-derived door openings and supported gangway floors
with a centered 4 cm grid (2 cm for the tight ICF 1A approach). All 21 passenger
models have a connected saloon-to-gangway path. Unconnected ends retain their
closed profile and a visible barrier; WAP couplers cannot be walked through. The
sound listener and footstep distance continue across the bridge. Open passage
profiles are rebuilt with the same command plus `-- --open-passages`.

Rebuild with background Blender after downloading the pinned source masters using
the existing coach/VB/WAP source tools:

```powershell
& .local/blender/blender-5.2.1-windows-x64/blender.exe --background --factory-startup --python tools/blender/bake_interior_walkways.py
```

The JSON is explicitly included in the Windows export preset. Tests cover wall
sweeps, corners, floor steps, crouch clearance, all model profiles, seat standing
space, WAP machinery access and compartment door metadata. The native integration
harness uses `tools/check_walking_playable.gd -- --fleet=icf` (also `lhb`, `vb8`,
`vb16`; `--kerala` checks the default geographic scenario) to check the actual camera, sound listener, seating, controller contexts
and coach transitions. The current control scheme is covered by check_controller_qol.gd.

## Playtest

R12 adds seated and boarding passengers. Occupied seats cannot be selected for
sitting. Passenger doors animate during scheduled Kerala stops, and traction
waits for the exchange to finish. Dynamic NPCs do not physically block the player.
See [Passengers](passengers.md) for behaviour, controls and remaining limits.

1. In the starting WAP-7, press Y/E, turn around, and approach the machinery door.
   Use A/left-click at the prompt. Return through it and sit back down with Y/E.
2. Tap X to enable AI (standing also enables it), enter the first/middle/last
   passenger coach, stand, walk and run down the aisle. Seats and partitions should
   stop you. Crouch and try the headlamp; sit in a different seat.
3. At a coach end, keep walking through the open gangway without clicking. Turn
   around midway and return, then cross fully. Repeat in VB8/VB16, where the second
   half faces the other way. Watch for view jumps, side falls or missing floors;
   clacks should become more prominent near the neighboring bogies.
4. Walk while the train moves and while using fast forward. The view should stay
   attached to the same coach without sliding or rail-joint sound offset.
5. Open dispatch/pause while holding RT, then close it. Release controls before
   moving again. Sit while holding W or RT: the train handle must stay unchanged
   until the control is released and deliberately pressed again.


## Passenger seats and row head-out views

Sitting in a passenger seat automatically hands driving to AI. While seated,
traction, brake, horn, reverser and AI/manual shortcuts cannot operate the train.
Stand with E / controller Y to move around the carriage. AI stays in charge until an explicit takeover;
standing never silently cuts its power or brakes.

From the passenger seat, D-pad left/right cycles left head-out, the same seat,
and right head-out. Keyboard Q and Shift+E choose the two sides; pressing the
same head-out shortcut again returns inside. Both views use the exact row and
carriage, follow its motion, and account for reversed coaches. D-pad up/down
continues through coaches standing, and holding Left/Right returns to pilot. Save/load preserves
the selected seat and side, including its AI control lock.

**The surface is worked out on a thread of its own** (`station_walk.gd`): nothing there may make a label and free it again. The main thread
lays a new label's words out from its message queue, and a label freed meanwhile stops the game ("Index p_index = 0 is out of bounds",
found 31 December 2026, in the game since R137). A recorder draws with no root, and then no lettering is made. Sections built on threads
keep their labels and are freed on the main thread: those are safe.
