# R85 release notes (1 December 2026)

**This is the build to play.** R84 with the sea and the hills brought in: under the
dispatcher's map, and in the distance of the 3D world north of Ernakulam. The simulation
is R84's exactly; R73 to R84 saves load.

## The dispatcher's map has ground under it

The map now lies on the land it runs through: the Arabian Sea with the shore picked out
as a thin lighter line, Vembanad and the backwaters between the coast line and the
Kottayam line, the low hills behind the coast, the Ghats, and the gap at Palakkad east of
Shoranur. The hills are shaded as if lit from the north-west. It is kept dark and quiet
so the track, signals and train tags stay the things you read.

- It is there at every scale and turns with the map when you press Turn. With the map
  turned, the sea runs along the foot of the desk and the hills along the top.
- Zoomed in to a station the picture fades towards plain ground: one of its pixels is
  128 m, which is too coarse to be worth showing at that scale. The backwaters round
  Ernakulam are still hinted at.
- The locator in the corner carries the same picture, so it is the shape of Kerala.
- The speckled wet ground east of Alappuzha is Kuttanad: the paddy land there really is
  below sea level, and the data says so.

## The far hills north of Ernakulam are real

The distant terrain in the 3D world was built when the railway ended at Ernakulam. North
of there it was a flat placeholder with a straight coast, and the sea south of Cape
Comorin was drawn as land. It is rebuilt for all three lines from the same survey, so the
real ranges should now stand inland of the line to Kozhikode. This is the far backdrop
only; the ground near the track was already real.

Seen so far in two places only, in the benchmark's views from source: at Shoranur the
ranges are there behind the station where there was one flat ridge, and at Kozhikode the
sea lies to the west. The rest of the northern line and the view south from Nagercoil
have not been looked at.

## Where the data comes from

NASA/USGS SRTM (the Shuttle Radar Topography Mission), public domain, the same source as
the rest of the game's terrain. Eight of the ten one-degree tiles were already here from
the Kozhikode work; two more (the Palakkad side) were downloaded for this. Details and
checksums are in the asset register.

## Measured

From the R85 package on this PC, the slot 5 ride at 4K, one minute, measured twice:
median frame 20.9 and 20.8 ms (48 fps), slowest 1% of frames 28.5 and 27.5 ms, 18 and 10
frames over 30 ms a minute (R84: 20.9 ms, 27.3 ms, 10). The first run had one frame of
368 ms that no earlier build has shown. In that frame the game itself did 3 ms of work
and the simulation none; the time was spent on the graphics card's side. It did not
happen in the second run, so it is recorded as a one-off, not explained. If you see a
single long freeze on a ride, that is worth telling me.

The four stations are as R84 (45 to 62 fps, each equal to its paused view), and
fast-forward asked for x16 reached x13.1, the best yet (R84 x11.7, R83 x12.7): that
figure moves by about one from run to run, so R84's dip was probably chance.

## What to test

1. **Open the desk (D)** and zoom out with the wheel until the whole railway shows. Is the
   ground readable but out of the way? Press Turn. Zoom into Ernakulam, Alappuzha and
   Shoranur: does the fade towards plain ground feel right, or would you rather keep more
   of the water at station scale?
2. **Ride north of Ernakulam** in daylight (Thrissur, Shoranur, towards Kozhikode) and
   look inland: hills in the distance where there were none. Anything floating, cut off
   or wrongly coloured at the edge of the detailed ground is worth a screenshot.
3. **Ride to Nagercoil** and look south: sea beyond the Cape, not land.
4. Everything listed for R84.
