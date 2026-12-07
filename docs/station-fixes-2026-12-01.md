# Station fixes, 1 December 2026 (R87)

The audit of twelve stations (`docs/station-audit-2026-12-01.md`) was followed the same
afternoon by five agents fixing its faults in parallel, each with one group, under shared
rules: nothing the simulation reads may change, no commits, one game window at a time,
before and after pictures from the auditors' cameras. The main session reviewed each
report against its pictures, ran the full tests, fixed one regression the agents missed,
and retook every group's pictures from the finished, combined state.

**Nothing under `sim/`, the native library, the route data or the terrain data changed.**
Saves load and the operating day is the proved one. Twelve of the final pictures are in
`art/ui/station-fixes`; the rest are on the main PC under `.local/station-fix`.

## Fixed

### Roads and paths across track at rail level (agent "ground")
`game/geographic_road_reservations.gd`, `game/geographic_level_crossings.gd` (new),
`game/geographic_road_surface.gd`.
- A road at rail level may cross the game's track only within 60 m of a place where the
  real map has that same road crossing a real railway at grade (2,115 such places
  map-wide; the tile data has no crossing nodes, so this is by geometry). Everywhere
  else it stops 7 m from the outermost track, leaving a grass verge. Tracks less than
  14 m apart count as one corridor, so nothing is left between them.
- Road area on the track bed, m2, before to after: Kollam yard 3,786 to 4.9; Kozhikode
  depot sidings 1,210 to 0; Ernakulam's Kottayam-line curve 906 to 0; Ernakulam south
  sidings 573 to 0; south throat 302 to 0; Kayamkulam underpass stubs 124 to 3.3.
- Real crossings unchanged: Kochuveli Road, Alappuzha's Beach Road, two at Nagercoil,
  and three checked elsewhere. Cost: about 0.4 s at start-up.

### Raised roads, decks, ramps and steps (agent "raised")
`tools/maps/road_surfaces.py` and the regenerated `assets/models/scenery/road-surfaces.json`,
`game/geographic_road_steps.gd` (new).
- Mapped steps are drawn as stairs wherever they meet a raised deck (37 ways map-wide):
  Thiruvananthapuram Central west, Kottayam north, Kollam east.
- A bridge deck runs straight between its two abutments. It used to sit at the height of
  its higher end, which hung the far end of a flyover 12 m up and put car-park aisles on
  a 6.6 m deck in Thiruvananthapuram Central's forecourt.
- A raised side road that ends in mid-air ramps down if 15% is enough, otherwise it is
  drawn at ground level (about 1,300 road ends map-wide).
- A raised road already above the rails where it crosses them is carried up to wire
  clearance: roads crossing 0.6 to 7 m above the rails went from 12 to 0 (Nagercoil's
  depot road among them).
- Two raised roads parting at a narrow angle stay level while they overlap (the notch in
  the flyover east of Thiruvananthapuram Central; 430 points levelled).
- The road on a tall wall east of Thiruvananthapuram Central is a real embanked approach,
  not a fault.

### Platforms and the station footbridge (agent "platforms")
`game/station_platform_bands.gd` (new), `station_platform_civil.gd`,
`station_platform_boundary.gd`, `station_furniture.gd`, `station_lighting.gd`,
`station_board_screens.gd`, `platform_crowd_plan.gd`, `platform_navigation.gd`,
`geographic_railway_chunk.gd`.
- Two platform faces back to back with less than 4.04 m between them (the room a track
  would need) are one island: one slab, one canopy on the midline, furniture down the
  middle. Every such gap on the map is 3.74 m or less; the next widest is 12.2 m.
- The station footbridge crosses square to the tracks at one place and every stair meets
  it (Kollam's landings were spread over 108 m along its curve). Checked at all 82
  stations with a footbridge.
- A platform face with open ground behind it gets its boundary fence (Kollam and eleven
  other stations).
- A stand-in station building has a gate, steps and a path to its platform (49 stations).
- No platform slab is drawn over a neighbouring track anywhere (271 faces checked). This
  also caught Varkala Sivagiri, Murukkampuzha and Dhanuvachapuram, which the audit had not seen.
- Passengers stand and walk only on what is drawn.

### Station sites, stray sidings and buildings (agent "sites")
`game/station_precinct_plan.gd`, `game/geographic_scenery_chunk.gd`.
- The 51 stations with the stand-in building now have a site of their own, so map
  buildings and non-serving roads are cleared from under it (the house in the front of
  Thrissur's building, the road through Aluva's shed).
- Mapped rail is not drawn where it touches a real running road, a platform or a station
  site, and a way with 25 m or more of such pieces is dropped whole (Shoranur 182 pieces,
  Kottayam 141, Thiruvananthapuram North 63, Kozhikode 31).
- Buildings are checked against roads in the eight neighbouring tiles as well as their
  own.
- A building is not drawn where the railway's cutting has taken the ground from under it
  (Kottayam 33, Thiruvananthapuram Central 21, Tirur 21).

### Ground, water and track ends (agent "earth")
`game/geographic_earthworks.gd`, `geographic_scenery_chunk.gd` (terrain only),
`geographic_shore_cells.gd`, `geographic_mesh.gd`, `geographic_data.gd`,
`geographic_formation_support.gd`, `shaders/geographic_ground.gdshader`, `track_view.gd`,
`game/buffer_stop.gd` (new).
- Saw-tooth cuttings and banks: the teeth were in the colour, one flat tint to a 2 m
  square. Ground is tinted per corner and each fine square is split along its flatter
  diagonal. The rock line along a 30 degree crest wandered 1.3 m; now 0.05 m.
- Every dead-end track has a buffer stop (150 on the map; none on a boundary portal).
- Nagercoil's depot pad has a clean edge.
- In a cutting, away from the platforms, the flat formation stops 9 m beyond the
  outermost road. At Kottayam it had run to 51 m with the last track at 23 m, leaving a
  walled trench with roads hanging over it.
- A mapped road passing under a dry rail-bridge span gets a cutting (6.4 m below rail
  level, 7.5% ramps). Kayamkulam's state highway now has 6.9 m of headroom.

### Found by the main session's review and fixed
The first version of that cutting also took the ground from under tracks that have no
bridge: Kollam's two loops beside the bridged main line (up to 5.8 m) and the track bed
just beyond both ends of about ten short spans. Now a road gets no cutting if it would
also pass under an unbridged track, and a cutting never takes the flat formation beside
a track that is not on a bridge. A whole-map check finds ground and track bed apart only
inside tunnels. `tests/test_station_fix_underpass.gd`.

## Not fixed

Needing a change to track data, which moves signals, changes run times and breaks saves
standing on the road concerned. **The user's decision:**
- **Shoranur platforms 5 and 7.** They no longer bury each other's tracks, but what is
  left is a bare strip 1.3 m wide. Road 7 has to move from 23.1 to 30.3 m
  (`tools/maps/kozhikode_line.py` `roads()`), which lengthens the yard by 62.5 m at each
  end.
- **Thrissur's station building** stands about 44 m from the real one, because the game's
  platform 4 lies on the real building. Road 4 would have to move to the far side.
- **Varkala Sivagiri, Murukkampuzha (which lost its footbridge), Dhanuvachapuram:** a platform
  face that would cover the next track is now drawn narrow; the data is still wrong.
- **Nagercoil's depot sidings cross a real mapped tank.**

Needing new map data:
- Buildings and roads beyond Nagercoil (about 36 tiles past the surveyed route are empty)
  and the scenery beyond Kozhikode's last 1.5 km.
- The Periyar's straight edge north of Aluva (map points 150 m apart).

Left as smaller faults:
- Kollam: a dead-end road still lies in the gap between the two halves of the yard (the
  gap is wider than 14 m), and a scrap of road under the SP Office overbridge.
- A road meeting the line at a shallow angle ends in a slanted cut.
- Side streets meeting a raised road at a shared end point still step 0.3 to 0.5 m.
- Stand-in stations have no forecourt: the serving road ends 4 m short, on grass.
- Mapped sidings that leave the scenery corridor still end without a buffer stop.
- In cuttings the road-height generator's idea of the ground still differs from the
  game's (older than today).
- No level-crossing gates: the game has no such model. Night views were never inspected.

Also noted: `tools/test-road-surface-gate.mjs` fails 0 of 4 because its temporary copy of
the project predates the Kottayam line; not part of the test suite.

## How it was checked
- Each agent: its own feature tests, before and after pictures, two places the audit had
  not visited, and a measured cost. Scenery building is within noise of before (108
  tiles: 29.2 s to 28.5 s); start-up gains about 0.5 s.
- Full test suite, native core: 1,200 passed and 1 failed (the Kollam track bed), then
  the fix above and the tests round it.
- Final pictures of every group retaken from the combined state, zero script errors in
  each run; twelve looked at.
- 47 new tests in six `tests/test_station_fix_*.gd` files; one existing test changed
  (`test_platform_crowd` measured people against the data width; islands are now wider).

## What working five agents in one tree taught
- A picture run loaded the world while another agent's scripts were half edited: 7,687
  script errors and no stations. After that every agent had to keep its scripts compiling
  at each step, check the whole tree before a picture run (`tree-ok.sh`) and discard any
  run whose log had a script error.
- The agents' own tests did not cover each other's ground: the track-bed regression came
  from one agent's rule meeting another's older test.
