# R106: the whole map and a 448-service day; outside views as fast as the cab (5 December 2026)

## The railway and the day
- **Five more lines are open:** Shoranur to Palakkad and on through the Walayar ghat to
  Coimbatore, the Nilambur branch, the Guruvayur branch, the chord past Shoranur (Thrissur side
  to Palakkad without calling at Shoranur) and the chord at Ernakulam (Ernakulam Town to the
  Kottayam line without Ernakulam Junction). See `new-day.md`.
- **Kerala Round the Clock now has 448 services** (356 before): 74 on the new routes (42 on the
  Palakkad line, 16 each to Nilambur Road and Guruvayur), 18 more on the lines there were.
  93 of the old services moved, most by 5-15 minutes; K1 now leaves at 06:50.
- **Twelve services reverse at a station and carry on** (eight at Shoranur, four at Ernakulam
  Junction). When you drive one, the game tells you on arriving: change ends with **R**, then
  leave. Under the AI it turns by itself. See `reversing.md`.
- The dispatcher's map shows and names the new lines; Home's journey list has the new services.

## From the night of 5 December (first build with it)
- **AI trains whistle** by Indian Railways practice at level crossings, stations and tunnels.
  Your own train stays silent when you drive. See `horn-practice.md`.
- **Night:** the headlight lights the track and leaves the trees dark; tail lamps; an oncoming
  train shows from far off; signals keep their colour; stations show as a row of lights; towns
  have street-light points and windows lit room by room. See `night.md`.
- **Lineside:** culverts, compound walls and fences, sleeper stacks and released rails, relay
  huts at crossings; rank grass with a worn path beside the ballast; fuller palm crowns.
- **Frames arrive more evenly:** the scenery streamer no longer makes the main thread wait for
  the renderer every frame.

## Hitches fixed in this build (found with the new benchmark)
- **Train models no longer stall the picture as they are put together.** A coach took about
  100 ms; it takes about 2. Starting a journey at a busy station no longer runs at 7 frames a
  second for the first seconds, and a train coming into view no longer costs a hitch.
- **Outside views are as fast as the cab.** With your head out at a busy station the game spent
  9-11 ms a frame on train sound control and 7 ms on moving the trains; now 4 and 3. Nothing
  heard or seen was changed: the sound is proven identical by a test of everything handed to
  the mixer, the trains' poses by a replay.
- **The stutter every ten to thirty seconds on the busier day is gone.** The dispatcher's
  planning took 20-65 ms in one step now and then; the same decisions now take a few ms (the
  whole day replays identically).
- Measured at 4K with your graphics, the new benchmark's arrival, before and after:
  cab 16.7 -> 14.2 ms a frame, head out 24.0 -> 14.2, looking back 24.4 -> 13.6; the slowest
  1% of frames 36-42 -> 27 ms. V011's first three and a half minutes: no frame over 50 ms, as
  in R105, on the busier day.

## The benchmark
"Benchmark this PC" is now an arrival: the game rides a superfast into Thiruvananthapuram
Central at 08:53 past four standing trains with the AI driving, first from the cab, then with
your head out, then turned to look back along the train as it stops; then x8 and x16. "Run
the arrival only" leaves the fast-forward out. See `performance.md`.

## Known
- **Longer waits than before on the line north of Ernakulam:** a local can stand up to an hour
  for overtakes at Aluva or Angamaly (33 minutes was the longest before), and trains wait up to
  44 minutes at Ernakulam D cabin for the single leg into the Junction.
- Eight trains that start at Ernakulam Junction leave up to ten minutes late: their rakes come
  out of a full yard after the booked time.
- The new lines have no level crossings yet; kilometre posts there may count from the wrong
  place; the ghat's forest and elephant works are not drawn; east of Walayar the country still
  looks like the coast.
- The first time the renderer meets something new after a build it can still freeze once
  (0.2-1.6 s seen) while it compiles shaders; the second time it does not.
- The very first frame after loading takes about 80 ms.
- At 4K with everything on the graphics card needs 12-17 ms a frame, so on a 144 Hz screen
  frames arrive two refreshes, then three. 3D render scale 85% or G-Sync hides it.
- Fast-forward x16 is still limited by the simulation and the train sound.
