# R73 at true 4K on the playing PC — 30 November 2026

Source: `Documents\TrainGame-Benchmark-20261130-174442.zip`, the shipped R73 build
(`984edb6d`) run by `tools/benchmark-windows.ps1 -Resolution 4K -Fullscreen` with nothing
else running. First on-screen run of the day benchmark; one pass.

- **Machine:** Core i9-13980HX, RTX 4090 Laptop GPU (16 GB), 64 GB RAM.
- **Rendered size: 3840×2160, verified** from every captured frame. Fullscreen was needed:
  a 3840×2160 window does not fit a 3840×2160 screen once it has a title bar, and the
  October "4K" run had landed on the 3024×1890 streaming display.
- **Settings:** the High baseline: render scale 1.0, 8× MSAA plus FXAA, 8192 shadows,
  V-sync and frame cap off.
- **Scene:** the shipped day at 08:00, 256 services, 50 trains running, dispatcher live.

## Frame rate

Median frame time; "1% low" is the 99th-percentile frame.

| View | Median | fps | 1% low | Limited by |
|---|---:|---:|---:|---|
| Cab, paused | 17.4 ms | 58 | 20.2 ms | GPU (16.9 ms) |
| Cab, live for 60 s | 17.4 ms | 58 | 36.0 ms | GPU; simulation spikes |
| Ernakulam Junction, paused | 16.2 ms | 62 | 17.1 ms | GPU (15.7 ms) |
| Ernakulam Junction, live | 30.4 ms | 33 | 44.5 ms | **CPU** (GPU only 14.8 ms) |
| Shoranur, paused / live | 18.7 / 18.6 ms | 53 / 54 | 19.5 / 36.5 ms | GPU |
| Kozhikode, paused / live | 20.3 / 20.4 ms | 49 / 49 | 21.2 / 39.3 ms | GPU |
| Kottayam, paused / live | 21.9 / 22.1 ms | 46 / 45 | 22.7 / 41.7 ms | GPU |

- **GPU-limited at 46–62 fps** in every view but one, with 8× MSAA at 4K. 23–40 million
  primitives and 2,950–5,240 draw calls a frame. Peak engine-side video memory 6.0 GiB.
- **Ernakulam live is CPU-limited at 33 fps** with five trains presented: per frame the
  simulation takes 5.5 ms, train audio control 7.2 ms and train presentation 3.6 ms.
- **Simulation:** median 5.5–6.4 ms a frame, 99th percentile 17–23 ms, worst 27–40 ms. The
  1% lows in live views (36–42 ms) are the dispatcher's once-a-second pass.

## Fast-forward

| Requested | Achieved | Frame time (median / 95th) | Trains running |
|---|---:|---:|---:|
| ×8 | ×7.0 | 136 / 169 ms (about 7 fps) | 51 |
| ×16 | ×7.5 | 59 / 288 ms | 50 |

The simulation cannot keep up, so the engine runs up to eight catch-up ticks in a frame and
the picture drops to a slideshow. The real ceiling at this hour is about ×7.

## What this says to do

1. **GPU:** compare 4× and 2× MSAA and 4096 shadows at 4K (`-SavedGraphics` with the
   Balanced preset saved) before touching geometry.
2. **Ernakulam live:** train audio control costs more than the simulation there; profile it.
3. **Fast-forward:** it needs both a cheaper simulation (`perf/fast-forward`: 0.1 s slices
   and a 2 s dispatcher ran the day 1.5× faster) and to stop tying the frame to catch-up
   ticks (simulation on its own thread, or a cap on ticks per frame with the achieved rate
   shown).
4. **The benchmark itself:** the station views look at the forecourt, so the trains are
   behind the building and canopies; point them along the platforms. The report's startup
   `render_target_size` field is still wrong (9216×5184 here); the captured size is right.
