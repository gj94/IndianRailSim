# Life in the sky and on the water (agent `skywater`, 13 December 2026)

What a traveller on a Kerala train sees moving over the land and on the water, added on the
night of "a living railway". Code: `game/sky_water_life.gd` (placement, per tile, on the
builder threads), `game/sky_water_keeper.gd` (the one node), `game/sky_water_meshes.gd`
(the meshes, made in code: no model files, no textures), shaders
`game/shaders/sky_water_*.gdshader`. Tests: `tests/test_sky_water_life.gd`.

**Off switch:** `TRAIN_GAME_NO_SKY_WATER_LIFE` (any value), read once at start: nothing of
this is built and no node is added.

## What was there before

- The water is already alive (`game/shaders/geographic_water.gdshaderinc`, 9 Dec): waves,
  calm patches, wind streaks, flow under bridges and round piers, rain rings, floods. Left
  as it is.
- The sky (`game/shaders/day_night_sky.gdshader`) is a fixed cumulus dome with stars and a
  moon with its phase; it takes no time on purpose (its cubemap stays cached). The weather
  draws rain cells with their shafts, and the lightning. Left as it is: clouds still do not
  drift (see "Not done").
- Birds: standing egrets beside cattle and in paddy (`game/geographic_life.gd`), a duck
  flock on Kuttanad fields (`game/land_scenery.gd`). All still. Boats: moored canoes and
  skiffs at working banks, a rice barge at a bank, Chinese nets. All still.

## What was added

| Thing | Where and when | How it moves |
|---|---|---|
| **Egrets in the fields** | Groups of 2-7 on paddy, grass and open low ground 24-220 m from the line (an absolute 64 m lattice; half its cells tried within 100 m of the line, a fifth beyond) | Stand, walk a few slow steps at a time round a small circle, strike at the ground. **A group 100 m ahead of a moving camera goes up**: off along the line, out over the land in a wide loop 10 m up, and down again where it stood 23 s later, each bird a moment after the last. Day only; about half stay away in heavy rain |
| **Egrets wading** | Ones to threes in the shallows of ponds, canals and backwaters, every 24 m of shore about four in ten tried, 16 m and more from the line | The same, with a shorter walk |
| **Egrets on the wing** | One to three over every tile with water or paddy, each on a wide wandering round 20-34 m over the ground (and the rail) | Fly steadily across the fields, white against the green. Day, fewer in rain |
| **Crows on the masts** | The top of about one ordinary overhead-line mast in six on the open line (not portals, anchor masts, masts under bridges, or stations), some with a second bird | Sit, peck, and every minute or two fly a short loop out over the land and back. Day only |
| **Drongos on the wire** | A row of two to six on the catenary (the upper wire) of about one span in eleven, in the first metres from a support, where that wire runs 0.8-1 m over the contact wire the pantograph touches (about 7 m over the rail); none mid-span, where the two wires close; none at stations or where tracks lie on both sides | Sit; now and then one sallies out to the side and comes back to its place. On one such span in forty, instead of the drongos, a single white-throated kingfisher (turquoise and chestnut, red bill). Day, few in rain |
| **Crows on the ground** | Ones to threes picking over open ground 23-70 m from the line (about a sixth of an absolute 64 m lattice's cells) | Hop, peck, and go up as the train comes: a short loop out over the land and back, 10 s |
| **Crows about** | Two to six a tile, everywhere, each on its own wide wandering round 20-30 m over the highest ground near it (over the masts where it crosses the line) | Fly with a steady beat and short glides. Day, few in rain |
| **Brahminy kites** | A pair (or one) wheeling over most tiles with wide water, one over a quarter of the others; 38-90 m up | Circle on set wings with a rare beat, banked into the turn, the circle wandering. From about 08:00 to 18:00 (thermals), not in rain or under a storm |
| **Terns** | A loose flock of 4-9 working low over wide water (backwaters and rivers), its middle 95 m and more from the railway and 60 m from any bank | Wheel 6-14 m over the surface, beat and glide, never over the bridge. Day, few in rain |
| **Cormorants on fishing stakes** | Stakes in ones to threes in backwaters, rivers and big ponds, near a bank, 22 m and more from the line; a cormorant with its wings held out on about six in ten | Still (they are) |
| **Pigeons over stations** | One flock of 6-22 over every station, 19-30 m over the ground (over the masts and the footbridge; none on platforms, which are `platformlife`'s) | Wheel together in a loose bunch, banking, beat and glide. Day, not in rain |
| **Flights to roost** | Egrets in a loose V, crows in a straggling stream and flying foxes, each on a line across about half the tiles, 28-95 m up | Cross the sky; a few egrets and crows by day, the whole flock in the morning (06:00-07:45) and at dusk (17:30-18:40); the flying foxes only as the light goes (18:30-19:20) |
| **Boats under way** (none while the water is up after long rain) | A dugout canoe with a man paddling, a country boat (vallam) poled along with a load, and on the wide backwaters in their country a houseboat (kettuvallam) or a ferry; at most four a tile (eight on wide water), each on a beat of its own inside one water, 30 m and more from the railway (never under its bridges) | Out along one side of a long narrow loop and back along the other, coming about at each end; the man's stroke checks the boat; they rock; the engined boats leave a wake; a lamp at night on most, seen from far as a point of warm light on the dark water |
| **Fishermen at work** | Canoes lying to 36-190 m from the line on any water (an absolute 48 m lattice, three cells in ten on wide water); four in ten of the men are on their feet with a cast net | The boat rocks; the seated man works his lines slowly; the standing man swings and throws, the round net opens over the water ahead of the bow, sinks, and is gathered in again, every nine seconds or so |
| **Canoes at the bank** | Made fast to a pole along the shores 33-200 m from the line, about one place in nine every 30 m of shore, at most five a tile, clear of the older still boats | Rock on their moorings |
| **Duck rafts** | Kuttanad's flocks swimming on any water there, a few village ducks elsewhere | A raft of thirty-odd paddling slowly on a beat, heads dipping |
| **Water lilies** | Patches a few metres in from the bank on about six ponds in ten that the hyacinth has not carpeted | Still |
| **Fish rising** | On ponds, canals and backwaters within 150 m of the line, 4 m and more in from the bank | A ring spreads and fades, then another a few metres off, every 7-22 s at each place. Not in rain (the rain's own rings take over) |
| **Butterflies and dragonflies** | Threes to sixes 10-45 m from the line on an absolute 32 m lattice: butterflies (yellow, white, dark, tawny) in the verge, dragonflies over wet ground | Butterflies wander with a clapping beat; dragonflies hold and dart. Warm daylight, no rain; drawn to 70 m, so they are for a standing or a slow train |
| **Fireflies** | Clusters of 5-13 in the growth 16-75 m from the line (absolute 48 m lattice) | Wander and flash, neighbours nearly together. Night only; a third of them on a dry night, all on a damp one, none in a downpour |
| **A far aircraft** | One in the sky on about six passes in ten, a pass every 400 s, each on its own heading at 9.5 km | By day a speck drawing a white contrail that thins out behind; by night a red and a green lamp, the red beacon and the white strobes. Not under a cloud deck or in rain |

Everything is placed from hashes of absolute map metres (never the tile's random stream),
so a tile rebuilt after streaming or an origin shift is identical. Regions come from
`land_scenery.gd`'s bands (houseboats and ferries in barge and Chinese-net country, ducks
in Kuttanad).

Birds are drawn at their real size (a great egret a metre tall, a crow under half a metre):
from a train they are what they are in life, small white or dark shapes that catch the eye
because they move.

## How it is done (and what it costs the main thread)

- **A bird is one MultiMesh instance and has no script.** Its mesh carries two poses
  (flying in `VERTEX`, standing in `CUSTOM0`) and the wing's span in `UV`; the vertex shader
  `sky_water_bird.gdshader` works out its path (a put-up loop, a wheel, or a line across the
  sky), its heading and bank, the wing beat (arm from the shoulder, hand from the wrist a
  little behind) and the blend between standing and flying, from the instance's custom data
  and the time. Boats do the same with a beat (`sky_water_boat.gdshaderinc`) and a stroke
  that swings the man and his pole between two poses.
- **The clock is the renderer's own `TIME`, and it has to be.** A first version passed its
  own clock as a uniform: flying birds were then invisible in the game (though not in a bare
  test scene). The game runs temporal anti-aliasing, which works out where each vertex was
  in the frame before by running the vertex shader again with that frame's values; a uniform
  is the same in both runs, so a fast bird a few pixels across had no motion and was blended
  away into the background behind it. With `TIME` the earlier run gets the earlier time and
  the motion vectors are right. So nothing is set per frame at all.
- **One node** (`sky_water_keeper.gd`) for all of it. Once a second it works out each
  kind's share for the hour and the weather (`sky_water_life.shares`: egrets by day, kites
  in thermals, fireflies on damp nights...) from `day_night.state.hour` and `WeatherState`
  (rain, darkness, wetness, cover: read only, nothing written) and sends the renderer only
  the shares that changed; a bird whose kind is not out is drawn as nothing by the shader.
  Five times a second it looks through the listed groups (egrets, crows on the ground) of
  the tiles round the camera and, for one within 100 m ahead (crows 60 m) and 120 m aside
  of a camera moving at 4 m/s or more, writes the time into its birds' instance data (a
  handful of `set_instance_custom_data` calls); the shader does the rest. The list of
  tiles round the camera is kept by going through the listed nodes sixty a frame. Nothing
  allocates per frame.
- **Knowing `TIME` on the main thread.** No call returns it. Measured
  (`.local/life/skywater/time_probe.gd`): it is real time since the engine's first frame,
  not the sum of the process steps (those are capped on a long frame and fall seconds
  behind in a hitchy minute). So the keeper counts the engine's ticks, less the frames that
  were not drawn, and sets its zero once: in its first steady frames (the journey's loading
  screen is still up) it reads `TIME` from a two-pixel viewport whose colour is `TIME`.
  Once only, because that read waits for the GPU (it stalled a frame for 0.1-0.5 s on this
  busy PC when it was done every minute; dropped). Until the read nothing is put up. The
  keeper's own intervals run on real seconds for the same reason.
- **Threads** (`docs/thread-audit.md`): meshes, materials and the two scripts called into
  are made or found in `prepare()` on the main thread before the builders start and are only
  read after; `add(c)`, `mast()` and `wire()` run on builder threads, read shared data, and
  write only the tile's (or the overhead-line stretch's) own nodes.
- Shared files touched, one line for each call: `game/kerala_scenery.gd` (`dress`:
  `add(c)`), `game/geographic_world.gd` (`prepare()`, `attach()`),
  `game/geographic_railway_chunk.gd` (`build_ohe`: `wire()` after each span's droppers,
  `mast()` after each support's number plate).

## Rules

Held by `tests/test_sky_water_life.gd` (15 tests) except the three marked "not tested".

- A group that goes up is only placed where its way out meets no other line (the land
  35 m and 70 m out is 22 m and more from any track); a mast's crow and a wire's drongos
  only where the side they fly to has no track (not tested: the test railway is one line).
- Nothing stands nearer a track centre than 16 m (waders, lilies), 22 m (field egrets,
  crows on the ground, stakes), 30 m (any part of a boat through its whole beat), 10 m (a
  firefly, a butterfly), except crows on mast tops (8 m up and 3.1 m and more out) and
  drongos on the catenary, which sit over the track itself but above everything that
  moves: 0.8 m and more over the contact wire. A bird put up flies away from the line: its
  loop never comes back over the track (checked through the whole flight, both turns, every
  place in the group); a crow leaving a mast never flies towards the track, a drongo never
  dips under its wire or crosses to the other side.
- Wheeling and crossing birds fly 17 m (pigeons), 18 m (crows and egrets on the wing),
  25 m (roost flights) and 35 m (kites) or more over the ground: over the wires. Terns fly
  low, and so only over open water with their whole wheel 30 m and more from the railway.
- Birds wheeling bank into their turns, the inside wing down (not tested: seen in
  `tools/sky_water_preview.gd -- --scene=bank`).
- Waders, stakes and boats are inside their water polygon; boats through the whole beat,
  bow and stern.
- A fish rises only where the ring it spreads stays on the water; lilies and terns' wheels
  are over water.
- Hours and weather: no bird at midnight, no kites before the day warms or in rain, few
  egrets in a downpour, roost flights at dusk, flying foxes after sunset, fireflies only at
  night.
- A rebuilt tile is identical; two tiles differ; the off switch leaves everything out.

## Cost

**Main thread** (`TRAIN_GAME_LIFE_STATS=1`: the keeper's own stopwatch round everything it
does in a frame, after its first 120 frames; the PC shared with six other agents all the
while). As the keeper now stands, three journeys one after another (K1 from 07:45, cab,
100 s, four groups of egrets and crows put up in each): **0.008, 0.011 and 0.008 ms a
frame on average over 6,736, 3,026 and 5,443 frames; the worst frame 0.148, 0.140 and
0.140 ms.** `tools/look.gd` at three places: 0.008-0.010 ms average, 0.11-0.19 ms worst
(2,374 and 3,077 frames). Writing a group's instance data when it is put up takes
0.003-0.017 ms. The one read of the renderer's `TIME` takes 0.7-16 ms, in the keeper's
sixth to fifteenth frame, behind the loading screen (once, in a `tools/look.gd` run on
the loaded PC, 135 ms); it is told apart in the figures above.
Not explained: earlier versions of the keeper showed a single frame of 4-8 ms in three
rides out of five (they hid the nodes of kinds with none out from the main thread, a call
to the renderer for each; that is gone), and one run of the present keeper while writing a
film (636 frames) had one frame of 2.2 ms in the put-up pass, of which the timed renderer
calls were 0.02 ms. On this PC a thread that loses the processor inside the stopwatch
looks the same; with the stats on, a slow frame now says which part it went in.

Tile building (the builder threads; the `SKYWATER tile ... built in` lines give each part):
20-110 ms a detailed tile round the Aroor backwater on the loaded PC, the dearest part the
boats' search for clear water (up to 40 ms on a tile of wide water), then fireflies,
butterflies and fish rises (the nearest-rail look-up each place needs); 22 ms on average
and 48 ms at most on 29 tiles of dry country (Neyyattinkara, Varkala). A tile takes some
2.8 s in all, so this is 1-4 % of it.

Found on the way, for anyone timing main-thread work: a line printed to the console costs
milliseconds (the first stopwatch figures of 4-13 ms a frame were the stats' own prints:
they are now printed after the stopwatch stops). And a suspicion not confirmed: that a
call to the RenderingServer from the main thread can carry the tile builders' queued work
with it. Where it was tested (a call that changes nothing, timed ahead of each put-up) it
took 0.002-0.005 ms every time; the keeper still makes as few such calls as it can.

**GPU**, 1600x900, `tools/look.gd --gpu --aa`, on / off (`TRAIN_GAME_NO_SKY_WATER_LIFE=1`),
run back to back. Draw calls and primitives are exact (other agents' work changed the
"off" figures between rounds, so the pair below is one on and one off run taken three
minutes apart):

| View | Draws on | Draws off | Primitives on | Primitives off |
|---|---|---|---|---|
| Ezhupunna-Thuravur, cab | 3018 | 2992 | 13.437 M | 13.411 M |
| Ezhupunna-Thuravur, wide | 2130 | 2101 | 3.903 M | 3.875 M |
| backwater at xz 1695,18778, cab | 3147 | 3110 | 11.223 M | 11.183 M |
| backwater, wide | 793 | 758 | 2.516 M | 2.473 M |
| Thuravur station, cab | 3479 | 3457 | 6.875 M | 6.850 M |
| Thuravur station, wide | 2612 | 2592 | 3.765 M | 3.741 M |

**+20 to +37 draw calls and +24,000 to +43,000 primitives a view** (budget: +120 and
+800,000). Transparent overdraw: the wakes (a few square metres of thin foam behind the
engined boats only), the fish rises (two thin rings in a 5 m quad, mostly empty), the
fireflies (points of three pixels) and the aircraft's contrail (a line a pixel or two
wide). **GPU milliseconds could not be measured to the 0.4 ms of the budget**: six other
agents were rendering, and the same view read anything from 2.4 to 170 ms through the
night. The quietest readings of each (GPU median, 09:10-09:40): backwater cab 5.5 on /
5.6 off, backwater wide 2.4 on / 2.5 off, Ezhupunna-Thuravur cab 6.5 on / 6.2 off, wide
3.2 on / 2.8 off, Thuravur wide 3.0 on / 3.2 off; six runs alternating on and off at the
backwater gave 5.5, 11.6, 17.0 on and 10.7, 16.0, 16.5 off. No difference shows through
the noise; whether it is under 0.4 ms is for a quiet PC to say, with the off switch.

## What to look at (playtest)

1. **A coast-line service south from Ernakulam in daylight, cab or head out of a door**,
   over the Aroor-Kumbalam backwater bridge and on through Ezhupunna and Thuravur: on the wide water canoes with a
   man paddling or fishing, one on his feet throwing a round net, a country boat being
   poled, a houseboat or the ferry further out with its wake, terns low over the water,
   stakes with cormorants holding their wings out, kites wheeling high. Do the boats look
   right in size and pace? Is the water too empty or too busy near the bridge?
2. **Open stretches after it**: egrets standing in the wet ground and the shallows should
   go up as the train comes (100 m ahead), fly off over the land and settle again behind
   you; crows on the ground the same, closer. A crow on a mast top now and then, a row of
   drongos on the upper wire near a mast. Do they lift off believably? Any bird that seems
   to fly at or through the train is a fault: say where.
3. **Any station stop**: pigeons wheeling over it (not on the platforms). With the train
   standing by open ground, butterflies in the verge and dragonflies over the wet.
4. **A pond beside the line** (Vaikom Road, Ambalappuzha-Thakazhi): a raft of ducks
   paddling, lily pads, a fish rising now and then.
5. **Dusk (a service about 18:00)**: egrets in a loose V and a straggle of crows crossing
   the sky to roost, then flying foxes as the light goes; **night**: boat lamps on the
   backwater, fireflies in the dark growth beside the line (more after rain), an aircraft's
   lights crossing; by day its contrail.
6. **Heavy rain** (Graphics, Weather): the kites, pigeons and butterflies gone, few
   egrets, no fish rises.
7. Performance: F10 with and without `TRAIN_GAME_NO_SKY_WATER_LIFE=1` on the backwater.

## Sounds these would want (for `soundlife`; none is made here)

- Crows: single caws from the masts and the birds crossing, a clamour at the dusk stream.
- Egrets: almost silent; wing-claps and a low croak as a group goes up.
- Drongos and the kingfisher on the wire: the drongo's metallic chatter, the kingfisher's
  loud rattling laugh. Terns: thin sharp calls over the backwater.
- Brahminy kites: the thin mewing call, far off, over water.
- Pigeons: wing clatter when the flock turns close over a station.
- Flying foxes: chatter at the roost trees at dusk (far).
- Ducks: a raft's quacking over the water.
- Boats: the pole's knock on the gunwale, a paddle's dip, a houseboat's slow diesel, the
  ferry's engine and its horn at a jetty, water slapping a hull, the hiss and patter of a
  cast net landing on the water.
- Fish: a small plop as one rises on a still pond (a standing train).
- Night: the frog chorus is the weather's already; a boatman's call across the water.
- The aircraft: a faint high rumble a quarter of a minute after it passes overhead.

## Development aids (not used in play)

- `TRAIN_GAME_LIFE_STATS=1`: each tile prints what it placed and how long each part took
  (and, with `TRAIN_GAME_SKYWATER_FOLLOW` set, an `xz:` place of each kind for
  `tools/look.gd --at=`); the keeper prints its main-thread time and each group put up.
- `tools/sky_water_preview.gd`: the birds, boats, lilies, fireflies and the aircraft close
  up and in motion without the world, as contact sheets (seconds to run; no anti-aliasing,
  so it does not show the fault described above).
- For `tools/look.gd` runs: `TRAIN_GAME_SKYWATER_MARK=<n>` draws every bird magenta and n
  times its size (to find them in a picture); `TRAIN_GAME_SKYWATER_EYE`,
  `TRAIN_GAME_SKYWATER_FOLLOW` hold the camera on a bird or a boat;
  `TRAIN_GAME_SKYWATER_PUT_UP` puts every group up; `TRAIN_GAME_SKYWATER_SHOTS` saves a
  sequence of pictures in a journey (see `sky_water_keeper.gd`). The best pictures of the
  night are in `.local/life/skywater/best/`.

## Not done / next

- **Clouds do not drift.** The sky's cumulus is a fixed dome so that its cubemap stays
  cached; moving it means re-rendering the sky's radiance, and it is the weather's shader
  (not touched). A slow rotation of the whole sky through the environment would also turn
  the drawn sun and moon away from the light.
- Floating things do not rise with a flood (the water shader lifts a river up to 2.6 m in a
  long spate). So the boats, their wakes and the duck rafts are taken off the water as the
  weather's standing water (`WeatherState.puddles`, read only) passes .3 to .6; the stakes
  and lilies stay at the mapped level, as the land agent's barges do (the hyacinth rises with it, `docs/track-edges.md`). Not seen
  in a flood: the rule is tested, the picture is not.
- Boats keep away from the railway, so none passes under a bridge.
- Birds answer the camera's train only: another train passing puts nothing up.
- At TIME's hourly wrap the wheeling birds jump to another place on their rounds (the boats
  do not: each beat is a whole number of rounds to the hour).
- No birds on platform roofs, fences or footbridges (`platformlife`), none on the lane
  electricity lines (the poles are placed after this module runs).
- Moths round lamps (platforms are `platformlife`'s), swallows over the water, drifting
  hyacinth on the rivers. The older still canoes and skiffs at working banks do not rock
  (the new ones made fast along the shores do).
- A real ride is hard to film for birds unattended: the pictures come from `tools/look.gd`
  with the development aids above. The egrets going up beside a moving train were seen in
  the logs (groups put up 60-100 m ahead at 7-25 m/s), in a marked film from above, and
  are in `.local/life/skywater/best/cab-pass-ezhupunna-thuravur-50ms.mp4` (21 s from the
  cab at 180 km/h, true size, written with `--write-movie`; the keeper counts the film's
  fixed steps there, as `TIME` does); not yet watched at a window by a person.
- One frame of 2.2 ms in that film run's put-up pass, and single frames of 4-8 ms in three
  earlier rides, are not explained (see the cost section). With the stats on a slow frame
  now says which part it went in.
