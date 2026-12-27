# WAP5: the driver's cab

Reference for modelling the cab and making its instruments and controls work. Researched 27 December 2026. **Read `docs/cabs/wap7.md` first**: the
WAP5 desk is the WAP7 desk. This page gives the proof, the differences, and what the pictures of the WAP5 add.

**How sure each point is**

- **[C] confirmed**: seen or stated in two independent sources (two different locomotives in two photographs count).
- **[L] likely**: one good source, or one picture of one locomotive.
- **[G] guessed**: worked out or assumed by the writer. Do not build on it without a look at a picture.

Letters in brackets such as (Q1) are the sources in section 12. **No video was watched**, only cover pictures. "Left" and "right" are the driver's, looking
forward. "Far" is towards the windscreen, "near" towards the driver.

## 0. What is built (27 December 2026)

The whole room of the front cab and its working desk: `assets/models/cabs/wap5_desk.glb` (79,191 triangles; built by
`tools/blender/build_cab_desk_wap5.py`), described in `game/cab/wap5.gd`; the display is `game/cab/wap5_screen.gd`; tests in
`tests/test_cab_wap5.gd`. The Tejas has it too. The system: `docs/cabs/system.md`. In sections 1 to 12 the research stands as it was;
where this section says otherwise, this section counts.

**The desk is the WAP7's** (`tools/blender/cab_desk_clw.py`, for both), so what moves, what stands still, what the display shows and how
sure each is stands in `wap7.md`, section 0. Other than on the WAP7:

| Part | On the WAP5 | Sure |
|---|---|---|
| Brake | the turning A9, as on 30003 | [L]. The two-handle unit of the newer ones is left for later: how its handles move was not found |
| Horn stick | red ball; HT at the far end, LT at the near one | [L] (Q2). It tips away from the driver [G]; the game has one horn |
| Parking brake gauge | black dial, PARK BRAKE, in its box painted PB | [L] (Q2). It has lines and no figures: these could not be read |
| Display | class WAP5, number 30022 as on the model's side | [C] that it shows class and number |
| Ring of speed | red from **160 km/h** | **ours**: the maker's manual says 130, and the game's trains run to 160 with this locomotive |
| Hood | lower than the WAP7's, its lip at the foot of the windscreens; the speedometer on the pillar | place [C]; heights fitted to the model's windows [G] |

**The room.** Its size is that of the game's body; the cab's own sizes were not found.
- Front wall and pillar painted as the walls, with a rubber seal and a reddish edge round the glass; round corners; olive-cream walls (Q2) [L].
- Doors, windows to slide, grab rails, back wall with door, covers, locker and extinguisher: made after what is usual on these locomotives and after
  gj94's own WAP7 model [G]. No picture of the back wall or the ceiling was found.
- Blue and white check cloth on both seats [L] (Q3). "LOGBOOK HOLDER" on the cupboard [L] (Q2), "VCU RESET PROVIDED (A/D SIDE)" under the right windscreen [L] (Q3; there it is on the hood's lip).
- Three pedals and a sloping plate before the driver's feet [L] (Q4); a heater and vents under the desk [G].
- Two fans, blinds, lights and a vent under the ceiling: one fan at the front left is [C], the rest [G].
- The seats stand about 24 cm further ahead than in the old model, at the desk; the floor one can walk on is baked anew for that (`tools/blender/bake_cab_floor.py`).
- **Not built:** the two-handle brake unit with its small green display; the fixed slanted pane before the side window (the game's body has no opening for it).

## 1. In short

- **Same desk as the WAP7** [C]: panel B with four air gauges at the left, panel A with four meters, six lamps, a row of switches and the emergency
  button ahead, panel C with display, light switches and buzzer at the right; stick throttle with black ball; speedometer on the pillar
  (Q1, Q2, Q3, Q4, Q5; the maker's lettering is the same word for word).
- So **derive it from our WAP7 desk**. What must change: the room (windscreens, distances), the **brake unit at the left**, the parking brake gauge, colours, seats.
- **The brake.** Two WAP5 of recent years have a black two-handle brake unit with a small green display, not the turning A9 [C] (Q2, Q5). The WAP5 of 2008 has the
  turning A9 [L] (Q1). Recommended: the two-handle unit.
- **Horn stick:** the desk in Q2 is lettered beside it, far to near: "HT", "LT", "HORN": high tone, low tone. This settles an open point of the WAP7 page [L].
- Speedometer 0–180 km/h [C]. The trains of the game run to 160 with it, so the dial fits.

## 2. The room

### What is the same as in the WAP7
Driver left, assistant right; two windscreens with a pillar; bars outside; one wiper each; sliding side window with a fixed slanted pane before it; caged fan high
in the front left corner; closed cupboard in the middle under the desk with open leg space at the driver's; doors behind the seats [C] (Q1, Q3, Q4, Q5).

### Dimensions

| | Value | Sure |
|---|---|---|
| Length of the cab | **2434 mm** | [L] (T1) |
| Body width | 3142 mm (WAG-9 3152) | [L] (T1) |
| Height with pantograph down | 4237 mm | [L] (T1) |
| Length over buffers | 18162 mm | [L] (T1) |

The cab length is the only cab dimension found for any of these locomotives. Its two end points are not named in the source. Desk and panels: take them from the WAP7 desk unchanged [G].

### Glass
- Windscreens: wide, rounded corners, leaning clearly back, black rubber with a reddish sealing edge in some [C] (Q3, Q4). Seen from inside the glass is about 1.5 times as wide as
  high [G] (read off Q4).
- **Bars:** about 14 to 17 thin upright bars, slightly fanned by the lean of the glass, and **two cross bars**, one near the top, one near the bottom [C] (Q3, Q4). Not a square mesh.
  **In the game** (`game/stone_guards.gd`, the outside of the locomotive, seen from the cab and from the platform): 14 upright bars 84 mm apart and
  two cross bars a tenth of the height from top and bottom, in a plain frame, in the place of the square net. That they stand upright with two
  cross bars is confirmed; the number and the thickness are likely. They are drawn 5 mm thick, not to a measured size: from the seat no heavier than
  the WAP7's bars look from its own.
- **Wiper:** long blade held upright by a slanting double arm; it turns on a point at the lower inner corner [C] (Q4, Q6). At rest the blade stands upright near the middle or inner side of the glass.
- **Wiper motor:** cream cast cylinder with thin blue and black air pipes, lying on the ledge under the glass, near the pillar [L] (Q1c, seen on the right-hand glass).
- **A thin steel rod with a small dark ball**, standing up from the ledge below the glass just above panel A [C] (Q3, Q4). Probably the lever to move the wiper by hand [G].
- Blue band across the top of the glass, a tinted film or blind [L] (Q3).

### Walls and seats

| Locomotive | Desk and walls | Seat | Source |
|---|---|---|---|
| 30003, 2008 | very light grey, a little green | — | Q1 |
| Unnamed, about 2020 | grey desk, worn at the edge; olive-cream walls | light blue | Q2 |
| Unnamed, Q3 | light grey, worn | **blue and white check cloth**, broad back | Q3 |
| Unnamed, about 2023 | very light grey | navy blue, plain | Q4 |
| Gatimaan Express, about 2020 | mid grey | — | Q5 |
| Unnamed, 2023 | sage green | dark blue with small white dots | Q7 |

All [L] one by one; that they differ is [C]. The lip over the panels often carries painted words, as "VCU RESET PROVIDED (A/D SIDE)" [L] (Q3). The cupboard door is stencilled "LOGBOOK HOLDER" [L] (Q2).
In Q4 a paper pocket is cut into the same place.

- Below the desk, before the driver's feet, a sloping plate with small dark pedals or buttons [L] (Q4). In the WAP7 they are three: sanding, PVEF, vigilance.

### View from the seat
As in the WAP7: bars, wiper, the lip of the hood just under the glass, the speedometer box at the right edge. Q3 shows it best: the lip runs level
from the left wall to the pillar, panel A below the glass, the display below the pillar [C] for the arrangement (Q3, Q4).

## 3. Panel B: air gauges

Same four places as the WAP7, now read in two WAP5 [C] (Q1b, Q2, where they are painted "BC", "MR/FP", "AFI", "BP"):

| Place | Shows | Scale read on 30003 (Q1b) |
|---|---|---|
| Top left | "BRAKE CYLINDERS", "BOGIE 1" and "BOGIE 2", two needles | 0–7 kg/cm² on each side, both zeros at the bottom |
| Top right | "MAIN RESERVOIR" left, feed pipe right, two needles | 0 to about 10, on each side, zeros at the bottom |
| Bottom right | "BRAKE PIPE", one needle | 0–7, clockwise from about half past seven to half past four; needle at 5 |
| Bottom left | air flow: dark needle and **red** pointer | fine ticks, "MIN" and "MAX" at the lower ends [G] |

- **Colours:** 30003 has white dials, black needles, chrome rings, Davies & Metcalfe [L] (Q1b). Q2: the brake pipe dial is black, the other three pale. Q4: all black. **Use the WAP7's black ones.**
- **Parking brake gauge.** Two places seen:
  - in its own sloping box at the desk's far left, below panel B, painted "PB": **large black dial**, white figures, one white needle, "PARK BRAKE", "kg/cm²" [L] (Q2). A round black dial stands in the same place in Q5 [L];
  - on the centre pillar above the speedometer, white dial in a broad black ring, 30003 only [L] (Q1c; its words could not be read, so that it is this gauge is [G]).
  Build the first. Figures not read fully; needle at rest.

## 4. Panel A

Read word for word on 30003 (Q1a). Identical with the WAP7 [C]:

- Meters: **UBA** (square, 0–50–100–150 V), **U** (upright, 0–30 kV, green about 20–27), **BOGIE 1**, **BOGIE 2** (100–50–0–50–100, "%"; **green above zero, orange-red below**; thin dark pointer at 0).
- Lamps: top row LSDJ red, LSHO orange-yellow, LSP red, LSAF red-orange (unlit colours in 30003); others show LSP **yellow** [C] (Q2, Q3, Q5): use red, yellow, yellow, red as in the WAP7. Below right LSVW amber.
  Far left LSCE amber.
- Switches: BL key "C OFF D"; ZBAN above; ZPT, BLDJ, BLCP, BLHO, then with a gap ZTEL. The BL key has a **red grip** in Q2 [L], a key ring in 30003.
- Buttons: BPCS green, BPPB red, BPVR yellow; red mushroom on a yellow disc lettered "EMERGENCY …".
- Seen lit in service: BPCS bright green [C] (Q3, Q5), LSHO orange on the Gatimaan Express, whose coaches are fed by the locomotive [L] (Q5).

The 25 kV sensor unit and phone sockets seen in Q8 are later additions for the assistant's side; leave them out.

## 5. Panel C and the display

- 30003: small yellow-green text display, four lines, with five keys in a cross and three in a column; LSFI red and BPFA yellow; ZLC, ZLI, ZLDD above; BLPR, ZPRD, ZLFW, ZLFR below; BPFL orange knob; round buzzer grille lettered
  "BZ-V-O-F" [L] (Q1d). As in the WAP7.
- **Present-day: "DRIVER DISPLAY UNIT", "ADVANCED RAIL CONTROLS BANGALORE"**, colour screen in a black frame, to its right a round key socket "USB", an **orange** key block above a **grey** one (or two brown and grey blocks in Q3) [C] (Q2, Q3).
  It is the display whose manual the project already has (`ARC DDU User Manual V5.0`), which names the WAP5 as one of its locomotives. So **the WAP7's screen can be used unchanged**, with "WAP5" in the picture of the locomotive and its own number.
- Another make in Q7: blue ground, large speed figure in a ring in the middle [L]. Not needed.
- **The red part of the speed ring.** The manual sets the limit for the WAP5 at **130 km/h**. The game's `tejas` runs at 160 and `lhb_wap5` at 140, so the ring would stand in the red for long stretches. **A choice:** as in the manual (130), or the locomotive's own
  limit of 160. Recommended: 160, marked as ours.

## 6. Speedometer

On the centre pillar, turned to the driver [C] (Q1c, Q3, Q4, Q6, Q7). Always **0–180 km/h**.

| Type | Look | Seen in |
|---|---|---|
| Grey housing, light dial, keypad and a nameplate below, small red lamp at the upper left | the WAP7's usual one | Q6, at speed on the Gatimaan Express; similar in Q9 |
| Black housing, two rows of yellow keys, dial green when lit | | Q7 |
| **Secheron**, black dial, white figures, orange needle, **red figures "000 kmh"** in the lower half, in a cream box with cooling slots on top | | 30003 (Q1c) |

- Q6 checks the scale: at the 160 km/h of its title the needle stands a little below level, to the right. **−120° + 1.333° for each km/h** gives 93° there [C] with the WAP7 page.
- In the Secheron the number window **shows the speed** ("kmh"). In the Medha type it shows time and energy (seen on a WAP4, see `wap4.md`). So with the grey type leave the window blank or show the clock.
- Lit pale green at night [C] (Q7, Q9).
- Build the grey type (as in the WAP7 desk).

## 7. Handles

### Throttle and reverser
As in the WAP7 [C] (Q2, Q3, Q4): black plate on the desk at the driver's right, below the corner of panels A and C. Stalk with a large black ball, sloping slot; **reverser** on the far side of the same plate, short black lever on an upright pin, its
long end to the **left**. Q2 has "REVERSER" and "THROTTLE" painted beside them. In Q3 the plate is worn to brown metal. The marks were not legible on a WAP5; take the WAP7's: TE MAX, 2/3, 1/3, 0, 1/3, 2/3, BE MAX.

### Brakes: the main difference

**a) Two-handle unit** (Q2 clearly; the white grip also in Q5) [C]:
- Black box about 1.5 times as long as wide, on a black base plate with a screw in each corner, on the raised step at the driver's left, set at an angle, its long side running away from the driver to the right.
- On top a sloping plate with a **small green text display** (two lines) and a small silver knob [L] (Q2).
- **Handle 1**, near end: **thick white grip**, about as long as the box is wide, on a short metal stem that comes out of a grey curved slot cover. On the desk next to it is painted "…TO", so this is the **automatic (train) brake** [L].
- **Handle 2**, far end: thinner metal lever with a flat metal head and a crosspiece, from a second curved cover. The locomotive's own brake [L].
- Movement: each **rocks far–near about a level axis**, over its curved cover [L] (the shape; and the Knorr unit in the WAP7 page, section 7). Positions there: REL, RUN, MIN, FS, EMER, in this order. **Which end is EMER was not found.** On this maker's other units the
  brake goes on by pushing away from the driver [G].
- Angles: not found. Start with 0° RUN, 12° MIN, 40° FS, 55° EMER, −8° REL [G].

**b) Turning A9** (30003, 2008) [L] (Q1e): as in the WAP7. Dark blue-black plate, polished metal head, stem with black ball, clock positions from above: Release 6, Initial about half past four, Full service about 2, Emergency about half past one. This is the picture the WAP7 page's angles come from.

**Which one:** (a) is recommended: both WAP5 pictures of about 2020 in which this place can be seen have it, and it is the one thing that makes the cab a WAP5 of today. (b) costs nothing, as the WAP7 desk has it already, and is right for an earlier WAP5. If the time is short, build (b)
first and exchange the unit later; nothing else depends on it.

### Others
- **Horn:** stick in a ribbed black boot on the desk between panels B and A. Ball **red** in Q2, black in 30003 and Q4 [C]. Painted beside it from far to near "HT", "LT", "HORN" [L] (Q2): far probably gives the high tone, near the low one [G].
- SA9 pedestal: with unit (a) not needed; not seen in Q2.

## 8. Differences to the WAP7, for the modeller

| Part | WAP7 desk | WAP5 | Do |
|---|---|---|---|
| Panels A, B, C, throttle, horn | — | same | keep |
| Train brake | turning A9 | two-handle unit | exchange (section 7) |
| SA9 pedestal | yes | second handle of the unit | take out with unit (a) |
| Parking brake gauge | white, small box | black, large, "PARK BRAKE" | new dial |
| Horn ball | black | red or black | red is a nice mark of this class [L] |
| Display | ARC colour | same | type and number "WAP5" |
| Speedometer | 0–180, grey | same | keep |
| Seat | blue | blue-white check, or navy | new cloth |
| Windscreens | WAP7's | the game's WAP5 openings, below | fit the hood to them |

### Which locomotive
**The usual two-cab WAP5 built at Chittaranjan, in its form of about 2020.** The game's body is that: flat front, number 30022, headlight at waist height.
- Builders: ABB (later Adtranz) 30000–30009 or 30010, 1995–96, then Chittaranjan until 2024; 249 built [L] (T1; T5 says 11 imported). **No difference in the desk between the two was found:** 30003 is an ABB one and has the same panels as the later ones [C]. Only gauges, speedometer and brake
  differ, and these have been exchanged over the years.
- In Kerala: 30083 of Vadodara was photographed at Thiruvananthapuram in 2023 [L] (T4). Erode and Royapuram have had 10 and 8 since 2025 [L] (T1). It is a guest there, not a daily sight.
- 30300-series numbers are WAP7. Pictures titled "WAP-5" must be checked; those used here agree with 30003.

## 9. What the game can drive

As in `wap7.md`, section 9, with the names of `system.md`. Only the differences:

| Part | Value | How | Note |
|---|---|---|---|
| Speedometer | `speed_kmh` | [[0,−120],[180,120]] from the top | exact; 160 stands at 93° |
| Brake handle 1 (white) | `brake_order`, `emergency` | 0 RUN; small MIN; 1 FS; emergency EMER | shows the order; REL never used |
| Bogie meters, upper half | `pull` | 0 to 100 % | brake half still |
| Display TE in kN | `pull` × **258 kN** | only if the game's own pull agrees with it | starting pull 258 kN [L] (T1) |
| Horn stick | `horn` | small tip away | direction [G]; the game has one horn value |
| Throttle, reverser, BLPR/ZPRD, ZLC | as WAP7 | | |

**Still:** all five air gauges, UBA, U, brake half of the meters, brake handle 2, the unit's small green display (dark or blank), BL and all other switches, all lamps and buttons, the pedals. On the display, unknown values stay `--`.

**For the user to decide:** two-handle brake unit or the WAP7's A9; the start of the red ring (130 or 160); and the same question about the resting needles as in the WAP7.

## 10. What the game's cab looks like now
`.local/cab-views/ir_wap5_tejas_final.png`, sizes from `.local/ir-normalized/ir_wap5.blend`. Most visible first:
1. A **dark blue sloping slab** instead of a desk with an upright hood. The real one is light grey with black panels.
2. **Three pale blue dials** with a red stub and no figure. There are no such dials. They sit where panel A should be.
3. A **plain bright blue screen** in a box standing up in front of the right windscreen. The real display lies in the hood, below the glass.
4. **No speedometer** on the pillar; no throttle, brake or horn in view; a dark cylinder stands at the left where the brake belongs.
5. **Square mesh** instead of upright bars with two cross bars.
6. The wiper is one slanted stick; the real blade stands upright on a double arm.
7. Pillar almost black; the real one is painted like the walls.
8. No fan, no lettering, no lamps.

Openings in the model: windscreens each **1.14 m wide, 0.70 m high** (leaning back 0.29 m), 0.26 m between them, lower edge **2.74 m** above the rail; eye mark at 3.10 m, 0.62 m left of the middle, about 0.8 m behind the glass. The picture itself seems taken from about 2.9 m [G].
The hood's lip should come to about 2.70 m. The real pillar carries a speedometer box about as wide as the pillar, so 0.26 m suits.

## 11. The Amrit Bharat WAP5 (`ab2_wap5`), short, for later

A different cab: one end of the locomotive has a rounded nose with a new cab, the other end the old one [L] (T2, record of 35030). From two cover pictures (Q10, Q11: Q11 is lettered "L/30106"):

- **One wide windscreen**, no bars, two wipers with double arms [C]. Desk of plastic shell, **dark blue-grey**, one broad padded-looking lip [C]. CLW names glass-fibre panels, an improved desk and an impact-proof windscreen [L] (T3); air conditioning, a turning driver's seat [L] (T3b).
- Upright row, from left to right [C] (Q10, Q11 overlap): blank black panel; **DRIVER DISPLAY UNIT** (the same ARC screen, orange and grey keys); **speedometer** in the desk, green round dial, two rows of yellow keys; panel with **three upright meters** (amber when lit),
  four yellow lamps and four round buttons; **two round black gauges** one above the other; then a further block of buttons for the assistant.
- Flat part before the driver, from left to right: brake handle with black ball on a light metal plate; a black plate with some fifteen round lamps, buttons and turn switches, among them an orange and a **blue mushroom** button; throttle with black ball on a light plate, small black reverser at its left [C].
- On the lip a sticker: "BPVG SWITCH (MUSHROOM HEAD) OPERATE WITH PALM" [L] (Q10): the blue button is for vigilance.
- Leg space open on the left; right of it a cupboard with a blue socket [L] (Q11).

**The game's cab now** has the one wide glass right. Wrong: two displays with a blue speed dial (one display is right, and a round speedometer beside it), red ball on the stick (black), two black levers at the left (one brake handle with a ball), no meters.

## 12. What could not be found out; sources

| Gap | What would settle it |
|---|---|
| Two-handle brake unit: names, order and angles, which way applies | a close picture. Videos: [wQ9nQNyeDmE](https://www.youtube.com/watch?v=wQ9nQNyeDmE) (0:56, its cover is Q2), [kFy3rDGdAOU](https://www.youtube.com/watch?v=kFy3rDGdAOU) (3:53, a driver at work). Not watched |
| Sizes of desk and panels | the driver's manual, volume A, or a CLW drawing |
| Parking brake gauge figures | same video |
| Back wall and ceiling of a WAP5 | [pBQkS5N034M](https://www.youtube.com/watch?v=pBQkS5N034M) (2:18, Howrah 30190) |
| How often a WAP5 comes to Kerala | nothing found but single pictures |
| Pillar gauge of 30003 | IRFCA [Speedometer.JPG](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/Speedometer.JPG.html): looked at; too coarse to read |

**Downloads that would help (not opened; the user decides)**

| File | Publisher | Size, licence | Would settle |
|---|---|---|---|
| [Driver's manual of the WAP5, volume A](https://rdso.indianrailways.gov.in/works/uploads/File/VOL-A%20DRIVERS-MANUAL-OF-WAP5.pdf) | RDSO | not shown | panels, brake handles, wiper, pedals. The site did not answer on an earlier try; `tg-work/cab-manuals/wap5-vol-a` is empty |
| [WAP-5 aerodynamic, press release](https://clw.indianrailways.gov.in/uploads/WAP-5%20Aerodynamic%20Electric.pdf) | Chittaranjan Locomotive Works, October 2024 | not shown | the Amrit Bharat cab |
| [WAP5 and WAG9 brakes](https://www.irfca.org/docs/wap5-wag9-brakes.doc) | IRFCA | not shown; ask the site | brake handles |

### Sources
All pictures are **for looking at only**; none may go into the game. IRFCA pages were looked at in a browser.

| | What | Used for |
|---|---|---|
| Q1 | **WAP5 30003**, 12 January 2008, "Rahul", IRFCA: a [panel A](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/%2330003.JPG.html), b [gauges](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/Dials.JPG.html), c [speedometer](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/Speedometer.JPG.html), d [panel C](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/Switches.JPG.html), e [train brake](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/Brake.JPG.html) | all lettering, scales, A9 |
| Q2 | [Cover of wQ9nQNyeDmE](https://i.ytimg.com/vi/wQ9nQNyeDmE/maxresdefault.jpg), "Inside the Cab of WAP5" | **best whole desk**, sharp: brake unit, painted names, display, horn |
| Q3 | [Cover of 7apEOT1BTf8](https://i.ytimg.com/vi/7apEOT1BTf8/maxresdefault.jpg), "WAP5 Inside Cab view" | **best view of the room**: windows, fan, bars, seat, panel A |
| Q4 | [Cover of YuJsVgKrHz8](https://i.ytimg.com/vi/YuJsVgKrHz8/maxresdefault.jpg), "wap-5 cabin view" | whole desk from behind, windscreen, under the desk |
| Q5 | [Cover of kFy3rDGdAOU](https://i.ytimg.com/vi/kFy3rDGdAOU/maxresdefault.jpg), Gatimaan Express | side windows, white brake grip, lit lamps. Class from the train (WAP5), not named |
| Q6 | [Cover of kmwulrEZV1s](https://i.ytimg.com/vi/kmwulrEZV1s/maxresdefault.jpg), Gatimaan Express at 160 | pillar, speedometer, both wipers |
| Q7 | [Cover of tVHPkCRCZuE](https://i.ytimg.com/vi/tVHPkCRCZuE/oardefault.jpg), "WAP5 Locomotive Cab View" | green cab, other display, seat |
| Q8 | [Short yFMP5eVyF-c](https://www.youtube.com/shorts/yFMP5eVyF-c), thumbnail only, class not named | later additions |
| Q9 | [Cover of bpdVlzbIEHc](https://i.ytimg.com/vi/bpdVlzbIEHc/maxresdefault.jpg) | lit speedometer at night |
| Q10 | [Cover of owkDlJrUV70](https://i.ytimg.com/vi/owkDlJrUV70/oardefault.jpg), "WAP5 cab view" | Amrit Bharat cab |
| Q11 | [Cover of -BbD-i6X32s](https://i.ytimg.com/vi/-BbD-i6X32s/oardefault.jpg), "Aerodynamic Wap5 Cabin of Amrit Bharat Express 2.0" | the same, lettered L/30106 |
| T1 | [Wikipedia, WAP-5](https://en.wikipedia.org/wiki/Indian_locomotive_class_WAP-5) | dimensions, numbers, sheds, pull |
| T2 | [IRFCA record of 35030](https://irfca.org/apps/locos/21778), read only in search results | one nose cab, one old cab |
| T3, T3b | CLW press release (download list) and an [interview on CLW](https://metrorailnews.in/?p=76369), read only in search results | Amrit Bharat cab |
| T4 | [30083 at Thiruvananthapuram](https://www.railpictures.net/photo/826148), 2023, photo Jay railfotographia | a WAP5 in Kerala |
| T5 | IRFCA album [WAP5 construction and testing](https://irfca.org/gallery/Locos/Electric/wap5_7/wap5abb/), Ron Bannon | builders, first numbers |
| T6 | `ARC DDU User Manual V5.0`, already in `tg-work/cab-manuals/arc-colour` | display, 130 km/h |
| — | `docs/cabs/wap7.md` | everything not repeated here |
