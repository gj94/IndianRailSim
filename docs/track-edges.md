# The overgrown edge of the line, and hyacinth on the canals

What grows wild between the ballast and the trees (`game/track_edges.gd`), what it must never hide
(`game/sight_lines.gd`), and water hyacinth on still water (`game/water_mat.gd`). The low carpet and grass under it are
`game/verge_growth.gd`'s (`docs/ground-as-it-is.md`), the trees behind it `docs/trees.md`'s.

## The edge

| Where | What |
|---|---|
| Wet country, 5 to 9.5 m from a track | knee to chest high: guinea grass, Sphagneticola with yellow flowers, touch-me-not, fern, low creepers, reeds in the wet |
| Wet country, 7 to 27 m | bushes and young trees smothered in creepers, Mikania, communist green, lantana, castor, elephant grass, Macaranga and teak saplings, wild taro, here and there a young coconut or a banana gone wild |
| On walls, fences, trunks, mast feet | creepers: on up to nine wall panels in ten in thick stretches, on some trunks and poles, round the feet of some masts (below the number plate) |
| Dry country (east of the Palakkad Gap, south of Nagercoil) | next to nothing for hundreds of metres, then a stand: Prosopis, avaram, Calotropis, dead grass, prickly pear, palmyra before it has a trunk |
| Cleared stretches, 60 to 150 m long | cut stems, stubs and litter, green, brown or grey by their age, and a little that has come up again |

### Who grows where

`WET` and `DRY` in `game/track_edges.gd` list the plants: shape, dress, height, how common, how much for the wet and for the shade,
and between which distances from the track. Every 16 m `company()` works out who has a place: by the ground's wetness and
shade there, and by a slow noise of each plant's own (60 to 170 m long). So a stand is mostly a few kinds, and gives way to others
in 50 to 200 m. `thickness()` gives thick and thin stretches of about 100 m, `stand()` the dry country's stands, `cleared()`
where a clearing gang has been.

### Twelve shapes, 76 dresses

`tree_Weed_*`: `Heap`, `Hump`, `Mat`, `Shrub`, `Broad`, `Thorn`, `Cane`, `Tuft`, `Pear`, `Palmyra`, `Cut`, `Climb`. A shape is one model and one
batch. Which plant it is, its *dress*, is one of up to eight rows in `assets/models/scenery/trees/weeds.json`: which leaves
(a row of the picture `weed_albedo.png`), the share of flowers and of dead leaves, the tint, and whether it flowers only in the fair
months. The dress rides in the ratio of a plant's two level scales (z over x: .80 + .05 a dress, `Trees.DRESS`), so it needs no data of its own and
no batch of its own. Each plant is also bent a little by its place (`weed_shape` in `weed.gdshaderinc`; always inwards, never
wider than its model, so the clearances hold). The far picture has one row a dress.

A creeper is not dead by the armful: single dry leaves stand among the green, a few more towards the middle of a patch (`weed_dry` in
`tree_leaf.gdshaderinc`). Kans grass in plume stands singly in wet open ground, some nine to a tile of 512 m, never two in
neighbouring squares of 16 m (`PLUME` in `game/track_edges.gd`).

To change them: `tools/blender/trees/weed_maps.py` (the leaves' pictures), `weed_plants.py` (the shapes), then
`tools/build_trees.gd -- --only=Weed`, `cpu_cards.py weed`, `cards.py`, and the import; the Python parts in a background Blender. `CARD_LIGHT` in
`game/tree_models.gd` is the brightness of the far pictures. `tools/tree_stand.gd` shows a shape in a dress as `tree_Weed_Shrub#4`.

### Where the choice comes from

- Mikania, and that alien creepers and shrubs take over disturbed ground in Kerala: the list of 89 invasive plants of the Kerala State
  Biodiversity Board and the forest research institute (efloraofindia.com/efi/89-invasive-plant-species).
- Communist green (Chromolaena odorata) as a common weed: a survey of Aloor, Thrissur (Biji and others, 2016).
- That railway edges favour alien plants: mdpi.com/2079-7737/10/8/698.
- Tamil Nadu: avaram (Senna auriculata) and Calotropis gigantea beside roads near Pazhavoor, Tirunelveli; Calotropis and Prosopis at Gangaikondan;
  Prosopis juliflora around Madurai and Dindigul (field notes of the Centre for Social and Environmental Innovation).
- Not found: a survey of the plants beside Kerala's railway, a source for prickly pear beside this line, and dates of flowering here. Lantana,
  Sphagneticola, castor, elephant grass, prickly pear and palmyra seedlings are the task's list and what the films show, not a survey. The game has no
  calendar: Mikania and communist green flower in the fair weathers and hardly in the monsoon ones (`Trees.season`, set by `game/ground_mist.gd`).

### How often the same one comes again

`tools/check_edge_repeats.gd -- --all --every=9` counts it on every ninth tile of the map (28 December 2026):

| | Wet, before | Wet, now | Dry, before | Dry, now |
|---|---|---|---|---|
| Different plants in all | 8 | 51 | 3 | 22 |
| Different plants within 100 m of one | 7.0 | 33.8 | 3.0 | 17.1 |
| The same one within 100 m | 23.2 | 10.3 | 29.9 | 7.3 |
| The same, seen from the same side | 2.90 | 1.28 | 3.74 | 0.91 |
| Nearest same one, middle | 5 m | 9 m | 6 m | 12 m |
| Groups of three that come again within 100 m | 71 % | 18 % | 92 % | 25 % |
| Triangles a tile, nearest level | 571,710 | 460,503 | 164,065 | 119,056 |
| Batches in a cell of 64 m | 5.36 | 5.15 | 2.32 | 3.08 |

The same counts a shape and dress as one plant, whatever its bend, height and turn.

Never: nearer than 4.75 m to a track's centre (a mast's creepers: 2.25 m), on ballast or the path beside it, on roads,
houses, yards or bridges, within 34 m of a level crossing or 55 m of a station (thin to twice that), nor in a line of sight.

## What the driver must see

`sight_lines.gd` keeps a list of every signal, speed board, whistle board, gradient and kilometre post and the gates of
every level crossing. For each it draws lines from the driver's eye, every 24 m on every running track before it, loops and
crossovers too: 520 m back for a signal, 320 m for a speed board, 380 m for a gate. A plant that would rise into a line is
left out. (The land's own list of rails, `geo.segments`, leaves out some loops: do not use it for this.)

    <godot> --headless --path . --script res://tools/check_track_edges.gd -- --all [--part=0/2]

plants the whole map and looks at every target from every 10 m; exit code 1 if a plant hides one or stands too near a
track. Two parts side by side take about six minutes. On 28 December 2026: 6,458 signals, boards and gates from 229,618 places, 1.64 million plants and 4,746 masts, none hidden.
A depot's lead counts as a track to look from: it runs beside the line and over its crossings. It works on the land without its houses, roads and
walls: those only leave plants out. It looks at these plants alone, not at trees or houses that hid something before.
The creepers on trunks and poles are missing there, as the trees are: they follow the same rule, and `--at=<places>` builds
places in full with them (nine places, 108 targets, none hidden).
Run it after a change to these rules, to signals or to boards. `tests/test_track_edges.gd` checks the rules on a made-up line.

## Hyacinth

Canals are grown over in stretches, from bare to nearly closed; small ponds may be closed; larger ponds and backwaters have
a fringe; a river has a few loose rafts at its bank; the sea has none. Nothing floats within 9 m of a track and only loose
rafts to about 30 m, so a train's bridge crosses open water. The mats are squares of 2 m drawn to 430 m. Their shader lifts
them in clumps up to knee height, opens holes, frays the edge, and turns patches yellow, brown or violet with flowers; they
rise with the water (`water_state.gdshaderinc`, shared with the water itself) and are cut at the shore, which is taken from
the water's own outline. Within 52 m real leaves stand in them. Far leaves shine as one dull sheet, so they do not
sparkle at low sun or in rain.

### Rafts adrift

Most of it is moored, as above. Besides, groups of one to five round rafts, .7 to 2.6 m in radius, go slowly to and fro (`game/water_drift.gd`):

- A group keeps to a straight beat between two places where something stops it: a bend, the bank, the moored mats or a pier of
  the railway's bridge. In midstream it opens, where it lies it closes up, and all the time it swings round slowly.
- On canals and rivers it goes with the tide, twice a day each way, and lies still for hours at the ends. On lakes and backwaters it goes with the
  breeze: landward by day, seaward by night. No raft makes more than 4.1 cm a second.
- Where a raft is follows from the hour alone (`place()`; the same sums are in `water_drift.gdshaderinc`). So nothing jumps when a tile
  comes in or a saved game loads, and nothing is counted or stored.
- A beat is laid only where all of it, as wide as the group ever opens, is clear of banks, islands, boats and their courses, nets, roads, stations and
  the other beats. Not under the line's own deck: 4.7 m from a track's centre is the nose of a pier, and there it stops.

Why so: the water's movement steers a mat more than the wind does, tides carry it back and forth, and it gathers at banks (University of
California, ucanr.edu/node/109032); on the Vembanad lake it drifts with wind and current and closes the waterways (onmanorama.com, 3 September 2026).

`tools/check_water_drift.gd -- --all [--part=0/2]` follows every raft of the map through the day, a place every ten minutes. On 28 December 2026: 11,083 rafts on
4,137 beats in 500 tiles, 242 of the beats to a pier, 0 faults. Laying them takes a builder thread up to 0.14 s in the fullest tile.

Off, for comparing: `TRAIN_GAME_NO_EDGES=1`, `TRAIN_GAME_NO_WATER_MATS=1` (the older mats return), `TRAIN_GAME_NO_WATER_DRIFT=1`.

## What it costs

The new plants against the nine before them, drives of 20 s at 25 m/s from the cab, 3840 x 2160, High, RTX 4090 Laptop, 10:30, order
new, old, old, new (28 December 2026):

| | Median, GPU | 95th percentile, GPU |
|---|---|---|
| Kayamkulam to Ochira | -0.06 and -0.12 ms | -0.08 and -0.22 ms |
| Alappuzha canals | -0.67 and +0.05 ms | -1.12 and -0.04 ms |
| Dry country, xz 72150, -115921 | -0.05 and -0.36 ms | -0.05 and -0.48 ms |

So no dearer, and the differences are mostly noise. One frame over 25 ms in each drive, the first.

Video memory: the pictures take 37 MB more than the nine plants' (62 MB at first; the relief maps are kept at half size since, which
cannot be seen), the shapes nothing. The game's whole use swings by 100 MB between two equal runs. Loading a place in `look.gd` takes
27.3 s on average against 27.7 s (six runs each, 26 to 30 s), so no longer. Planting a tile takes no longer: 629 ms on average against 681 ms before, on the
same 186 tiles with the machine busy (part one measured 130 ms on a quiet one).

The rafts adrift, shown and hidden in turn on a standing picture, 3840 x 2160, High, 10:00: beside the Alappuzha canals +0.06 ms, on the Kochi
backwater +0.04 ms, from the air +0.01 and -0.01 ms at the median. Drives past the canals with and without: +0.32 and -0.33 ms, which is noise; no new frame over 25 ms.

The edge as a whole against none (part one, the nine plants): drives of 25 s at 25 m/s from the cab, 3840 x 2160, High, RTX 4090 Laptop, with and without both switches, two pairs each
(28 December 2026; without them the older mats are drawn, so for the canals this is the difference, not the whole cost):

| | Median, GPU | 95th percentile, GPU |
|---|---|---|
| Kayamkulam to Ochira, 10:30 | +0.21 and +0.22 ms | +0.28 and -0.09 ms |
| Alappuzha canals, 10:30 | +0.25 and +0.08 ms | +0.21 and -0.39 ms |
| Cherthala to Tiruvizha, heavy rain | -0.13 and +0.14 ms | -0.13 and +0.15 ms |

One frame over 25 ms in each drive, with and without (its first). Video memory: 60 to 100 MB more in the first pairs,
between 70 MB less and 100 MB more in the second. Planting a tile takes a builder thread 0.13 s on average and up to 0.7 s
at the thickest; the lines of sight are 2 ms of it. Collecting the targets and tracks adds 0.27 s to the loading.

## Where it falls short

- Creepers do not hang from the overhead line's wires or cover whole walls and buildings, as they do in places.
- Twelve shapes are still twelve: close by, two bushes of one shape and different leaves can be told to be of one build.
- In the dry country there are more batches than before (the table above), with fewer triangles.
- A dress is one plant all over: no lantana flowers out of a Mikania heap.
- Drifting hyacinth goes to and fro on straight beats; it does not wander round a bend or from one tile into the next, and the wind of the hour does not
  change its way. It does not pile up at a pier: single groups come to lie there. Lotus and lilies are still the older patches (`docs/sky-water-life.md`).
- Works in progress are kept clear only through the roads' and yards' own clearances.
