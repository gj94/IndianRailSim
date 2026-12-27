# The Palakkad gap and the Tamil Nadu side: scenery by position

Agent `tamil`, 6 December 2026 (afternoon pass). Builds on `docs/regional-scenery.md`
(the flora agent's regions and plants) and `docs/tamil-nadu-look.md` (Tamil Nadu's
houses, towns, boards and industry), which still describe most of what is drawn.
Rendering only: no `sim/`, route data, road, platform or railway geometry changed.

## What the country is like (and what the game now does)

From Shoranur the Palakkad line runs east up the Bharathapuzha valley into the Palakkad
gap, the 30 km break in the Western Ghats between the Nilgiris (north) and the Anamalais
(south), and out onto the Coimbatore plain. Kerala's closed coconut-and-garden canopy
thins: round Palakkad paddy with palmyra (Borassus) palms on the bunds; past Kanjikode
the land dries, red-brown soil, scrub, palmyra lines, tamarind and neem along the roads;
the Walayar reserve forest (dry deciduous, elephants) on the border; then Tamil Nadu's
open dry fields, thorn scrub, coconut farms on bore wells, flat-roofed concrete houses
and temple towers. The gap funnels the westerly monsoon wind, and it is wind country:
KSEB's first wind farm (1995) is at Kanjikode, and the plains south of the line from
Kozhinjampara to Kinathukadavu and Palladam carry rows of turbines.

## Gradual, not a border (`game/scenery_regions.gd`)

Two new weights, both 0 more than 4 km from the Palakkad line and everywhere on the
coast, Kottayam and Kozhikode lines:

| Function | Along the Palakkad line (main chainage) | Drives |
|---|---|---|
| `gap(x, z)` | 0 at Palakkad Jn (44.3 km), 0.39 Kanjikode, 0.69 Chullimada, 0.91 Walayar, 1 from 74 km (smoothstep 45-74 km); never below `tamil_nadu` | What grows and the ground: `regional_flora.gd` uses it where it used the state weight (fewer trees, palmyra for coconut, Prosopis hedges, dry plots instead of paddy past about 59.5 km, red and black soil, straw grass) |
| `tamil_country(x, z)` | 0 at Kanjikode, rising to 0.55 at the border (56-69.4 km), then the state | Houses (`kerala_homesteads.gd` via `tamil_towns.country`): eastern Palakkad's border villages are Tamil-speaking and many houses are flat-roofed, so the Tamil Nadu house mix arrives before the border |

The gradient is read from the nearest of the line's axes (a line B leg's chainage runs
ahead of the main line's near where it leaves it). `tamil_nadu` (the state) is
unchanged: shop boards, wall adverts, Tamil signs and station style keep to the state.
`dry` (the Palakkad plain) now also rises with `gap` towards 1.

## What grows (`game/regional_flora.gd`)

- **Clumps and open fields, not savanna.** The dry country used to thin every pick evenly
  (45 % near the line, 65 % in the canopy), which drew trees 20-40 m apart on tan lawn.
  Now `open_fields` (a few-hundred-metre noise in absolute metres) decides: 15-80 % of
  near picks and 25-95 % of canopy picks go, so trees gather round wells, villages and
  temple groves with open fields between.
- **Coconut farms** (the Pollachi side's irrigated groves): blocks of a few hectares where
  a noise says so (a few per cent of the land, from `gap` 0.3; none inside Coimbatore and
  Podanur, `tamil_towns.urban`), palms in 7.5 m rows, one planting
  so one height (0.82-1.0 of the model). Billboards only (beyond `IMPOSTOR_RAIL`, and in
  the canopy): rows of full-mesh palms beside the line cost too much.
- **Avenues** (`avenues`, one hook in `geographic_scenery_chunk.gd _planting`): tamarind
  (the neem model at 1.35-1.8) and neem (0.95-1.2) lining trunk, primary, secondary,
  tertiary and unclassified roads in stretches some hundreds of metres long, a tree every
  15 m each side (gaps), 3.9-7 m off the centreline. Models within 70 m of the railway (at
  most 48 a tile), billboards beyond; none within 24 m of a track.
- **The plants** (`tools/blender/scenery_regional.py`, rebuilt with
  `build_regional_flora.py -- --only=palmyra_palm,neem_tree`):
  - `neem_tree` (also tamarind, Terminalia): a rounded dome 9 m across coming down to
    about 2.7 m. It was a vase of bare branches under a flat top and read as an acacia
    umbrella from above. 6.1 k triangles (was 5.4 k).
  - `palmyra_palm`: 42 stiff fan leaves (was 34), the lowest hanging out and down so the
    head is closed underneath, and a skirt of nine dead leaves. 1.6 k triangles.
  - `scenery_library.gd TREES` holds their new impostor sizes.

## Wind farms (`game/wind_turbines.gd`, `game/shaders/wind_turbine.gdshader`)

| Farm | Where | Machines |
|---|---|---|
| Kanjikode (KSEB, 1995) | nine sites in the Kanjikode industrial area, 600-1150 m south of the line round thewindpower.net's (unconfirmed) 10 47' 45" N 76 43' 57" E, each 30 m or more from every mapped building and road and outside the industrial campuses (`.local/agents-1206/tamil/kseb_sites.py`) | 225 kW: hub 31.5 m, rotor 27 m, 42 rpm |
| KINFRA park, Kanjikode (2017, 22 MW for KSEB) | eleven sites 250 m apart, 2-2.6 km south of the line east of Kanjikode station, chosen the same way (`kinfra_sites.py`) | 2 MW: hub 80 m, rotor 100 m, 13 rpm |
| Kozhinjampara | the gap's floor 5-8 km south of Kanjikode-Walayar, five rows | 600 kW-1.25 MW: hub 60 m, rotor 52 m |
| Kinathukadavu | 3-10 km south of Madukkarai-Podanur, seven rows | 2 MW class: hub 78 m, rotor 84 m, 15 rpm |
| Chettipalayam | south-east of Podanur towards Palladam, four rows | hub 80 m, rotor 88 m |
| Muppandal, Panakudi, Kayathar | beside the Madurai line: the Aralvaimozhi gap (28 machines), Panakudi (11), Kayathar (21) | drawn with `dindigul_line` only |
| Udumalai | beside the Pollachi line (39 machines) | drawn with `pollachi_line` only |

Rows run north-south across the wind, rotors face west into the gap wind (±6 degrees),
8 % stand still. None within 1.1 km of the line (Kanjikode's 550 m), in the reserve
forest, or in Coimbatore, Podanur or Madukkarai. Placed plausibly, not surveyed:
OpenStreetMap maps no turbine in the corridor.

- One `MultiMesh` for all 123 (one draw plus its depth pass), 330 vertices each, no
  shadows. The vertex shader turns the rotor (`TIME` and per-instance speed and phase in
  `INSTANCE_CUSTOM`), stretches the tower down to the ground, and widens towers and
  blades far away to about a pixel (an unresolved white line, as the eye sees it, rather
  than shimmering nothing). Nothing runs per frame in script.
- Red obstruction lamps on the nacelles flash together at night (`train_night_glow`),
  held at about two pixels however far; by day only their small housing shows.
- A child of the distant hills (`geographic_horizon.gd`), so the "Distant hills" setting
  hides them with the horizon, and rebased with it. Built once behind the loading screen
  (about 60-90 ms, mostly the regions' first load). Only with the Palakkad line on.
- Heights from the horizon's relief (lowest of four 128 m samples, less 8 m: never
  floating); sites on ground steeper than 30 m in 128 m are dropped.

## The distant plain (`game/geographic_horizon.gd`)

Beyond the streamed tiles (2.45 km) the horizon was Kerala's canopy green everywhere.
`dry_country(x, z, height)` tints the gap's floor and the Coimbatore plain khaki and
olive and lowers the canopy lift there (few crowns): rising east of x 46 km (Kanjikode),
full past Walayar, only on the gap's floor (it climbs from about 90 m at Palakkad to
400 m at Coimbatore); the Ghats either side keep their forest green. It is 0 outside a
box whose nearest point is 47 km from every coast, Kottayam and Kozhikode line point,
beyond the 45 km far clip, so the coast's horizon is drawn exactly as before
(`tests/test_regional_scenery.gd` checks the distance and that a coast tile's mesh is
identical).

## Seeing it

`tools/look.gd` draws with the classic 2.2 km far clip and haze; `tools/look_hills.gd`
(same arguments) uses the game's default "Distant hills" far clip and haze, which is what
shows the turbines and the distant plain as the player sees them.

## Cost

Paired runs with `TRAIN_GAME_GAP_OFF=1` (A) and without (B), `tools/look_hills.gd --gpu`, the
same checkout a few minutes apart (the neem and palmyra models are new in both). Draw calls
and primitives, cab and wide views:

| Place | Cab draws | Cab primitives | Wide draws | Wide primitives |
|---|---|---|---|---|
| Palakkad-Kanjikode | 3575 -> 3420 (-4.3 %) | 9.11 M -> 8.42 M (-7.6 %) | 2426 -> 2354 (-3.0 %) | 3.93 M -> 3.28 M (-16 %) |
| Walayar | 2529 -> 2239 (-11.5 %) | 4.78 M -> 4.42 M (-7.5 %) | 1931 -> 1819 (-5.8 %) | 2.77 M -> 2.09 M (-25 %) |
| Madukkarai | 2172 -> 2140 (-1.5 %) | 4.26 M -> 4.32 M (+1.6 %) | 1966 -> 1946 (-1.0 %) | 2.59 M -> 2.62 M (+1.2 %) |
| Podanur | 2108 -> 2085 (-1.1 %) | 5.30 M -> 5.37 M (+1.3 %) | 1875 -> 1789 (-4.6 %) | 2.74 M -> 2.69 M (-1.5 %) |
| Coimbatore | 2641 -> 2501 (-5.3 %) | 6.75 M -> 6.53 M (-3.3 %) | 2061 -> 1955 (-5.1 %) | 3.35 M -> 3.25 M (-2.8 %) |
| Kottayam (coast) | 3195 -> 3199 | 9.18 M -> 9.17 M | 1886 -> 1887 | 4.77 M -> 4.77 M |

The gap's open country draws fewer trees than the even coast-like thinning did; the
turbines are one MultiMesh. GPU milliseconds were not measurable that afternoon (six
agents on one GPU at 100 %: the same view read 4 to 260 ms); by draws and primitives the
pass is inside the budget (+5 % GPU, +8 % draws) everywhere. Nothing updates per frame
in script.

## Tests

`tests/test_regional_scenery.gd`: the gap rises monotonically with no step over 0.1 a
kilometre (PGT 0, KJKD 0.25-0.6, WRA > 0.8, ETMD 1); houses turn Tamil before the border
but the state does not; the coast (ERS, QLN, TCR, SRR, KTYM, CLT) has no gap weight and no
regional field, the dry horizon is beyond the far clip of every coast point, a coast
horizon tile is identical; no turbines on today's railway; turbines clear of the line,
facing west, nine at Kanjikode, deterministic; the turbine mesh's parts and winding;
the open-field noise is patchy.

## Not done / next

- The houses: Coimbatore's and Podanur's fabric is still sparse (separate cubes on a
  lattice) for a city of two million; real Tamil towns are rows of attached houses.
- Temple towers: `tamil_towns.gd` draws a painted gopuram now and then; the big temples
  (Perur, Koniamman) are not placed.
- Season: the plain is drawn as December after the north-east monsoon; by March-May it
  is much browner and the deciduous forest bare.
- Wind farms on the Nilgiri and Anamalai foothill ridges (Udumalpet side) are beyond the
  horizon radius and not drawn.
