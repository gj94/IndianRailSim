# Vande Bharat trainset: the driver's cab

Reference for modelling the cab and making its screens, instruments and controls work. Researched 27 December 2026.

**How sure each point is**

- **[C] confirmed**: stated or drawn in an official document (the maintenance manual M2 or the training notes T1), or seen
  in two independent sources.
- **[L] likely**: one good source, or one picture of one trainset.
- **[G] guessed**: worked out or assumed by the writer. Do not build on it without a look at a picture.

Codes such as (M2 p349) are the sources in section 13; the page is the page of the upload. M2, T1 and H1 were read as
copies on Scribd, not from the publisher's own site. "Seen" means seen in a still picture. **No video was watched.**
"Left" and "right" are the driver's, looking forward. "Far" is towards the windscreen, "near" towards the driver.

**Later the same day** the Driver's Manual (D1) and the desk manual (D2) were read. What they settle is worked in below,
marked D1 or D2. **What was built from all this, and what of it is guessed, is section 14.**

## 1. In short

- The driver sits on the **left**, the assistant (or guard) on the right, at one horseshoe desk across the whole cab [C].
- The train is driven with **one T-handle at the driver's right hand**. It moves **far–near**: upright is coast, pushed
  away is power, pulled near is brake, and the last notch near is emergency [C].
- There is **one** more brake handle, a lever with a ball at the driver's left. It works the brake pipe by hand and is only
  the back-up. There is **no independent brake** [C for the lever; no source shows an independent brake].
- Speed is read from a **white dial, 0–200 km/h** [L, seen in two pictures] and as a number on the train screen [C].
- The train screen (DDU) shows line voltage and current, drive/brake/coast, speed, and power or brake per motor car [C].
- The game knows speed, the handle, power, brake effort, emergency, headlight, wipers and horn, and doors in part. It knows
  **no** pressure, voltage, current, circuit breaker or parking brake, so three air gauges and many lamps stand still.
- **Recommended for the game: the 2022/23 set with the Medha desk and Kavach**, the same cab for 8, 16 and 20 cars
  (section 9).

## 2. The room

### Seats and people
- Driver left, assistant or guard right, two separate workplaces at one desk [C] (M2 p350, T1 p15, P1).
- Two black high-backed seats with headrests and armrests, mirror images about the middle [L] (P1; T1 p8 shows the same).
- The driver sits at the left knee space, so roughly behind the Kavach screen, with the speedometer a little to the right
  [G, from the drawing M2 p351].

### Desk: shape and size
- Horseshoe: a straight front and two wings coming back beside the seats [C] (M2 p354 top view, T1 p15, P1).
- Three parts [C] (M2, T1): **Section A**, upright panels 1–10; **Section B**, the table top; **Section C**, pedestals and
  knee spaces below.
- Real sizes known: the master controller plate is **368 × 242 mm**, screw holes at 354 × 228 mm [C] (M2 p349).
- Sizes scaled from drawings, about ±10 %, all [G]: desk 2.8 m wide over the wings, 1.0 m deep with the wings; table top
  1.8 m wide, 0.25–0.3 m deep; table 0.9 m above the floor; top edge of the upright panels 1.25 m.
- Car: 3,240 mm wide, 4,140 mm high, 24,000 mm over couplers [C] (T1 p4–6).
- Colour: dark blue-grey desk; screens and lamp fields on black or dark panels; switch plates light grey in T1's photos [L].
  Black or dark brown gauge panel [L] (P1, T1 p16, H1 p25). The drawings in M2 use other colours; follow the photos.

### Below the desk (Section C)
- Middle pedestal: MEDHA plate, a red round alarm, four square buzzers with captions, and sockets [C] (M2 p351, p355, T1).
  The buzzers are fault, passenger alarm, VCD and signal bell; there is a 110 V charging socket [C] (T1, M2 p356).
  P1 shows five buzzers and two sockets, so sets differ [L].
- Left knee space: foot switch for the vigilance device [C] (T1).
- Right pedestal, facing the assistant: a **red-handled lever, the assistant's emergency brake** [C] (M2 p351 and p355
  drawings, P1; H1 p41 names it but puts it on the table top in the first sets).
- Left pedestal: a black lever in a slot [L] (P1). What it does was **not found**.

### Windscreen, windows, walls
- **One** single raked windscreen, wider at the bottom, with a black surround; no middle pillar [L] (P1; T1 p8 agrees).
- Two wipers, one from each lower side [L] (P1); electric, with washer jets on the arms [C] (M2 p367–369).
- Cream roller-blind box across the top of the glass, with cords [L] (P1).
- One side window each side, low and leaning forward, black rubber edge [L] (P1, T1 p8). Behind it a cab side door [L]
  (T1 p8, small picture).
- Cream or off-white smooth lining with seams [L] (P1, T1 p8). Brown-grey floor [L] (T1 p8).
- Wall behind: an equipment cupboard behind the driver (CRW) and one behind the assistant (GCRW) [C] (M2 p358–361). The CRW
  holds computers, relays and, at the bottom, a row of breakers and switches. A door leads to the passenger saloon [C] (T1).
  How the doors of the cupboards look closed: not found.
- View: one wide pane, the desk top low in front, black wiper arms at the bottom, sloping side pillars [L] (P1).

## 3. The upright panels, left to right (2022/23 set)

The order below is [C]: M2 p351 (drawing with names), T1 p15–18 (photos and text) and P1 agree.

| No. | What is there |
|---|---|
| 1, left wing | Light, headlight and wiper switches, battery voltmeter |
| 2 | Two round air gauges |
| 3 | Train screen (DDU / TCMS) |
| 4 | Kavach screen (TCAS) |
| 5 | Speedometer and recorder |
| 6 | 4 × 4 lamp field |
| 7 | Communication screen (MCP) with a row of lamps above |
| 8 | CCTV / guard screen |
| 9 | One large air gauge for the assistant |
| 10, right wing | Door buttons and air-conditioning switch |

### Panel 1 (photo T1 p16, all [C] with the text unless marked)
- Bottom row, four black rotary switches: CAB LIGHT (D) off/on, CAB EMY LIGHT off/on, SPOT LIGHT (D) off/on, headlight
  **OFF – BR – DIM** (left, middle, right).
- Above: blue button BAT V TEST; wiper switch, black square, **off / intermittent / slow / fast**, 90° steps, push to wash
  (M2 p369). Off is at the top, slow at the bottom, fast left, intermittent right.
- Square white **battery voltmeter**, figures 0, 50, 100, 150 V, needle at rest at the left [L].

### Panel 2, air gauges
- Lower left **MR–BP**, upper right **BC–AR**; both have two needles [C] (T1 p16, H1 p25, M2 p351, P1).
- Black bezel, dark face, yellow-green scale and figures, white needles, unit **kg/cm²**, maker Midlands [L] (H1 p25, clear
  close-up; T1 p16 looks the same).
- Scale: **the photo shows 0 at lower left, 7 at the top and 14 at lower right** [L] (H1 p25, a first-series set).
  **Contradiction:** the drawings in M2 p351 show white faces, 0–10. Use the photo.
- Normal values: MR 8–10 (T1 p69) or 7.5–10 (T1 p74); another training text says 6–8 (S1): **contradiction**. BP 5.0 [C].
  Holding brake 1.8–2.2 in the brake cylinder at a stand [C] (T1). Emergency 3.8 (T1; one page says 3.8–4.2).

### Panel 5, speedometer
- White face, black needle, figures 0 to 200 **every 20**, "km/h", 100 at the top [L, seen in P1 and T1 p16].
- 0 at about 8 o'clock, 200 at about 4 o'clock: about 240° in all, even steps, so **1.2° per km/h** [L, measured on both].
- In the lower gap a small green-grey LCD; below it a lockable cover strip, a keypad and a small orange label [L] (T1 p16).
- **Contradiction:** the drawings of the manuals figure the dial 0–160 with 80 on top. The photos show 0–200; the photos
  are followed.
- It is also the speed recorder [C] (M2 p352, T1). What the LCD shows: not found.

### Panel 9
- One large gauge, brake pipe only [C] (M2 p353, T1). Drawing: white face, **0–14 kg/cm²** every 1. The photo in T1 p17
  shows a dark face with yellow figures, single needle [L].

### Panel 10, doors
- Four green buttons on top: DOOR OPEN LEFT twice, DOOR OPEN RIGHT twice; the two of a side are pressed together [C] (T1).
- Below: door enable, blue DOOR CLOSE, yellow RMPU ON lamp, RMPU control switch, one more switch [C] (T1, M2 p353).
- **Contradiction:** door enable is a yellow button in T1 and a rotary OFF/ON switch in the drawing M2 p353.

## 4. The screens

### Train screen, DDU (panel 3)
- One per cab, touch screen, 10.4 inch [C] (T1 p8, M2 p356). Metal or black frame, MEDHA above, three small lights at the
  left edge [L] (T1 p16). The train can run without it [C]. A later design has two train screens and 18 inch [L] (I2); which
  sets have it was not found.
- Fixed layout [C] (M2 p356–358, T1 p22–25), top to bottom:
  1. head line: train number, name of the page, date, time;
  2. cream soft keys. M2 and the text of D1 say 10; **the drawing of the Drive/Brake page in D1 (figure 5.4) has 11**:
     EP Brake WSP Test, EP Cock ISO, Door TL, High Voltage, PIS, IDL Stop, ACU, Train CFG, Air Spring, RAKE, Loops [C];
  3. main area;
  4. red or yellow line: message to be acknowledged, with an "Acknowledge" button;
  5. green line: running list of events, with down and up arrows;
  6. yellow line: pop-up message;
  7. lower right corner: "Vmax : n", or **"Zero Force"** when traction is locked out.
- Black background, white text, thin white frames [C] (pictures T1 p24–25, H1 p26).
- **Strip at the top of every running page** [C] (same pictures):

| Field | Look |
|---|---|
| OHE Voltage | blue bar 0–30 kV and a figure, e.g. "Train 21.5 KV" |
| MR | bar 0–11 Bar and a figure, below OHE Voltage (D1) |
| OHE Current | red bar and a figure, e.g. "84 A"; **0–600 A in D1**, 0–500 A was read from the small pictures of T1 |
| BP | bar 0–6 Bar and a figure, below OHE Current (D1) |
| VCD Count | green figure |
| Mode | "Coast" seen; Drive and Brake are the other states of the handle |
| Speed (Kmph) | large white whole number |

- **RAKE INFORMATION** (home page) [C]: four blocks UNIT1–UNIT4, each 4 × 6 small icons: cab, pantograph, circuit breaker,
  loop, bell, compressor, converters, motors, doors, parking brake (P), brake. Blue = on or in order, white = off or open,
  grey = no data, red = fault, yellow = attention, **pink = brake applied; pink with E = emergency** (T1 names blue, pink and
  E; the other colours are read from the pictures: [L]). Keys: Drive/Brake, Air Spring, EnrgyOver, Brake, Login, Events,
  Drv Msgs, Maint.Mode, Legends, Brightness, Door.
- **Drive/Brake** [C] (T1 p25): one upright bar for each motor car (MC1, MC2 in each unit, 8 bars for 16 cars), scale
  0–100 %. A small light-blue triangle at the side = what the handle asks; the filled bar = what is achieved, **blue for
  traction, orange for brake**; the figure stands in a box below. **This is the page to make work.** D1 (chapter 5) says what the bars mean [C]:
  both the triangle and the bar are a **percentage of the greatest effort available**, and the braking effort is the
  **electric and the air brake together**. The asked value may differ from unit to unit.
- **Brake** [C] (T1): brake cylinder pressure per car and bogie, brake pipe of both cabs, holding brake.
- Others [C]: air spring, energy, login, events, driver messages, maintenance, settings.
- Which page a driver keeps open while running: not found.
- The desk manual (D2) gives 10.4 inch for the DDU, Kavach and CCTV screens and 7 inch for the MCP [C].
- For 8 cars: 2 units, 4 bars. For 20 cars: 5 units, 10 bars. Both [G]; no such picture was found.

### Kavach (panel 4)
- Fitted from the 2022 sets on, not in the first two [C] (M2 p11).
- **Two makers seen** [L each]: Medha (T1 p16, switched on) and HBL (P1, off, red title "KAVACH LP-OCIP", numbered keys).
- Medha, on: a round speed dial with a white needle at the left, a bar scale for distance beside it, a column of ringed
  signs at the right, message lines below, keys on all sides. Under the screen five round controls: black, green, green,
  blue, red [L] (T1 p16, small picture).
- Behaviour [C] (M2 p387): warns by sight and sound above the permitted speed, **brakes when more than 5 km/h over**, guards
  against passing a red signal and rolling back, sends and cancels SOS, sounds the horn at level crossings.

### Communication screen, MCP (panel 7)
- 7 inch colour touch screen in a grey or black frame, card slot and small loudspeaker at its right [C] (M2 p24, p352–353).
  For announcements, driver–guard talk, passengers' emergency calls and route data. On in P1 and T1 p17: white page with
  coloured buttons [L].
- Lamp row above: blue **MIN 1 PANTO UP**, three spares, then a yellow or red one, or a switch; differs by set [L].

### CCTV (panel 8)
- Same frame as the DDU [C] (M2 p351–352). Shows rear-view cameras on arrival at a station, and the camera near an emergency
  call [C] (M2 p24–26).

### Clock
- No separate clock found. Time stands in the head line of the DDU [C].

## 5. The lamp field (panel 6)

Grid, colours and names seen in T1 p17 and P1 and listed in T1 p17 and H1 p30–31 [C]. A lamp is lit when its words are true.

| Row | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| 1 | NOT ALL PANTO UP, yellow | NOT ALL VCB CLOSED, yellow | EMR BRAKE, red | EMR OFF, red |
| 2 | MIN 1 PB APPLIED, red | MIN 1 AS FAILED, yellow | MIN 1 BRK APPLIED, red | MIN 1 DOOR OPENED, red |
| 3 | AC FAULT, red | SPARE, clear | MIN 1 VCB CLOSED, blue | RDM, blue |
| 4 | OHE AVAILABLE, green | ALL DOORS CLOSED, green | SINGLE UNIT OPERATION, yellow | TCN FAILURE, red |

- PB = parking brake, AS = air spring, VCB = main circuit breaker, RDM = rescue driving mode, OHE = overhead line, TCN = train
  data network. EMR OFF = emergency off (pantograph down, breaker open).
- Turning the key on lights all lamps for 5 seconds [C] (T1).
- Standing with doors open (P1): PB, BRK, DOOR OPENED, VCB CLOSED, OHE lit [L]. Doors shut (T1 p17): VCB CLOSED, OHE and ALL
  DOORS CLOSED lit [L].
- **Differences:** first sets have PANTO 1-4 UP in the first place and PANTO 2-3 UP in the spare place (H1); the drawing
  M2 p352 shows that older form and a blue AS lamp. T1's text once says air spring "applied"; the lamp reads FAILED.

## 6. The table top, left to right (2022/23 set)

Order [C] (drawings M2 p351, p355; T1 p18–21 for the plates).

### 6.1 Brake controller (BCH), far left
- A thin metal lever with a **black ball**, in a short slot running far–near, on its own plate [C] (drawing M2 p355, photo
  H1 p38). Caption BRAKE CONTROLLER.
- Three positions: release (BP 5.0), middle holding position, application (BP falls) [C] (H1 p38, S1). **Far = release**, near
  = application [C for "forward is release" (T1); near follows from it]. The drawing shows the lever upright with one
  position each side.
- Used only if the electric brake control fails, for tests and when changing cabs [C] (T1).

### 6.2 Driving switches, between brake lever and master controller
Grey plate, seen in T1 p18 [C with its text], three columns, far row first:

| Row | Left | Middle | Right |
|---|---|---|---|
| 1 | green signal-exchange light | – | – |
| 2 | red signal-exchange light | **EMR OFF**, red mushroom | VCD LAMP, red |
| 3 | ATO ENABLE, white | PANTO up/down, spring rotary | SIGNAL BELL, yellow |
| 4 | FLASHER, yellow | MC (breaker) on/off, spring rotary | **HORN HIGH TONE**, large yellow |
| 5 | FAULT RESET, blue | PANTO MODE pos. 1/2/3 | **HORN LOW TONE**, large yellow |
| 6 | **EMR BRAKE**, red mushroom | PAS ACK, yellow | **VCD ACK**, large red |
| 7 | CRUISE CONTROL, yellow, lights | ENS, yellow, lights | VCD RESET, large red |

The exact place of the green light in row 1 is [L]. ENS = neutral section: pressed for 2–3 s at the 250 m board; it flashes,
then stays lit [C] (T1).

### 6.3 Master controller (MCH), at the driver's right hand
- Schaltbau S334 H32, one plate with three things [C] (M2 p348–350, drawings):
  - far left a **key switch**: RDM – 0 – ON;
  - near left the **reverser**, a small lever: FWD (far) – 0 – REV (near);
  - right the **main handle**: a T on a stem, bar across the direction of travel, in a slot running far–near.
- The three lock each other mechanically [C].
- **Positions of the main handle, measured from upright** [C] (M2 p349, drawing with angles):

| Position | Angle | Side |
|---|---|---|
| Max. power | 45° | far |
| Min. power | 11° | far |
| Coast (0) | 0° | upright |
| Min. brake | 11° | near |
| Full service brake | 36° | near |
| Emergency (EB) | 45° | near |

- Plate marks beside the slot: Driving, 0, Braking, EB [C].
- Bare metal handle in P1 [L]; the drawing's yellow is only a drawing colour.
- Between min. and max. it is stepless as far as the drawing shows [G].
- How it brakes [C] (T1): motors brake first, air fills in; the holding brake comes on by itself at a stand and goes off
  when power is asked. The handle rests at 0 at a stand.

### 6.4 Shunting plate, right of the controller
- Narrow upright plate, SHUNTING OPERATION: key NORMAL/SHUNTING; TE/BE 33/67/100 %; direction FWD/0/REV; SPEED LIMIT yellow;
  BRAKE red; DRIVE green [C] (M2 p354, T1 p20, P1). For shunting only; the running reverser is the one in 6.3.

### 6.5 Assistant's side
- One or two gooseneck microphones, yellow foam or white head [C] (M2, T1 p20, P1).
- Switch plate [C] (T1 p20–21 photo, M2 p354): cab light, lamp test (blue), spot light, emergency brake mushroom; microphone
  TR/PA, lights 50/100 %, marker light red, marker light white; signal bell yellow, TPWS red, flasher yellow, VCD lamp red;
  green and red signal exchange, two large yellow horn buttons, VCD ack red.

## 7. The other controls

| Control | What was found |
|---|---|
| Emergency brake | Four ways [C] (T1): MCH to EB; red mushroom EMR BRAKE (driver or assistant); BCH to application; assistant's red lever. Lamps EMR BRAKE and MIN 1 BRK APPLIED light, the DDU shows "Zero Force" and the pink E |
| Reverser | On the master controller plate (6.3) [C] |
| Constant speed | CRUISE CONTROL button, pressed at the wanted speed; it lights [C] (T1). Lowest speed and whether the set speed is shown: not found (one second-hand text says above 60 km/h) |
| Horn | Two large yellow buttons, high and low, at both places [C]. No foot horn found |
| Wipers, headlight | Panel 1 [C] |
| Doors | Panel 10, on the **assistant's** side [C] |
| Pantograph | Spring switch UP/DOWN and mode switch, plate 6.2 [C] |
| Parking brake | No handle. Applied by switch or when the key goes off, released by a push button [C that it is automatic with the key (T1); button from Q1: L]. Where the button is: not found |
| Vigilance (VCD) | Red lamp, buzzer, large red ACK and RESET, foot switch, count on the DDU [C]. Time limits: **not found for this train**. Q1 puts the reset on panel 1, T1's photo on plate 6.2 (first sets: right plate); trust the photo |

## 8. Differences between versions

| Version | Cab |
|---|---|
| First two sets, 2018/19 | Same desk shape and most of the same parts, **other order**: driving switches on upright panel 4, dummy TPWS on 7, assistant's switches and BP gauge on 8, communication screen on 9; horn and VCD in a column beside the master controller; no Kavach, no signal-exchange lights [C] (H1 p21–41, M2 p11). Blue-and-white desk is a drawing; the photos show grey |
| From the third set, 2022 on ("VB2", 44 sets with Medha equipment) | As described here [C] (M2 p4, p11; T1; P1). Trade press speaks of a bigger cab [L] (W1) |
| Saffron-grey, from Aug./Sept. 2023 | Desk in one even colour and an emergency button moved to easier reach [L] (N1–N3, press). The new place was not found |
| 8, 16, 20 cars | No source shows a different cab [L]. Only the number of units on the DDU must differ [G] |
| Makers of the electrics | Medha mostly; BHEL, Siemens, Alstom, CG and Titagarh for others [L] (W1). **No picture or text of a non-Medha desk was found** |
| Sleeper | No proof that it shares this desk. Left out |

## 9. Which one for the game

**The 2022/23 set with Medha desk and Kavach, one cab for 8, 16 and 20 cars.** Two official documents and one large free
photo describe exactly this one, and it is the only one with enough proof. The known differences of the saffron sets are
small. Kerala: 16 cars Trivandrum–Kasaragod from launch, 20 cars since January 2025; Trivandrum–Mangaluru 8 cars, then 16
since May 2025, and a 20-car set arrived for Kerala in September 2025 [L] (K1, K2). **Who made the electrics of the Kerala sets was not found**, so "Medha" there is [G].
The game has 8 and 16 cars but no 20-car train at present.

## 10. What each thing can show in the game

Read from `sim/train.gd` (`t`), `game/cab_brake.gd` (`Brake`), `game/cab_protection.gd`, `game/ported_train_view.gd` (`view`).

### Has a value

| Real thing | Game value | How |
|---|---|---|
| Speedometer needle | `t.speed` | −120° + 1.2° × km/h from the top, held at 200 |
| DDU Speed | `t.speed` | whole km/h |
| DDU Mode | `t.controller` | above 0 Drive, 0 Coast, below 0 Brake |
| DDU date and time | `world.clock_seconds()` | time only; the game has a day number, no date |
| DDU train number | `t.service_name` | |
| Drive/Brake page, triangle | `absf(t.controller)` | asked for, % |
| Drive/Brake page, bar | `Brake.power(t)`, `Brake.effort(t)` | achieved, %; blue or orange. The game gives one value for the train, so all bars are equal. `effort` is the **whole** brake, and so is the real bar (D1) |
| "Zero Force" | `t.emergency`, or doors open with manual doors | |
| Main handle | `t.controller`, `t.emergency` | power p > 0: 11° + 34° × p far; brake b > 0: 11° + 25° × b near; 0: upright; emergency: 45° near, if the emergency is taken as made with the handle |
| EMR BRAKE lamp, pink E | `t.emergency` | |
| MIN 1 BRK APPLIED | `Brake.effort(t) > 0` | |
| Doors lamps | `t.passengers.phase` in the door phases | `Passengers.door_state()` gives left/right too, but only for a player with manual doors |
| Reverser | `t.cab_end` and `t.lifecycle` | FWD in the leading cab of a train in service, 0 in the other. The game has no reverser of its own; setting back after a passed signal (`t.cab.incident.stage == "back"`) could show REV |
| Horn buttons | horn key; `t.horn_sequence` changes | press for a moment |
| Headlight switch | `view.headlight_mode` 0/1/2 | off, dim, bright. Real order on the switch: off, bright, dim |
| Cab light switch | `view.cab_lamp` | |
| Wiper switch | `WeatherState.wiper_mode` | off, intermittent, slow, fast: exactly the real four |
| MIN 1 PANTO UP | raised pantographs in the view | drawing only, not simulated |
| Kavach speed and warning | `t.speed`; `cab_protection.display()` | its warnings and penalty brake follow the game's own rules, not Kavach's (+5 km/h) |

`Brake.kind()` knows `vb8` and `vb16` as electric brakes, **not `vb20`**: needed if a 20-car train comes.

### Has none: stands still or stays dark
- Air gauges: MR, BP, BC, AR, and the assistant's BP. `Brake.effort` is a share of full brake, not a pressure.
- Battery voltmeter; OHE voltage and current on the DDU; energy.
- Lamps: NOT ALL PANTO UP, NOT ALL VCB CLOSED, EMR OFF, MIN 1 PB APPLIED, MIN 1 AS FAILED, AC FAULT, MIN 1 VCB CLOSED, RDM,
  OHE AVAILABLE, SINGLE UNIT OPERATION, TCN FAILURE.
- VCD lamp, count, buttons, foot switch. The game's acknowledge key (K) answers signal warnings; it is not this device.
- Cruise control, ENS, ATO, pantograph and breaker switches, flasher, signal bell, parking brake, brake controller lever,
  key, shunting plate, assistant's lever.
- MCP, CCTV, speedometer LCD, icons of the rake page except doors, brake and cab.

## 11. The game's cab before this work, against the real one

Looked at: `held.png`, one view from the driver's seat, an 8-car train.

**About right:** horseshoe desk, dark blue-grey, one wide windscreen; order gauges – train screen – TCAS – speedometer – lamps –
communication screen; colours of the 4 × 4 lamps nearly right; one big T-handle at the right hand; a lever with a ball at
the left; a direction switch; gooseneck microphone.

**Wrong:**
1. **IND. BRAKE lever:** no such thing on this train. Take it out.
2. **AUTO BRAKE lever:** right in kind, but it should be a thin lever in a slot at the far left on its own plate, without the
   ribbed boot, marked BRAKE CONTROLLER.
3. **The whole plate of driving switches is missing** (6.2): the two red mushrooms, yellow horn buttons, red VCD buttons,
   pantograph and breaker switches. It belongs where the second lever is.
4. **T-handle:** its marks run from side to side (B, 0, P…). The real one moves far–near with Driving, 0, Braking, EB.
5. **Direction switch** belongs on the T-handle's plate, with a key switch beyond it, marked FWD-0-REV, not F-N-R.
6. **Speedometer** is figured every 25; real every 20. The LCD, cover strip and keypad below are missing. White face and 0–200
   are right. The needle is red; real black.
7. **Air gauge** is white; the photos show dark faces with yellow-green scales.
8. **Lamp captions are invented** (HV, SLIP, BATT, FIRE, READY…). Use section 5. Two lamps in row 1 are orange; real yellow.
   Row 3 differs: real red, clear, blue, blue.
9. **Train screen** is invented ("TRAIN STATUS"). Use the layout in section 4.
10. **TCAS screen** is empty: no frame keys, no five controls below.
11. **Left wing panel** has push buttons and pull knobs; real: four rotary switches, wiper switch, one blue button, voltmeter.
12. **Telephone handset and keypad "CAB RADIO"**: in no source. Take it out.
13. Everything is one joined mesh; nothing moves.

Not judged, because outside this picture: assistant's side, right wing with the doors, pedestals, wall behind, seats.

## 12. What could not be found out

| Gap | What would settle it |
|---|---|
| Which DDU page is used while running; what the LCD shows | A cab-ride film |
| Exact desk sizes: panels are now taken from the scale of the drawings with the 368 × 242 mm plate as measure | The arrangement drawing of the DTC, no. 889-9-0-001, named in M2 p11 |
| Fifth lamp above the MCP: "MIN 1 PO" is all that can be read | A close photo |
| Air gauge scale in 2022/23 sets: 0–14 or 0–10 | A close photo of panel 2. P1 at full size is not sharp enough |
| Kavach screen in use, close up | A cab-ride video frame of a Kavach section, or the makers' booklet |
| Black lever on the left pedestal | P1, lower left; or a picture from the driver's seat to the left |
| Wall behind and cupboard doors | Any cab tour. One was found but **not watched**: https://www.youtube.com/watch?v=GQA44mQgeJ8 (no time mark known) |
| Desk of saffron sets, and of the Kerala sets | A photo taken in Kerala. None found |
| Meaning of white, grey and yellow icons on the rake page | The "Legends" page of the DDU, probably in D1 |

### The manuals

D1 and D2 were read on 27 December 2026, for reference only: no picture, drawing or text of theirs is in the game.

All from the forum of IRIMEE, the Indian Railways' mechanical engineering institute:
https://rskr.irimee.in/forum/vande-bharat-trainset-manuals/ . **No open licence is stated**, so use for reference only, nothing
from them in the game. Sizes are from the server's header.

| | File | Size |
|---|---|---|
| **D1** | Driver's Manual: https://rskr.irimee.in/forum/wp-content/uploads/2023/07/Driver’s Manual.pdf | 26.3 MB |
| **D2** | Driver desk manual (Medha), "Maintenance Manual for DD_MAE675UV2.pdf", same folder | 5.6 MB |
| D3 | Maintenance manual volume II, V2.0 (same as M2, sharper pictures), same folder | 95.9 MB |
| D4 | Wiper manual, "Train 18 manual issue 3.pdf", same folder | 2.8 MB |
| D5 | Driver seat, "8. SLIM 450M U_M manual.pdf", same folder | 0.9 MB |

D3 to D5 were not needed. Photo P1 has a free licence (CC BY-SA 4.0, 2.07 MB); as reference it
needs no download, and it should not go into the game without the user's word because of its share-alike terms.

## 13. Sources

| Code | What | Used for |
|---|---|---|
| M2 | Maintenance Manual of VBE Trainset V2.0, vol. 2, IRCAMTECH (Indian Railways), Sept. 2022, 571 pages. Copy: https://www.scribd.com/document/824584992/Trainset-V2-Maintenance-Manual-Volume-II-System-Documentation | Differences to the first sets (p11), communication (p24–26), **master controller (p348–350)**, desk (p350–356), DDU (p356–358), cupboards (p358–361), wipers (p367–369), Kavach (p387). Text and drawings seen |
| T1 | Train Set 18 course material, version 2, Electric Traction Training Centre Vijayawada, South Central Railway, 76 pages. Copy: https://www.scribd.com/document/689350802/Train-setV2-18-Vande-Bharat | Panels with photos (p15–21), DDU pages (p22–30), driving (p69–75). Text and pictures seen |
| H1 | "Train 18" slides in Hindi by a railway instructor, 179 slides: https://www.scribd.com/presentation/813018377/1-Train-18-PPT-Hindi | First sets: panels (21–41), gauge close-up (25), brake lever photo (38). Hindi text not readable in the copy; pictures, English and figures used |
| P1 | Photo "Cabin of Vande Bharat Express", Sameer2905, 27 Dec. 2023, CC BY-SA 4.0: https://commons.wikimedia.org/wiki/File:Cabin_of_Vande_Bharat_Express.jpg | The whole cab from behind; seen at full size. One trainset |
| S1 | Brake slides: https://www.slideshare.net/slideshow/vande-bharat-brake-system-very-important/271664078 | Brake lever positions, MR 6–8 |
| Q1 | Question bank: https://www.scribd.com/document/873692770/Objective-questions-T18-00 (extract only) | Parking brake, VCD reset |
| I2 | IRIMEE, trainset maintenance experience: https://rskr.irimee.in/sites/default/files/Trainset%20maintenance%20experience%20SSB.pdf (extract only) | Newer screens |
| W1 | https://en.wikipedia.org/wiki/Vande_Bharat_(trainset) and search extracts on makers | Versions, makers |
| N1–N3 | https://zeenews.india.com/railways/vande-bharat-express-now-gets-host-of-new-features-check-top-10-improvements-2666639.html ; https://www.nativeplanet.com/news/discover-the-new-features-of-vande-bharat-trains-how-they-are-different-from-old-ones-009525.html ; https://www.tribuneindia.com/news/india/nine-vande-bharat-trains-roll-out-with-new-feature-after-passenger-feedback-547344 (extracts) | 2023 changes. They repeat one ministry list, so they count as one source |
| K1, K2 | https://www.onmanorama.com/travel/travel-news/2025/09/03/onam-gift-20-rake-vande-bharat-kerala.amp.html ; https://www.onmanorama.com/travel/travel-news/2025/05/22/tvm-mangaluru-vande-bharat-begins-service-with-sixteen-coaches.amp.html | Train lengths in Kerala |

Sites that refused reading (Skyscrapercity, Team-BHP, Zeebiz) were left alone.

## 14. The cab as built

`tools/blender/build_cab_desk_vande_bharat.py` makes `assets/models/cabs/vande_bharat_desk.glb` and the picture with all
lettering and dial faces. `game/cab/vande_bharat.gd` says what follows what, `game/cab/vande_bharat_screen.gd` draws the train
screen. The desk's blue-grey body, the hood, the seats and the walls are the ones the game had; the table top is new and
8 cm deeper, because the real plates did not fit on the old one.

### Moves or lights

| Part | Follows |
|---|---|
| Speedometer needle | speed, 1.2° for each km/h, held at 200 |
| T-handle | the handle: far 11°–45° power, near 11°–36° brake, 45° near in an emergency, upright at coast |
| Reverser, key | FWD and ON in the cab that drives, 0 in the other |
| Two yellow horn buttons (driver's) | the horn |
| CAB LIGHT, headlight and wiper switches | the game's settings; full headlight stands on BR, the middle |
| EMR BRAKE lamp | emergency brake |
| MIN 1 BRK APPLIED lamp | brake effort of 2 % or more |
| MIN 1 DOOR OPENED, ALL DOORS CLOSED | the doors of the passenger exchange |
| MIN 1 PANTO UP | the pantographs drawn on the train; the line voltage is not known |
| Train screen | speed, mode, asked and given effort, train number, time, Zero Force; 4 bars for 8 cars, 8 for 16 |

By night the faces of the dials glow softly. This is a guess: how the real dials are lit was not found. The screen is
dimmed at night; it lights nothing around it.

### Stands still or stays dark, because the game does not know it

- Both double air gauges and the assistant's BP gauge (no pressures), the battery voltmeter.
- On the train screen "--" and an empty bar: OHE voltage and current, MR, BP, VCD count. No date. The soft keys do nothing.
  The two message lines stay empty: no event is made up.
- Lamps that are off are deep, dull glass (`DIM` in the builder), those on the desk too; the horn and VCD push buttons are painted and stay bright.
- All other lamps of the 4 × 4 field: pantographs not all up, breakers, emergency off, parking brake, air spring, air
  conditioning, RDM, OHE available, single unit, network. They are there, unlit, with their real words.
- The brake controller lever at the far left: it is the back-up, and the game brakes with the T-handle.
- Kavach, MCP and CCTV screens: switched off. The game's own signal protection follows other rules than Kavach.
- Pantograph, breaker, cruise, neutral section, vigilance, shunting, marker lights, the assistant's switches and buttons,
  the door panel, the pedestal.

### Guessed

- Sizes of the panels, from the scale of the drawings (about ±5 mm). Heights and slopes of the panels: from photos.
- Size and shape of single buttons, screws, frames and the T-handle's stem; the turn of the reverser (27°, to its marks) and key (90°).
- The words REL, HOLD and APP beside the brake controller's slot: the positions are known, the plate's words are not.
- Colours of FAULT RESET (blue) and ATO ENABLE (white): from the photo in T1; the drawing in D2 has red and green.
- The arch the T-handle comes out of stands still: the drawing in D2 (figure 6) shows its shape, and 45° each way just fits its
  length, but whether it moves with the handle is not said.
- DOOR ENABLE as a button, as in T1. The small signs of the keypad. The right wing's exact order.
- Lettering is drawn with an ordinary sans-serif; the maker's was not identified.
