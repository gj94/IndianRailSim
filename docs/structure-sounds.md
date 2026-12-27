# Bridges, crossings and what stands beside the line, heard (24 December 2026)

Before this a train sounded the same on ballast, on a girder bridge and through a level crossing;
only tunnels, a platform's walls (for a person on foot) and the crossing's own bell and horns were
heard. Nobody has listened to any of it yet: it was made and set by measurement. The approved
rolling, impact and squeal sounds are untouched, and none of this plays in "Approved track reference".

## What you hear

| Place | Sound |
|---|---|
| Open-deck steel girder | a dry, broad roar under every bogie on it, a hollow knock of the deck with each joint |
| Through truss | the same, thinner and harder; each post goes by the window |
| Ballasted concrete bridge, culvert | a dull rumble under 160 Hz: felt more than heard, a soft thud with each joint |
| Level crossing | the panels between the rails clatter for the 5 to 11 m of the deck, bogie by bogie |
| Under a road bridge | the train's own sound thrown back for the 8 to 30 m of it |
| A platform's face, its roof, a cutting's side, the posts of a truss, a train on the next track | the same, less, on the side it stands |

Beside the line you hear each bogie arrive on the bridge and leave it; aboard, the bridge begins
when *your* coach reaches it. Closed coaches and cabs get it through the floor (6 dB less).

## Where they are

`game/structure_field.gd` works out once a journey, on a worker (1.5 to 1.8 s), what each track
edge runs over and beside, from what is drawn:

- bridges and culverts: `geo.bridges` with the type `geographic_bridge_styles.gd` draws (277 girder,
  2 truss and 723 concrete stretches); level crossings: `level_crossing_view.gd` jobs (982 stretches);
- platforms and their sheds: `station_platform_bands.gd` (472 sheds);
- road bridges over the line: `data/terrain/road_overbridges.json`, 282 of them, from
  `tools/find_road_overbridges.py` (the scenery's roads against the rails, only bridge ways, at the
  drawn width). Run it again if roads or tracks change.

`deck_at(edge, s)` answers for a point; `under(snapshot)` for a whole train. The passing trains'
water reads the same field (`docs/wet-weather.md`, "Crossings and bridges").

## How it sounds

`game/structure_audio.gd`, one node a journey:

- **Beds**: a loop a kind and side, driven by the power sum of the bogies on it, on the rolling
  sound's own law (nearest bogie, distance, train level, the walls between). A bogie comes on over 3 m.
- **Strikes**: `platform_audio.gd` starts the deck's thud with the clack itself (same offset, same gains).
- **What is thrown back**: `reflect` dB on the track and wind layers of `listening_space.gd`; no echo and
  no ringing (the user found a metallic reverb wrong). On foot, a room only under the real shed.
- Mixer: "Bridges & crossings" in the Track group (`structures`); 0 to mute.
- Off for comparisons: `TRAIN_GAME_NO_STRUCTURE_SOUND=1`.

The sounds (`assets/sounds/structure/`) are noise shaped by `tools/audio-source/structure_sounds.py`:
no recordings. The strikes are decaying bands of noise, so nothing in them can ring.

## Levels

A-weighted, dB below full scale, the train at 90 km/h (`tools/capture_structures.gd`; ICF express,
listener at the middle of a 100 m bridge or in a coach crossing it). "Before" is the same train on ballast.

| Listener | Before | Girder | Concrete | Other |
|---|---|---|---|---|
| Beside the line, 4 m from the rail | -27.6 | -22.6 (+5.0) | -26.3 (+1.3; +6 unweighted) | truss -21.4 (+6.3), crossing -25.9 (+1.7) |
| On the crossing or the bridge itself, 2 m | -25.7 | -20.2 (+5.5) | -24.2 (+1.5) | crossing -23.3 (+2.2) |
| Head out, middle coach | -26.9 | -24.0 (+2.9) | -26.3 (+0.6) | under a road bridge +2 to +3 for 0.4 s |
| Head out, last coach | -26.9 | -23.9 (+3.0) | | |
| Open window | -27.1 | -24.8 (+2.3) | -26.6 (+0.5) | |
| AC coach | -32.8 | -30.8 (+2.0) | -32.3 (+0.5) | |
| Locomotive cab | -28.0 | -25.5 (+2.5) | -27.5 (+0.5) | |
| Beside, 30 km/h | -36.0 | -33.0 (+3.0) | | |
| Beside, Vande Bharat, 110 km/h | -27.3 | -22.3 (+5.0) | | |

Open-deck steel is reported 5 to 15 dB louder than ballast beside the line; this stays at the low end,
so that the master limiter (-0.8 dB) is hardly touched: standing 2 m from a train on a girder, 2 ms
of a whole pass would go over it and it takes at most .8 dB off those moments. The crossing was 2 dB
louder at first and reached the limiter by itself in a real journey at 2 m (24 Dec 2026). In a real journey (S016
over the Perumon girder at 84 km/h, head out) the roar began and ended with the coach it was heard from.

Cost on the main thread in a real journey beside the Perumon girder: .02 ms a frame with no train near,
about .2 with one express on the bridge, about .35 with two; finding where the bridges are takes under
2 s on a worker thread once a journey.

## To adjust by ear

All in `game/structure_audio.gd`: `DECK_DB` (girder, truss, concrete, crossing), `STRIKE_DB` (the
joint's thud), `CLOSED_DB` (closed coach or cab), `BACK_DB` (road bridge, platform face, roof,
cutting, train alongside, truss post). A bridge is heard only as far as the train is (40 to 70 m, the
user's rule); a real girder roar carries much farther.

## Checks and tools

- `tests/test_structure_sound.gd`: what is where, the first and the last coach, the crossing, the
  mixer, the reference, the cost.
- `tools/capture_structures.gd`: any deck, view, coach, speed and stock, headless, to WAVs (`--off` for before).
- `tools/record_dev_sound.gd` writes the decks' levels and the kilometre of a real journey beside its WAVs.
