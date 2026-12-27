# WDM3A and WDM3D: the driver's cab

Reference for modelling the cab and making its instruments and controls work. Researched 27 December 2026.
83 of the game's 458 services. Models `ir_wdm3a`, `ir_wdm3d`.

**How sure each point is**

- **[C] confirmed**: seen or stated in two independent sources (two different locomotives in two pictures count).
- **[L] likely**: one good source, or one locomotive.
- **[G] guessed**: worked out or assumed by the writer. Look at a picture before building on it.

Codes in brackets are the sources in section 12. For videos the number after @ is the second. Videos were looked at as single frames,
without sound. "Left" and "right" are the driver's, looking the way the locomotive runs. "Far" is towards the front wall, "near" towards the driver.
Numbers in metres are in the game's frame: front -Z, x to the right, y up, rail top 0.

## 1. In short

- One cab, between a **short hood** and a **long hood**. It is used in both directions. Two control places stand in it, one for each direction [C].
- **In the game the short hood leads** (WDM3A: short hood z -7.45 to -6.30, cab -6.15 to -3.85, long hood behind). The coloured body the player sees at
  the right today is the short hood, not the long one. A locomotive leading a train with the short hood in front is normal practice, so the direction is right [C].
- The front wall is **solid in the middle**: the hood stands behind it. The driver looks out through one **tall, narrow window with round corners in the
  corner** between hood and cab side. The near track is hidden by the hood; the far track is seen [C].
- The eye was **outside the cab** ([-1.72, 3.36, -5.9]; the cab side is at x -1.45), as a driver leaning out. Now it is in the seat: 3A [-1.17, 3.30, -5.16],
  3D [-1.17, 3.32, -5.41].
- Build the **later desk**: dark grey, L-shaped round the driver, round air gauges in front, speedometer box at the inner end. The old upright ALCO stand belongs to
  the WDM2 and unrebuilt early WDM3A.
- **WDM3D: driver on the left in both directions** [C]. **WDM3A: most have the driver on the right**; only the first 57 and the rebuilt ones on the left (section 8).
- The **throttle has eight notches and idle**. Drawn towards the driver it pulls; the far half is the dynamic brake [L].
- Speedometer **0-160 km/h**, in a box with a small display and rubber keys [C].

## 2. The room

### Seats and people
- WDM3D, short hood leading: driver at the **left** window (V1). Long hood leading: again at the **left** (V4). So there are two desks, diagonally across from
  each other [C] (V1, V4, T2 "left hand drive").
- WDM3A, long hood leading: driver at the **right** in two locomotives [C] (V2, V3). Short hood leading in the related WDM2 17805: right [L] (P9).
- The other man sits at the other window, at the second desk, which faces backwards (V1 @30: his seat and the end of the second desk at the right edge) [L].
- Seat: high shell-back chair, blue (V1) [L]; round padded swivel stools in older cabs (P8-P10) [C].

### Desk outline (V1 = WDM3D, the pattern)
Dark grey moulded shell, matt, almost black, worn grey at the edges [C] (V1, V2, V3; green or yellow paint over it in V5e and V4). Seen from above it is an **L**:

```
        front wall (window in the outer corner)
   +-------------------------------+
   |  thick rounded lip            |\
   |  AFI  FP/BP  MR   BC   LM     | \  angled part
   |-------------------------------|  \ LED strip
   | A9  SA9        THROTTLE  REV  |   \ breakers
 w |                               |    \ headlamp switch
 i |            driver             |    | SPEEDO box
 n |                               |    |
```

- **Front panel**: leans back about 20-30 degrees [G], one row of five round or square gauges, a thick rounded lip above it that shades them [C] (V1, V2, V3).
- **Angled part**: at the driver's inner side the panel turns about 45 degrees towards the driver. It carries the lamp strip, four breakers and the headlamp switch [C] (V1, V2).
- **Speedometer**: a separate steel box standing at the inner end, turned to the driver [C] (V1, V2, V3, V5a).
- **Desk top**: flat, about forearm deep. Brake valves outside (window side), throttle in the corner by the panel, reverser inside [C] (V1, V2).
- WDM3A with right-hand drive has the same desk mirrored [C] (V2, V3).

### Sizes
**No drawing or dimension was found.** Use these [G], read off V1 and fitted to the game's body:

| Part | Size |
|---|---|
| Round gauges | about 100 mm across; five fill the front panel, 0.65-0.75 m |
| Load meter | square frame about 110 mm |
| Speedometer box | about 220 wide x 260 high x 120 deep; its dial about 150 mm |
| Desk top above the floor | 0.75-0.80 m; lip about 1.10 m |
| Corner window | 0.42-0.45 m wide (all the room between hood and side), about 1.5 times as high as wide (V1): 0.63-0.68 m |
| Head of the seated driver | eye about 1.25 m above the floor (floor about y 1.70) |

### Glass, doors, walls
- **Front wall**: solid in the middle, with cupboard doors into the short hood, closed by hasps. In the outer corners one tall window each, with well rounded corners,
  black rubber round it. **Wiper hung from the top**, double arm, upright blade [C] (V1, V2, V3). In the right part of the wall (V1 @30): a spoked pale **hand brake wheel**, a small
  grille and a hung box [L].
- **Doors**: one in the front wall left of the hood and one in the long-hood wall at the right in the WDM2 [L] (P9, T1), leading to the walkway. In the desk cab the
  corner place in front of the driver is a window; no door was seen there (V1).
- **Side**: large sliding window at the driver's elbow, two panes, bare aluminium frames, low padded sill for the arm. A narrow upright pane before it [C] (V1, V2, V3).
- **Long-hood wall** (behind the driver in the game): full-width electrical cupboard. Four upper doors with sloping tops that follow the roof. At chest height a control strip from left to
  right: four breakers; round battery ammeter; five or six breakers; buttons ALARM, START, STOP (red); engine control switch IDLE / RUN on a brass plate; the display and keys of the
  control computer, four lines of green text; four more breakers. Below it more doors. Chrome alarm bell at the corner [C] (V3 @2, @600; V5b).
- **Ceiling**: painted steel, a cage fan above the front window, a round or flush lamp [C] (V5e, P7).
- **Floor**: dark. **Below the desk**: open foot room.

### Colours
Walls and ceiling pale and dirty: cream-olive (V1), cream-yellow (V2), blue-grey-green (V3), pale green (P1-P6). **Pale cream-green is right for all** [C]. Desk dark grey. Cupboards as the walls.
Window frames bare metal. Valve bodies grey-green.

### View from the seat
- Straight ahead: the front wall. A little left: the corner window. Through it: at its **right edge the side of the short hood** with its grille and handrail, the walkway end with its hoop
  rail, then line side and far track. The vanishing point of a straight track is **just inside** the window (V1 @110-1140) [L].
- With the model's sizes [G]: an eye at x -1.15 sees the left rail from about 5 m (3A) or 10 m (3D) ahead, the track's middle from about 18 m or 35 m, the right rail from about 30 m or 60 m.
  Further in, for example x -0.95, the hood hides the straight track altogether. So the seat eye has to be close to the side.
- Long hood leading: the same window, but a 12 m hood with doors and handrail beside the view (V2, V3, V4). The game never shows this.

**Eye advised** [G]: WDM3A **[-1.12, 3.0, -5.15]**, WDM3D **[-1.15, 3.0, -5.45]**. Keep today's eye as the second view, "leaning out".
**The model needed a real corner window**: it had only 11 cm strips, which is why the eye was put outside. It has one now (section 10). Window x -1.03 to -1.42 (3A), -1.09 to -1.45 (3D), y about 2.80 to 3.45 [G].

## 3. Air gauges

White faces, black figures, black rings, thin black or red needles, unless said otherwise. From left to right, driver on the left (V1; chalk or tape letters on the desk):

| Gauge | Letters | Reads | Scale | Sure |
|---|---|---|---|---|
| Air flow indicator | AFI | air going into the train pipe | needle from a brass centre pin; normal 1 | [C] face, [L] scale (T3) |
| Feed / brake pipe | FP BP | two needles | 0-10 kg/cm2 | [C] / [G] |
| Main reservoir | MR | main reservoir | 0-10 or 0-14 kg/cm2 | [C] / [G] |
| Brake cylinder | BC | locomotive brake | 0-7 or 0-10 kg/cm2 | [C] / [G] |

- WDM3A (V2, V3): the order changes from locomotive to locomotive. V2 has a **large BP gauge** on the angled part and a blanked round hole.
- Early WDM3D (P1-P6): BP 0-7 kg/cm2 and an old vacuum gauge 0-76 cm Hg on the angled part [L]. Not for the 2020s.
- Three more on the cupboard wall: booster air 0-3, fuel oil, lube oil 0-10 kg/cm2 [L] (P3). Normal: fuel or lube 4-5, booster 1-1.5 [L] (T4).
- Sweep: about 270 degrees, zero lower left [L].
- **All stand still in the game.**

## 4. Meters, lamps, switches

- **LM, load meter**, right end of the front panel: square black frame, white face, moving-needle ammeter. **Green zone from the left, red at the right**. Blue tape label "LM" [C] (V1, V3).
  Scale on the older round one: AMPERES 0-15 x 100, green, yellow, red [L] (P8). Sweep about 90 degrees, zero left [G].
- **Lamp strip** "8 LED INDICATION PANEL" on the angled part, with a **green push button and an amber lamp at its left end** [C] (V1, V2; P2 with the maker's name SIRVEEN CONTROL SYSTEMS, SECUNDERABAD).
  What each lamp says was not read. Dark in normal running [L].
- **Four breakers** in a row under it, black levers, in guard brackets; yellow tape labels. Read with doubt: MFPB, GF, MCB2, MUSD (V1), ON, MUSD, MFPB2 (V2) [L].
- **Headlamp switch**, below or beside them: plate **"TWIN BEAM HEAD LAMP SWITCH"**, big black bar handle, positions round it: OFF FRONT & REAR; DIM REAR; DIM FRONT; BRIGHT REAR; BRIGHT FRONT;
  DIM FRONT & REAR; BRIGHT FRONT & REAR [C] (V1, P2, P7).
- **Horn**: two push buttons, pinkish red, pressed with two fingers [L] (V5c). In V3 two green buttons on the near edge of the desk are probably the horn [G]. In V1 none was seen clearly.
  Old stands have two brass push knobs (P8). Build two red buttons side by side on the desk edge near the throttle.
- **Lit at night**: gauge faces from inside or by a small lamp above; the figures of the speedometer's display, green; the text of the computer, green; the headlamp switch is dark [L] (V5e).

## 5. Displays

There are none on the desk except the small one in the speedometer. The difference between "old" and "microprocessor" locomotives is **on the back wall**, not at the desk:

- **E-type excitation (older)**: no screen; relays and breakers [L] (T3).
- **Microprocessor control**: a panel with green text of two to four lines and rubber keys on the cupboard wall. Three makes seen: GE "Bright Star" (text of the kind `READY I= 26A V= 72V P=2.2kg/cm2 T= 68C`, keys F1-F5, 0-9, SHIFT,
  CLEAR/DELETE, SPACE, BRIGHT/DIM, ENTER) [L] (P4); the unit in V3 [L]; Medha in later ones [L] (T2).
- **MCBG**, "Micro Controller Based GOVERNOR": light blue box, two-line green display, READY and SHUTDOWN lamps, 12 keys, green RESET [L] (P5).

All are behind the driver. Build one as a still panel, text `--`.

## 6. Speedometer

| | WDM3D (V1) | WDM3A (V2, V3, V5a) |
|---|---|---|
| Box | black frame, white face, maker **TELPRO** in red | grey-green steel box on a bracket, black plate |
| Dial | **0-160 km/h**, figure every 10, "km/h" | **0-160 km/h**, figure every 20 |
| Display | green strip below the dial | small green window in the dial |
| Keys | two rows of eight, yellow | 15 keys, blue or green |
| Lamps | STATUS and OVER SPEED in the upper corners | not seen |
| Cables | behind | two hanging from the bottom |

- Zero lower left, 80 at the top, 160 lower right: about **240 degrees, 1.5 degrees for each km/h** (measured on V1) [L]. Black needle.
- Map: `[[0, 120], [160, -120]]` about the axis towards the driver.
- The needle works. The display strip may show the same speed or the time; what it really shows was not read. Leave it at the speed [G].

## 7. Handles and pedals

Positions for driver on the left (V1). Right-hand drive is the mirror image.

- **A9, train brake**: outermost, beside the window. Grey-green cylinder about 90 mm across standing in the desk top, an upright dark lever with a collar on it, "A9" on the band [C] (V1, V2).
- **SA9, engine brake**: the same, next to it on the inner side [C] (V1, V2).
- **Throttle (master handle)**: in the corner beside the panel. Raised plate with a slot that runs **towards the driver**; a cranked bright steel stem comes out of it with a black grip (V1)
  or a light brown one (V2, V3). The slot is widest in the middle: idle [C] shape, [L] meaning.
- **Reverser**: inner side of the throttle in the WDM3D. Short level lever with a ball, on an upright pin in a round well. Turns [C] (V1, V2).
- **Selector handle**: belongs to the old stand and to early desks (P7: two ball levers in slots, one marked F N R). In the later desk its work is done by the far half of the throttle [L]. Do not build it.
- **Pedals**: none seen.
- Old stand (P8-P10): throttle with wooden grip swings level in a slot under the round top; A9 above SA9 on the face, handles to the right.

### How the handles move

| Handle | Axis | Movement | Sure | In the game |
|---|---|---|---|---|
| Throttle, power | level, across the desk (x) | from idle **towards the driver**, 8 notches, about 45 degrees in all | [L] direction (V1 @2, 65 against @300, 380; V2) / [G] angle | `power_order`, in notches |
| Throttle, dynamic brake | same | from idle away from the driver | [L] | stays at idle |
| Reverser | upright (y) | level lever, about 35 degrees each side; forward = far [G] | [C] turns | `reverser` |
| A9 | level, across the desk | lever leans near-far; **which way applies was not seen** | [L] / [G] | `brake_order`: near = released, far = applied, about 50 degrees [G] |
| SA9 | same | same | [L] | still, released |
| Horn | press | 4 mm | [L] | `horn` |
| Headlamp switch | towards the driver | turns, about 45 degrees a step | [C] / [G] | `headlight`: off, DIM FRONT, BRIGHT FRONT |

### Notches: a choice, not a fact
The real throttle rests only in idle and notches 1-8 [C] (T1, T3). The game's power order is stepless.

**Choice advised**: the lever stands in the notch `n = ceil(power_order x 8 - 0.05)`, idle at 0, and takes about 0.12 s from one notch to the next, so it clicks. The train goes on
pulling with the stepless order; only the lever is rounded. The other way, a lever that slides without notches, is simpler and looks wrong. Real drivers go up one notch at a time and wait; at a sudden full
order the lever should pass every notch in about 1 s in all. As in the WAP7, idle while the air brake is on.

## 8. Differences and which cab to build

| | Driver | Desk |
|---|---|---|
| WDM3A 14001-14057, first series | left [L] (T1, T2) | own early desk, notch wheel instead of a lever |
| WDM3A later, new-built | right [C] (V2, V3, T1) | later desk, mirrored |
| WDM3A rebuilt from WDM2 | right, old stand or later desk [L] | either |
| WDM3A 18536 of Ernakulam shed, 2009 | left | a single beige moulded desk with a notch **wheel**, F N R lever, slots marked SA9 and A9, white 0-160 speedometer [L] (P7) |
| WDM3D early, 2003-04 | left | green room, blue-grey desk, five gauges, GE computer (P1-P6) |
| WDM3D later | left [C] (V1, V4, T2) | dark grey desk as described |

**Build one cab for both: the later dark grey desk, driver on the left, short hood leading, as in V1.** Reasons: it is by far the best seen; it is right for every WDM3D; the game's seat is on the left already;
it is what ran in the 2010s and 2020s. For the WDM3A change only the speedometer (grey-green box, blue keys) and the grip of the throttle (light brown).

**What is then not right**: most WDM3A have the driver on the **right**. Section 10.

### What was wrong in the game before, most visible first (all five are mended, section 10)
1. No cab at all from the seat: the eye is outside, past the side sheet. No desk, no gauge, no handle, no window frame.
2. No corner window in the model, only 11 cm strips.
3. The cab inside (`Visual_CAB_MACHINERY_INTERIOR`) has a desk with coloured screens. There is no screen on the real desk.
4. That desk and the machine room are one mesh; it needs splitting.
5. The stored eye inside the model, (-0.62, 3.1, -4.98), is too near the middle: from there the hood hides the track.

## 9. What the game can drive

| Part | Value | Note |
|---|---|---|
| Speedometer needle | `speed_kmh` | 0-160 |
| Speedometer display | `speed_kmh` | whole number |
| OVER SPEED lamp | `warn` | only if the game's warning is about speed; otherwise dark |
| Throttle | `power_order` | in 8 notches |
| Reverser | `reverser` | |
| A9 | `brake_order`, `emergency` | |
| Horn buttons | `horn` | both go down |
| Headlamp switch | `headlight` | |
| Wiper | `wipers` | hung from the top |
| Gauge and display light | `night` | |

**Stand still**: AFI, FP/BP, MR, BC (pressure not known); LM (current not known); battery ammeter, booster, fuel and lube gauges; computer text `--`; SA9; breakers; START, STOP, ALARM; LED strip dark; hand brake.

The load meter could follow `pull`, which is the only thing it really shows: current makes the pull. But the figures would then be invented amperes. It is left to section 10.

## 10. What is built

Decided on 27 December 2026: driver on the left in both classes; the load meter moves with the pull, without figures; eight notches; pressures at zero; the
seat inside is the normal view and the head-out view stays.

| File | What |
|---|---|
| `tools/cab_corner_windows.py` | widens the corner windows of the two vehicle models (below) |
| `tools/blender/build_cab_desk_wdm3.py` | builds desk and room: `assets/models/cabs/wdm3a_desk.glb`, `wdm3d_desk.glb`, about 51,000 triangles each, 22 nodes, 10 materials |
| `tools/blender/view_cab_wdm3.py` | pictures from the seat without the game; `--check` lists what lies outside the shell |
| `game/cab/wdm3.gd`, `wdm3d.gd`, `wdm3_window.gd` | descriptions; the speed in the speedometer's window |
| `game/cab_wipers.gd` `HUNG` | the wiper that hangs from above |
| `tests/test_cab_wdm3.gd` | needles, handles, directions, room inside the shell, window and wiper |

**The windows.** The author's model had 11 cm strips. The inner edge now stands at the hood's side: 3A x 1.04 to 1.40, 3D x 1.09 to 1.425, all four corners. The side
window begins 35 cm further forward with a narrow fixed pane; the mirror went with it. The tool only slides vertices in their own flat wall; it proves that no
triangle turned over. It is run once on the untouched `.glb`, before `tools/cab_desk_split.py`.

**One cab, two faces.** WDM3D: black speedometer with a figure every 10, 16 yellow keys, STATUS and OVER SPEED lamps, black grip. WDM3A: grey-green speedometer with a
figure every 20, 15 blue keys, cables hanging from it, brown grip. The 3D's shell is 16 cm higher and stands 25 cm further forward.

**What moves**

| Part | Shows |
|---|---|
| Speedometer needle and window | speed, 0-160 km/h; whole km/h in the window [L] |
| Load meter | the pull, per cent of the greatest at a stand, from the left end of the green to the red. No amperes |
| Throttle | the power order in eight notches, one each .12 s [G], drawn towards the driver, 4 degrees a notch [G] |
| Reverser | forward is away from the driver [G] |
| A9 | released near, full service away, emergency at the far end [G] |
| Horn buttons, head lamp switch | the horn; OFF, DIM FRONT, BRIGHT FRONT of its seven places |
| Wiper | rests upright at the window's outer edge, wipes to the inner one |
| Dials | lit at night |

**What stands still**: air flow, feed and brake pipe, main reservoir, brake cylinder at zero (no pressures in the game); SA9 (the game has one brake); battery ammeter;
governor and control computer (`--`); breakers, START, STOP, ALARM, IDLE/RUN; the eight small lamps and OVER SPEED stay dark, because the game's own warning is not about
speed; hand brake, fans, the second desk.

**Seen in the running game** (27 December 2026, 1600x900, native core, Direct3D 12)

| Run | What was looked at |
|---|---|
| L007 at 10:05 (3A) | by day: running, full power, braking, emergency; to the sides and behind |
| M002 at 21:40 (3A) | at night, cab lamp on and off: every dial can be read, the lamps that are off look off |
| L045 at 10:05 (3D), heavy rain | drops, the wiper's clean strip, drops on the side window |
| S061 at 08:20 (3D) | standing at Ernakulam: throttle and brake, head out, on foot |
| M135 at 08:35, M087 at 09:07 (3A) | the second one after its turn at Shoranur: the cab leads with the short hood again; head out on both sides; on foot through the cab |
| M095 at 04:42 (3A), heavy rain | full brake, emergency, from outside with the lit cab |
| a studio, both classes abreast | by day and at night from six places outside: the cab lamp lights the own cab only, the other diesel's stays dark; driver and assistant sit in their seats |

- The locomotive has one cab and always leads with the short hood; there is no rear cab to look at.
- By day the sky lights dark greys blue. The desk's grey is therefore a little on the warm side.
- On foot the eye is 1.58 m above the new floor. The seat and the desk are left out of the free floor (baked for the test with `tools/blender/bake_cab_floor.py`,
  `-6.2 -3.86 1.98 --one` for the 3A, `-6.45 -4.2 1.98 --one` for the 3D; the shared grids get it when the branches come together).
- The yard's picture of the WDM3D (`assets/textures/yard_stock/ir_wdm3d.png`) was made again with the new windows. Use `TRAIN_GAME_NO_STOCK_WEAR=1` with
  `tools/bake_yard_stock.gd`: the yard's other vehicles are clean.
- Not measured: the time on the graphics card.
- Another train's diesel shows the author's old cab through its windows, as every class does (`docs/cabs/system.md`): the working desk stands only in the player's.

**Guessed in the building**

- The floor stands 0.22 m above the vehicle's own sheet, so that a seated driver looks over the sills. Nothing of it is seen from below.
- All sizes; the speedometer's place at the inner end of the shelf, turned to the driver; the words on the four breakers; the gauges' full scales; figures drawn somewhat larger
  than on the real gauges, so that they can be read at 1600x900.
- The two brake levers' marks; the brake end of the throttle's slot is there and never used.
- The things that lie about: check list, walkie-talkie, first-aid box, extinguisher, fans.

## 11. What could not be found out

- Any measured size of cab, desk, gauge or window.
- The way the A9 lever goes on this desk, and its marked positions.
- The full scale of the air gauges and load meter of the later desk; the words on the eight lamps.
- Where the horn buttons are on the WDM3D desk of V1.
- Whether a WDM3A of a Kerala working in 2020-2026 had the later desk. Ernakulam shed had few of either class [L] (T2).
- The colour of the later WDM3D's floor and the inside of its roof.

### Would need a download

| File | Publisher | Size, licence | Would settle |
|---|---|---|---|
| https://scr.indianrailways.gov.in/scr-view/HQ/Head%20Quarter/1659008799735-ALCO%20Study%20Material-English.pdf | South Central Railway | not shown | handles, positions, gauge values, breakers |
| WDG3A operating manual, May 2012: https://www.scribd.com/document/470527776 | uploaded by a reader, from DLW | needs an account | same desk and control computer, with pictures |
| "ALCO loco contactors", rskr.irimee.in | railway training centre | not shown | little; names of breakers |

## 12. Sources

IRFCA pages were looked at in the browser, nothing was saved. Pictures are for looking only.

**Videos** (frames looked at)
- V1 WDM3D, short hood leading, driver left, 110 km/h: https://www.youtube.com/watch?v=H_trDRoPCQU (RF bipin). **Best source.**
- V2 WDM3A, long hood leading, driver right: https://www.youtube.com/watch?v=jsJVLJhi7J8 (RF bipin)
- V3 WDM3A, long hood leading, driver right, back wall at 2 and 600 s: https://www.youtube.com/watch?v=w3Pd-GgpmhI (RF bipin)
- V4 WDM3D, long hood leading, driver left, yellow desk: https://www.youtube.com/shorts/IwIkleM8nJ8
- V5 cover pictures only: a) speedometer box https://www.youtube.com/watch?v=dLeEdxj4g3E ; b) starting panel https://www.youtube.com/watch?v=V5Gbct6mxNI ; c) horn buttons https://www.youtube.com/watch?v=Ds2tqIji6LQ ;
  d) cab with driver on the left https://www.youtube.com/watch?v=kXTmEc3YLp0 ; e) night, green desk https://www.youtube.com/watch?v=ojzl5uHNfi0

**Pictures**, all under https://www.irfca.org/gallery/Locos/Diesel/DieselCab/ (name + `.html`)
- P1-P6 new WDM3D, Krishnarajapuram shed, 4 January 2004, Bharath Narayan: Picture_019s.jpg to Picture_026s.jpg (P1 = desk, P2 = lamp strip and switches, P3 = wall gauges, P4 = GE computer, P5 = governor, P6 = room; the numbers do not follow the file names)
- P7 WDM3A 18536, Ernakulam, December 2009, Jimmy Jose: IMG_0147a.jpg, IMG_0145a.jpg
- P8 WDM2 18484, Ernakulam, 31 May 2004, Jimmy Jose: Sany0430.jpg
- P9 WDM2 17805, Ernakulam, Jimmy Jose: SANY0092.jpg, SANY0093.jpg, SANY0095.jpg, SANY0096.jpg
- P10 18600, Madgaon, 31 October 2004, Rahul Devesher: Dscn0835.jpg
- P11 notch wheel, WDM2 16200, 2002, PVS Praveen Kumar: photo4.jpg

**Texts**
- T1 IRFCA, diesel locomotive classes: https://irfca.org/faq/faq-loco-2d.html
- T2 Wikipedia, WDM-3A and WDM-3D: https://en.wikipedia.org/wiki/Indian_locomotive_class_WDM-3A , https://en.wikipedia.org/wiki/Indian_locomotive_class_WDM-3D
- T3 IRFCA, switches of the WDM2 and its short-hood variant (Apurva Bahadur): https://irfca.org/docs/wdm2-switches.html , https://irfca.org/docs/wdm2-jumbo.html
- T4 Normal readings: short texts shown by the search engine for the manuals in section 11, not the manuals themselves
- Body sizes: the game's `game/train_body_loco_shapes.gd`, `tools/blender/port_ir_stock.py`
