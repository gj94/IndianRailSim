# Amrit Bharat 2.0 (WAP-5 push-pull)

The user's models from [gj94/Amrit-Bharat](https://github.com/gj94/Amrit-Bharat)
(revision `7bda9a9`, "Rework models to match photos", pinned in `tools/ab2_sources.json`) are the fifth imported
formation, `ab2`:

**WAP-5 + SLRD + 4 GS + 12 SL + 4 GS + SLRD + WAP-5**: 24 vehicles, 565.0 m. It fits
the 600 m platforms.

- **Both locomotives:** the streamlined cab faces outward on each. Each loco raises the
  pantograph trailing in the direction of travel.
- **SLRD orientation:** each SLRD keeps its luggage/guard end next to its locomotive and
  its Divyang/sleeper vestibule towards the coaches. Its luggage room is closed off, so
  the SLRD gangway only exists at its vestibule end.
- **Physics:** 1,212 t (2 × 78 t + 22 × 48 t), 2 × 4.4 MW. Maximum acceleration is
  capped by two WAP-5s' 258 kN each (0.43 m/s²). Top speed 130 km/h, drag 0.9.
  Push-pull, so **R** changes ends at a stand, like Vande Bharat.

## Where it appears

- **Solo working:** F9 or Escape → Traffic / solo fleet → *Amrit Bharat 2.0*.
- **Service Designer:** stock choice (130 km/h line speed).
- **Journey browser:** stock filter. Search for "amrit", "wap-5" or "push-pull".
- **Direct launch:** `-- --fleet=ab2`.
- **Not in the shipped timetable:** the shipped day (Coastal Overtakes, 190 services) is
  unchanged. Putting Amrit Bharat services into it means regenerating that day's
  prepared starts and audits.

All existing onboard features work:
- cab and head-out views from either loco;
- **V** passenger view, with **PgUp/PgDn** to change coach, **←/→** to move along it and
  **Home** to switch between aisle and berth;
- walking inside and between coaches, using the baked walk grids;
- boarding passengers through the four side doors;
- coach directory and seat bookmarks.

Seats:

| Coach | Places |
|---|---|
| SL | 80 berths |
| GS | 80 seats |
| SLRD | 8 (Divyang/sleeper bay) |

Coaches are non-AC with open windows (listening space as ICF open stock, LHB gangway acoustics).

## Performance

The rake is cheaper to draw than the WAP-7 + 22 LHB express it sits beside.

**Triangles:**

| Vehicle | Triangles |
|---|---|
| WAP-5 | 176k |
| SL | 256k |
| GS | 206k |
| SLRD | 125k |
| LHB SL, for comparison | 854k |

**Draw cost** (`tools/capture_amrit_bharat.gd`, same camera placements, 1600×900), CPU / GPU ms:

| View | AB2 | LHB |
|---|---|---|
| Whole rake | 3.17 / 2.51 | 3.50 / 3.16 |
| Front close | 1.94 / 2.33 | 3.14 / 3.04 |
| Cab | 2.06 / 2.46 | 2.41 / 3.67 |
| Saloon | 3.51 / 2.66 | 3.68 / 3.51 |

On the real route (main scene, 1920×1080), render CPU / GPU ms:

| View | AB2 | LHB |
|---|---|---|
| Cab | 3.17 / 4.50 | 3.22 / 6.26 |
| Exterior | 3.54 / 5.40 | 3.57 / 5.79 |
| Whole train | 3.97 / 5.64 | 4.16 / 6.50 |

The rake has more draw calls (simple colour materials make more surfaces per mesh group),
but the frame cost is lower in every view.

**What keeps it cheap:**
- the walk-only collision mesh is dropped, so there are no runtime physics bodies;
- interiors are culled beyond 100 m;
- Godot generates distance LODs and shadow meshes;
- the shared distant shadow hull is used.

`tests/test_amrit_bharat.gd` guards the triangle and mesh-group budget against the LHB express.

Times above were measured on the first port (`b1c579d`). The reworked `7bda9a9` adds
~16% triangles, detail textures and a see-through weathering layer. It still measured
below the LHB express in the same capture run: whole rake 2.20 vs 2.69 ms GPU, cab 2.13
vs 2.96 ms, saloon 2.19 vs 2.88 ms.

## Textures and weathering

`7bda9a9` multiplies small tileable textures onto the colours and adds a sheet-metal
normal map. Dirt is a separate see-through `AB2_WAP5_Weathering` mesh. Godot extracts the
embedded textures as `assets/models/ported/ab2_*_*.png`.

- **Compression:** these textures are set to VRAM compression (`compress/mode=2`; the
  normal maps use `compress/normal_map=1`). That is about 8 MB instead of about 45 MB
  uncompressed. Godot keeps these `.import` settings when it reimports.
- **Livery finish:** the game's service-finish shader skips textured materials, so the
  source textures are what you see.
- **Toned down (user request, 30 November):** the source weathering read as heavy grime.
  `port_amrit_bharat.py` sets three constants before export:

  | Constant | Value | What it does |
  |---|---|---|
  | `DIRT` | 0.35 | dirt overlay opacity |
  | `PAINT` | 0.5 | blotchy paint contrast |
  | `WAVINESS` | 0.3 | normal-map strength |

  Change them and rerun the converter to adjust.

## Rebuild

Sources go in the ignored `.local/`. The converter opens the pinned file with scripts
disabled and never saves over it.

```powershell
git clone https://github.com/gj94/Amrit-Bharat.git .local/amrit-bharat-source
& 'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe' --background --factory-startup --python tools/blender/port_amrit_bharat.py
& 'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe' --background --factory-startup --python tools/blender/bake_interior_walkways.py -- ab2_wap5 ab2_slrd ab2_gs ab2_sl
& 'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe' --background --factory-startup --python tools/blender/bake_interior_walkways.py -- --open-passages ab2_wap5 ab2_slrd ab2_gs ab2_sl
& 'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe' --background --factory-startup --python tools/blender/exterior_door_census.py -- ab2
& $g --headless --path . --import
& $g --headless --path . --script res://tools/bake_passenger_paths.gd
```

`bake_passenger_paths.gd` rewrites every model. Keep the committed entries for the other
fleets and take only the `ab2_*` entries, as done here.

**What `port_amrit_bharat.py` does:**
1. It writes each vehicle as `.local/ab2-normalized/<id>.blend`, in the fleet converter's
   frame (front +X, rail top 0), with:
   - axis-aligned pivots: body, interior, bogies, axles and pantograph joints;
   - coupling empties at the measured coupler faces (loco 9.42 m ahead of and 9.081 m
     behind its bogie midpoint);
   - driver's-eye empties on the left seat of each cab;
   - `PAX_` seat markers from the source bay layout.
2. It then runs `port_tf3_assets.convert`, and adds to the manifest:
   - pantograph poses solved by two-link inverse kinematics (head level, raised to the
     5.6 m wire / housed flat);
   - the aisle position (0.68 m).

Blender 5.2 opens the source (saved by 5.3) with a version warning. The triangle counts
match the repo's README.

**Checks:**
- `tools/check_ported_assets.gd`: wheel/rail contact, curves, reversal, pantograph range,
  cameras;
- `tools/check_ported_playable.gd -- --only=ab2`: real scene, menus, driving, the complete
  corridor trip, change of ends;
- `tools/capture_amrit_bharat.gd`: captures in `.local/ab2-captures/` plus PERF lines.

## Not modelled

From the source:
- the optional pantry car and the 3.0 AC coaches;
- functional cab gauges (the HUD drives);
- animated doors (they stay closed, as on the other fleets);
- separate ceiling fans.

The livery uses the game's service-finish shader over the source colours, as the other
fleets do.
