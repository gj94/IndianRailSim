# R105: tree flicker gone, three kinds of hitch removed (5 December 2026)

Same railway and day as R104 (Kerala Round the Clock with terminal limits).

- **Trees no longer flicker as they change between billboard and model.** The old hand-over
  faded through the engine, which draws a fading tree with no depth: trees in the band drew
  over each other and blinked. Models now switch outright and each billboard appears over
  its own tree through a fine stipple, at about 150-175 m. Houses use the same hand-over.
  See `detail-hand-over.md`.
- **A 200-250 ms freeze beside some bridges is gone.** A speed board or signal near a bridge
  asked the terrain for a height on the main thread, which read the map tiles around it the
  first time. A worker now does that reading ahead of the train.
- **The stutter every ten seconds or so is gone.** Each 220 m the eight scenery builders all
  started at once and everything else ran two to five times slower for half a second
  (frames of 33-54 ms). Scenery well ahead is now built two at a time.
- **Distant hills** are made on a worker (they cost 30-60 ms on the main thread now and then).
- The first time you pass a place after a new build, the renderer may still stall once for
  300-400 ms while it compiles shaders for what it has not drawn before; the second time it
  does not (the game keeps its shader cache). The export now asks the engine to compile
  shaders at build time, but in this build's benchmark that made no measurable difference.
- Measured on your slot 5 save (V011, 4K): frames over 33 ms in a minute 36 -> 7, the
  longest game hitch 412 -> under 50 ms.

Groundwork from the other PC: Shoranur junction, the Palakkad Gap, Nilambur, Guruvayur and
the Ernakulam chord are in the data, all switched off. The railway and the day are unchanged
(re-made and compared call for call).

Known:
- At 4K with everything on, the graphics card needs 15-17 ms a frame, so on a 144 Hz
  screen frames arrive unevenly (two refreshes, then three). Graphics > 3D render scale 85%
  gives it room; variable refresh (G-Sync) on the screen hides it. Being worked on.
- Fast-forward x16 is about 10 fps (R104 about 12, measured back to back); its worst
  frames are the train sound, as before.
