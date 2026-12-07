# R90 release notes (2 December 2026)

**This is the build to play.** R89 with a faster, steadier picture and fewer roads climbing
where they shouldn't. The operating day, the dispatcher and the track layout are R89's:
**saves from R73 to R89 load and carry on.** R89 is kept beside it.

## Faster and steadier at the same look

Measured from the installed packages at 4K fullscreen on this PC:

| | R89 | R90 |
|---|---|---|
| Your slot-5 save, your settings: typical frame | 21.9 ms (46 fps) | 17.4 ms (58 fps) |
| the same: slowest 1% of frames | 28.8 ms | 23.2 ms |
| the same: frames over 27 ms a minute | 87 | 12 |
| Benchmark, cab running: typical frame / slowest 1% | 23.1 / 33.9 ms | 17.4 / 21.5 ms |
| Benchmark, Ernakulam, Shoranur, Kozhikode, Kottayam | 16.2, 18.8, 20.6, 20.4 ms | 13.5, 15.3, 15.6, 15.2 ms |
| Benchmark, fast-forward ×8 / ×16 achieved | ×8.01 / ×12.6 | ×8.00 / ×13.4 |

- **The regular stutter from a moving cab is gone.** The real-time bounced light (SDFGI)
  rebuilt itself from every tree and palm, at full detail and at every distance level at
  once, each time the train moved on a few metres: 8 to 13 ms extra on those frames.
  Trees, shrubs, grass and small things no longer feed it; buildings, the ground,
  platforms, canopies, bridges and trains still do, and the trees' simpler shadow shapes
  still darken the ground under them. A paused frame looks the same as in R89 (it differs
  by 0.55 in 255 on average).
- **Edge anti-aliasing is 2× MSAA instead of 8×**, with the temporal anti-aliasing and
  FXAA as before. With TAA doing the steadying, 8× bought nothing measurable and cost
  about 5 ms a frame. If you had 8× (or 4×) saved, it moves to 2× once, and the
  Graphics settings say so; choosing 8× again is kept. The Epic preset keeps 8×.
- **Shimmer:** measured frame to frame on a moving cab, distant trees and wires are as
  steady as in R89 and the track bed beside the train is about 5% steadier.
- **New option, Display & image → Upscaler / temporal AA: FSR 2.** It renders below
  native resolution with little blur, the fastest way to a sharp image at a lower render
  scale, but it shimmers more on foliage and wires than the standard TAA. Off by default.

## Roads near the line

- **A road no longer lies sideways across a cutting's side.** Where the railway's
  earthworks have taken the ground from under a mapped road (Wadakkanchery's road beside
  the line was the worst: asphalt and centre line draped over a steep bank), the road
  stops at the edge, as roads already did at the railway boundary. Nor does a road run
  straight down a sheer face.
- **Ramps are gentler.** A raised side road may now ramp down to the ground at 1 in 10 at
  most (it was 1 in 7); one that cannot stays at ground level. Map-wide, road pieces
  steeper than 1 in 10 fell from 531 to 97.

## What to test

1. **Drive a stretch in the cab** with your usual settings: the frame rate (F10) and
   whether the regular hitches every second or two are gone.
2. **Shimmer:** trees, wires and fences at a distance from a moving cab, and the ballast
   and sleepers beside the train.
3. **Graphics settings → Display & image:** edge anti-aliasing shows 2× MSAA and a note
   that it moved from 8×. Try 8× again if you want to compare.
4. **Cab and coach interiors** by day: as dim as before.
5. **Wadakkanchery from the cab**, and the stations either side: the road beside the line
   no longer climbs the bank.
6. **Load an old save** from R88 or R89.
