# The new lines' lineside (5 December 2026, agent `lineside`)

R106 was the first build with the five further lines (Palakkad line with line B and the
Shoranur legs, Nilambur, Guruvayur, the Shoranur and Ernakulam chords). The other PC built
them without seeing them rendered. This note is what the railway's own lineside on those
lines needed, and what was done.

## Level crossings
- `data/terrain/level_crossings.json` held only the old lines' crossings. It is extended by
  `tools/maps/build_level_crossings.gd -- --new-lines`: the old rows are kept as they are (same
  order, positions and `lc#n` numbers) and the further lines' crossings are appended, each
  with `line` (scenery line id, or `slot7`/`slot8` for line B's legs). A new row is one whose
  road meets a track on a further line (edge chainage 780 000 m and up: slot 2 and above).
- An old row whose road no longer meets any track is dropped; one whose tracks changed is
  refitted and reported. On 5 December: the phantom at (-1150, -3423) on Ernakulam's old
  Kottayam alignment was dropped (lc#67 before; every later old crossing moved down one
  number), and `lc:-297:549` (Ernakulam, km 1.58) was refitted (one track moved 1.7 m with the
  chord's re-laying).
- 46 new crossings: Palakkad line 13, line B 2, Nilambur 18, Guruvayur 13. The researched list
  in `lines/palakkad.json` (`level_crossings`) is matched at every place but two:
  Lakkidi (LDY, s 20 064.6, map 15 114, -87 076) falls on LDY's platform roads in the game
  (the game's platforms are longer than the real ones; a road over a platform is left out, as
  everywhere), and the one 1.2 km east of Palakkad Jn (s 44 895.8) has no at-grade road in the
  map tiles there. Crossings the press reports as closed (Shoranur–Palakkad) are still built:
  the mapped road crosses the rails, and a gate there reads better than a bare road.
- **6 December (`next/kinks`):** Lakkidi's roads now end at the loops' mapped east points, 37 m
  short of the crossing (`station_overrides/LDY.json`, `docs/palakkad-line.md`): run
  `build_level_crossings.gd --new-lines` again and the crossing at (15 114, -87 076) is built, on
  `LDY_MNY_D0` / `U0`. Tracks at the other new-line crossings near junctions moved by under a
  metre (the leg out of Shoranur, the Guruvayur branch's first 300 m): the refit reports them.
- `--why=x,z[;x,z]` prints what became of the mapped crossings near a point.
- `TRAIN_GAME_LEVEL_CROSSINGS=res://<file>` makes the game read another sites file (before and
  after pictures with `tools/look.gd`).
- Road surfaces (`assets/models/scenery/road-surfaces.json`) need regenerating so the roads
  join the new decks (the main session does it).

## Kilometres (`game/line_kilometres.gd`)
Each line counts kilometres from its own datum, as Indian Railways does: coast and Kottayam
lines from Ernakulam (unchanged), the Palakkad line from Shoranur, Nilambur from Shoranur,
Guruvayur from Punkunnam, a chord from its first cabin, from the line files' `km_offset`.
Line B's legs count on from line A's kilometre where they leave it, along their own length.
Each line (and leg) is its own group of posts; before, every further line shared one group,
so posts of different lines with the same number knocked each other out (611 posts before,
796 after; every old-line post unchanged), and line B's posts and masts read 400-800 km.
Used by the kilometre and gradient posts (`lineside_furniture_view.gd`), the mast plates
(`geographic_ohe_layout.gd`: e.g. Mannanur 407/7 -> 6/8, Walayar's leg 803/17 -> 70/4) and the
traffic events' text (`launch.gd` `_route_km`: "Palakkad line km 44.3").

## Dispatcher's map
`ERS_DEPOT_LY_LEAD0` (Ernakulam's yard lead) has its ends on two axes (coast and the re-laid
Kottayam line), so the plan map left it out. It is now measured on the lower slot's axis,
its far end its length beyond; it is drawn where it was laid (0.00 m) and rakes on it show.

## Speed boards
Checked on the new railway (`posted()`): no board faces against a one-way line, none on a
crossover, the chords and junction leads follow the old rules (points by signals). Single-line
stations put the T/P (termination) boards on the main platform road, as the old rule does
at any station (96 such on the old lines); see the sweep notes for what that looks like.

Tests: `tests/test_new_lines_lineside.gd`.
