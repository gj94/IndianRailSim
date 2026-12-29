# R137 - a day of 733 trains, stations walked from end to end, clouds that drift (29 December 2026, local)

Everything in R136 (`docs/r136-release-notes.md`), with the changes below. Saved games from R134, R135 and R136 load; older ones do not.

## The new day: Kerala & Tamil Nadu 733
- **733 services** in place of 582: 26 Vande Bharats, 190 superfasts, 236 mails and 281 locals at 193 stations (`docs/whole-map/services.md`).
- **The orange Vande Bharat** with 16 cars runs four services, the Kasaragod and Mangaluru pairs: V001, V010, V023, V024 (`docs/vb-orange.md`). The one with 8 cars can be had in a custom service.
- **WAG-9 and WAG-12B** run as light engines, with their working cabs (`docs/light-engines.md`).
- **The stop once a second is gone:** while a train waited for a free yard road the game stood still for up to half a second in every second (06:29, 08:26, 12:20, 15:06 and 18:10 of the old day).
- **1,172 new announcements** for the new trains, in Malayalam, Tamil, Hindi and English.
- A saved game of R134 to R136 goes on with its own 582 trains; start a new day for the new ones.

## Play a custom service
- **Journeys, Custom service** (`docs/custom-service.md`): choose one of 21 trains, put the stops in order, set times, type and priority, and run it as one more train of the day, to drive or to ride.
- **A quick check after every change:** are the stops connected in this order, can the times be kept with every signal green, is the start platform free, does the train fit. A time that is too early moves to the earliest that can be kept; a taken platform comes with another time and other platforms to choose from.
- Other trains on the way are not checked: the dispatcher sorts that out. Your services are kept under My services; saving, Continue and Restart work as for any other.
- The station announces it as "a special train", in all four languages.

## On foot
- **Every station can be walked from end to end** (`docs/walking.md`): each platform from ramp to ramp, an island from edge to edge, the footbridge by its stairs, and out through a gate beside the building to the front. All 199 stations were walked by a program; Viranialur and Virudhunagar have no building of ours, so no front.
- **The 37 halts with nothing between their platforms:** 16 got a footbridge, 21 a foot crossing with boards. For 30 of them it is a guess (an express stops: a bridge); the lists are in `docs/walking.md`.
- At a foot crossing a warning comes when a train is due within 25 seconds; with less than 12 nobody steps onto the track.
- Boards at the foot crossings, gates and platform ends speak Tamil in Tamil Nadu, Malayalam elsewhere, and English.
- A game saved on a bridge or in front of the station loads on the nearest platform.
- Nobody can step off the side of a stair into the air any more (Thiruvananthapuram, the entrance steps).
- 12 houses of the map that stood in footbridges are gone.
- Lamps on the footbridges, under them, at the foot crossings and along the ways out; no mast stands in a bridge any more.
- Getting up from a seat no longer stands still for a tenth of a second.

## Stations
- **About 90 kinds of things of real platforms** stand where they belong: book and tea stalls, enquiry windows, weighing machines, taps, seats, benches, barrows, wheelchairs, bins, parcels (`docs/station-life.md`). The floor runs up to the building's wall.
- **Walls** carry about 4,600 fare tables, notices, name plates, switchboards and pipes, in the language of the place.
- **People** sit on benches and on the floor, stand at stalls and taps, and a sweeper walks the platform. Whoever gets off walks round pillars and others, and nobody disappears in front of you any more.
- **Outer platforms are wider**, 178 stations, with grey stained paving, trees in round seats and benches. Many widths are guesses (`docs/platform-width.md`).
- **The stairs of covered footbridges are no longer black** by day, and lamps stand in front of 104 station buildings that had none.
- **By day one can see under the roofs:** daylight comes back from the floor and the sunlit edge. No black foot under walls and doors, no pale band at their top.
- **Platform roofs from below:** three kinds of steelwork, coloured roofs at six stations. In the evening the lamps light the whole platform in towns; halts keep their pools of light.

## Smoother
- **Shoranur, 20:00, heavy rain: 9.7 ms a frame instead of 17.1** (from source, 1600x900). The game looked at all 2,350 people of an express in every frame; lamps drew their shadows again although nothing moved; road works asked for all trains five times a second.
- **The autosave no longer holds the picture:** every five minutes the game stood still for about 0.1 to 0.2 seconds; now that frame takes 33 to 38 ms (1440p, heavy rain). 760 saves compared with the old way: no difference.
- Two short halts: one of 26 ms a few seconds into a journey is gone; when a Vande Bharat met its first other train the picture could stand for 0.4 s (a blower sound read from disk in the middle of a frame), now 0.03 to 0.06 s.

## The coach at night
- **Night windows mirror the coach:** its seats, lamps, berths and people stand in the dark glass, fainter where a town or a station lights the world outside (`docs/window-mirrors.md`). It costs 0.2 to 0.4 ms a frame (measured from source, 1080p).
- The ceiling lamps of the LHB coaches glow along the whole coach.
- **By day the glass of AC coaches is dark** from outside and mirrors the sky, with the people faint behind it, near and far alike. Sleeper and general coaches keep their open windows.
- **Humsafar, Tejas, Garib Rath, Vistadome, Amrit Bharat, MEMU and the like:** at dusk and at night one sees into the lit coach instead of bright white panes, and they have glass on both sides; the left side had none from outside.

## Rain at the windows
- **Drops stand, run and streak over the coach windows**, down at a stand and backwards at speed; in the sleeper they hang from the window bars and fall.
- Half the windows of Tejas, Humsafar, Garib Rath, Vistadome, MEMU and DEMU never had rain; now all have.
- Nobody's face fills the picture from the seat beside you.

## Sky and light
- **Clouds with bodies** drift with the wind, grow and dissolve, take the colour of the low sun, and throw shadows that cross fields and track.
- **Eyes that adapt:** dark on going into a tunnel, clearer after some seconds, back at once outside; a little more to see at dawn and dusk. The nights are as dark as before.
- **The headlight lights a tunnel by day**, and the lamps of cab and coaches come up in it.
- **Towns glow** faintly on the night sky by their size, more under closed cloud and in rain.

- **Morning mist** lies over fields and water and lifts with the sun.
- An AC coach is no longer dark by day; the lamps of a coach light the berths below them.

## Beside the track
- **Water hyacinth** has new plants, in mats with open water between them.
- **The plants no longer repeat:** twelve kinds in 76 dresses, in groups that change along the line. No signal, board or gate is hidden.
- A red cutting no longer shows a checked pattern: its layers wander and its stains come only in places.
- The sleepers far ahead no longer light up as a bright slab in the headlight.

## Roads
- 15 more level crossing gates of the map; no road lies under water; fewer steps, and roads under bridges have their depth.

## Also
- The orange Vande Bharat wears its real paint near and far, and has white walls inside.
- **Signs in the coaches can be read:** 40 in the LHB coaches were backwards (WC, the class over the doors), 112 in Amrit Bharat, Humsafar, Garib Rath, Tejas, MEMU and others faced the wall (EXIT, berth numbers), 31 in ICF coaches read from one side only.
- **The Hindi on the trains is written right:** the noses of EMU, MEMU and DEMU had nine empty boxes where भारतीय रेल belongs, and on 14 coaches and locomotives (Amrit Bharat, Humsafar, Tejas, Garib Rath and others) the vowel signs stood in the wrong place.
- The platform panel on foot no longer causes a short hitch every half minute.
- No platform roof hangs over the next track any more (nine islands, Madurai the most).
- One could walk through the yellow nameboards; now their legs stand in the way. No bench or column stands over the rails where an island narrows (Vanchi Maniyachchi, Madurai).
- **The camera outside a train** stands beside it whichever way the line runs, and turns with it on a curve. On some stretches it stood inside the next coach.
- In the service browser a light engine no longer offers a ride or counts passenger calls.

## Known
- **Custom service:** after its last stop a train may stand at the platform for a long time where the nearest yard is far away.
- Buildings have no inside: booking halls stay closed.
- The footbridge or crossing at the 30 halts above is a guess.
- At 02:30 the platforms are still too busy.
- 26 words of the new announcements (Malayalam, Hindi, Tamil) have been heard by nobody who speaks the language.
- A busy platform costs more than in R136: Ernakulam in heavy rain 18.3 ms a frame instead of 16.6 (4K, High); on the line 0 to 1 ms more.
- When a train enters the railway one frame can take about 40 ms (the simulation's; with the timetable PC).
