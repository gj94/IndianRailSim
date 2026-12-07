# R87 release notes (1 December 2026)

**This is the build to play.** R86 with an afternoon of graphics fixes: the tunnel floor
that glowed in the evening, and the faults found by inspecting twelve stations. The
simulation, the timetable and the track are R86's exactly; R73 to R86 saves load. R86 is
kept beside it.

## Tunnels are dark in the evening

You saw the roof of a tunnel dark and its floor lit as if by the sun. It was the sun: a
shadow setting let low-angle sunlight through the hill and the lining (at noon the tunnel
was already dark). Fixed. After sunset a faint blue floor remains: that is moonlight,
which casts no shadows in this game.

## Stations

Twelve principal stations were inspected and the faults fixed by rule, so the same fix
applies along the whole map, not only where it was first seen.

- **No more streets across the track.** Where track had been rebuilt over the real street
  map, streets crossed it at rail level with no crossing: Kollam's yard, about 24 streets
  across the Kottayam-line curve at Ernakulam, a road strip between Ernakulam's platform
  roads, the stabling sidings at five stations. A road now crosses only where the real
  map has a level crossing; elsewhere it stops short of the railway with a grass verge.
- **Island platforms are one platform.** Ernakulam 4/5, Kottayam, Kozhikode, Shoranur,
  Thrissur, Aluva, Thiruvananthapuram North and Kollam had two slabs with a trench
  between. One slab, one canopy, benches down the middle.
- **Footbridges connect.** Kollam's station footbridge crosses square and its stairs meet
  it. Mapped footbridges have stairs (Thiruvananthapuram Central, Kottayam, Kollam).
- **Thiruvananthapuram Central's forecourt is flat.** Car-park aisles had been lifted
  onto a 6.6 m deck. Raised roads no longer end in mid-air or cross the line a few metres
  above the rails.
- **Stations clear their own site.** No house in the front of Thrissur's building, no
  road through Aluva's shed, no old sidings under Thiruvananthapuram North's building or
  inside Kottayam's platform 6. Buildings no longer hang over cuttings.
- **Cuttings have clean faces** where they had saw-tooth edges (Kottayam, Aluva,
  Shoranur), and Kottayam's cutting no longer leaves a walled trench beside the line.
- **Every dead-end track has a buffer stop** (150 of them).
- **Kayamkulam's highway passes under the rail bridge** in a cutting. It used to run into
  the underside of the bridge.
- **Platform backs are fenced** where they opened onto grass, and stations with the
  stand-in building have a gate, steps and a path from platform to building.

The full account, with what each fix is and where it lives: `guides/station-fixes-2026-12-01.md`.
The inspection that led to it: `guides/station-audit-2026-12-01.md`.

## Measured

From the R87 package on this PC at 4K, once:
- **The slot 5 ride,** one minute: median frame 21.5 ms (47 fps), slowest 1% of frames
  28.4 ms, 14 frames over 30 ms a minute (R86: 21.4 ms, 27.9 ms, 10). The same within
  the run-to-run spread seen today.
- **Stations:** Ernakulam 16.6 ms (60 fps), Shoranur 19.0 (53), Kozhikode 19.5 (51),
  Kottayam 19.4 (52), each equal to its paused view. Kozhikode and Kottayam are 2 to
  3 ms quicker than R86 measured them (21.4 and 23.0), which fits what was removed there
  (old sidings, buildings over cuttings), though R86's benchmark was taken on a hot PC,
  so part of that gap is the PC and not the build.
- **Fast-forward** asked for x16 reached x12.7 (R86 x9.9 on its hot run, R85 x13.1).
- No errors, no long frames, clean exit.

## Not fixed, and why

These need the track itself moved, which changes signals and run times and breaks saves
standing on the road concerned. They wait for your decision:
- **Shoranur platforms 5 and 7** no longer bury each other's tracks, but are left as a
  bare strip 1.3 m wide between two tracks.
- **Thrissur's station building** is about 44 m from where the real one stands.
- **Varkala Sivagiri, Murukkampuzha, Dhanuvachapuram:** one platform each drawn narrow so it does
  not cover the next track; Murukkampuzha has lost its footbridge.
- **Nagercoil's depot sidings** cross a real tank.

Smaller things left: a dead-end road in the gap between the two halves of Kollam's yard;
roads that end in a slanted cut where they meet the line at a shallow angle; no
forecourt at stations with the stand-in building; nothing beyond the surveyed route
south of Nagercoil. There are no level-crossing gates, and nobody has looked at the
stations at night.

## What to test

1. **A tunnel in the evening.** Ride south of Thiruvananthapuram (the tunnels are between
   Thiruvananthapuram South and Nagercoil) between 17:00 and 18:15. The floor should be
   dark except near the mouths.
2. **Shadows at sunrise and sunset in the open.** Anything striped, detached from its
   object, or missing is worth a screenshot. This is the one place the tunnel fix could
   have a side effect.
3. **Kollam:** arrive from either end. Streets across the yard should be gone, the
   footbridge square with stairs that meet it. A dead-end road between the two halves of
   the yard is known.
4. **Ernakulam:** leave towards Kottayam and look for streets across the line; stand on
   platform 4/5.
5. **Thiruvananthapuram Central:** the forecourt, and the footbridge at the west end.
6. **Any island platform:** walk across the middle. Passengers should stand on the
   platform, not where the trench was.
7. **Kayamkulam, south end:** the highway under the bridge.
8. **A depot or siding end:** the buffer stop.
9. Anything that looks wrong at a station you know well: these fixes are rules applied to
   all 107 stations, and only about twenty were looked at.
