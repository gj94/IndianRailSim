# Chaos mode: what is to be seen

What the player sees of an event of chaos mode: the men, the animals, the boards and the lamps. The interface is in
`docs/chaos-contract.md`, the plan in `docs/chaos-mode-plan.md` (section 8). Water, rocks and the fallen tree are in
`docs/chaos-nature.md`; what it all sounds like is there too.

## How it is put together

- `game/chaos_view.gd` is the frame. It reads the simulation's rows four times a second and gives each event its part when the
  camera is within 3 km, and takes it away beyond 3.8 km. Parts make their pieces a few at a time (0.5 ms a frame; more behind the loading screen). With chaos off it makes nothing, loads nothing and does not run.
- `prepare()` is called once behind the loading screen. It makes everything the parts need and has it drawn very small before
  the camera, so that nothing is made ready when it first comes into view.
- `game/chaos/kit.gd` has what the parts share: figures at work, tools, boards, lamps, and the places. A place is asked for
  with `clear_place()` (beside this track), `clear_somewhere()` (beside whatever tracks lie there), and `taken()`, `masts()` and
  `standing()` say what is there already.
- `game/chaos/guard.gd` shows every row's `flags` and `boards`, whatever the event is.
- The picture is a function of the row alone. A saved game, a skip or a train that comes late shows the same as if one had watched.

## The figures

`game/shaders/chaos_figure.gdshader` draws the people of `docs/people.md` at work, both hands on the tool: legs and arms are solved in
the shader, by the clock of the people beside the line. No script moves anybody. There are sixteen poses (`POSES` in `kit.gd`). `man.gd` tells
a figure where to stand clear and when to go; it walks there and back in the shader too.
Tools, helmets, vests, raincoats, boards and cases are made by script in the game (`piece.gd`). No outside models.

## The parts

| Part | What is seen |
|---|---|
| `works.gd` | A gang with crowbars, shovels, beaters and hand tampers, a man with ballast on his head, a supervisor; heaps, sleepers and a rail laid out; a banner flag across the track while it is shut; at night a generator and two flood lamps. They stand clear and face the train at 700 m, and go back to work behind it. |
| `signal.gd` | A ladder beside the head with the maintainer on it, a helper a few steps beyond the post who shows red to the train, the open case and tools behind him: a train waits a few metres before its signal, and sees them from there. At night the red lamp, a work lamp, a lamp on the ladder beside him. With leave to pass (`leave`) the red flag on the staff gives way to a green one; when the signal works again no flag is shown. Under a gantry, or where there is no room beside the post, he works at the case. |
| `cattle.gd` | Cows and buffaloes that walk up, stand and amble on the track, and a man with a stick who drives them off. Then they graze beside it. At night his lantern hangs on a stake before them: a driver who stops 100 m short sees what he waits for. |
| `points.gd` | A pointsman and a fitter at the point machine, its cover off. The crank turns in the machine's end while the fitter watches the blades; then a clamp and padlock on the closed blade, and green to the train that crawls past. |
| `guard.gd` | Lookouts with flags by day and lamps by night; the temporary boards. |

Cattle leave the track before a train is there whatever the simulation says: ten seconds before, at a run. The same goes for the man.

## Looking at it

- `tools/look_chaos.gd`: any part at any place with a made-up row, without a journey. Its header has the options.
- `tools/chaos_gallery.gd`: the poses on a bare floor.
- `TRAIN_GAME_CHAOS_STATS=1` prints what the script costs.
- `--gpu` in `look_chaos.gd` prints what the event alone costs: the same view with it and without it, ten times each.

## What it costs

RTX 4090 Laptop, 1600x900, Direct3D 12, 27 December 2026. The card's time is the middle of ten differences, with and without the event.

| Event and view | Card | Render thread | Draw calls |
|---|---|---|---|
| Works, 60 m before it, night / day | +0.16 / +0.05 ms | +0.20 / +0.18 ms | 64 / 82 |
| Works, 11 m beside it, night / day | +0.21 / +0.14 ms | +0.03 / +0.06 ms | 23 / 81 |
| Signal, 12 m before it, night | +0.05 ms | nothing to measure | 19 |
| Cattle (7), 45 m before them, day | nothing to measure | nothing to measure | 18 |
| Cattle (7) with the lantern, 126 m / 45 m before them, night | +0.03 / +0.11 ms | +0.15 / +0.18 ms | 14 |
| Points, 3 m, night | +0.07 ms | +0.02 ms | 7 |

Below about 0.1 ms the differences are as large as their own spread.
Script: 0.02 to 0.03 ms a frame on average. The frames that take longest are the readings of the rows, four a second: mostly under
0.6 ms, up to 1.7 ms while an event begins. That time is `chaos.scenes()` in the simulation, not the drawing. The rows are never read in
a frame that makes figures. The lamp on the signal's ladder came after these measurements.

Making things when an event comes within 3 km (`TRAIN_GAME_CHAOS_STATS=2` names every step and its time): no step over 0.8 ms in
rides with works and stuck points. The plates, posts and figures of the boards are made behind the loading screen (`kit.gd`
`board_parts()`): building one in play took 2 to 5 ms, up to 32 ms on a loaded PC. Setting one up takes 0.3 ms or less.

## What is proved, and what is not

`tests/test_chaos_view.gd` (11 tests): nothing is made without chaos; men and gear stand outside the gauge of every track when a train is
near; the gang goes back to work and leaves; no animal is in a train; the maintainer comes, climbs and leaves, and shows red, green with leave,
or nothing; the men at stuck points keep off every track; a row met late shows the same.
Nothing stands within 2.2 m of the middle of an open track, over 14 places on double lines (7 straight, 7 in curves) and 14 signals. The nearest: a
board 2.29 m, gear 2.47, a man 2.71, the staff 2.72, the banner 4.03. Boards stand 3 m out or more, and never between two close tracks.
In a journey from the cab: the gang (V011), stuck points at Kollam (S024) and Mavelikara (L112), cattle by day (L112) and in rain at night (L228), the red signal by day and night, leave to pass it, and
the signal that clears while the train stands (L112, L228). By the look tool: rain, night, the ends of works and of cattle.

- The people of the lineside do not know of an event: one may stand near a gang.
- Stuck points turn their men toward the noses of the blades when the row has no direction.
