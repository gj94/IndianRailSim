# WAG-9: the driver's cab

Built 28 December 2026 for the timetable with goods trains. **Read `docs/cabs/wap7.md` first**: the WAG-9 desk is the WAP7 desk [C]. This page
says what is built, what differs, and how sure each point is. Nothing new was looked up: it stands on the sources of `wap7.md` and `wap5.md`
(the letters in brackets are theirs), on what was on this PC, and on gj94's own models.

**[C]** confirmed by two sources, **[L]** likely (one good source), **[G]** guessed. "Left" and "right" are the driver's, looking forward.

## What is built

- The desk and the whole room of both cabs: `assets/models/cabs/wag9_desk.glb` (76,276 triangles), built by `tools/blender/build_cab_desk_wag9.py`.
  The desk is `cab_desk_clw.py`, as for the WAP7 and the WAP5; the walls are `cab_room.py`, made for this one and the WAG-12B.
- The description: `game/cab/wag9.gd`; the display: `wag9_screen.gd`; tests: `tests/test_cab_wag9.gd` (every test of the WAP7's desk, on a WAG-9, and its own).
- The plain desk, seats, fans and blinds of the old cab are a node of their own (`Visual_CAB_A_DESK_REST`, `_B_`), split by `tools/cab_desk_split.py`.
  They are shown in every cab but the player's. The body, its glass and its floor are the same triangles as before: **the outside did not change**, so the far
  versions need no new baking.
- One can stand up and walk about in both cabs, to the desk and to both side doors. See "The floor" below.
- The cab is lit as in the other locomotives: daylight through the glass, a ceiling lamp with its switch (I), a lamp over the desk at night.
  Before, the WAG-9 and the WAG-12B counted as coaches there.

What moves and what stands still is the WAP7's list (`wap7.md`, section 0). No reading is invented: hotel load, oil and the like rest at zero.

**The player cannot reach it yet** (28 December 2026): neither the list of formations (F9, `--fleet=`) nor the timetable has a WAG. Both read `CHOICES` in
`sim/stock/ported_stock.gd`, which comes with the timetable of goods trains. Until then: `tools/look_cab.gd` and the tests (`tests/freight_view.gd`).

## Other than on the WAP7

| Part | On the WAG-9 | Sure |
|---|---|---|
| Same panels A, B and C, same handles, meters and gauges | yes | [C] (P9, T1, P11) |
| Speedometer | the pale square of the Memotel type, its window in the lower part, 0-180 km/h | [L] (P9: 31082) |
| Its scale | 0-180 is seen in the picture; a text gives 120 for the WAG-9 (T2) | the picture counts for more |
| Ring of speed on the display | red from **100 km/h** | [L]: a display manual gives 100 for the WAG9 and WAG9H. The game's train may run to 120 |
| Lamps LSHO and BLHO (hotel load: power for the coaches) | not there; their holes are stopped | they have no use on a WAG-9 [L] (T1, T2); that the holes are stopped is [G] |
| Display | class WAG9, number 31034 as on the model's side | [C] that it shows class and number |
| Desk and faces | mid grey | [L] (P9) |
| Walls | light grey | [G] |
| Seats | grey mesh | [L] (P9: 31082) |
| Overspeed (a tone at 105 %, brake at 110 %) | not built: the game has no such device | [L] (T1) |

**The room.** Its size, windscreens, side windows and doors are those of the game's body; they were measured in its Blender master. The cab's own sizes were not found.
Back wall with door, covers, locker, extinguisher, grab rails, fans, blinds, lamps, sockets, pipes: after what is usual on these locomotives and after gj94's own
WAP7 cab [G]. No picture of the back wall or the ceiling was at hand.

## The floor

`data/interiors/` has no grid for the WAG-9, and that folder was closed while the timetable was made. So its grid is in `assets/models/cabs/floors.json`, read by
`game/cab/floors.gd`, which adds it to what the walk, the gangways and the platform doors read. When a grid with this name comes into `data/interiors/`, that one counts.
It is baked from the exported models, not from the Blender master, as for every cab with a room of its own:

    blender --background --factory-startup --python tools/blender/bake_cab_floor.py -- wag9 assets/models/cabs/wag9_desk.glb -8.60 -6.95 1.812 --own --doors=1.535,-7.41

171 cells of 8 cm to stand on in each cab. The machine room is not modelled: its door stays shut.

## Left for others

- `sim/stock/ported_stock.gd`, `LOCOMOTIVES`: neither the WAG-9 nor the WAG-12B is in it, and `CHOICES` has neither. The walk's texts, the sound of the room and the engine's
  sounds go by that list. That file belongs to the timetable PC now.

## Pictures

    godot --path . --resolution 1600x900 --script res://tools/look_cab.gd -- --at=between:KYJ-OCR --stock=wag9 --views=in:seat,in:desk --aa --time=15:00 --kmh=62 --handle=.6

`tools/look_cab.gd` shows any vehicle's cab in the game's scenery, light and weather, from either end, without a journey.
