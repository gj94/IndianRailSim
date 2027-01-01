# Chennai suburban EMU (direct-current motors): the driver's cab

Reference for the working cab of `ir_chn_dmc`, the driving motor coach of the conventional 25 kV set in cream over green (docs/chennai/emu.md). Researched and built 29 December 2026.

**How sure each point is**

- **[C] confirmed**: seen or stated in two independent sources.
- **[L] likely**: one good source, or one picture of one train.
- **[G] guessed**: worked out or assumed by the writer. Do not build on it without a look at a picture.

Letters such as (P1) are the sources in section 7. "Left" and "right" are the driver's, looking forward. All pictures and films: **looking only, no licence for the game**; nothing was downloaded, traced or copied.

## 1. In short

- **No picture of the inside of a Chennai cab was found.** What is built is the cab of the same kind of train elsewhere: Kolkata's 25 kV sets (P2-P5: the same family of ICF coaches with tap changer and direct-current motors) for
  the room and the desk, and Mumbai's direct-current sets (P1) for what can be read on the plates. That Chennai's looked alike is **assumed** [G].
- Light **sea green** all over [C] (P1-P5). The driver sits at the **left** [C] (P2, P5). (The old metre-gauge sets of Madras had the driver at the right (T1); that is another train.)
- Left hand: the **brake controller** on a cabinet of its own, higher than the desk. Right hand: the **master controller** on the desk [C] (P2, P5). Its arm is the **dead man's handle**.
- Before the driver round black air gauges, then three square meters over a field of signal lamps, then a panel of breakers turned towards them; on the desk a bank of black switches [C] (P2, P4).
- The speed is on a **recorder box on the left pillar** [C] (P3, P5), not on the desk. No screen anywhere.
- The horn is a **pedal** [C] (T1, N1).
- The game can truthfully move: speed needle, controller, dead man's handle, reverser, brake handle and its lamp, wiper valve, head light, cab light, horn pedal. **Pressures, volts and amperes do not exist in the game: those eight needles stand at zero.**

## 2. The room

| | | Sure |
|---|---|---|
| Walls, desk, cupboards | sea green `#a9c6b6`, desk a little darker; ceiling cream white | [C] (P1-P5); the exact shade [G] |
| Floor | bare steel chequer plate | [C] (P2, P3) |
| Seats | two, blue vinyl on a bent post | [L] (P2) |
| Side doors | window with a bar, small louvre at the foot | [L] (P2) |
| Rear wall | green cupboards with latches, door to the equipment room, extinguisher | [L] (P3); the door in the middle [G] |
| Ceiling | caged black fan, round lamps, loudspeaker | [L] (P2); two lamps instead of one [G] |
| Sun blind | light roller blind over the windscreen | [L] (P4) |
| Destination box | hangs behind the glass; belongs to the coach, seen from behind | [L] (P2) |
| "MAX. SPEED 100 km/h" in red below the glass | | [L] (P2: painted on the wall there) |

Sizes: the shell is the coach's own (docs/chennai/emu.md). The desk is 0.80 m above the floor, 0.55 m deep; the brake cabinet 0.99 m high. All sizes of the desk are judged by eye [G].

## 3. The desk, left to right

1. **Speed recorder** on the pillar, turned to the driver: white dial **0-120 km/h, 2 degrees for a km/h**, 0 at -120, 60 at the top; small text window, keys, lock [L] (P1: a Medha box in Mumbai; P5 shows a box in the same place). The maker's name is left out.
2. **Brake cabinet**, yellow plate BRAKE CONTROLLER, round polished cap with a short handle [C] (P1, P2).
3. **Master controller**: grey cast box; key of the reverser near the driver, upright with a fork behind it, flat arm, cream mushroom knob [L] (P1).
4. **Air gauges** [C] (T1, P2): main reservoir and brake pipe in one (two needles, 0-14 kg/cm2), brake cylinder (0-5). Black, figures glowing green at night (P2, P4). The scales are those of the MEMU's gauges [G].
5. **Three square meters** [C] (T1, P2, P4), white: battery (0-150 V; [L] P1), line (0-30 kV [G]), motor current of motors 1 and 3 (0-600 A [G]). Which is which is guessed.
6. **Ten signal lamps** under them. Names from T1 and T2 [L], their order [G]: ABB open, rectifier fuse blown, motor switches, auxiliary rectifier fuse blown, charger failure; unit fault, auto warning, overload, EP applied, brake continuity.
7. **Breakers**, dark green, two rows of toggles [L] (P2); names CONTROL, EP, HEAD LIGHT, BELL after P1, the others [G].
8. **On the desk**: 2 x 7 black tumbler switches [C] (P2, P4), named after the list of controls in T1 and T2: pantograph, breaker, compressor, overload reset, lights, fans, EP supply [L]; tail light and cab light [G]. Then the turning switch
   of the head light [G for its use], the **wiper's air valve** [L] (T1: a switch with a regulator on the driver's desk), red push button, bell push.
9. **The other end**: red handset, red emergency brake handle [C] (P2, P3).
10. **Right wall, the guard's**: switches and pushes for bell, alarm, lights and fans; gauges for brake pipe and brake cylinder [C] (T1, P2, P3).
11. **On the floor**: the horn's pedal [C] for the pedal (T1, N1; a silver one in P2), its place [G].

## 4. The handles

| Handle | Positions | Sure | As built |
|---|---|---|---|
| Master controller | OFF, SHUNT, HALF, FULL | [C] (T1, T2) | 30 degrees each, to the right [G] |
| Dead man | held pressed down; let go, a spring lifts it, power goes and the brake comes on | [C] (T1; P2 shows the arm standing up) | up 30 degrees [G]; down while the train moves or power is asked for |
| Reverser | FORWARD, REVERSE, a key | [C] (T1, P1) | 45 degrees each way [G] |
| Brake controller | release and running, full service EP, lap, automatic service, emergency; between the first two the EP brake grows with the angle | [C] (T1, T3) | the DEMU's angles: 45 degrees to full EP, 125 to emergency [G] |

Pressures, for whoever adds air to the game [C] (T1, T3): main reservoir 5.8-7.0 kg/cm2, brake pipe 5, brake cylinder 1.5-2.0 with the EP brake.

## 5. What the game drives

| Part | Value | Note |
|---|---|---|
| `Needle_speed` | `speed_kmh` | |
| `Handle_master` | `notch` of 3 | the game's power is even; the handle shows the nearest step |
| `Handle_grip` | `grip` | rides on `Handle_master` |
| `Handle_reverser`, `Handle_brake`, `Handle_wiper`, `Switch_headlight`, `Switch_cab_light`, `Button_horn` | `reverser`, `brake_handle`, `wipers`, `headlight`, `cab_lamp`, `horn` | |
| `Lamp_ep` | `brake_order` | lit while the driver brakes; the other nine lamps are never lit: the game does not know them |
| `Needle_mr`, `_bp`, `_bc`, `_bp_guard`, `_bc_guard`, `_battery`, `_line`, `_motor` | none | stand at zero, on purpose |

## 6. Left out, and not found out

- Left out: Kolkata's head-code box on its posts (not on Chennai's front), Mumbai's warning system panel (not used here), the hand brake's wheel, the ammeter's selector switch (named in T1, its place not found).
- Not found: a picture of a Chennai cab, any drawing with sizes, the angles of the handles, the scales of line voltmeter and ammeter.
- **One good picture of a Chennai cab would settle most of the [G]s.** Ask before changing the layout for it.

## 7. Sources

Papers (no licence stated: facts only)
- T1: IRIEEN, "EMU MEMU technology in Indian Railways": controls, gauges, indications, wiper, horn pedal, circuits.
- T2: IRIMEE, "Basics of EMU": controller, dead man, brake.
- T3: IRFCA, "EMU Brake Testing", irfca.org/docs/emu-brake-test.html, and RDSO specification 0096 rev. 4: brake positions and pressures.

Pictures and films (copyright of their makers; looked at only)
- P1: IRFCA gallery, "Coverage Of Mumbai Central and Kandivali Emu Car Shed", Arzan Kotval and Amit Patel, 27 May 2011: desk of a direct-current set. (Its later three-phase desks were not followed.)
- P2: YouTube qrToCSwwNwE, "internal operating system and brake controller of an EMU train": the whole desk, Kolkata.
- P3: YouTube DNWYCcr0mUk, "View from Motorman's Cabin, Old EMU Local Train", and RcQZt6S7aC8, "Inside the local trains driver cab in old icf emu rake", Kolkata.
- P4: YouTube YcMUFwif9hU, "Driving E.M.U train video": the desk at night.
- P5: YouTube 4VSOjawTnII, "A Journey of a Motorman", Howrah - Amta: how the driver sits, both hands, the recorder.
- N1: Outlook Traveller, "A day with Mumbai's suburban train drivers": the horn is worked with the foot.

## 8. The cab as built

- Model `assets/models/cabs/chn_emu_desk.glb` (46,000 triangles, 10 materials, one drawn sheet), made by `tools/blender/build_cab_desk_chn_emu.py`; description `game/cab/chn_emu.gd`; test `tests/test_cab_chn_emu.gd`.
- It is the whole room (`room`), with its own floor in the walking maps. The cab at rest, seen in every other motor coach, is a simple copy of it in the coach's own model (`cab_at_rest` in `tools/blender/chennai_emu/build_chn_emu.py`): the game's common
  fittings with digital screens are gone.
- After a change of the coach: `port_chn_emu.py`, `cab_desk_split.py -- ir_chn_dmc`, `bake_cab_floor.py -- ir_chn_dmc assets/models/cabs/chn_emu_desk.glb -10.36 -8.40 1.226 --one`, import (the other steps are in docs/chennai/emu.md).
- The other three motor coaches of a train and the far models have no moving desk, like every class.
