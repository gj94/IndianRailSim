# Chaos mode: flood, rocks, fallen tree, and all its sounds

What these parts are, what was seen and measured, what was not. The interface is `docs/chaos-contract.md`; the frame, the
men, the lookouts and the boards are `docs/chaos-view.md`.

## What there is

| File | What |
|---|---|
| `game/chaos/flood.gd`, `game/shaders/chaos_flood.gdshader`, `chaos_splash.gdshader` | The water, its wake and spray, the gauge post, mud and straw afterwards, the patrolman |
| `game/chaos/rockfall.gd`, `game/shaders/chaos_rock.gdshader` | Earth, boulders, the scar on the bank, the gang |
| `game/chaos/tree.gd`, `assets/models/chaos/fallen_*.glb` | The tree, its stump, logs, sawdust, the gang |
| `game/chaos/sounds.gd`, `assets/sounds/chaos/` | The sounds of all seven kinds |
| `game/chaos/way.gd` | The line about a place, sampled once: used by flood and rocks |
| `tools/chaos-sound/`, `tools/chaos-textures/`, `tools/chaos-trees/` | The scripts that make every file above |
| `tools/nature_ride.gd` | One event met in a real journey: pictures and the sound recorded |
| `tests/test_nature_chaos.gd` | The rules below |

### Flood
- One level surface, a mesh of its own over every track of the line and the low ground beside it. Its height is the row's
  `water` and nothing else. It meets the land where the land is as high as the water, so there is no standing edge.
- It is opaque. A transparent one took up the bounced light of what lies behind it (the engine's global light) and showed
  ghosts of the grass. Rails near the surface are drawn through it by the shader, which knows how deep they lie.
- The sky and the headlight are in it by its low roughness; rings only while it rains.
- The wheels of up to two trains, on any track, draw a wake and throw spray, only within 260 m of the camera.
- It tells the shaders of the people beside the line where it stands (`chaos_water`), so nobody of the lineside stands in it.
- The track's own wetness and `track_water.gdshaderinc` are untouched.

### Rocks
- A tongue of red earth and up to 96 rocks over one track, from the bank on the row's side. Every rock and every part
  of the earth has its moment; one number, `done`, moves them all in the shader. Nothing runs from frame to frame.
- A rock taken off ends at least 2.45 m from the track's middle, on the bank's side. The earth stops short of the other track.

### Tree
- The scenery's own trees, laid down and cut up beforehand: a mango or a coconut palm on the coast, a neem in the dry country.
- `done` to 0.56: the boughs are dragged off one by one to heaps beside the line. Then the stem over the rails is sawn into
  four lengths from the thin end, which are rolled beside the cess; at last its butt sinks to the ground. Logs, sawdust, leaves,
  the stump and the torn earth stay.
- Nothing of it reaches the other track at any time.

### What both have: how a driver notices them, and the first passing
- While the track is shut, a red banner across it 22 m before and behind the place, with two red lamps by night. It moves along
  or stays away where another track comes within 2.2 m of its posts. By night a flood lamp and a generator beside the work.
- A train on the shut track waits at the station before and gets there when the work is over. So the gang stays, standing clear
  with its tools, and one of them shows green (flag, by night a lamp). They go 45 s after the first train has passed, or after
  15 minutes when none is within 700 m. One of the rock gang keeps his eyes on the bank.
- After a load the part does not know whether a train has passed already: the men may stand there once more, for the rest of the
  15 minutes.
- At work they are seen mostly from the other track.

### Sounds
- Placed in the world, through the same bus as the life beside the line, so a cab or a coach dulls them. Mixer: the lineside's
  level ("life_line"). Silent while paused, loading or fast-forwarded, and in the mixer's reference mode.
- All are read in `prepare()`, behind the loading screen (66 ms). Nothing is read in play.
- After a skip or a fast-forward nothing bursts out: what came about meanwhile is over.
- Six single sounds and three running ones at most at a time.
- The detonators: three, ten metres apart, 20 m before the lookout of track work and rockfalls. They go off under the first
  train after the track is given back, and under any that the lookout meets with red.
- Men who stand clear are not heard at work.
- Where a man strikes is not tied to the moment his tool comes down.

## Rules with tests
Thirteen tests, `--filter=nature_chaos`: everybody's clothes and tools made behind the loading screen; the banner clear of every other track; the gang there for the first train and gone after it; the tree and the rocks clear of the other track always and of their own at the end; a tree
come upon late lies as if one had stayed; no man at work with a train there; no water when it has fallen; every sound has
its files and a level; the sounds fit their row; no burst after a skip; the detonators once, under the first train.

## What was seen and measured (27 December 2026)
In real journeys, with the frame's own hook (`tools/nature_ride.gd`):

| Kind | Met | Heard | Loudest, outside life / the whole train (dBFS) |
|---|---|---|---|
| Flood | own track, 19 km/h, from the cab, head out and outside | wheels in water, running water, lapping | cab -31.5 / -11.3; outside -14.9 / -8.1 (left ear only) |
| Tree | other track, 68 km/h head out, 92 km/h cab | saw idling and cutting, a word | head out -24 (left ear only) / -3.3; cab -38 / -7.3 |
| Rocks | other track, 129 km/h, cab, at work and 15 minutes after | earth running | -38 / -10 |
| Track work | other track, 81 km/h, head out | tamper, bar, shovel, hammer, a word | -18 / -4.4 |
| Points | own way, 7 to 48 km/h, head out | tap on the rod, spanner, words | -18 / -3.2 |
| Cattle | own track, head out | bell, lowing, drover | -11.6 (left ear only) / -4.1 |
| Signal | own track, failed | nothing: it has a sound only while it is mended | |

"Outside life" is the whole bus, with the birds and people beside the line in it.
- Paused two seconds: nothing begins, all players held. Fast forward three seconds: the same. The second after it: nothing begins.
- Drawing, event shown and hidden in turn 30 times, at 1600 x 900 (tree by day: 12 times, without the lock): flood -0.07 ms (it hides what
  lies under it), tree +0.09 by day, +0.08 to +0.16 by night with the lamp, rocks +0.10 to +0.15. In heavy rain the flood's figure was
  lost in the noise of another window.
- Script, the whole of chaos mode, on a PC loaded by other work: 0.07 to 0.37 ms a frame on average with an event near, 0.49 the worst
  stretch. The budget of 0.2 ms is not proved: a quiet PC was not to be had. Most of it is the reading of the rows.
- One frame: a change of stage and the sounds under 0.2 ms. Making the parts, in steps, about 1 ms at the most in play with
  the PC loaded (`_heap_row` 1.0, `_lay_out` 0.8).
- `chaos_water`: a man beside the line is gone in the water and there without it; people on a wall above it stay. No shader errors.
- Nearest to the middle of another track: banner posts 4.03 m at the places tried, never under 2.2 m anywhere; lamp and
  generator 8.5 m.

## What is not proved
- Nobody has listened: the sounds were judged by level and spectrum, and by what the game reports as playing.
- The detonators and the mending of a signal have not been met in a journey, only in the tests.
- The gang waiting for the first train, and the green: seen in the look tool by day and night, not in a journey.
- By day the green tree is hard to tell from the green behind it at 100 m and more: the banner and the orange men are what is seen.
- Where the ground is coarse the water's edge shows its triangles, close by and from outside.

## Assets, in the form of `docs/assets.md`
No downloads. Nothing bought. All of it is made by scripts in the repository.
- `assets/sounds/chaos/*.wav`, `bank.json`: synthesised by `tools/chaos-sound/synth_chaos.py` (numpy, scipy, seeded). No
  recordings. Original work for this project. Of these `shout-*.wav` (18) are synthetic voices spoken by
  **AI4Bharat Indic Parler-TTS** (`ai4bharat/indic-parler-tts`, Apache-2.0, the installed model of the announcements) through
  `tools/chaos-sound/render_shouts.py`.
- `assets/textures/chaos/*.png` (noise, mud, scar, gauge, bark, cut wood): drawn by `tools/chaos-textures/make_textures.py` and
  `tools/chaos-trees/fell_trees.py` (seeded). Original work for this project.
- `assets/models/chaos/fallen_{mango_tree,neem_tree,coconut_palm}.glb`: the scenery's `mango_tree`, `neem_tree` and `coconut_palm`
  (registered in `docs/assets.md`; same sources and licences), laid down and cut up by `tools/chaos-trees/dump_trees.gd` and
  `fell_trees.py`; stems, cut faces and stumps are original geometry. The mango's leaves use the registered maps of **Tree Small
  02** (Poly Haven, CC0).
- The boulders, the earth and the water are geometry in code; the earth uses the registered **Red Laterite Soil Stones** (Poly
  Haven, CC0).
