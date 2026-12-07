# R108: the new lines' ground, a camera tied to the train, signals off the tracks (6 December 2026)

The day is unchanged: Kerala Round the Clock 445, the same sealed pack as R107. Saves from R107 load.

## Faults found playing R107
- **Walls and a flat sea-level plain beside the new lines are gone.** R106 and R107 were packed
  without the elevation of the Palakkad, Nilambur and Guruvayur lines: the land had no height
  and the railway's formation stood up from it as a wall. The elevation is in the package now,
  the pack audit refuses a build without it, and where elevation is ever missing the ground
  keeps the land's coarse height. See `map-edges.md`.
- **Starting on the new lines is quicker.** V016 at Coimbatore took about three minutes to load
  in R107, for the same reason (a tile there took 61 s to make instead of 10 s). From source it
  is ready in about 66 s. See `regional-loading.md`.
- **Signals no longer stand in a track.** 32 of 1,996 posts stood in or beside another track
  (Madukkarai, Lakkidi, Kanjikode and twelve more stations). A post now goes to the nearest
  clear place: the other side, or further out.

## Camera
- **A free camera tied to the train.** Press **G** from any train view: the camera starts where
  the view is and you fly it freely (right-drag looks, left-drag moves, Shift-drag up and down,
  wheel zooms). It rides with the train and turns with it through curves, so the place you chose
  stays. **G** again returns to the cab.
- **On a controller: press the left stick at a head-out view** to let the camera go from the
  window, and again to return to that window.

## Dispatcher
- **The desk opens on your own train and follows it**, not where the map was last left. Panning
  or choosing a station lets go as before.

## Known
- **Sharp turns in the track** between Kanjikode and Ettimadai and elsewhere: 96 places turn
  more than 3 degrees, 18 more than 10. It is in the layout's data and needs a re-made day; the
  list is in `track-kinks.md`.
- M101 still leaves Ernakulam Junction about 24 minutes late (its rake comes out of the yard
  after its booked time).
- Scenery tiles are missing in three small places (the Coimbatore end, the Nagercoil end,
  Nilambur depot); plain ground is drawn there.
