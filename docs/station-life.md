# What stands on the platforms

The plan, ranked, with the photographs looked at: `docs/station-life-plan.md`. This page is how it works.

## The kit

47 models: seats, stalls, parcels, water, bins, fire buckets, plants, boards, things on the columns. All are
made in code by `tools/blender/station_kit.py` (helpers in `station_kit_lib.py`); each has a near and a far
form, its shade baked into the vertex colours, and its own footprint for the walker's map. They share one
picture, `assets/textures/station_kit.png`, drawn by `tools/make_station_kit_atlas.gd` from the list
`tools/station_kit_atlas.json`. Nothing in it is a photograph and no company is named.

Words on boards are in Malayalam and English, in Tamil Nadu in Tamil and English: the Tamil half of the picture
lies an eighth of it lower, and the shader moves to it.

To change a model:

```
py tools/blender/station_kit_atlas.py                      # only if the picture's layout changed
blender --background --factory-startup --python tools/blender/station_kit.py [-- --only=barrow]
<godot> --path . --script res://tools/make_station_kit_atlas.gd      # only if the picture changed; then --import
<godot> --headless --path . --script res://tools/bake_station_kit.gd # -> assets/models/stations/station_kit.res
<godot> --path . --resolution 480x400 --script res://tools/kit_sheet.gd -- --out=<sheet.png>   # to look at all of it
```

`tools/blender/station_kit_view.py` renders a few of them on the processor, when the graphics card is busy.

## Where things stand (`game/station_life_kit.gd`)

Worked out from the station's size, code and platform alone, so a station always looks the same and no two do.

* By the office on the first platform: notices, fire buckets, water, scales (big stations and some towns), bins, pots.
* Under the shed: seats in ones to threes with uneven gaps; stalls between the columns.
* Barrows, carts and motorcycles wholly behind the yellow tactile line; each load on one platform of a station only.
* Near one end of the office, always the same end at one station: what waits for the parcel van.
* Beyond the shed: beds, tubs, hoardings, now and then a repair.
* On the columns: switch box and conduit, downpipes; between them rows of battens (lit at night, no light of their own)
  and, at major and town stations, advertising boards. Diamond name plates only at the twelve stations where a
  photograph shows them (list in the plan). On the wall behind: slogans and murals.
* Nobody trades at a station where no train of the day calls.

Rules, held by `tests/test_station_life_kit.gd` over the whole map: nothing inside anything else, nothing nearer
the coping than 1.3 m, nothing before a gate, a door or a stair, and every platform can still be walked as far
as without the kit. The footprints are the last thing put on the walker's map (`platform_navigation.gd`), so
sellers, passengers, the crowd that moves and the player go round them.

The benches, bins, water point and stall that `station_furniture.gd` had places for are now drawn from the kit in
the same places. Where the floor runs on to the building (below), things stand back against its wall.

## The building's wall (`game/station_walls.gd`)

What hangs, is painted and is pasted on the wall to the platform: reservation charts, the board of trains, fares,
circulars, the system map, a ticket counter with its grille, helpline and warning boards, plates over the doors and
out from the wall, letterings low and high, bills half torn off, switchboards with their pipes, a cooler with the
stain below it, loudspeakers. By the booking hall it is full; along the wings it thins out. 28 kinds of piece and 14
plates, about 4,600 on 192 walls. Each fits between the doors and windows that `kerala_station_building.gd` draws
(`openings()`; the test `tests/test_platform_settled.gd` holds that over the whole map). All of it is in the joined
meshes above: no draw call more. The numbers and names on charts are strokes, not letters; train boards carry kinds of
train, no real numbers. The plaster itself has patches of fresher and yellower paint (`kerala_station_building.gdshader`).
`TRAIN_GAME_NO_STATION_WALLS=1` leaves it out.

## People who use the place (`game/platform_settled.gd`)

On the chairs and benches, on the floor with their backs to the wall and their bags beside them, at a stall's counter,
at the tap: thick by the booking hall and the bridge, next to nobody at the ends. They are planned with the things
they use, so the walker's map knows them. They are drawn as a crowd of their own (`SettledCrowd`,
`platform_crowd_view.gd` with `still`): nothing is written to the card while the camera stays where it is, and they
throw a shadow only within 9 m. From half past nine at night to half past five most of them are gone, and more people
lie asleep by the wall. Four figures sit on the floor with crossed legs (`assets/models/people/pax_floor_*`, made by
`tools/blender/build_mpfb_passengers.py`). A cleaner with a long broom walks slowly along one platform of a town
station and two of a big one (`platform_life_plan.gd`). `TRAIN_GAME_NO_SETTLED_PEOPLE=1` leaves the sitters out.

## Drawing

Far away, and always for flat things (boards, slogans, name plates, tube lights), the pieces of 60 m of platform are
one mesh, `KitFar<x>_<z>`, joined on the builder's thread. It has one material for the whole map
(`station_kit_far.gdshader`): each corner carries where its thing stands, how big it is and how it is painted, and
the shader folds a thing away while its near form is drawn, and again beyond 75 m (small) or 170 m (big). These
meshes throw no shadow. Near by, within 10 to 34 m by size, a thing is an instance of its own finely made model;
only big things and things in the open throw a shadow then.

So a station of 687 things (Shoranur) costs very few draw calls. Measured on the platform at 20:00 in heavy rain, 4K High, with the kit
and with it hidden, three times each: Shoranur 3,017 against 3,004 calls, Ernakulam 2,437 against 2,423; the card's
and the processor's time the same within what one run differs from the next (.2 ms). With walls, goods, people and the floor
behind (29 December, wet ground and rain): Shoranur 3,043 calls, 3,051 without the floor behind; Ernakulam 2,475 and 2,474.

Paint is faded and dirtied in the shader (`station_kit.gdshaderinc`, the same for both forms); things under open sky
get wet. The insides of the stalls are lit at night.

`TRAIN_GAME_NO_STATION_KIT=1` leaves out the kit and the floor below, for comparisons.

## The floor to the wall (`game/station_apron.gd`)

Station buildings stand a little behind the platform's back edge: 137 of 194 by 0.3 to 2 m, Ernakulam by 2.2 m,
Thiruvananthapuram by 4.6 m. That slot was open, with weeds in it. The platform's floor now runs up to the
building's wall. It is drawn only; the walker still stops at the old edge.

## Sheds from below (`game/station_shed_frame.gd`)

The steel that holds a platform roof up comes in three kinds seen in photographs: *strut* (pairs of columns with long
slender struts out to the eaves: Ernakulam, Shoranur), *lattice* (a lattice girder from column to column and light trusses
across: Dindigul, Tirunelveli) and *haunch* (a big open wedge on both sides of the column's head: Karunagappalli,
Kayamkulam, Haripad). Columns are two channels with plates or lacing between, or a plain box, the foot in the station's
colour. `SEEN` names the eleven stations a photograph shows; at the others the kind follows from the station's code and is
a guess. Roof sheets: `ROOFS` in `station_dressing.gd` names six colours seen. Roof, height and columns' places are as
before. `TRAIN_GAME_OLD_SHEDS=1` brings the old steel back for comparisons.
At Shoranur and Ernakulam (20:00, rain, 4K High) the new steel is 90,000 and 40,000 more triangles, no draw call more
(3,043 and 2,475) and no time that shows.

## Lamps under the sheds

At towns and big stations the pools of the lamps overlap (`BEAMS` in `game/station_lighting.gd`): half way between two lamps
the floor has a quarter of the light under them, before it was a twelfth. Halts keep their pools in the dark. The same
lamps, no more of them, and the same time on the card.

## Daylight under the roof

By day light comes in under a platform roof from both open sides and up from the sunlit floor and track. The engine's
bounced light leaves the raised floors out (`gi_participation.gd` says why), so that part was missing: the weighing
machine, the stalls and people's clothes were nearly black at noon. `game/shaders/roof_bounce.gdshaderinc` puts it back
for the kit, luggage, people and the floor under a roof: a share (`ROOF_BOUNCE` in `game/day_night.gd`) of the sun's own
light on level ground, by its height and the cloud before it, most on what faces down, least on what faces up. No lamp and
no pass. It is nothing in rain, after sunset and at night. Who stands under a roof is told by a flag (65536 in the figure's
custom data; passengers in a coach do not have it). The kit's darkest paint, wood and rubber also have a film of dust now:
nothing on a platform reflects less than 3 %. The station building's wall to the platform has the same term
(`kerala_station_building.gd covered()` marks it with 6/255 in the vertex alpha beside the finish), but not while the engine
takes the wall into its bounced light (it looks straight down an axis then, which the projection shows): what it takes it
keeps, and the wall would glow on after sunset. Tested at 27 times the strength: with the guard the picture returns to what
it was within 2 %, without it the wall stays three to six times too light. `TRAIN_GAME_NO_ROOF_BOUNCE=1` leaves the bounce out for comparisons.

The footbridge was darker still, in rain too, and there the bounced light itself was the cause: deck, stairs, truss and
roof stood in it and shut each other in. The bridge now has meshes of its own (`Railway_footbridge_*`,
`geographic_railway_chunk.gd`), which `gi_participation.gd` leaves out, and its steps are drawn in the platforms' cement
finish, which has the bounce by day (`station_platform_civil.gd _step_faces`): the bare concrete reflects only an eighth.

At night the 104 stations whose building has no surveyed forecourt (Guruvayur, Kozhikode, Madurai) had no lamp before it.
Two to four posts now stand along the outer edge of the paving there (`station_precinct_plan.gd apron_posts()`); where
they stand is a guess.

## Guesses

Which stall stands where, how many barrows, which hoarding, and which stations send fish (chosen by the nearness
of a harbour).
