# R74 release notes (30 November 2026)

R73 with the driver's view corrected in every cab: an eye point of its own for each cab,
the driver always on the left, thinner stone guards and a longer zoom. Nothing in the
simulation, timetable or map changed; R73 saves and exported service files load in R74.

## The driver's eye

In R72 every newly imported cab got one generic eye point: 3.1 m above the rail and 1.75 m
in from the nose, wherever that model's windscreen was. It left the driver looking at the
cab roof in the units and at the wall below the windscreen in most locomotives. Each cab
now has its own eye point, measured against its windscreen and judged on screen with two
signals ahead.

| Cab | Was | Now |
|---|---|---|
| MEMU, DEMU, EMU | Eye above the top of the windscreen | 2.66 m up, 0.9 m behind the glass: the screen fills the view |
| WAP-4 | Eye below the windscreen | 3.53 m up, closer to the glass |
| WAP-5 (Tejas, Garib Rath and others) | A little high | 2.95 m up |
| WDP-4, WDP-4B, WDP-4D | Eye low: mostly wall | 3.5 m up, 0.7 m behind the glass |
| WDM-3A, WDM-3D | No view out at all | The driver leans from the left side window and looks along the hood |
| WAP-7 | 1.7 m behind the glass: a narrow band above the desk | 1.4 m behind: a large screen, speedometer and desk still in view |

The Amrit Bharat WAP-5 keeps its eye point.

**The WDM-3 models have no forward cab windows** (only 11 cm strips at the cab corners), so
a view from the seat cannot show the line. The side-window view is the workaround; proper
front windows would be a change to the models themselves.

## Driver on the left, everywhere

The Vande Bharat driving car and the WAG-9 and WAG-12B had the eye on the right, as their
source models placed it. Every cab now has the driver on the left, and a test holds it there.

## Stone guards

The WAP-4, WAP-5 and WDP-4D guards were 12 mm square bars, which from the seat read as a
cage. Every bar is still there at a third of the thickness, inside and out.
**The WAP-7's guard is unchanged:** its bars are welded into the body's 121,000-vertex
hardware surface and cannot be thinned without re-exporting the model. Sitting closer to
the glass helps there; a proper fix is a change to the model.

## Zoom

- **Controller:** hold the right stick in and push the left stick up or down. The triggers
  raise and lower your eye by up to 0.4 m; clicking the left stick resets. This was already
  there (Train Sim World layout); it now zooms in further.
- **Mouse:** the wheel, as before.
- **Range:** the cab view now zooms in to a 24 degree field of view (was 38), which makes a
  signal 600 m away as large as one at 200 m unzoomed.

## Benchmark

`Benchmark.ps1` has a `-Fullscreen` switch. A true 4K measurement needs it: a 3840×2160
window does not fit a 3840×2160 screen. R73 measured this way: `guides/benchmark-2026-11-30.md`.

## What to test

1. **Cab view in each kind of train** (F9 solo drive, or pick services from the journey
   browser): a MEMU or DEMU, a Tejas or Humsafar, a Double Decker or Antyodaya (diesel), an
   ICF train behind a WDM-3A, a Vande Bharat and a WAP-7. In each, can you read signals and
   see the line comfortably without moving your head?
2. **Controller zoom** in the cab: hold the right stick in, push the left stick up to zoom
   in and down to zoom out; triggers raise and lower the eye; left-stick click resets.
3. **Look around** in those cabs: the eye should not clip through a seat, wall or desk.
   The Vande Bharat is the one to check: its eye moved across the cab to the left.
4. **Stone guards** on a WAP-4 (Humsafar), WAP-5 (Tejas) and WDP-4D (Antyodaya): thin
   enough now? And is the WAP-7's worth a model change?
5. **WDM-3A and WDM-3D:** is the lean-out view acceptable, or would you rather the models
   were given front windows?
