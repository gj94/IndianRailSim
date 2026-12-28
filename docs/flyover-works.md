# Banks and walls at bridges

## Where a line passes over another

One place in the map: the Pollachi line over the two Coimbatore mains at Podanur (74851, -109692), 8.5 m up, at about 40 degrees.

**What was wrong.**
The ground beside a track is made by the nearest track alone: flat for 14 m to each side, then a bank of 1 in 2.
Where a track 8 m up runs beside one below, the ground jumped from one to the other within a metre: raw upright earth.

**What stands there now.**
`game/flyover_works.gd` gives the upper line a bank of its own there, 4.6 m wide to each side of the track, 1 in 2 beside it.

- At the bridge's ends a wall stands straight across the bank, its top falling with the slope.
- Beside a lower track a retaining wall stands 4.8 m from the track's middle, where the slope would come nearer.
- Beside a road a wall stands 1.2 m from the carriageway.
- The road bridge 13 m north of the flyover is joined to it by masonry: no bank has room between them.
- Walls are grey concrete with a coping, weep holes and streaks. How they look in truth was not seen: it is a guess after other Indian bridges.
- The ground has a 2 m grid, so it keeps 3 m behind a wall's face; pitching covers those metres.
- Over the last 40 m at each end the bank widens to the ordinary formation.

The rows are in `assets/open_trackside/works/flyover_works.json`. After any change to these tracks, bridges or roads:

    <godot> --headless --path . --script res://tools/build_flyover_works.gd

`tests/test_flyover_works.gd` fails when the file no longer fits the railway. The folder is part of the prepared scenery's key.

## Bare decks
Tufts and markers beside the track (`game/lineside_furniture_view.gd`) were left out only when a 32 m stretch began on a bridge.
Now each place is asked, so nothing grows on any bridge deck.

## The other bridge ends
Every bank had a flat top 14 m to each side (40 m and more at stations) and stopped at a bridge in an upright face of red earth.
`tools/survey_steep_banks.gd` found 262 of 896 ends with a step of more than 2.5 m, up to 8.3 m (27 December 2026).
(Two higher ones, at chainage 254588 and 248234, were bridges that do not exist: see the tunnel mouths below.)

`game/bridge_end_banks.gd` now narrows the bank over the last 34 m:

- beside the outermost track, 4 m from its middle, the bank falls 1 in 1.5;
- a concrete wall stands across its end, as long as the step is, its top falling with the bank;
- the short splayed wing walls are left out where the long one stands;
- the lowered ground goes over into the land beside it within 12 m.

The rows are in `assets/open_trackside/works/bridge_ends.json`: 400 ends, 257 of them with a step of more than 2.5 m.
517 sides have the sloping bank (2,664 m of wall). After any change to tracks, bridges or roads:

    <godot> --headless --path . --script res://tools/build_bridge_end_banks.gd

**Level walls.** On 137 sides something stands on the bank that would sink: a road (122), another track's bed (9), or a yard more than 90 m
wide (6). There the bank stays as it is and an upright wall holds it, 2,739 m in all, up to 40 m from the outermost track.
The wall leaves a gap where a road or a track runs through its line, 440 m in all. Where the drawing breaks a road off at the face, because
the ground is too steep for it, the wall closes the gap (772 m). `road_traffic_lanes.gd` decides which roads those are, so vehicles and walls agree;
it no longer drives vehicles over a gap in a road whose two ends lie more than 1.5 m apart in height.

7 sides have neither: roads take up their whole face. They are under `left` in the file, with their chainage.

A path or stream that would hang down a wall ends at its foot and goes on behind the pitching (8 places). There are no steps for the paths.
Slope, wall and concrete are a guess after other Indian bridges; no picture of these ends was at hand.

**All ways to the ground.** The native library gives the graded ground; `geographic_data.gd _made_ground` puts the banks on it, for single
points and for whole tiles. Two builders work the ground out for themselves and ask the same function: `ghat_works.gd ground_beside` and the
weather's map (`weather_ground_land.gd`). `tests/test_bridge_end_banks.gd` compares them all.

**Cost.** A bridge end is 144 triangles (median) and 0.4 ms of a builder's time; 97,000 triangles on the whole map. 361 cells of 8 m
get the ground's 2 m grid that did not have it. The time to ask for a point of ground did not change measurably (10.6 to 15 us, both ways).

`TRAIN_GAME_BRIDGE_ENDS=0` shows the old ends.

## Masts on bridges
A mast on a bridge stood on a concrete block hanging in the air. Now two steel channels and a strut carry it from the girder. Where the
mast is more than 3 m out from the deck (Podanur's portal), it goes on down to a foundation in the ground. No mast was moved.

## The elephant underpass at Walayar
Its wing walls ended on the bank's flat top and stuck out of it: two long black wedges from the cab. They end below the top now, or give way to
the long wall.

## Two tunnel mouths
Near Kuzhithurai and Eraniel a stream crosses the line on the map, and the route data guessed a bridge from it (`mapped_bridge: false`).
But the line is in a tunnel there and the stream runs over the hill. The room dug under the bridge left a trench across the mouth, with a
road and its buses in it. `geographic_data.gd` now leaves out a guessed bridge inside a tunnel; the route data itself is unchanged.

The hill closes over the bore only 12 m behind the mouth. A road nearer to the mouth, or just before it, now crosses on a deck at the land's
height, as over any deep cutting. A test drives a car over both decks (`test_bridge_end_banks.gd`): it keeps within 5 cm of
the deck. The roof behind a mouth lay 2 m above the land, over that road, and left a dark pit on both sides of it. It now lies just under the
land and is as wide as the headwall. The stream ends at the cutting's edge; in truth a channel must carry it across.

Five more guessed bridges lie in cuttings 4.7 to 10 m deep, outside tunnels (chainages 217287, 230428, 232771, 237171, 258246). A stream can
hardly run under those. They were left as they are.
