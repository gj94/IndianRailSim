# R63: Headlight Switch and Clean Approaches Past Ernakulam and Nagercoil

Fixes from the R62 playtest. Everything else is as in R62.

- **Headlights:** press **L** while in the train to switch the locomotive headlights
  off / dim / bright (the key had been lost when the controller bumpers were
  reworked; they were stuck on bright). The beam is also much stronger: a brighter,
  slightly wider main beam plus a wide, low flood that lights the rails and ballast
  just ahead. On foot, L is still the walking lamp. The beam now only faintly lights
  the night haze: before, the air just ahead of the lamp glowed as a white bloom in
  the middle of the cab view.
- **Terrain past Ernakulam and Nagercoil:** the 2 km approach tracks out to the
  portals ran beyond the mapped route, so the ground was never cut to them and
  stood up to 5 m above the rails. Terrain is now graded to every track beyond the
  mapped ends.

- **Night haze:** the far-distance fog at night is now near-black, the moon no
  longer lights a glow in it, and the sky tints it less. Before, a pale grey
  patch hung over the line wherever the view opened to the horizon.
- **Coach window light at night:** about 40% of the old brightness, reaching 3 m
  from the coach instead of 4.6, with soft edges and uneven windows (some
  curtained). Before, it read as long, bright, identical stencils.

- **White glow over other tracks at night:** a soft white halo hung over the
  neighbouring lines, came and went as the train moved, and never appeared on
  your own track. Cause: the small end faces of every concrete sleeper had
  broken texture coordinates, which made their lighting invalid (not-a-number);
  those pixels showed black but the bloom spread them into a white halo. Seen
  only from the side, so only on other tracks. Fixed in the sleeper mesh; your
  playtest save no longer shows it.

Known, not yet fixed: beyond Ernakulam a bridge deck sits beside the down line
instead of under it, and one set of overhead wires runs off across the grass.

## Try it
1. At night, drive K1 or a VB and press L: off, dim, bright. Can you now see the
   track ahead on bright, and is the white bloom in the middle of the view gone?
2. At night look down the line: is the pale haze over the tracks gone? Ride
   head-out: does the window light beside the coaches look natural now?
3. Drive or ride north out of Ernakulam and south out of Nagercoil to the portals:
   is the track clear of the ground now?
