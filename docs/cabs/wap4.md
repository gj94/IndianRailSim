# WAP4: the driver's cab

Reference for modelling the cab and making its instruments and controls work. Researched 27 December 2026.

**How sure each point is**

- **[C] confirmed**: seen or stated in two independent sources (two different locomotives in two photographs count).
- **[L] likely**: one good source, or one picture of one locomotive.
- **[G] guessed**: worked out or assumed by the writer. Do not build on it without a look at a picture.

Letters in brackets such as (P1) are the sources in section 13. "Seen" means seen in a still picture; **no video was watched**, only
cover pictures. The WAG5, WAG7, WAM4 and WCAM locomotives have the same tap-changer controls, so they are used for close details and
named each time. "Left" and "right" are the driver's, looking forward. "Far" is towards the windscreen, "near" towards the driver.
Clock positions on the desk top are seen from above, 12 o'clock far, 6 o'clock at the driver.

## 0. What is built (27 December 2026)

The whole cab, desk and room: `assets/models/cabs/wap4_desk.glb` (63,310 triangles, 16 materials, one drawn sheet), built by
`tools/blender/build_cab_desk_wap4.py`, described in `game/cab/wap4.gd`; the red number is `game/cab/wap4_notch.gd`, the text display
`game/cab/wap4_text.gd`, the speedometer's window the WAP7's (`game/cab/wap7_window.gd`); tests in `tests/test_cab_wap4.gd`. The system:
`docs/cabs/system.md`. The vehicle's own cab (5,626 triangles at each end) is taken out by place while the working one stands there; the floor
and the shell stay. In sections 1 to 13 the research stands as it was, section 11 as the cab was before.

It is generation B in light grey, after 22603 and 22626 (section 9).

**What moves, and how sure it is**

| Part | Moves with | Sure |
|---|---|---|
| Speedometer | speed, 0 to 180, 1.33 degrees for each km/h | scale [C] |
| Red number | the notch: power ordered x 32, in whole steps of 0.4 s | the display [C], 32 notches [C], the time [L]; the link to a stepless throttle is **a choice** |
| Wheel | 0; + while the number climbs, N when it stands, − while it falls | places and order [C], angles [L], when it is where: a choice |
| MPJ, the reverser | F in the cab in use, 0 in the other, R while the engine sets back | marks [C], 40 degrees [G] |
| A9, red | the brake ordered: Running, first application, full service, emergency | order [L]; way of turning and angles [G], as in the WAP7 |
| Horn valve | pressed while the horn sounds; the nearer of two | [G] |
| ZPT | to 1 while a pantograph is up, else 0 | marks [C]; that 1 is the one in use [G] |
| BLPRF, BLPRD | headlight: off, dim (both on), full (BLPRF alone) | names [C]; both on for dim [G]; which way is on [G] |
| ZLC1 | cab lamp; off up, on down | [L] |
| Wiper valve | a quarter turn as the wipers run faster | [G] |
| LSGR, green | lit at notch 0 | [L] |
| LSB, yellow | lit with the reverser at 0 | [L] |
| Windows of display and speedometer | the time | that they show it [L] |

**What stands still, and why.** The five air gauges, current, both motor voltages, line and auxiliary voltage: the game does not know them; at their zero.
SA9, MPS (at 0), the BL key, the other 13 levers of the switch box, the push buttons, the assistant's horn, lever and red flap, the fan, the seats: nothing in the
game stands behind them. BLDJ, BLCP and BLVMT are drawn switched on, as in a running locomotive. The other eight lamps, the display's red lamp and ACK key and the push buttons are dark: deep, dull glass of their colour, so that nobody takes them for lit. The electric brake's half of
the wheel's plate is lettered but never used.

**Guessed in the shapes.** Every size; the lie of the pipes; the cupboards' handles and relays; the machine-room door's plate; the assistant's lever; the
words of the label window for the switches not read in a picture; the keys of the speed recorder. The number 22352 on the back wall is the one painted on the
model's side. The speed limit that is stencilled in the real cab is left out: 110 was read on 22626, and the game runs faster. No maker's name is lettered.

**The driver's eye** came down from 3.53 m to 3.30 m above the rail and sits against the seat's back (1.02 m behind the glass). The hood's lip is just under the
glass, as in the pictures; the red number, the meters and the upper gauges are seen without looking down; the wheel and the handles by looking down.

**Bars before the glass:** upright bars with two cross bars, as in section 2, are made for WAP4 and WAP5 together in `game/stone_guards.gd` by the WAP5's agent (commit
`6b663cdad` and `e79611f86` (feet 72 mm) from `cabs/wap5`; it changes the outside of the locomotives, and is agreed; it comes in with that branch). On this branch alone the old net is drawn. The WAP4 has
14 uprights, the cross bars a tenth of the height from top and bottom: that they are upright with two cross bars [C]; count and thickness [G]. They are
drawn 5 mm thick because that looks no heavier from the seat than the WAP7's bars, not because it was measured.

**For the walkways** (`walkways.json`, baked with the old furniture; vehicle frame, front cab): each seat pan was x ±(0.38 to 0.86), z −6.95 to −7.41, its back z −6.83 to
−6.93. It is now x ±(0.42 to 0.90), z −7.22 to −7.68, the back z −7.10 to −7.29. New on the floor: cupboards at the back wall, x ±(0.455 to 1.355), out to z −7.06; the desk from z −7.88 (left),
−7.94 (middle), −7.99 (right), −8.06 (assistant).

## 1. In short

- The driver sits on the **left** [C].
- This is a tap-changer locomotive: power is taken in **32 steps** ("notches") with a **steering wheel** lying on the desk, not with a
  stick [C]. The wheel does not stand at the notch. It is turned to + to go up and left at N to hold; the number is read elsewhere [C].
- There are three generations of desk. **Build generation B**, as in Arakkonam's 22603 and 22626 (section 9).
- Along the hood, from left to right: five black round **air gauges**; four upright **meters**; black box with 16 **switches**;
  narrow **lamp box** with ten lamps; panel with text display and a **red two-figure notch number** [C].
- The speedometer hangs on the **pillar between the windscreens**, 0–180 km/h [C].
- Two **brake valves** stand on the block at the driver's left hand; the red handle is the train brake (A9) [C].
- The game can show honestly: speed, train brake order, reverser, headlight switches, horn, cab light. The notch and the wheel can follow
  the throttle by a rule, which is **a choice** (section 8). All air gauges and all electric meters stand still.

## 2. The room (generation B)

### Seats and people
- Driver left, assistant right [C] (P1, P2, P3).
- High-backed seats on a post with a crank. Cloth with a grey wave pattern in 22626 [L] (P2), blue cloth in 22711 [L] (P8), black
  imitation leather in 22313 [L] (P10).

### Desk outline
From left to right [C] (P1, P2, P3):

1. **Left block**, lower than the rest, beside the driver's left knee and hand. The two brake valves are on it. The two horn valves lie on
   top of it, behind the brake valves.
2. **Middle block**, a raised box straight ahead of the driver. On its top the plate with the big wheel, and right of the wheel the small
   levers MPS and MPJ.
3. **Right block**, level or a little lower, with the pantograph switch ZPT.
4. Then the plain lower desk top of the assistant.

Over the back edge stands the **instrument hood**: upright sheet-steel panels, leaning a little back, set in one shallow curve and
shaded by a narrow lip on top. The order in it: gauge panel (turned to the driver), meter panel, switch box, lamp box, display panel
(turned back to the driver) [C] (P1, P2, P3).

Below: closed boxes right up to the front of the desk, with push buttons in chrome rings on their front faces. The driver has little room
for the legs [C] (P1, P2; the caption of P8 says real leg room came later). No pedals were seen in B.

### Dimensions
**No dimension of the cab or desk was found.** Known: body 3179 mm wide, 18794 mm long, 4272 mm high [L] (T3).
Proportions read off P1 and P3, all [G]:

| Part | Proportion |
|---|---|
| One upright meter | 1 wide to 2 high |
| Wheel, across | about two and a half meter widths; a third of the middle block's width |
| Large brake-pipe gauge | about 1.3 times the smaller gauges |
| Switch box | about 1.5 wide to 1 high, as high as the meters |
| Lamp box | about 1 wide to 2.5 high |

A scale to start from [G]: panel-mounted meters of this kind are usually about 72 by 144 mm. That would make the wheel about 180 to 200 mm across.

### Glass, doors, walls
- Two front windscreens with rounded corners, leaning back, in black rubber, with a pillar between them [C] (P1, P2, P3).
- Outside each: **many close upright bars**, about twelve or more, and two cross bars. **Not a square mesh** [C] (P2, P11, P12).
- One wiper each. Its air motor sits inside, on the ledge under the glass, with small pipes and a hand lever [C] (P12, P13: WAG5/7).
- Side: a window that slides, with a slatted shutter that can be pulled across [L] (P1), and a smaller fixed pane in front of it [C] (P11, P12).
- Outside doors in the side walls behind the seats [L] (P9b).
- Walls: painted steel with visible ribs and bolts beside the windscreen; steel pipes for cables [C] (P1, P2).
- Fan in a round wire cage, high in the driver's front left corner [C] (P1, P2).
- Heater: black upright box with slots, by the driver's side wall [L] (P2).
- Ceiling: sheets with small round holes in 22603 [L] (P1).
- Back wall: cupboards with tall **oval glass panes**; relays and small breakers behind. Stencilled in 22626: "LOCO NO 22626",
  "MAX SPEED 110 KMPH", "GEAR RATIO 23-58" [L] (P2b).
- Assistant's side: plain low desk with open leg room, own horn valve, own lever, red emergency brake flap at the far right [C] (P8, simulator P14).

### Colours

| Locomotive | Desk and walls | Source |
|---|---|---|
| 22603, 22626 (Arakkonam) | light to mid grey | P1, P2 |
| Santragachi loco, 2005 | grey with a pink tinge | P3 |
| Santragachi loco, about 2016 | sea-blue-green | P11 |
| 22313 (Lallaguda, rebuilt) | green | P10 |
| Loco in a 2024 video | sea-blue | P9a |

All [L] one by one; that the colour differs from one to the next is [C]. Panels black or in the desk's colour. Panel screws and bolts are large and visible [C].

### View from the seat
The left windscreen fills the view, barred, with the wiper across it. The hood's lip runs along just under the glass. The speedometer box stands at the
right edge of the glass, on the pillar, face turned to the driver. The wheel is in front of the driver, low [C] for the arrangement (P1, P2, P12).

## 3. Air gauges (left end of the hood)

Five black round gauges on a black panel; pipe fittings show below [C] (P1, P2, P3).

| Place | Shows | Scale | Sure |
|---|---|---|---|
| Top left, **larger** | Brake pipe (BP), one needle | "BRAKE PIPE kg/cm²", 0–7, figure at each 1 | place [C] (P1, P3); scale [L] (P4) |
| Top right | Air flow indicator (AFI): needle and a **red** fixed pointer | fine ticks | [C] (P1, P4); scale not read |
| Below, left | AR and PR (air reservoir, a second small reservoir), two needles | about 0–10 | names [L] (P4); which place [L] (P1) |
| Below, middle | Brake cylinders (BC), one needle | about 0–6 | same |
| Below, right | Main reservoir (MR) and feed pipe (FP), two needles | about 0–10 | same |

- Label plates, white on black: **BP, MR, FP, AR, PR, BC, AFI** [L] (P4, on older 22282).
- 22544 has the large gauge in the centre and the four others at the corners [L] (P5).
- Black dials, white or yellow-green figures and needles [C] (P1, P4). The Santragachi loco has some white dials [L] (P3).
- **Brake pipe dial:** 0 at about half past seven, 7 at about half past four, clockwise, about 270° in all, so about 39° for each kg/cm² [L] (P4).
  Same as in the WAP7 page.
- Service values (for the resting question): brake pipe 5.0, feed pipe 6.0, main reservoir 8 to 10, brake cylinders 0 when released, 3.5 with
  SA9 full on [C] (T1, T2).

## 4. The four upright meters

Four black housings side by side, each about 1 wide to 2 high, with a **bulging curved glass**, one screw at top and bottom. A red pointer moves
up and down a colour strip at the left of a black scale with white figures [C] (P1, P6, WAG7 P7). Above each a small label plate.

| Order | Shows | Figures, from top to bottom | Colour strip, from top to bottom | Sure |
|---|---|---|---|---|
| 1 | Motor current (AM / TM, "kA") | 1.5 – 1 – 0.5 – **0** – 0.5 – 1; zero below the middle | white; red (about 0.8–1.2); green (0–0.8); yellow (just below 0); red; white | [L] (P6, 22075; simulator P14 alike) |
| 2, 3 | Motor voltage (U / TM, "V") | 800, 600, 400, 200, 0 | white; green (about 400–850); yellow (0–400) | [L] (same) |
| 4 | UA: line voltage left in kV, auxiliary voltage right in V | left 35 … 5, 0; right 600 … 100, 0 | red; green (about 17–27 kV); orange | [L] (same) |

- That UA stands last on the right is [C] (P4, P6). Whether there are one or two current meters differs: 22075 has one, 22282 has three "TM" plates and UA1 [L].
- Above zero the current pulls, below zero it brakes [L] (P6). Limits in the caption: 750 V each motor, 1000 A for ten minutes, 900 A for long [L].
- Label plates seen: "AM-4 TM-4", "U-5 TM-5", "U-6 TM-6", "UA-2" [L] (P6). On 22603 and 22626 the plates could not be read.
- At night: small lamps light the scales from inside [G].

## 5. The switch box ("BL box")

Black upright plate. **Eight lever switches along the top, eight along the bottom**, like piano keys. In between, a window with sixteen labels in two
rows, which **glows amber** when lit [C] (P7a, P7b, P2, P8). The third and fourth of the top row are **red and joined**: one double switch.

| Row | Left to right |
|---|---|
| Top | BLDJ · BLRDJ · **BLSN (red, double)** · BLPV · BLCP · BLCPD · BLVMT |
| Bottom | BLRA · BPSW · BLZLF · BLLM · BLPRR · **BLPRF** · **BLPRD** · BLLF |

- Words in the window (WAG7, the same maker's box) [L] (P7a): "NEUTRAL SECTION", "COMPRESSOR AUTOMATIC", "COMPRESSOR DIRECT", "BLOWERS", "REAR HEAD LIGHT",
  "FRONT HEAD LIGHT", "HEAD LIGHT DIMMER", "MARKER".
- What they do [L] (T2): BLDJ holds the main breaker, BLRDJ closes it (held until LSDJ and LSCHBA go out); BLCP, BLCPD compressors; BLVMT motor blowers;
  BLSN neutral section; **BLPRF front headlight, BLPRD dims it**, BLPRR rear; BLLF white marker, BLZLF red marker; BLLM corridor lights.
- **Key BL** at the box's right side: metal handle with a ball on a boss; plates "ON" (handle down) and "OFF" (handle to the right) [L] (P7a, P2).
- Which way a lever tips for "on": not read. Suggested: down is on, as on the other black switches of these cabs [G].

## 6. Lamp box and display

### Lamp box
Narrow black plate, two columns of five round clear domes, each with four small LEDs, headed "SIGNAL LAMP BOX (LED)" [C] (P7c legible; same box in P2, P3, P8).
In 22626 a grab handle stands between it and the display [L].

| | Left column | Right column |
|---|---|---|
| 1 | LSRSI "RECTIFIER", yellow | **LSDJ "CIRCUIT BREAKER", red** |
| 2 | **LSB "BRAKING", yellow** | LSCHBA "BATTERY CHARGER", green |
| 3 | LSP "SLIPPING", red | **LSGR "TAP CHANGER", green** |
| 4 | LSOL "M.U. SIGNAL", yellow | LSFL "FLASHER LIGHT", yellow |
| 5 | LSDBR "DYNAMIC BRAKING", red | LSSIT "STATIC CONV.", yellow |

- Names and colours [C] for the box (P7c, P9c), but both legible pictures show WAG7 or a teaching picture. 22075 has LSPAR and LSAF as the last two on the right [L] (P6).
- When they light [L] (T2): LSDJ while the main breaker is **open**; LSCHBA while the charger does not work; **LSGR at notch 0, out as soon as a notch is
  taken**; LSB while the reverser stands at 0, out at F or R; LSP on wheel slip.
- *Contradiction:* training slides (T4) give older bulbs in other colours (LSGR blue, LSRSI white, LSOL red) and say LSGR is lit while notches are on. The pictures and T2 were preferred.

### Display panel
Grey-green plate at the right end of the hood, turned to the driver [C] (P1, P2, P3):
- text window, grey-green, two or four lines ("SYSTEM READY", date, time, faults) [L] (P7c);
- keys MENU, ▲, ▼, ENTER and a yellow ACK; a lamp "ALARM" [L] (P7c);
- **red two-figure number: the notch**, "00" at rest [C] (P1, whose caption says so; P2; P3). Very large in 22603, small in 22626;
- two toggle switches with label plates at its right in 22626 [L] (P2).

### The older notch dial (generation A only)
"TAP CHANGER NOTCHES" (label NR-2), white dial in a square black plate, black needle. **0 at the top, clockwise, exactly 10° for each notch**: 18 at the bottom,
32 at 320° [C] (P15 on two locomotives, P6). Use it if the user prefers a needle to the red number.

## 7. Speedometer

- Grey-green box on a steel bracket on the **pillar between the windscreens**, turned to the driver; white dial above, small window, key field below [C] (P1, P2, P3).
  A second place exists: on top of the gauge panel at the far left, in later cabs [C] (P8, P11).
- **0–180 km/h**, figure at each 20, "Km/h." under the top [C] (P16a, P16b). 0 at −121° from the top, 90 at the top, 180 at +122°. Take
  **−120° to +120°, 1.333° for each km/h**, as in the WAP7 [C] (measured in P16a).
- Lettering on the Medha type: "SPEED TIME DISTANCE CUM ENERGY RECORDER"; small lamps "OVER SPD" left and "FAULT" right [L] (P16a).
- **The window shows the time and an energy count** ("12:51:48", "03569845 Kwh"), not the speed [L] (P16a). This also answers an open point of the WAP7 page.
- Older ones end at 150 or 160 [L] (P16c). The class limit is 140 km/h [L] (T3); 22626 has 110 stencilled in the cab.
- At night the dial is lit; green on this maker's boxes in WAP7 and WAP5 [C], on a WAP4 not seen.

## 8. Handles

### Master controller wheel (MP)
- Black **three-spoke steering wheel** lying almost flat on an upright column, on a round black plate with red letters. A pointer cone on the hub shows the position [C] (P1, P3, P5, P17a, P17b).
- Positions round the plate. The pointer points **at the driver (6 o'clock) at 0** [C] (P17a, P17b, P5). Angles measured in P17a [L]:

| Way | Positions in order from 0 | Angle from 0 |
|---|---|---|
| To the driver's **left** = pulling | **0**, **−**, **N**, **+** | 0°, about 35°, about 80°, about 120° |
| To the driver's **right** = electric brake | **P**, **N**, **+/−** | about 30°, about 80°, about 120° |

- So **to take power the wheel turns clockwise, seen from above** [C] (order of letters in P17a and P7b, P9c).
- Plate in front: red on black, "TRACTION ←→ BRAKING"; only "TRACTION" where there is no electric brake [L] (P6, 22075). Some WAP4 have none.
- What it does [L] (T2): from 0 to N, then each touch of **+** adds one notch; at **N** the notch is held; each touch of **−** takes one off; at **0** all
  run back. Lamp LSGR goes out, current and notch rise.
- It springs back from + to N by itself [G]: described as a "touch", but no source says so plainly.
- The tap changer runs all 32 notches in 11 to 13 seconds [L] (T2), so **about 0.4 s for each notch**.

### How the wheel should follow the game's stepless throttle: a choice
The game's throttle is a number from 0 to 1, not a wheel. Nothing real fixes the link. Proposal, to be named as a choice in the class page:

1. **Notch wanted** = `power_order` × 32, rounded. Any order above 0 is at least 1.
2. **Notch shown** steps towards it by one each 0.4 s, up or down. This is the red number (and the needle of the old dial).
   It is a display only: the pull of the train does not wait for it.
3. **Wheel:** at **0** (0°) while the order is 0; at **N** (80°) while the shown notch equals the wanted one; at **+** (120°) while it climbs;
   at **−** (35°) while it falls. About 0.2 s from one to the next. While climbing it may rest at + rather than twitch 32 times.
4. On the train brake the order is 0, so the wheel goes to 0 and the notches run off, as a driver does. The brake side stays unused.

This needs one small value the system does not have (`notch`, made from `power_order` alone, plus rising/falling). **Without it:** map the wheel
0 → 0°, 0.02 → 80°, held; and show the number as `power_order` × 32. That is correct at rest and in steady running, and only lacks the movement at + and −.

### The others

| Handle | Where, look | Positions and movement | Sure |
|---|---|---|---|
| **MPJ** reverser | Right of the wheel, nearer the driver. Small boss with a removable handle, crescent plate | **F** far, **0** middle, **R** near; upright pin; at 0 the handle points right | [C] (P1, P5, P8); pointing right [L] |
| **MPS** field weakening | Right of the wheel, on the far side. Lever with black ball on a brass or green boss, crescent plate | **0 1 2 3 4**, 0 far, 4 near; upright pin. Used from about notch 20 up [L] (T2) | [C] (P1, P3, P5) |
| **ZPT** pantographs | Right block. Round black plate "PANTOS", removable lever with ball | "2 0 1" | [C] (P1, P6) |
| **A9** train brake | Left block, the valve **nearer and to the right**, **red handle** in B. Grey cast body, handle lying flat, turning about an upright pin | release/running, minimum reduction, full service, over-reduction, emergency [L] (T2) | place [C] (P1, P3); the old 22282 has them the other way round (P4) |
| **SA9** loco brake | Left block, further left | "REL" left, "APP" right on the body [L] (P18, WAG7 with the WAP4 shell) | place [C] (P1, P3) |
| **Horn** | Two small lever valves lying on the left block behind the brakes ("piano type") | pressed or tipped; direction not found | [C] (P1, P5; caption of P8). Red in 22544 |

- **A9 turning direction and angles: not found.** Use the WAP7's arc (anticlockwise from above to apply, about 0° / 45° / 110° / 125°) [G]; it is another maker's valve.
- Brake pipe drop for each A9 position, kg/cm² [L] (T2): minimum 0.4–0.6, full service 1.2–1.6, over-reduction 2.2–2.8, emergency to 0.
- Push buttons on the front faces, chrome ring [L] (P8, 22711): "BPP-2 … PROGRESS", "BPR-2 … REGRESS", "BPT-2 TESTING SIG. LAMP", "BPQD-2". On 22603 not legible. BPSW2 (releases the loco brake) near the A9.
- Cab light switches ZLC1, ZLC2: small toggles, OFF up, ON down [L] (P6).

| | Wheel | A9 | MPJ |
|---|---|---|---|
| Standing, braked | 0 | applied | 0 or F |
| Taking power | N, touching + | running | F |
| Holding | N | running | F |
| Coasting | 0 | running | F |
| Train brake | 0 | minimum to full service | F |
| Emergency | 0 | emergency | F |

[L]: follows from the positions above.

## 9. Differences, and which cab to build

| | A: old | B: "new design", about 2000–2006 | C: about 2007–2015 |
|---|---|---|---|
| Seen in | 22075, 22282, 22313 (P4, P6, P10) | 22544, 22603, 22626, a Santragachi loco (P1, P2, P3, P5) | 22711 (P8), later unnamed ones (P9) |
| Instruments | separate plates; gauges in a box at the left | one curved hood | one hood, close to the WAP7's |
| Notch | dial | red number | red number or display |
| Meters | four curved upright | four curved upright | flat, two by two, white faces |
| Speedometer | by the gauges or before the driver | on the pillar | on top of the gauge panel, far left |
| Horn | valves | valves | stick with black ball in a rubber boot |
| Legs | none | hardly any | open, with pedals |

[C] that they differ like this; the number limits between them are [L]. A few
rebuilt conventional locos have a stick instead of the wheel [L] (P9d).

**Recommended: generation B, from 22603 and 22626**, light grey, with the pillar speedometer and the red notch number.
1. Arakkonam and Erode had by far the most WAP4 of the south (83 and 86, T3), and these two are Arakkonam's.
2. It is the best documented: three near-identical locomotives in pictures of the whole desk.
3. The game's body has the headlight **above** the windscreens. The real class has that only from about number 22573 [L] (T3), which is B or C.
   (The number in the game's model, 22352 of Vadodara, belongs to an older one.)
4. C would be easier to derive from the WAP7 desk, but no complete, legible picture of one was found.

**Do not use** recent short videos of a "WAP-4 cab" without checking: many covers are made by picture generators and show desks that do not exist.

## 10. What the game can drive

Names from `docs/cabs/system.md`.

| Part | Value | How | Note |
|---|---|---|---|
| Speedometer needle | `speed_kmh` | [[0,−120],[180,120]] from the top | exact |
| Notch number | `power_order` | section 8 | **a choice** |
| Wheel | `power_order` | section 8 | **a choice** |
| MPJ | `reverser` | 1 = F, 0 = 0, −1 = R | exact |
| A9 | `brake_order`, `emergency` | 0 running, small minimum, 1 full service; emergency its own place | shows the order. Over-reduction unused |
| Horn valve | `horn` | small tip or press | direction [G] |
| BLPRF, BLPRD | `headlight` | 0 both off; 1 both on; 2 BLPRF only | off and full exact; that dim means both on is [G] |
| LSGR | notch 0 | lit at 0, out above | follows from the notch |
| LSB | `reverser` = 0 | lit at 0 | follows T2 |
| ZLC1 | `cab_lamp` | OFF / ON | exact |
| Wiper valve | `wipers` | small turn | that it is there [C]; how it turns [G] |
| Label window, dials | `night` | amber; pale white | colour of the window [C] |

### Parts with no value: they stand still
- All five air gauges; the current, voltage and UA meters.
- SA9, MPS, ZPT, BL key, all other BL switches, all push buttons, assistant's controls.
- Lamps LSDJ, LSCHBA, LSP, LSRSI, LSOL, LSDBR, LSFL, LSSIT: dark.
- Text display: blank, or the clock only (`clock`): the real one shows date and time [L].

## 11. What the game's cab looks like now
`.local/cab-views/ir_wap4_humsafar_final.png`; sizes read from `.local/ir-normalized/ir_wap4.blend`. Most visible first:
1. **No desk, no instrument, no handle in view.** Only a wall with a window. The picture's eye is about 3.5 m above the rail and the lower edge of the glass is at 3.02 m [G, worked out from the horizon],
   so everything under the glass falls below the picture. The model's own eye mark is at **3.10 m**. The real hood's lip is just under the glass. So the
   eye must come down as well as the desk go in, or the desk will again hardly be seen.
2. A **red and black slab** hangs in at the top right. It is where the headlight box of the body stands, seen from inside. A ceiling or an inner lining has to hide it.
3. The body's red paint shows on the inner edge of the window. The real one has grey paint and black rubber.
4. **Square mesh** before the glass; the real one has close upright bars with two cross bars.
5. No speedometer on the pillar, no fan, no side shutter, no seat back.
6. Walls too smooth and white; the real ones are grey, ribbed, bolted.

Windscreens in the model: each 1.06 m wide and 0.60 m high, with 0.30 m between them, lower edge 3.02 m. The eye is 0.9 to 1.0 m behind the glass and 0.62 m left of the middle.

## 12. What could not be found out, and what the user may decide

**For the user:** B or the later C; the red number or the old needle dial; the wheel moving to + and − or only 0 and N; whether MPS should step at high notches (no, recommended);
gauges at zero or painted at a running value (the same question as for the WAP7).

| Gap | What would settle it |
|---|---|
| Dimensions | nothing found; a CLW desk drawing |
| A9 and horn: way and angle of movement; does the wheel spring back | the videos [uhw_PObvykI](https://www.youtube.com/watch?v=uhw_PObvykI) (5:29) or [exzuJjK9lic](https://www.youtube.com/watch?v=exzuJjK9lic) (7:02, explains MPJ, MPS, ZPT), [HGc2sg5voTk](https://www.youtube.com/watch?v=HGc2sg5voTk) (11:22, cab parts). Not watched; time marks not known |
| Label plates of the four meters and front buttons on 22603, 22626 | a closer picture; the ones on IRFCA (P1, P2) were looked at and are too coarse |
| Scale of the air flow gauge; which way a BL switch is on | same videos |
| Generation C whole desk | [SnQ8-0S95n8](https://www.youtube.com/watch?v=SnQ8-0S95n8) (3:10, Santragachi loco) |

**Downloads that would help (not opened; the user decides).** Size and licence are not shown for any of them.

| File | Publisher | Would settle |
|---|---|---|
| [Algorithm for driving the WAP4](https://st2.indiarailinfo.com/kjfdsuiemjvcya0/0/0/1/7/1409017/0/wap4drivingalgorithm284819.pdf) | posted on IndiaRailInfo, author not known | how notches are really taken, when MPS is used |
| [Training paper AE3](http://www.aaryansoftwares.com/results/AE3.pdf) | railway training school, Bhusaval | lamps, switch positions, brake handles |
| "Conventional Loco Material", 198 pages, Scribd 792159777 | needs an account | drawings of the desk |

## 13. Sources

All pictures are **for looking at only**; none may go into the game. IRFCA pages were looked at in a browser on 27 December 2026.
Base of the IRFCA addresses marked °: `https://irfca.org/gallery/Locos/Electric/electric_cab_photos/`.

| | What | Used for |
|---|---|---|
| P1 | [22603](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/22603_controls.jpg.html), Arakkonam, January 2005, IRFCA | whole desk B, notch number, speedometer |
| P2, P2b | [22626 cab](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/22626_cab.jpg.html), [rear panel](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/22626_rear_panel.jpg.html), [stencils](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/22626_details.jpg.html), Basin Bridge, July 2005 | desk B, seat, back wall |
| P3 | [Santragachi loco](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/11_G.jpg.html), Bhusaval, August 2005 | desk B, brake letters |
| P4 | 22282: ° [IMG_1709](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/IMG_1709.JPG.html), [IMG_1710](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/IMG_1710.JPG.html), Delhi, 2006 | gauge names and scales, desk A |
| P5 | [22544](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/sam0012.jpg.html), Allahabad, February 2003 | wheel plate, levers, red horns |
| P6 | [Inside WAP4](https://irfca.org/members/sites/zubin/WAP4.html), 22075 | meters, lamps, levers, legends; desk A |
| P7 | WAG7: a [switch box](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/BL%20Keybox%20Natural-Watermark.JPG.html); b ° naren_384.jpg, naren_391.jpg; c [lamps and display](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/Fault%20Display%20and%20Signal%20lamps.JPG.html), December 2009 | lettering |
| P8 | 22711, November 2007: [1](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/DSC02113.JPG.html), [2](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/DSC02115.JPG.html), [3](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/DSC02116.JPG.html), IRFCA | desk C, buttons, assistant's side |
| P9 | Video covers: a [nYUK0Qhg8Ao](https://i.ytimg.com/vi/nYUK0Qhg8Ao/oardefault.jpg); b cEV7Cweku1Q; c [exzuJjK9lic](https://i.ytimg.com/vi/exzuJjK9lic/maxresdefault.jpg); d HGc2sg5voTk | desk C, door, lamps |
| P10 | [22313](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/IMG_9133.JPG.html), 2009 | rebuilt cab |
| P11 | [Cover of SnQ8-0S95n8](https://i.ytimg.com/vi/SnQ8-0S95n8/hqdefault.jpg), Santragachi WAP-4 | bars, far-left speedometer, two-by-two meters, sea-blue |
| P12 | ° [view through the bars](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/wap4_gitanjali_cab_view_curve.jpg.html) | bars, view |
| P13 | [Cover of RdowlYAxyIo](https://i.ytimg.com/vi/RdowlYAxyIo/maxresdefault.jpg), WAG5/WAG7 | wiper motor on the ledge, curved meters, wheel |
| P14 | Training simulator: [DSC02090](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/DSC02090.JPG.html), ° DSC02096.JPG | gauge and meter names |
| P15 | ° Imga1132.jpg (WCAM-3), wam4_notch_31.jpg (WAM4) | notch dial |
| P16 | Speedometers: a [130.jpg](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/130.jpg.html); b [22359, Erode](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/wap4_100kmh_speedo.jpg.html); c [Secheron](https://irfca.org/gallery/Locos/Electric/electric_cab_photos/secheron_speedo.jpg.html) | scale, window |
| P17 | Wheel plate: a ° DynBrake.jpg (WCAM-3), 2005; b covers of uhw_PObvykI and exzuJjK9lic | positions and direction |
| P18 | [WAG7 27895 with the WAP4 shell](https://irfca.org/gallery/Locos/Electric/wag7x/wag7_27895_asn_new_wap4_shell_cab.jpg.html), 2007 | SA9 letters |

| | Text | Used for |
|---|---|---|
| T1 | [Starting a WAP4 or WAM4](https://irfca.org/docs/waX-starting.html), 2004 | order of work, pressures |
| T2 | Troubleshooting manual for tap-changer locos, on pdfcoffee: [1](https://pdfcoffee.com/elect-loco-tsd-pdf-free.html), [2](https://pdfcoffee.com/electric-locomotive-tsd-pdf-free.html); publisher not named | wheel, notches, lamps, brakes |
| T3 | [Wikipedia, WAP-4](https://en.wikipedia.org/wiki/Indian_locomotive_class_WAP-4) | sizes, numbers, sheds, headlight |
| T4 | [Training slides on conventional locos](https://www.slideshare.net/slideshow/3-stc-trs-conventional-01-c-basics-of-el-loco-pptx/282756815) | older lamp colours |
