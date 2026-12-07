# Map edges: ground where data is missing

## The fault (R106, R107)
Beside the new lines in the packaged game the railway stood on a sheer brown wall, tens to
hundreds of metres high, over a pale flat plain with small trees (V016 at the yard beyond
Coimbatore Junction, and 1.6 km before Podanur Junction).

**Cause: the packages carried none of the new lines' 32 m elevation tiles.** `.bin` files are
not Godot resources, so the export takes only those named in `export_presets.cfg`
`include_filter`, and it names the elevation of `kerala_coast`, `kerala_inland` and
`kerala_north` only. The 154 + 90 + 26 tiles under `data/routes/kerala_palakkad/elevation`,
`kerala_nilambur/elevation` and `kerala_guruvayur/elevation` were missing (checked in
R107's `packs/route-*.pck`: 464 + 108 + 302 elevation files, none of the new roots'; their
`tiles/*.json` and `index.json` are in, being JSON resources). `GeoData.height_at` returned
0 m there, so the terrain lay at sea level while the railway's formation kept its surveyed
height (about 420 m at Coimbatore) and the earthworks graded from it down to 0 m: the brown
face is the earthwork slope colour. The distant relief (`data/terrain/horizon`, packaged)
stood at the real height behind. Runs from source have every file and never showed it, so
`tools/look.gd` pictures were right.

Not the cause: scenery tiles. Every 512 m key within the detail radius of a track gets a
terrain job whether a tile file exists or not (`_collect`), and a key without a tile builds
its ground from the elevation with no features. Missing scenery tiles within 1,150 m of
track (headless survey, `.local/cosmetic/edge/probe4.gd`): 12 beyond Coimbatore
(`CBE_PORTAL`), 16-30 around the Nagercoil end (`NCJ_DEPOT`, `NCJ_END`, `NCJ_PORTAL`), 11 at
the Nilambur depot (`NIL_DEPOT`). None on Kozhikode's north end, the Kottayam line,
Guruvayur, the chords, line B or the other depots. No track has a 4 km elevation square
missing (in source) within 2.6 km.

## The fixes
- **Packaging (main session, `export_presets.cfg`, not changed here):** add
  `data/routes/kerala_palakkad/elevation/*.bin,data/routes/kerala_nilambur/elevation/*.bin,data/routes/kerala_guruvayur/elevation/*.bin`
  to `include_filter` (and, for completeness, each root's `index.json` and `tiles/*.json`, as
  for `kerala_inland`). Every further line root needs the same. The packaged map-data licence
  (`tools/build-windows.ps1`) appends only the coast, inland and north READMEs.
- **Rendering safety net (`game/geographic_data.gd`):** where no 32 m elevation tile exists,
  `height_at` reads the horizon's 128 m SRTM grid (`coarse_height`, bilinear, plus the same
  micro-relief); sea and land beyond the horizon data are 0 m, as the horizon draws them.
  Missing squares are now remembered like tiles (they used to cost a `file_exists` per root
  for every sample). Against the 32 m data the fallback is 2-5 m off on average (worst 8-22 m
  in rough ground; the horizon grid is minimum-filtered), and the ground near the track within
  7-16 m: no walls. Where the 32 m data exists nothing changes (same code path, same values).
  `TRAIN_GAME_PACKAGED_ELEVATION=1` makes a source run read elevation as R106/R107 did (only
  the coast's, Kottayam's and Kozhikode's), to see the fallback.
- **Failed tile builds (`game/geographic_world.gd` `_worker`, `game/geographic_plain_ground.gd`):**
  a near tile whose scenery build returns nothing (a script error returns null) gets the plain
  8 m terrain from the elevation, with the railway's formation and earthworks, and a warning,
  instead of never appearing. A failed far patch is still dropped.

## Checking
- `tests/test_map_edges.gd`: the fallback at Coimbatore and before Podanur is within 15 m of
  the surveyed height, has no step over 4 m in 10 m, the coast's heights are unchanged, and
  beyond all data the ground is at 0 m.
- Pictures: the saved V016 position (save slot 2) through the benchmark's saved-journey mode,
  with `APPDATA` pointed at a scratch copy; `tools/look.gd --at=xz:71640,-117500` for the yard.
