# R134 - the whole map runs, and the country looks like Kerala (28 December 2026, local)

Everything in R133 (`docs/r133-release-notes.md`), with the changes below.

**Saved games from before R134 do not load:** the timetable is a new one.

## A timetable for the whole map
- **582 trains** on every line of the map, with services to Madurai, Dindigul and Pollachi (`docs/whole-map/`).
- Station announcements for all of them: 1,796 new recordings, every train's number and name (`docs/station-announcements.md`).
- Not in this timetable: the older diesels (WDM3A, WDM3D, WDP4), the DEMU and the Vistadome coaches. A larger one is being made.

## Scenery from real data
- **Houses, flats, shops and offices** stand where they are mapped, at their measured heights, along every line. Lit room by room at night, a lamp at the door, shops with depth and their own boards.
- **Trees:** coconut, areca, mango, jackfruit, neem, rubber, banana, bamboo and more, made for this game and placed from mapped trees and heights.
- **The ground beside the line** is grown over as it is in Kerala: creepers, weeds and grass, red laterite where it is bare; drier and yellower in Tamil Nadu. Rice stands in rows.
- **Walls** between the line and the houses, plastered, laterite or concrete, stained by the monsoon; fences on posts in the dry country.
- **Bridges and flyovers** end on banks held by walls, and masts on bridges stand on brackets. Paths no longer run along the rails as bridges. 304 overhead posts no longer stand in a road.

## Headlights
- Each locomotive's light sits at its own lamps and has the railway's own reach (3.2 lux at 305 m, from the Indian rules), a narrow beam with a wide, weak light on the ground close by. Dimmed for an oncoming train as before.

## Rain
- Crowns turn dark green in a storm, no longer nearly black.
- The drain beside the line is a soft, dry ditch in fair weather and carries brown water in rain.
- Posts, signal masts, boards, level crossings, lamps, buffer stops, bridge paint, tunnel brick and yard stock now get wet too; before, they stayed dry in a storm.
- Bus windows no longer turn white in rain, nor the pools on a road.
- Light rain now wets the ground slowly and leaves no flood; before, it left as much water as heavy rain.

## Also
- The game could crash at its start, or run on slow code for the whole session, when two of its threads asked for the native library at once. Mended.
- Changing ends at a stand gave a script error in the rolling sound. Mended.
- No slit of sky over the brick of the tunnel mouths.

## Known
- The Amrit Bharat trains (M096 for one) still have the old, simple cab.
- A near tree with the sun behind it is still very dark.
- 261 overhead posts still stand in a road, most of them where the road crosses the line.
- The names of far-off places in the announcements were not checked by a native speaker.
- **Bridges and flyovers** are still too thin, some with odd angles, and roads have sharp bends and steps: being remade for the next build.

## To playtest
1. **The new lines:** Madurai and Dindigul in the evening, Pollachi by day. Smooth? Do trains keep moving?
2. **The view from the cab** in Kerala and then in Tamil Nadu: does it look like the real line? What looks wrong first?
3. **Headlights at night:** a WAP7, a MEMU and a Vande Bharat. Bright enough, far enough? Dim it, and meet an oncoming train.
4. **Announcements:** the Tamil and Hindi names of the new trains.
5. **A storm** through open country and at a station: puddles, wet platforms, the trees.
6. **Frame rate** at 4K High near Lakkiti in the morning (V005), at Ernakulam and at Madurai.
