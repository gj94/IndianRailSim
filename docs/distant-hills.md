# Distant hills

Added 26 November 2026. Before this, the world stopped at about 2.2 km behind heavy fog, so the real relief in the elevation data was never seen. The Western Ghats sit 20–40 km inland of the Thiruvananthapuram–Nagercoil section and rise to about 1,800 m.

## What it does

- `game/geographic_horizon.gd` draws coarse real terrain from the edge of the streamed world (about 2.5 km) out to 42 km. Tiles are 8 km; each has a 128 m mesh used within 18 km and a 512 m mesh beyond.
- `game/shaders/terrain_horizon.gdshader` colours it as Kerala canopy from a distance: lighter plains with open patches, darker forest on high ground, laterite on steep faces and smooth sea. It throws away fragments within 2.45 km of the camera, where the detailed terrain is drawn.
- The horizon sits 3 m low and uses minimum-filtered heights, so it never pokes through the detailed ground where the two overlap.
- With hills on, the far clip is 45 km and the depth haze is a long, gentle ramp: about 16% at 2.2 km, about 60% at 20 km. `Budget.haze()` in `game/railway_render_budget.gd` holds both haze settings. With hills off, the old 1.0–2.05 km haze returns unchanged.
- Graphics → Scenery → **Distant hills** (On by default).

It is render only. It does not touch the railway, the simulation, clearances or the prepared timetables. The data lives in `data/terrain/horizon/`, outside `data/routes/kerala_coast/`, so the prepared-day fingerprints stay valid.

## Data

`tools/maps/build_horizon.py` resamples the cached SRTM GL1 tiles (`.local/kerala-route/N0?E07?.tif`) to 509 tiles (4.3 MB). It reads the TIFFs with zlib, so any Python with numpy works:

```
.local/blender/blender-5.2.1-windows-x64/5.2/python/bin/python.exe tools/maps/build_horizon.py
```

It checks its coordinate transform against the hilliest shipped 32 m terrain tile and fails if they differ by more than 1 m. The current difference is 0.05 m.

## Limits

- SRTM measures tree tops and roofs, not bare ground. A bare-earth source (FABDEM) is the planned next step for the ground near the track; its download host was unreachable on 26 November.
- North of 10°N, around Ernakulam, there is no source tile. That strip is drawn as sea west of 76.22°E and low land east of it.
- The detailed ground near the line still looks like open grass. Denser planting out to the horizon is the next scenery step.
