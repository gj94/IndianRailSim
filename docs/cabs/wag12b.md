# WAG-12B: the driver's cab

Built 28 December 2026 for the timetable with goods trains. The system: `docs/cabs/system.md`. **Little is known here, and this page says so**: no manual and no
photograph of this cab was on the PC, and nothing was downloaded. What is known comes from the notes of the author's own model
(`wag12_v01/README.md`), who had looked at a photograph of the cab by A. Rupanagudi, and from what was measured in the model.

**[C]** confirmed by two sources, **[L]** likely (one good source), **[G]** guessed. "Left" and "right" are the driver's, looking forward.

## What is built

- The desk and the whole room, for both sections: `assets/models/cabs/wag12b_desk.glb` (58,553 triangles; the plain cab had 9,320), built by
  `tools/blender/build_cab_desk_wag12b.py`; the walls by `cab_room.py`.
- The description: `game/cab/wag12b.gd` for `wag12b_a` and `wag12b_b`; the displays: `wag12b_drive.gd`, `wag12b_loco.gd`; tests: `tests/test_cab_wag12b.gd`.
- The plain desk, seats, fans and lockers are a node of their own (`Visual_CAB_DESK_REST`), shown in every cab but the player's.
  The body, its glass and its floor are the same triangles as before: **the outside did not change**.
- One can stand up and walk from the seat between the seats to both side doors. The floor is in `assets/models/cabs/floors.json` (see `docs/cabs/wag9.md`), baked from
  the exported models. The machine room is not modelled: its door stays shut.

**The player cannot reach it yet** (28 December 2026): neither the list of formations (F9, `--fleet=`) nor the timetable has a WAG. Both read `CHOICES` in
`sim/stock/ported_stock.gd`, which comes with the timetable of goods trains. Until then: `tools/look_cab.gd` and the tests (`tests/freight_view.gd`).

**The boards under the lid** have a trace of light of their own (`LIFT` in the builder, a ninth of their colour): by day none of the game's light reaches them,
where in a real cab the pale walls throw some back. It is no lit lettering.

## What moves, and what does not

| Part | Shows | Sure |
|---|---|---|
| Power handle, right hand | the pull asked for, 0 to 100 %, away from the driver | that there is a handle at each hand [L] (the author's notes and model); which is which and its way [G] |
| Train brake handle, left hand | release, least service, full service, emergency; towards the driver to apply | [G] |
| Direction | forward, 0, reverse | [G] |
| Horn button; head lamp, cab lamp and wiper switches | the same things in the game | [G] |
| Lamps EMERGENCY BRAKE, BRAKES APPLIED, PANTO | the train's | [G] |
| Left display | speed, pull in kN and %, what is asked for, brake, direction, head lamp, pantograph, train number, time | that there are two displays [L]; every layout is gj94's own drawing [G] |
| Right display | both sections, the one of this cab first; pull shared equally; the raised pantograph (the game raises the trailing one) | [G] |
| Gauges: main reservoir and brake cylinder, brake pipe and feed pipe; the assistant's brake pipe | **rest at zero**: no pressure is simulated | that there are round gauges [L] |
| Line voltage, current, main breaker, oil, battery, the three pressures on the display | `--` | not simulated |
| Locomotive's own brake, vigilance, main breaker, neutral section, fault reset, compressor, blower, sand, parking brake, wheel slip | stand still, lamps dark | [G] |

- **Speed** is on the display only, 0 to 140 km/h, red from 120: 120 is the game's greatest speed for this locomotive. If the real one has a recorder of its own, it is missing here.
- The pull in kN is what the game's physics gives, not a figure of the maker's.

## The room

Windscreens, side windows, side doors, floor and ceiling are the game's body, measured in its Blender master. The posts and panels beside its windows stand 14 cm in from the skin,
so the walls stand before them and the windows have deep linings.
- Guard bars before the windscreens and roller blinds: [L] (the author's notes). The bars are the body's own.
- The driver sits at the left, as in the game's other locomotives [L].
- Air from the roof unit, no fans: the author's roof has the air conditioner [L]; the author's plain cab had two fans, left out here [G].
- Cabinets, first aid box, extinguisher, telephone, writing mat, heater, pedals, colours, seats: [G]. Seats, lamps, blinds, the door behind and the pedals are parts of gj94's own WAP7 cab.

To better it one needs: one clear picture of the desk from the seat, and the displays' pages.

## Pictures

    godot --path . --resolution 1600x900 --script res://tools/look_cab.gd -- --at=between:KYJ-OCR --stock=wag12 --views=in:seat,in:desk --aa --time=15:00 --kmh=62 --handle=.6
