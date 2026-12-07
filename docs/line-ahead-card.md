# The line ahead: the driver's card (1 December 2026)

The card under the toolbar used to say "Next stop", a station and a line of text. It is
now a small drawing of the line ahead, with the clock at its foot.

Code: `game/line_ahead.gd` reads the railway, `game/line_ahead_card.gd` decides what to
show (`plan`, tested without drawing) and draws it. `game/main.gd` asks four times a
second, with the journey facts it already gathered. Nothing in `sim/` changed.

## Reading it

The line runs down the card from the train (the blue dot, or a blue ring round the badge
when standing at a platform).

- **A badge on the line is the road the train takes** through that station; the number in
  it is the road's number. **The thin strokes beside it are the station's other platform
  roads**, laid out as the driver sees them: a stroke to the left of the badge is a road
  on the driver's left. So the drawing says both which platform and how many.
- **Yellow badge:** the train stops there. **Mint outline:** it runs through.
- **Broken outline:** the route is not set that far yet. For a stop it is the booked
  road; for a station run through it is the road expected. The line itself turns from
  solid to dashed at the same place.
- **The next stop** has the station's yellow nameboard, the distance, and the minutes to
  arrival.
- **Lateness is a colour.** The minutes, and the line from the train down to the next
  stop, are green when the train is on time or early, amber from one to five minutes
  down, red beyond that. A small figure beside the minutes says by how much ("+4",
  "−2"); it is left out within a minute of time. A red dot before it means the train is
  waiting on a signal or a dispatcher's hold, so the time is not a promise.
- **At a platform** the top of the card is the station's nameboard, one word (Boarding,
  Doors closing, Departs, Ready, Held) and a countdown.
- At most two stations run through are listed before the next stop; the rest are counted
  ("12 more"). The stop after next closes the list.
- Long names are shortened as the station boards shorten them (Jn, Tvm) before they are
  ever cut.

## Where the facts come from

- **The way ahead** is followed as the points lie for as long as the signals are off for
  this train. Past the first signal still at danger nothing is set, so from there the
  shortest way to the next booked stop is followed (the same distance table the journey
  estimate uses) and every row is marked as not set.
- **Platform roads** are the station's roads with a platform face
  (`platform_width > 0`), plus the train's own road if it has none: Kollam shows six of
  its twelve roads, Varkala three, or four for a train on its faceless down main.
- **Left and right** come from each road's surveyed offset across the line, mirrored for
  the direction of travel.
- **Lateness** is the estimated arrival (the figure the card always showed) against the
  booked arrival at the next stop.

What it costs: the track is followed once a second (about a millisecond for an express
60 km from its next stop, less for a stopping train) and at once when the train arrives
or leaves; the countdown and the lateness are refreshed four times a second; a frame with
nothing new to show costs three comparisons. The first version re-read the line four
times a second and rebuilt a long string every frame, and the packaged ride measured
46 fps against R85's 48: that is what this arrangement removes.

The stop after next is looked for along the track for a short way past the next stop
(150 pieces of track); if it is further than that it is taken from the timetable, on its
booked road.

## Known limits

- An expected road is a prediction. The dispatcher may put the train somewhere else, and
  the badge changes when the route is set.
- A station is listed once the train's way actually runs through one of its roads.
  Stations on the other line at a junction are never listed.
- The minutes are the existing estimate: free running at line speed, no allowance for
  checks ahead.
