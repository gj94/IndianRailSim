# R104: fewer hitches, lighter autosaves (4 December 2026)

Same railway and day as R103 (Kerala Round the Clock with terminal limits).

- **Autosave stutter cut.** An autosave copied every train each time, and trains that had
  finished their run keep all their passenger records: late in the day a save froze the game
  for up to half a second. Trains that are not running now reuse their last copy (checked
  field by field): about 110 ms at 20:00 instead of 340-520, 70-90 ms at 08:00 instead of
  110-160 (measured on a source build; the packaged game is faster).
- **Sound hitch over runs of joints gone.** Crossing a cluster of joints at speed cost
  20-60 ms frames for half a second; now under 20 ms. What you hear is unchanged.
- **A lost clack restored:** a joint hit again after a pause (a slow train) could play nothing.
- Shader compiles the first time something appears still cost a frame or two each, once:
  the game keeps its shader cache, so a stretch driven before does not hitch again.
- Groundwork from the other PC for more lines (no new line yet; the railway is unchanged,
  proven by replay).

Known: fast-forward x16 is about 12 fps (as R101); R102's faster x16 was the arrangement that crashed.
