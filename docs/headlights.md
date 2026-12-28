# Headlights: where they are and how they shine (28 December 2026)

The user asked whether the light comes from where the lamps are on each locomotive, and for
brightness, reach and angles as in real life. It did not: every train's light stood at one place,
2.25 m over the rails on the nose. Now it stands at the lamps of its own model, and the beam is
set from the railway's own figures.

## Where the lamps are
`game/headlamp_places.gd` has the height over the rails and the place along the vehicle, for each
end. `tests/test_night_lights.gd` holds the table against the lamp glass of every model.

| Vehicle | Height, m | The old light stood |
|---|---|---|
| WAP-7 | 1.99 | 0.26 m too high |
| WAG-9 | 2.50 | 0.25 m too low |
| WAG-12B | 2.27 | right |
| WAP-5 | 2.25 | right |
| WAP-5, Amrit Bharat | 3.70 (tail end 3.99) | 1.45 m too low |
| WAP-4 | 3.85 | 1.60 m too low |
| WDM-3A | 3.48 | 1.23 m too low |
| WDM-3D | 3.63 | 1.38 m too low |
| WDP-4, WDP-4B | 2.70 cab end, 3.60 hood end | 0.45 and 1.35 m too low |
| WDP-4D | 2.74 | 0.49 m too low |
| MEMU, EMU, DEMU | 3.65 | 1.40 m too low |
| Vande Bharat | 2.10, either side of the nose | 0.15 m too high |

The glare, the glow in rain, the glints in the wet and the lamps of trains too far away to be
drawn all take the same height. The Vande Bharat keeps one beam, from between its two clusters.

## How they shine

| | Real figure | In the game |
|---|---|---|
| Brightness | at least 3.2 lux on the track centre 305 m ahead (RDSO, twin beam headlight) | the same: about 300,000 candela in the middle |
| Fall-off | with the square of the distance | the same (before: nearly in proportion, so far things were much too bright) |
| Aim | measured on the track at 305 m | the axis meets the rails there, from every lamp height |
| Width | RDSO's papers found give no angles. US rule: 200,000 cd in the middle, at least 3,000 at 7.5 degrees, 400 at 20 | half at 2.3 degrees, about 3,000 at 7.5, about 650 at 20, gone at 55; the wide light is turned 20 degrees to the ground, so that a storm does not light up over the whole sky |
| Shape | a round reflector, no cut-off | round (before: cut off above the lamp) |
| Dim | a second filament that shines downwards (Diesel Traction Training Centre, Guntakal) | a third as strong, 1.5 degrees lower. The two numbers are ours: no figure found |

`NIGHT_EXPOSURE` in `game/train_night_lights.gd` says how bright one lux looks. The game has no
camera exposure, so this one number is by eye. By day the same lux count for little beside
the 100,000 of the sun, and the picture says so (`DAY_SHARE`).

Not known, so not claimed: the colour of the light by type (halogen is warmer than LED; all are
the same here), and the spread RDSO asks for.

Sources: RDSO specifications ELRS/SPEC/PR/0024 (24 V twin beam), RDSO/2017/EL/SPEC/0134 (LED twin
beam), the rail inspection vehicle draft that cites it, Diesel Traction Training Centre Guntakal
"Twin beam head light", 49 CFR 229.125 (USA).

To look at one: `tools/look.gd -- --at=<place> --views=cab --time=21:30 --lamp=ir_wap4 [--dim]`.
