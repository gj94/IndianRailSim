# WAP7: the driver's cab

Reference for modelling the cab and making its instruments and controls work. Researched 27 December 2026.

**How sure each point is**

- **[C] confirmed**: seen or stated in two independent sources (two different locomotives in two photographs count).
- **[L] likely**: one good source, or one picture of one locomotive.
- **[G] guessed**: worked out or assumed by the writer. Do not build on it without a look at a picture.

No official manual could be read directly (section 11), so no point rests on one. Letters in brackets such as (P1) are the
sources in section 12. "Seen" means seen in a still picture. **No video was watched**; where a video is named, only its cover
picture was seen. The WAG-9 has the same desk as the WAP7 [C] (P9, T1, P11), so WAG-9 sources are used and named as such.
"Left" and "right" are the driver's, looking forward. "Far" is towards the windscreen, "near" towards the driver.

## 0. What is built (27 December 2026)

The working desk: `assets/models/cabs/wap7_desk.glb` (32,187 triangles in place of 92,557; built by
`tools/blender/build_cab_desk_wap7.py`), described in `game/cab/wap7.gd`; the display is `game/cab/wap7_screen.gd`, the small window of
the speedometer `game/cab/wap7_window.gd`; tests in `tests/test_cab_wap7.gd`. The system: `docs/cabs/system.md`.
In sections 1 to 12 the research stands as it was; where the manuals or a second look at the pictures say otherwise, this section counts.

**What moves, and how sure it is**

| Part | Moves with | Sure |
|---|---|---|
| Speedometer | speed; 0 at eight o'clock, 90 at the top, 180 at four, 1.33 degrees for each km/h | scale [C] |
| Window in the speedometer | the time | [L]: on one Medha dial of a WAP4 it showed time and energy. The Secheron type (black dial, red figures) shows the speed there, but that is not the type built. What the type with yellow keys shows was not seen. Energy is not in the game |
| BOGIE 1, BOGIE 2 | the pull the simulation uses, per cent of the greatest at a stand | scale [C]; which 100 % is meant [G]. Both read the same: the game has one pull |
| Throttle | the power ordered, pushed away from the driver up to TE MAX; at 0 on the train brake | way and marks [C]; 25 degrees each way [G] |
| Reverser | F in the cab in use, 0 in the other, R while the engine sets back | letters [C]; way of turning [G]; 35 degrees [G] |
| A9 | the brake **ordered**: Running, Initial from the first touch, up to Full service; Emergency in an emergency | order of the marks and way of turning [L]; angles measured from a WAP-5 [L] |
| Horn stick | tips away from the driver while the horn sounds | [G]. On one WAP5 the far side is lettered HT (high tone), the near side LT (low tone) [L]; the game has one horn. No such letters were seen on a WAP7, so there are none |
| ZLC; BLPR and ZPRD | cab lamp; headlight off, dim, full | places [C] |
| ZLI | switched on as it gets dark, with the light of the dials | [G]: nobody switches it in the game |
| Display | below | layout [C] (ARC manual, page 8) |

**The display.** Speed as a number and a ring, red from 130 km/h (the manual's limit for the WAP7 [C]); W, the pull demanded, and X, the pull
given; cab in use, direction, class and number; pantograph up or down; time; BC applied or released; the signs AUTO and EMERGENCY, red
with the arcs drawn in when they act [C].
- *Kilonewtons are the game's own.* A locomotive's train has its real mass and a greatest pull of 322.6 kN up to 4.5 MW (`sim/stock/ported_stock.gd`), so
  force = mass x acceleration by the motors. W is the handle's share of what the engine could give at this speed; X is what it gives.
- `BC` follows the brake effort of the game (above 2 %), not a pressure.
- The ring runs from 0 to 180 over 280 degrees [G]: measured on the manual's picture at 52 km/h.
- `--`: date, processor numbers, input power, frequency, line voltage, primary current, battery, main reservoir, brake pipe.
- Grey: main breaker, subsystems 1 to 20, protective relays, LSP, BPCS, ANTISPIN, LOCO, PARKING, VIGILANCE. For a healthy subsystem the real page is green; the
  game does not know, so it does not say so.
- APPLIED is written in orange [G]: the manual shows only RELEASED, in green.
- The locomotive number 39002 is the one painted on the model's side.

**What stands still, and why.** Brake cylinders, main reservoir, feed pipe, brake pipe, air flow, parking brake, line and battery volts: no such value in the
game; at their zero stop. SA9, BL (turned to D), ZPT, BLDJ, BLCP, BLHO, ZTEL, ZBAN, ZLDD, ZLFW, ZLFR, BPFL: nothing in the game stands behind them. All
lamps and lit buttons are dark, LSDJ, LSVW, LSFI and the buzzer with them. Dark means deep, dull glass of the lamp's colour, so that
nobody takes it for lit; the caps of LSDJ and LSVW are nodes of their own (`Lamp_lsdj`, `Lamp_lsvw`), lit by one line in `game/cab/wap7.gd` if they are wanted. The emergency stop does not move: the A9 shows the emergency brake. No electric
brake: the game counts the WAP7's brake as an air brake, so the BE side of throttle, meters and display is never used.

**Put right after a second look at the pictures**
- The instrument hood is one piece with a lip, its ends turned to the driver [C] (P1, P10, P11). The lid falls towards the windscreen by 5 cm [G]: so no more of the track is hidden than before.
- The bogie meters have cream frames, the battery and line meters black ones [L] (P3). Paddle switches stand in bright plates with two screws [C] (P1, P3).
- On ZPRD, FULL is up and DIM is down [L] (P3).
- The speedometer of the grey box with two rows of yellow keys (P5, P11) was built, with the 0-180 dial of P1 and P10 [C].
- Small black engraved plates name the panels and handles on lid and desk [L] (P1, P10).
- No maker's name is lettered on anything.

**At night** the air gauges glow pale green-white with luminous needles, the four meters yellow-orange, the speedometer green (sections 3, 4, 6); the display
gives 85 % of its daylight brightness and lights nothing around it. One small warm lamp above the driver's hands lights the desk.

**Sizes** are all [G]: panels A and C 32 cm high, the display 1.07 times the real unit (its maker gives 316 x 214 mm [L]), scaled from the pictures to the desk that was there.

## 1. In short

- The driver sits on the **left**, the assistant on the right [C].
- The desk has three black panels in a shallow angle round the driver: **B** (air gauges) left, **A** (meters, lamps,
  switches) in front, **C** (display, lights, buzzer) right. A fourth, **D**, is at the assistant's far right [C].
- The speedometer is not on the desk. It hangs in its own box on the **pillar between the two windscreens** and reads
  **0–180 km/h** [C].
- The throttle is a stick with a black ball, right of the driver. **Pushed forward it pulls the train; drawn back it brakes
  electrically** [C].
- The train brake (A9) is a **turning** handle on a raised step at the driver's left; the engine brake (SA9) is a yellow valve
  on a lower pedestal beside the seat [C].
- The game knows speed, power, brake order, emergency, horn, headlight and wipers. It knows **no** pressure, voltage or
  current, so all four air gauges and both voltmeters stand still.
- The older WAP7 cab in the game (`game/wap7_cab_view.gd`) differs from the real one: its speedometer ends at 160, its
  power and brake needles run 0–100 % on dials the real cab does not have, and it has four lamps (power, coast, brake,
  emergency) that were not found in any real cab.

## 2. The room

### Seats and people
- Driver left, assistant right [C] (P1, P5, P6, P7, P9, P10, P11, T1).
- Two high-backed seats. Blue cloth with a dark back [C] (P1, P5); grey mesh in WAG-9 31082 [L] (P9); dark brown in 30201
  [L] (P10); brown imitation leather with headrest in a 2025 cab [L] (P13).
- A folding seat for an inspector on the back wall, 75 cm above the floor, was ordered by RDSO in 2023 [L] (T8 for the
  content, T9 for the document's existence). Not seen.

### Desk outline
- Painted sheet steel. From left to right: raised step with the A9 plate; panel B, angled to the driver; panel A straight
  ahead; panel C, angled back towards the driver [C] (P1, P5, P10).
- A sheet-steel lip runs along the top of A, B and C and shades them [C] (P1, P10, P11, P12).
- Panel C's box ends the instrument hood near the centre pillar. The assistant's half is a lower, plain desk top [C]
  (P1, P10, P15).
- Below the desk: open foot space for the driver, a closed cupboard in the middle, open foot space for the assistant [C]
  (P1, P12, P15).
- Lower pedestal beside the driver's seat, left, for the SA9 [C] (P2, P10).

### Dimensions
**No dimension of the cab, desk or windscreen was found.** Known: the body is 3152 mm wide and the locomotive 20562 mm over
buffers, both for the WAG-9 [L] (T1). The WAP7 shares the body width [G]. Everything smaller has to be scaled from pictures.
Proportions read off P1 and P10, all [G]:

| Part | Proportion |
|---|---|
| One air gauge plate (square) | about half of panel B's width; the four fill the panel |
| Panel A | about twice as wide as high |
| Narrow meters (U, bogie 1, bogie 2) | about 1 wide to 2 high; the battery meter is square and as wide as two of them |
| Speedometer face | a little wider than one air gauge plate |

### Glass, doors, walls
- Two large front windscreens with rounded corners and a broad pillar between them [C] (P1, P10, P11, P14).
- A grille of vertical bars with a few cross bars outside each windscreen [C] (P10, P11, P12, P14).
- One wiper to each windscreen [C] (P11, P14). The arm turns on a point below the glass [L] (P11).
- Side of the cab, from back to front: a side window, then a fixed quarter window with a slanted front edge [C] (P5, P10).
  The side window slides [L] (P5).
- Sun blinds: a flat hinged or roller blind at the top of the windscreen, in cabs of 2020 and later [C] (P12, P13).
- Fan in a wire cage high in the driver's outer corner [C] (P1, P10). One for the assistant on the other side [C] (P13, T1).
- Outside doors in the side walls behind the seats [L] (P13).
- Back wall: a door to the machine room, near the middle [L] (P7, taken through that doorway; P4 shows the corridor
  behind). What else is on the back wall was not seen.
- Ceiling: perforated bright metal sheet with a long flat lamp [L] (P13, 2025). Older cabs: plain painted, small box lamps
  [L] (P5).

### Colours
| Locomotive | Desk | Walls | Source |
|---|---|---|---|
| 30201 (first of the class) | very light grey | same | P10 |
| 30202 | whitish | same | P6 |
| 30209 | blue-grey | blue-grey | P5 |
| Unnamed WAP7, 2009 | light grey | cream | P1 |
| 30221, new in 2004; WAG-9 31082 | mid grey | mid grey | P7, P9 |
| Unnamed, 2020s, with Kavach | teal | teal | P11 |

All [L] one by one. That the colour differs from one locomotive to the next is [C]. Panels are black with white engraved
letters and visible screws [C]; one late cab has a pinkish-buff panel A [L] (P12). Yellow stickers with printed labels are
common later additions [L] (P11). The speed limit is painted above the windscreen ("140 km/h" with Hindi text, or
"MPS-140 KMPH") [C] (P12, P13).

### View from the seat
The driver looks through the left windscreen, bars across it, wiper at its inner side. The speedometer box stands at the right
edge of the view, slightly above the desk. The lip of the desk cuts off the ground close ahead [C] for the arrangement
(P1, P10, P11). How much track is hidden is not known.

## 3. Panel B: air gauges

Four round gauges on black square plates, two by two [C] (P2, P5, P10, P11).

| Place | Shows | Scale | Sure |
|---|---|---|---|
| Top left | Brake cylinders, two needles: bogie 1 left, bogie 2 right | 0–7 kg/cm², figure at each 1 | contents [C] (P2, T1); top end [L] (read on the WAP-5, P8) |
| Top right | Main reservoir (left needle), feed pipe (right needle) | figures 0, 2, 4, 6, 8, 10; top end probably 12; kg/cm² | contents [C] (P2, T1); figures [L] (P5); top end [G] |
| Bottom right | Brake pipe, one needle | 0–7 kg/cm², figure at each 1 | contents [C] (P2, T1); scale [C] (P5, P8) |
| Bottom left | Air flow into the brake pipe: dark pointer and a red pointer set by hand | fine ticks, no unit readable | contents [C] (P2, T1); red pointer [L] (P2) |

- **Colours.** The three pressure gauges: black dial, white figures and needles [C] (P5, P10). The air-flow gauge: white dial
  in a black ring [C] (P2, P10). WAP-5 30003 has white dials with black needles [L] (P8).
- **Makers.** SAB WABCO on the WAP7 [C] (P2, P5); Davies & Metcalfe on the WAP-5 [L] (P8).
- **Two-needle gauges.** Both zeros are at the bottom (6 o'clock). The left needle climbs the left side clockwise, the right
  needle the right side anticlockwise; both end near the top. About 170° each [L] (measured from P5 and P8). A gap in the ring
  at top and bottom separates the halves [C] (P8, P11).
- **Brake pipe.** 0 at about half past seven, 7 at about half past four, clockwise, about 270° in all, so about 39° for each
  kg/cm² [L] (measured from P5, P8).
- **At night** the dials are lit and glow pale green-white [L] (P11).
- **Values in service** (for the resting position, section 9): brake pipe 5.0 [C] (P5, P8, T1); feed pipe 6 [C] (P5, T1);
  main reservoir between 8 and 10 [C] (compressors start and stop there, T1; about 9 in P5); brake cylinders 0 with the
  brake off.

**Parking brake gauge.** A fifth, white gauge in a black ring, in its own sloping box left of panel B, with "AR" (applied) and
"PR" (released) lettered on it. Seen in 30209 and in the 2009 locomotive [C] (P2, P5); absent in 30202 [L] (P6) and 30201 [L]
(P10). *Contradiction:* a WAG-9 handbook (T1) says the parking brake gauge does not apply to the WAP7. The pictures count for more. Its
scale could not be read; released is given as 5 in one text and 6 in another [L].

## 4. Panel A: meters, lamps, switches

Top left, side by side [C] (P1, P3, P5, P10, P12):

| Meter | Shows | Scale | Look |
|---|---|---|---|
| UBA | Battery voltage, V | figures 50, 100, 150; green zone about 90–110 [L] (P3) | Square with a quarter-circle dial [C] (P3, P7, P9); 30209 has an upright straight scale [L] |
| U | Overhead line voltage, kV | 0, 10, 20, 30; green zone about 20–27 [L] (P3) | Narrow, upright, pointer moves up |
| BOGIE 1 | Pull and electric brake of bogie 1, per cent | 100–50–**0**–50–100, zero in the middle [C] (P3, P5) | Narrow, upright; pull above zero with a green band, brake below with a red band [L] (P3) |
| BOGIE 2 | The same for bogie 2 | same | same |

- Pointers are thin and dark, moving up and down [C] (P3, P5, P12). Dials cream or white, frames black or cream [C].
- **At night** all four are lit from inside, yellow to orange [L] (P14, loco 30300).
- There is **no ammeter** on the desk: none seen in any picture [C], none in the texts.
- Whether "100 %" means the greatest pull at a standstill (322.6 kN, T1) or the greatest available at that speed was not
  found out. See section 9.

Lamps (colours as seen; the lamp glass shows its colour unlit too):

| Lamp | Place | Colour | Lights when | Sure |
|---|---|---|---|---|
| LSDJ | top row, 1st | red | main breaker open; goes out when it closes | [C] (P1, T1) |
| LSHO | top row, 2nd | yellow | the locomotive supplies the coaches (hotel load); no use on the WAG-9. Seen lit in P11 and P13 | place, colour [C]; meaning [C] (T1, T2) |
| LSP | top row, 3rd | yellow | wheels slip; sand follows | [C] place, colour; [L] meaning (T1) |
| LSAF | top row, 4th | red | train parted / too much air flowing; with the buzzer | [C] place, colour; [L] meaning (T1) |
| LSVW | below, right | yellow | vigilance warning: driver has done nothing for 60 s | [C] place, colour; [L] meaning (T1) |
| LSCE | far left | amber | too hot, above 70 °C | [C] place, colour; meaning [L] |

*Contradiction on LSCE:* the handbook (T1) says the control electronics are too hot, the caption in P3 says the machine room.


Switches and buttons:

| Item | Type and place | Positions | Sure |
|---|---|---|---|
| BL | key switch, left | C – OFF – D; to D (driving) on the right | [C] (P3, T1) |
| ZBAN | paddle switch, above the row | OFF up, ON down (banking engine) | [C] place; [L] use |
| ZPT | pantograph, paddle, 1st in the row | pressed at one end raises, at the other lowers; springs back | [C] place; [L] action (T2) |
| BLDJ | main breaker, 2nd | OFF up, ON down; springs back | [C] place; [L] action |
| BLCP | compressors, 3rd | OFF, AUTO, MAN | [C] (P3, T1) |
| BLHO | hotel load, 4th | OFF, 0, ON | [L] (P3) |
| ZTEL | limits pull (to about 300 kN), 5th | OFF, ON | [L] (P3) |
| BPCS | lit push button, green | constant speed | [C] (P3, T1, P13) |
| BPPB | lit push button, red | parking brake; lit when applied | [C] (P3, T1) |
| BPVR | push button, yellow | resets the vigilance warning | [C] place, colour; [L] use |
| Emergency stop | red mushroom on a yellow disc, lower right | press: latches; twist to free | [C] (P1, P5, P10, T1) |

**The emergency stop is not only a brake.** It opens the main breaker, brings pull and electric brake to zero, lowers the
pantograph and empties the brake pipe [L] (T1).

## 5. Panel C and the display

- **Older display (as built).** A small unit at the left of panel C with a yellow-green text screen, 4 lines of 40 letters, five keys in
  a cross and three in a column. Off: grey-green [C] (P1, P10, P14).
- **Newer display.** A colour screen of about 10.4 inches fills the same place, lettered "DRIVER DISPLAY UNIT"; to its right a
  round grey part and an orange and grey block (key or socket) [C] (P11, P12, P13).
- **What the newer screen shows** (home page) [C] in outline (P11, P13, and the maker's description T3):
  - a speed dial with figures below it, its ring green on the left and red on the right;
  - upright bars at the left. The maker names pull/brake with the demand beside it, line voltage 0–30 kV, primary current;
  - four small green values under the dial; a strip of small status boxes above; a yellow text area for messages.
  - Battery voltage green, red below 86 V; the red part of the speed ring starts at the speed limit, set to 130 for the
    WAP7 [L] (T3, read only in search results).
  - Other pages: subsystems, high voltage, inputs and outputs, converters, motors, auxiliaries, brakes, energy, temperatures,
    pressures, faults [L] (T3, T4).
  - The dial's highest figure could not be read. Screens differ by maker (P11 and P13 differ).
- **LSFI**, red lamp beside the display: flashes with a serious fault. **BPFA**, amber lit button below it: lit with any
  fault, pressed to acknowledge [C] place and colours (P1, P10, P14); [L] meaning (T1).
- Upper row: ZLC (cab lamp), ZLI (instrument lamps), ZLDD (driver's desk lamp), OFF/ON [C] place (P3, T1); meaning of each
  [L] (T1).
- Lower row: **BLPR** headlight, R – OFF – F; **ZPRD** headlight FULL / DIM (one text calls BLPR "bright" and ZPRD "dim"; the caption in P3 was preferred); ZLFW white marker lamps; ZLFR red marker lamps
  [C] (P3, T1).
- **BPFL**, orange knob at the lower right: flasher light [C] (P1, P10, P14, T1).
- Buzzer grille, round, top right [C] (P1, P10, P11). Different tones for vigilance, overspeed and air flow; 1170 Hz for fire
  [L] (P3 captions).

**Panel D** (assistant, far right): ZLDA desk lamp, BPVG green button (vigilance), 110 V socket, ZLH [L] (P2, one locomotive).

## 6. Speedometer

- In a box on the centre pillar, turned to the driver; the box often has slots on top [C] (P1, P10, P11, P12, P14).
- **Scale 0–180 km/h**, figure at every 20 from 20 to 180 [C] (P1: 2009 WAP7; P10: 30201; P9: WAG-9).
  *Contradiction:* texts give 0–160 for the WAP-5 recorder and 120 for the WAG-9 (T2). Three pictures show 180.
- Zero at the lower left (about 8 o'clock), 90 at the top, 180 at the lower right (about 4 o'clock), clockwise, about 240° in
  all, so **1.33° for each km/h** [C] (measured in P1, same layout in P10).
- Light dial, dark needle, "km/h" under the top [C]. Lit green at night [C] (P11, P14).
- A small number window in or under the dial [C] (P1, P10, P11). What it shows (speed, time or distance) was not read.

| Type | Seen in |
|---|---|
| Pale blue-green square, window in the lower part of the dial, small keys (Memotel type) | 30201, 30202, WAG-9 31082 (P10, P6, P9) |
| Grey housing, keypad of 15 below; nameplate probably Medha Servo Drives, Hyderabad [L] | 2009 WAP7 (P1); similar: 30300 (P14) |
| Black housing, two rows of yellow keys | 30209 (P5), Kavach-era cab (P11) |
| Black dial with red figures | one IGBT-converter locomotive [L] (P16) |

- Overspeed (T1, WAG-9 handbook) [L]: a tone of 745 Hz at 105 % of the limit, emergency brake at 110 %.

## 7. Handles and pedals

### Throttle (master controller)
- Black plate on the desk at the driver's right, in the corner between A and C. Straight stalk, large black ball, slot running
  far–near [C] (P1, P5, P6, P10, P11, P12).
- Marks from far to near: **TE MAX, 2/3, 1/3, 0, 1/3, 2/3, BE MAX** [C] (P1; 30202 has the same order with fewer marks, P6).
- **Power: push away from the driver. Electric brake: draw towards the driver** [C] (P1, P6, T5).
- It moves without steps [L] (T8). One text names steps at 33, 67 and 100 % (T1), which are the engraved marks.
- The angle of travel was not found.

### Reverser
- On the throttle's plate, beyond the throttle. A black lever turning on an upright pin, its long end pointing left [C]
  (P5, P13, P15a). In 30202 a thin rod with a small ball [L] (P6).
- Letters stand to the **right of the pin: R far, 0 in the middle, F near** [C] (P5: 30209; P15a: 37296).
- So for forward the pin's right side turns towards the driver and the long end swings **away** from the driver [G] (worked out
  from the letters; not seen moving).
- It turns only with the throttle at 0 and the locomotive standing [L] (T1; another text says below 2 km/h).

### Automatic brake (A9: the whole train)
- Black square plate on the raised step, left. Round metal head, short handle with a black ball that lifts off; one handle
  serves both cabs [C] for the look (P2, P5, P10); [L] for the single handle (T1).
- Positions in order: **Release, Running, Initial application, Full service, Emergency**, then **Neutral** (handle off) [C]
  (P8, T1; P5 shows the last ones).
- Turns **anticlockwise, seen from above, to apply** [L] (P8, WAP-5 30003). Clock positions there, 6 o'clock towards the
  driver: Release 6, Running just after it, Initial about 4.30, Full service about 2, Emergency about 1.30, Neutral 12.30.
  30209 has Full service and Emergency on the same side (P5). In 30201 (P10) the ball lies towards the left, which does not
  fit this arc; the locomotive stands idle there.
- Brake pipe at each position, kg/cm²: Release 5.4, Running 5.0, Initial 4.6, Full service 3.35, Emergency 0, Neutral 0 [L] (T1).
- **Newer brake (Knorr CCB).** The handle moves far–near like the throttle; REL 5.5, RUN 5.0, MIN 4.5, FS 3.0, EMER 0 [L]
  (T1). Which way applies was not found, and no picture was seen.

### Engine brake (SA9: locomotive only)
- Yellow or metal valve body with a black-grip handle, on the lower pedestal by the seat [C] (P2, P10, reddit thumbnail).
- Apply and Release; lifting the ring under the handle releases the engine's share of the train brake [L] (T1). Which way it
  turns was not found.

### Others
- **Horn:** short stick with a black ball in a ribbed rubber boot, at the back of the desk between B and A, plate "HORN" [C]
  (P1, P10, P12). A second one on the assistant's desk [C] (P1, P15). Which direction gives the high and which the low note: not found.
- **Pedals:** three metal buttons on a sloping plate, left to right SANDING, PVEF (releases the engine brake), VIGILANCE [L]
  for the names (P5), [C] for three buttons (P5, P7).
- **Wipers:** driven by air, speed adjustable without steps, can be moved by hand [L] (T1). The control was not found. A steel lever
  near panel D may be one [G].
- **Vigilance:** any action resets it, also the pedal, BPVR and the assistant's BPVG. Works above 1.5 km/h; lamp after 60 s,
  tone, then the brake after about 8 s more [L] (T1). Texts disagree on how long a reset must wait (32 s, 160 s, 3 min).

### How the handles move
| | Throttle | A9 | SA9 | Reverser |
|---|---|---|---|---|
| Standing, train braked | 0 | Initial or Full service | Apply | 0 or F |
| Power on | far, up to TE MAX | Running | Release | F |
| Coasting | 0 | Running | Release | F |
| Electric brake | near, up to BE MAX | Running | Release | F |
| Train brake | 0 | Initial to Full service | Release | F |
| Emergency | 0 | Emergency | — | F |

[L]: follows from the positions above; the columns are not from one source.

## 8. Differences, and which cab to build

| What | Older | Newer | Sure |
|---|---|---|---|
| Display | green text, keys | colour screen (P11, P12, P13) | [C] |
| Train brake | turning A9 | Knorr, moved far–near | [L] (T1) |
| Speedometer | pale blue-green Memotel type | grey or black types | [C] that they differ; order in time [L] |
| Kavach | none | screen with keys, lettered "KAVACH LP-OCIP" | [C] (P11, P15a) |
| Place of the Kavach screen | — | on a bracket **above panel B**, with an operating strip below it: black knob, blue and red buttons (P11). In 37296 it stands at desk level just beyond the reverser (P15a), so in that cab it takes the usual place of panel C or stands before it | [L] each |
| Cab | as described | 30333 (2025): new desk, one large windscreen; 37419: "crew-friendly" cab; some with air conditioning | [L] (T6, T7) |

- **Builders:** CLW from 1999, BLW from 2016, PLW from 2017 [L] (search results). **No difference that depends on the
  builder was found.** Pictures could not be tied to a builder, except those at CLW (P7, P9).
- The Kavach screen shows a speed dial, distance bars, a signal aspect and messages [C] (P17, T10).

**Recommended: the usual cab in its present-day form.**
1. Desk, gauges, handles and pillar speedometer as in P1 and P10: light grey desk, light walls, blue seats, black panels,
   turning A9, yellow SA9, 0–180 speedometer. This desk was seen in at least eight locomotives, in pictures from 2003 on, is
   legible and is almost fully labelled.
2. In panel C the **colour display**. It is right for a railway of today, it can show the speed and pull the game really has, and
   no value has to be invented. If the home page cannot be drawn well enough from P11 and P13, use the green text
   display of P1, switched on but blank.
3. No Kavach screen at first. The game's signal protection (`game/cab_protection.gd`) behaves in a similar way (warning,
   acknowledge, brake), so it could become its display later. That is for the user to decide.
4. Not the show cabs of 2025: single locomotives, hardly documented.

## 9. What the game can drive

Names from `sim/train.gd`, `game/cab_brake.gd`, `game/cab_protection.gd`, `game/ported_train_view.gd` and
`game/weather_state.gd`, read on 27 December.

| Part | Value in the game | How | Note |
|---|---|---|---|
| Speedometer needle | `speed` × 3.6 | −120° + 1.333° × km/h from the top, stop at 180 | exact |
| Number window, display speed | `speed` × 3.6 | whole km/h | that it shows speed is [L] |
| Bogie 1 and 2 meters, upper half | `CabBrake.power(t)` with `traction_acceleration()` | see below | both read the same: the game has one pull for the whole locomotive |
| Throttle | `controller` above 0 | 0 at the mark 0, 1 at TE MAX | on the brake it stays at 0 |
| A9 handle | `controller` below 0; `emergency` | 0 = Running; just below 0 = Initial; −1 = Full service; `emergency` = Emergency | shows the **order**, not the built-up brake |
| Reverser | the cab in use (`cab_end`) | F in the cab in use, 0 in the other | `speed` is never negative. R fits only while the train sets back behind a signal (`cab_protection.gd`) |
| Horn stick | `horn_sequence`, or the player's horn key | tip while it sounds | which way it tips is not known |
| BLPR, ZPRD | `headlight_mode` 0, 1, 2 | OFF; F with DIM; F with FULL | exact |
| ZLC | `cab_lamp` | OFF / ON | exact |
| Dial lighting | the game's night instrument lights | pale green, yellow-orange, green (sections 3, 4, 6) | |
| Wiper control | `WeatherState.wiper_mode` | — | the control's place was not found |
| Display: brake order or effort | `CabBrake.effort(t)` 0–1 | only as "brake effort, % of full service" | the real cab has no such gauge; do not put it on a pressure gauge |
| LSDJ red | `max_power` = 0 (dead line, failed engine) | possible | the breaker is not simulated: **ask first** |
| Buzzer, LSVW | `cab.warn` (signal warning to acknowledge) | possible | the real LSVW is for vigilance, not signals: **ask first** |
| Emergency stop button | `emergency` | only if the user wants it | the real one also drops the pantograph; the A9 shows the emergency already |

**Pull in per cent.** `power()` alone is the *demand*. The pull really acting, against the greatest at a standstill, is
`power(t) * traction_acceleration() / max_accel * 100`. It falls at speed, as the real pull does. Which of the two the real meter
shows is open (section 4). Suggested: the second for the meters, and the throttle for the demand [G].

**Brake.** The game counts the WAP7's brake as an air brake (`kind()` gives AIR), so the lower half of the bogie meters and
the BE side of the throttle have no value of their own.

**Computer driving.** `controller` changes the same way, so the handles follow without extra work. Smooth them, as it can jump.

### Parts with no value in the game: they stand still
- Brake cylinder gauge (both needles), main reservoir, feed pipe, brake pipe, air flow, parking brake gauge.
- Battery voltmeter (UBA), line voltmeter (U).
- Lower half (electric brake) of the bogie meters.
- SA9 handle; BL key; ZPT, BLDJ, BLCP, BLHO, ZTEL, ZBAN; ZLI, ZLDD, ZLFW, ZLFR; ZLDA, ZLH, BPVG.
- Lamps LSHO (the game has no hotel load), LSP, LSAF, LSCE, LSFI; buttons BPFA, BPCS, BPPB, BPVR, BPFL.
- Pedals: sanding, PVEF, vigilance.
- On the display: line voltage, primary current, battery, temperatures, pressures, energy, faults.

The brake effort of the game must not be turned into a pressure.

## 10. For the user to decide

Settled for the first showing in `docs/cabs/system.md` ("Settled for the first two"); still the user's to change, above all where the still needles rest.

1. **Where the still needles rest.** At zero (the locomotive looks dead) or painted at a normal running value: brake pipe 5, feed
   pipe 6, reservoir 9, cylinders 0, line 25 kV, battery 110 V. The second looks right while running but is wrong when braking,
   since the brake pipe would stay at 5.
2. **Display in panel C:** colour screen (recommended) or green text.
3. **Kavach screen** above panel B, driven by the game's protection: yes, later, or never.
4. **Throttle on the brake:** stay at 0 (matches the game's air brake, recommended) or go to BE as well.
5. **LSDJ on a dead line, LSVW and buzzer for a signal warning:** use them or leave them dark.

## 11. What could not be found out

| Gap | What would settle it (for a person to look at) |
|---|---|
| **Dimensions** of desk, panels, windscreens, seat height | CLW drawings 1209-08-… (desk, seat) and CLW specification MS/3/117; not found online. A photograph of the desk with a rule or a person in it would help |
| **The colour display's home page**, legible | *Settled:* ARC manual, page 8 (section 0) |
| **Movement of A9, SA9, reverser and horn**; Knorr handle | [RwbUthzueKA](https://www.youtube.com/watch?v=RwbUthzueKA) "cabin view and features"; [qKEXQ7_hVmM](https://www.youtube.com/watch?v=qKEXQ7_hVmM) "How to start". Not watched, time marks not known |
| **What the bogie meters show at speed** (demand or real pull) | [q8m8iniNFbU](https://www.youtube.com/watch?v=q8m8iniNFbU), Shatabdi at 130 km/h, loco 30300; the meters are lit on the cover picture. Watch them with full throttle above 100 km/h |
| **Back wall**, outside doors, ceiling in an older cab | [JebXX31R3wQ](https://www.youtube.com/shorts/JebXX31R3wQ) or [2dUCN0dMB84](https://www.youtube.com/shorts/2dUCN0dMB84), if the camera turns round |
| Top end of the main reservoir gauge, parking brake gauge and air-flow scale | a close picture of panel B; the best seen is P2 |
| Wiper control; what the speedometer's window shows | driver's manual (download list) |
| Whether both cabs are alike | nothing found that says otherwise; assumed alike [G] |

### Would need a download (nothing was kept; the user decides)
| Document | Publisher | Licence | Size |
|---|---|---|---|
| [Display manual, colour version](http://arc.net.in/PDF/ARC_Linux_DDU_User_Manual.pdf) | ARC | not stated | 2.3 MB, 35 pages |
| [Display manual, older version](https://www.arc.net.in/PDF/ARC_DOS_DDU_User_Manual.pdf) | ARC | not stated | not known |
| [Master controller manual](http://arc.net.in/PDF/ARC_Master_Controller_User_Manual.pdf) | ARC | not stated | not known |
| [WAP-5 driver's manual, volume A](https://rdso.indianrailways.gov.in/works/uploads/File/VOL-A%20DRIVERS-MANUAL-OF-WAP5.pdf) | RDSO, Indian Railways | not stated | not known; the site did not answer |
| [MS 494, inspector's seat](https://rdso.indianrailways.gov.in/uploads/files/MS%20494%20for%20provision%20of%20seat%20for%20inspecting%20official%20in%20Electric%20locomotives.pdf) | RDSO | not stated | not known |
| [WAP-5/WAG-9 brakes](https://www.irfca.org/docs/wap5-wag9-brakes.doc) | IRFCA | not stated; ask the site | not known |

The first two and the WAP-5 manual would settle most of the open points.

## 12. Sources

All pictures are **for looking at only**: no licence allowing use in the game was found for any of them. IRFCA asks to be
contacted before reuse.

**Pictures**

| | What | Used for |
|---|---|---|
| P1 | [Driver's desk](https://irfca.org/gallery/Locos/Electric/wap5_7/insidewap7/IMG_0092.JPG.html), unnamed WAP7, 23 May 2009, K. Kagzi, IRFCA | layout, throttle, speedometer |
| P2 | Same set: [brakes and panel B](https://irfca.org/gallery/Locos/Electric/wap5_7/insidewap7/IMG_0093.JPG.html), [panel D](https://irfca.org/gallery/Locos/Electric/wap5_7/insidewap7/IMG_0095.JPG.html) | gauges (caption names them), brake valves, panel D |
| P3 | Same set: [panel A close](https://irfca.org/gallery/Locos/Electric/wap5_7/insidewap7/Detailed%20view-Panel-A-WAP7%20loco.JPG.html), [throttle, A and C](https://irfca.org/gallery/Locos/Electric/wap5_7/insidewap7/IMG_0096.JPG.html) | meters, lamps, switches (captions) |
| P4 | Same set: [machine-room corridor](https://irfca.org/gallery/Locos/Electric/wap5_7/insidewap7/IMG_0078.JPG.html) | back wall door |
| P5 | WAP7 30209, December 2003, IRFCA: [panel 1](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/WAP7_Panel_1.jpg.html), [panel 2](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/WAP7_Panel_2.jpg.html), [cab 1](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/WAP7_Cab_1.jpg.html), [cab 2](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/WAP7_Cab_2.jpg.html), [pedals](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/WAP7_Pedals.jpg.html) | gauges in service, reverser letters, pedals, side windows |
| P6 | WAP7 30202, December 2003, IRFCA: [cab](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/WAP7_30202_Cab.jpg.html), [throttle](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/WAP7_30202_Throttle.jpg.html) | throttle marks, other reverser |
| P7 | [WAP7 30221, new at CLW](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/WAP7_seatless.jpg.html), November 2004, IRFCA | room without seats, pedals |
| P8 | WAP-5 30003, 2008, IRFCA: [dials](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/Dials.JPG.html), [brake](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/Brake.JPG.html) | gauge scales, A9 positions (sister class) |
| P9 | WAG-9 31082 at CLW, November 2005, IRFCA: [1](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/IMG_0681.JPG.html), [2](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/IMG_0683.JPG.html) | same desk, 0–180 speedometer |
| P10 | [WAP7 30201 "Navkiran"](http://www.egghof.com/Indien/Lokomotiven%20Breitspur/pages/WAP-7%20Cab.htm), photo Harald Hack | best whole view of the driver's side; the page says WAP-5, WAP-7 and WAG-9 cabs differ only in details |
| P11 | [Cover picture of 4MXkmwYanHo](https://i.ytimg.com/vi/4MXkmwYanHo/maxresdefault.jpg), titled WAP-7 at night | lit gauges, colour display, Kavach screen above B |
| P12 | [Cover picture of 2Q1pJhyu1c0](https://i.ytimg.com/vi/2Q1pJhyu1c0/oardefault.jpg), titled WAP 7 | colour display off, buff panel A, blind, horn |
| P13 | [Press picture, Kavach Prayagraj–Kanpur](https://static.pib.gov.in/WriteReadData/userfiles/image/image001O089.jpg), Press Information Bureau | colour display lit, ceiling, seats. Class not named in the text read: probably WAP7 [G] |
| P14 | [Cover picture of q8m8iniNFbU](https://i.ytimg.com/vi/q8m8iniNFbU/maxresdefault.jpg), WAP7 30300 | lit meters, green text display, bars, wiper |
| P15 | [Cover picture of JebXX31R3wQ](https://i.ytimg.com/vi/JebXX31R3wQ/hqdefault.jpg) | whole desk from behind, cupboard, second horn |
| P15a | [Cover picture of 8ESxu0rYRO8](https://i.ytimg.com/vi/8ESxu0rYRO8/oardefault.jpg), loco 37296 | Kavach screen (Kernex), reverser letters |
| P16 | [Cover picture of Yxp1s4_SahY](https://i.ytimg.com/vi/Yxp1s4_SahY/maxresdefault.jpg) | black speedometer, both wipers |
| P17 | Search-result thumbnail of a Kavach screen, [post](https://x.com/Amarrrrz/status/2023672301523497462) (post not opened) | Kavach screen contents |

The "reddit thumbnail" is the search-result picture of
[this post](https://www.reddit.com/r/trains/comments/shq7s8/footplating_the_nonworking_cab_of_a_wap7/); the page itself could not be opened.

**Texts**

| | What | Used for |
|---|---|---|
| T1 | [WAG-9 handbook](https://pdfcoffee.com/wag-9-book-english-pdf-free.html) (publisher not named) and [WAG-9 operating slides](https://www.slideshare.net/slideshow/3-wag9-operational-features-ppsx-traction/284084065) | names and meaning of lamps and switches, pressures, vigilance, brakes. The two agree so closely that they may share one origin, so they count as one source |
| T2 | Driver's manuals on Scribd, read **only in search results**: [1](https://www.scribd.com/document/430528811), [2](https://www.scribd.com/document/564720859), [3](https://www.scribd.com/document/853386005), [4](https://www.scribd.com/document/510412661) | switch action, recorder ranges |
| T3a | ARC colour display, user manual V5.0, pages 6 to 9, read on 27 December 2026 (looked at; nothing copied from it) | home page of the display, colours of its signs, 130 km/h |
| T3 | [ARC display unit](http://arc.net.in/Driver_Display_Unit.html); details of its manual only from search results | colour display |
| T4 | [NS Solutions display unit](https://nssolutions.in/driver-display-unit-ns1201.php) | display pages |
| T5 | ARC master controller manual, only from search results | throttle direction |
| T6 | [DT Next, May 2025](https://www.dtnext.in/news/chennai/royapuram-loco-shed-wins-beauty-contest-for-electric-locos-835079) | 30333 |
| T7 | [Post on 37419](https://x.com/ecor_railfans/status/1926319377000824923) | crew-friendly cab |
| T8 | [Another hobby simulator's source list](https://github.com/Heisenberg300604/bharat-rail-simulator/blob/main/web/docs/ASSET_CREDITS.md) | second-hand reports of RDSO papers (Kavach screen above panel B, inspector's seat). It calls its own dimensions approximate, so none were taken |
| T9 | RDSO list of modification sheets (search result) | that MS 494 exists, 26 July 2023 |
| T10 | [Kavach slides](https://www.slideshare.net/slideshow/kavach-rollout-and-it-s-implementation-ir/274936930), one slide seen as a search thumbnail | Kavach screen: 10.4 inches, contents |
