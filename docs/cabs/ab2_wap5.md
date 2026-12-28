# The Amrit Bharat's WAP5: the driver's cab

Built 28 December 2026. **Read `docs/cabs/wap7.md` and `docs/cabs/wap5.md` first**: the desk is theirs. This page says what is built in the
streamlined cab, what of the push-pull version is known to differ, and what of that is not shown. Nothing was downloaded: it stands on those two
pages, on gj94's own model (`docs/amrit-bharat.md`; the notes in its `scripts/loco.py` and `README.md`) and on general knowledge.

**[C]** confirmed by two sources, **[L]** likely (one good source), **[G]** guessed. "Left" and "right" are the driver's, looking forward.

## What is built

- The WAP5's desk and a whole new room in the streamlined cab: `assets/models/cabs/ab2_wap5_desk.glb` (63,624 triangles), built by
  `tools/blender/build_cab_desk_ab2_wap5.py`; described in `game/cab/ab2_wap5.gd` (the WAP5's description with its own room, eye and display);
  tests: `tests/test_cab_ab2_wap5.gd` (every test of the WAP7's desk, and its own).
- What stood there before (three flat blue and green screens, two gauges, seats) is a node of its own, `Visual_CAB_A_DESK_REST`: shown in every cab but
  the player's. Body, glass and livery are the same triangles as before: **the outside did not change**, so the far versions need no new baking.
Two panels of the body, one a side, are turned inwards just outside the glass: unseen from outside, they stood dark before the side windows. They are a node of
their own now (`blinds`, 130 triangles), away while the player is in that cab.
- **Both ends of the train** have it: a locomotive stands at each end with its nose outwards. The blunt cab at each locomotive's other end is never driven
  from in this train and keeps its plain desk (`front_only` in the description).
- One can stand up and walk to both side doors. The changed floor is in `assets/models/cabs/floors.json` (`over`), not in `data/interiors`.

What moves, what stands still and how sure each is: `wap7.md`, section 0. No reading is invented.

## Other than in the ordinary WAP5

| Part | Here | Sure |
|---|---|---|
| Windscreen | one, wide, raked back 38 degrees; slanting corners; a three-cornered window before each door | [L]: the model was matched to photographs of 35017 and 35028 |
| Desk | panels, handles, meters and gauges of the WAP5 | [G]: same class and works; no picture of this cab was at hand |
| Speedometer | the pale square type, on a wedge at the left corner: there is no pillar between two windscreens | place and type [G] |
| Class and number on the display | WAP5, 35028 as painted on the model | [L] |
| Ring of speed on the display | red from 130 km/h, the train's greatest speed | [L] |
| Pull in kN on the display | half of the train's: two like locomotives share it | [G] |
| Black board over the windscreen | the model's own, taken for a sun blind; no roller blinds | [G] |
| Fans | none: the model has an air conditioner on the roof over this cab | [L]/[G] |
| Walls, seats, lockers, colours | pale grey as in the model; parts from gj94's WAP7 cab | [G] |

## Known of the push-pull version, and not shown

- The rear locomotive is worked from the front cab through cables along the train [L]. So the real desk or display must show the second locomotive (its
  pull, its faults, whether the two are linked). How it looks was not found: our display shows one locomotive, and no lamp for it was made up.
- Both locomotives give the coaches' supply [L]; the lamp and switch for it are the WAP5's and rest dark.
- Whether these locomotives have the two-handle brake of the newer WAP5s, a camera display, or a crew announcement panel is not known here [G].
- Whether the blunt cab still has its full desk in service is not known.

## To look at it

    godot --path . --resolution 1600x900 --script res://tools/look_cab.gd -- --at=between:KYJ-OCR --stock=ab2 --views=in:seat,in:desk --aa --time=15:00 --kmh=62 --handle=.6
