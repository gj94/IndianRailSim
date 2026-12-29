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

The far track looked as bright as the near, from about 125 m on, up to R136 (the user, 28 December 2026). It was not
the lamp: there the detailed sleeper gave way to a plain box that stood 4 cm out of the stones all the way across, where
a real one is lower between the rails, so each showed the beam a whole pale face. The far sleeper has the near one's
profile now (`game/track_detail.gd`; +55,000 triangles in a view of 6.4 million, no difference in graphics time).

Not known, so not claimed: the colour of the light by type (halogen is warmer than LED; all are
the same here), and the spread RDSO asks for.

Sources: RDSO specifications ELRS/SPEC/PR/0024 (24 V twin beam), RDSO/2017/EL/SPEC/0134 (LED twin
beam), the rail inspection vehicle draft that cites it, Diesel Traction Training Centre Guntakal
"Twin beam head light", 49 CFR 229.125 (USA).

## In a tunnel by day (28 December 2026)

The beam's strength went by the hour alone, so a tunnel by day was black ahead of a lit headlight. Now it goes by how
dark it is where the lamp is: `geographic_tunnels.gd` `depth()` says how far a lamp is from both mouths of its bore,
`train_night_lights.gd` `set_bore()` does the rest, for every train that is drawn.

- The beam comes up over the first 25 m, and goes down over the last 15 m.
- Its light ends at the far mouth, so the land in the sun beyond gets none.
- Bright, dim and off work as at night. At night nothing changes.
- By day the lamp keeps its plain narrow cone, with no shadow map and no pattern. With them the card built 91 new
  shaders at the first mouth and frames in the bore took 40 to 60 ms. The cone is wider and softer there, .6 of the
  night's strength in the middle, with three times the wide light for what pale walls throw back (by eye).
- The lamps inside a cab or coach, and the lamps over the gauges, also go by the tunnel now.

Not done: the light that a coach's windows throw on the wall, and the red tail lamps, still go by the hour. Before the
mouth the bore ahead is dark, because the same beam would then light the land in the sun.

To look at one: `tools/look.gd -- --at=<place> --views=cab --time=21:30 --lamp=ir_wap4 [--dim]`.
