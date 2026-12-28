# Ideas after R133 (27 December 2026)

The user: "new suggestions for our game incl Graphics fidelity and non gameplay related. Things like station masters, a more
detailed pax mode where you can buy tickets, wait for trains". Two agents read the game, its pictures and the web and
proposed; nothing here is agreed or begun. Sizes: S a day of agent work or less, M, L. Costs are estimates unless "measured".

## Life on the railway
Already there: station staff with flags and lamps, porters, sellers, the guard's and the assistant's flags, calls and coach talk,
announcements, boarding any standing train, seats, a logbook for drives. Missing: nobody takes notice of the player, and a
ride has no purpose, ticket or memory.

| | Idea | Size | Stands on | Risk |
|---|---|---|---|---|
| L1 | **A trip with a ticket**: where to, ticket, wait (doze), your coach and seat, get down, keep the stub | first slice S, all M | `on_foot.gd:109`, `platform_walk.gd:95`, `coach_directory.gd:101` | the simulation may seat somebody in your place; the crowd already hides them (`passenger_crowd.gd:77`) |
| L2 | **"Right away"**: guard's green and whistle, you answer; the assistant calls signals; you acknowledge the station master's flag | M | `train_life.gd:733`, `life_sound.gd:630` | nagging: an assist with "voice only" and "off"; never holds the train |
| L3 | **Travel book**: rides, sightings, photographs, 137 stations with trains | S, then M | `journey_book.gd:72` throws rides away today | saving a picture reads back from the card: only behind a pause |
| L4 | **Coach boards and voice that fit the train** (now fixed numbers) | S-M | `station_furniture.gd:184`, `station_announcements.gd` | order after a reversal (Shoranur) |
| L5 | **Captions, larger text, signal names** | S / M | announcement queue, driver's strip | pages laid out for 1600x900 |
| L6 | **Short trips with connections** to catch or miss (M037 to L223 at Thrissur) | M, after L1 | `drive_finder.gd`, `drive_goals.gd` | long waits need the doze |
| L7 | **Walk the whole station**: across the island S, footbridge M, booking hall and waiting room L | L | `platform_navigation.gd:120` holds you to one face | stairs, streaming; start with three stations |
| L8 | **Life in the coach**: examiner, tea through the window, a talkative neighbour | M | aisle sounds, seated people | people through each other |
| L9 | **"What is that?"**: point at a signal, board, bridge for two sentences | S / M | board pointing | wrong facts: a source for each |
| L10 | **Home shows the railway now** | S | `launch_home.gd`, Explore by time | must not slow Home |
| L11 | **Station master for an hour** | L | dispatcher's desk; **probably needs sim/** (sparing one station from auto dispatch), then a reseal | your mistakes delay everyone |
| L12 | **The regulars**: invented commuters who remember you | M | figures, voices | the writing; a Malayalam speaker should approve |

First slice of L1: Home "Take a trip" -> ticket card -> on the platform, doze to five minutes before -> right coach and seat -> stub in the
travel book. No new model, no new walking area, nothing sealed; the ticket is an optional field of the save. Missing the train or riding past offers the
next one and never ends the trip.

Rejected: money, hunger and fatigue meters; more passengers or a train held for the player (changes the day); the real booking app, fares as
fact, branded food; station recordings with unclear rights; going into town by bus.

## How it looks
| | Idea | Size | Frame / card memory | Notes |
|---|---|---|---|---|
| G1 | **A coconut palm that looks like one**, 3-4 kinds | M | 0 to -0.5 ms, +20-40 MB | `kerala-canopy.md` "Not done" names it; leaflets must not shimmer |
| G2 | **A closed green verge** in place of lawn and tufts | M | +0.4-1.0 ms | `verge_growth.gd`; test on V011, head out |
| G3 | **Real houses and trees**, Ernakulam first (now 40.6 of about 1,300 km) | M a stretch | +2.7 ms at the dearest place near Kollam (measured, 1440p), +0.25 GB | downloads need a yes: 1.2-1.8 GB of buildings, canopy tiles; CC BY 4.0. After G1 |
| G4 | **Clouds with bodies that drift**, shadows over fields | M | +0.2-0.5 ms | `day_night_sky.gdshader`; the sky lights the world: gradual |
| G5 | **Eyes that adapt**: cab, coach, tunnel, dusk | S | 0 | exposure fixed at 1.0 (`world_view.gd:185`); set from what the game knows, half a stop |
| G6 | **Photo mode** | S | none in play | with L3 |
| G7 | **Windows that mirror the inside at night** | M | +0.05-0.2 ms | baked per class; with the rain on the glass |
| G8 | **Malayalam shop boards** S; open shops, better road vehicles M | S / M | +0.1-0.3 ms | `kerala_towns.gd:319`, `road_vehicles.gd:5` |
| G9 | **Water's edge** and mirrored boats | M | +0.2-0.5 ms | |
| G10 | **True fronts for six big stations** | L | +0.1 ms | photographs, a chosen year |
| G11 | **HDR output** | S-M | +0.1-0.3 ms | only with an HDR screen |
| G12 | **Towns glow on the night sky** | S | 0 | |

Rejected: DLSS and path tracing (need a fork of the engine), screen-space reflections (tried twice), a full mirror pass for water, area lights in coaches.
Yardstick: the 68 frames of a real journey in `.local/scenery-agents/reference/frames` (private, never committed).

## The lead's order
1. L1 first slice with L3's ride page. 2. G1, then G2. 3. L2. Small ones beside them: G5, G6, L4. Then G3 for Ernakulam.

## Sources for scenery as it really is (27 December 2026)
The user: "as true to life scenery as possible. It's okay if game size goes up." Looked up the same day; nothing downloaded.

| What | Source | Licence | State |
|---|---|---|---|
| Every house: place, size, heading | Google Open Buildings v3 | CC BY 4.0 | in use for 40.6 km; 2-3 more tiles of 400-600 MB for all of Kerala |
| Trees: where, how tall | WRI and Meta canopy map v2, about 1.2 m | CC BY 4.0 | in use for 40.6 km; 30 more tiles, about 5 GB |
| Storeys | Open Buildings 2.5D Temporal: height of what stands, 4 m effective, about 1.5 m mean error, to 2023 | CC BY 4.0 | new; would replace our guess. Size of the download not known |
| Coconut groves | Descals 2023, closed coconut canopy, 20 m (Zenodo 8128183) | CC BY 4.0 (its record) | new; 48 MB for the world. Scattered palms are not in it |
| Colour of the land by season, paddy, bare ground | Sentinel-2, 10 m | free with credit (from memory, terms page not read) | new; too coarse to be the ground near the line |
| Ground without trees and houses | FABDEM, 30 m | non-commercial, share-alike; its own page not read | new; heights are in the sealed route data, so only as a drawn ground, with care |
| Shop and place names | Overture places | CDLA permissive / Apache, by record | what it has in Kerala is not checked; real businesses' names: a decision for the user |
| Fronts of stations | Wikimedia Commons: photos within 1.5 km, of them named for a railway: Ernakulam 322 / 21, Thiruvananthapuram 500 / 45, Kottayam 351 / 6, Kollam 116 / 8, Palakkad 46 / 21, Shoranur 68 / 16, Kozhikode 438 / 16, Madurai 465 / 8 | each its own, mostly share-alike | to look at while modelling, never as textures |
| Street and trackside photographs | Mapillary | CC BY-SA, may differ by picture | needs an account of the user's; cover along the line not checked |

**Not usable:** Google's 3D cities and Street View (their terms forbid keeping, extracting or offline use).
**In no source:** wall and roof colours, fences, gardens, what a house looks like. Those stay drawn after photographs.
