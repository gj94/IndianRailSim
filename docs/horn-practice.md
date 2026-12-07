# Horn practice for AI-driven trains (5 December 2026)

The user asked: "We can also make AI follow horn practices by IR such as level
crossings and stations." Every train the AI drives (all the other trains, and yours
while the AI drives it) now sounds its horn where an Indian Railways loco pilot
would. Your own horn (H, pad B) stays yours: nothing is sounded for your train
while you drive it.

Code: `game/horn_practice.gd` decides (tested without rendering in
`tests/test_horn_practice.gd`); `game/traffic_presentation.gd` plays the blasts on
the train's existing horn. Nothing under `sim/` changed: the practice reads the
railway and writes nothing into it, is not saved, and the operating day is the
same day.

## The rule book and the practice

### What the rules say

- **GR 4.50, sounding of engine whistle** (General Rules for Indian Railways, Open
  Lines, 1976, with correction slips; Southern Railway's G&SR Chapter IV). The loco
  pilot shall sound the whistle according to the prescribed code, among other
  occasions before putting an engine in motion, when entering a tunnel and when
  approaching a level crossing; the code itself is set by special instructions,
  i.e. the zone's Subsidiary Rule.
- **SR 4.50, the whistle code** (Southern Railway: Kerala is Southern Railway's
  Thiruvananthapuram and Palakkad divisions). Short `o`, long `—`. The entries that
  matter for running trains:
  - `o` one short: ready to start (to an assisting engine), assistance not needed.
  - `oo` two short: calling for the guard's signal.
  - `—o` one long, one short: guard to release brakes, before starting.
  - `ooo`, `oooo`, `——oo`, `o—o`, `—oo`, `———`, `—o—o`, `oo—`: brakes, accidents,
    calling the guard, signal defects, train parting, alarm chain: emergencies and
    defects, not ordinary running.
  - **Intermittent or continuous whistle**: approaching a level crossing; passing
    through a tunnel, an area of restricted visibility, curves, cuttings, an accident
    site; **when running through a station**; approaching a stop signal at "On" or
    when fog or storm obstructs the view of signals; **when detained at a stop
    signal**.
  - Frequent short blasts: apprehension of danger (people or cattle on the line).
  - SR 4.50(ii)(1): loco pilots shall constantly whistle when approaching and
    entering tunnels, curves and cuttings where the view ahead is obstructed.
- **Whistle boards** (Indian Railways Permanent Way Manual, level crossings,
  "whistle indicator"; Railway Board letter of 2016 on loco pilots not whistling at
  curves, cuttings and level crossings):
  - A **W/L board** ("whistle, level crossing"; bilingual, the Hindi सी/फा) stands
    **600 m** before an unmanned crossing, and before a manned crossing where the
    road user's view of the line is not clear for 600 m; 350 m on a single line
    with good visibility. A **W board** (whistle) stands before curves and cuttings
    with a poor view.
  - Two boards, each 600 mm square, yellow with "W/L" in black, 2100 mm above rail
    level on a post banded black and white in 300 mm bands; not lit at night.
  - The driver whistles **continuously** (IRPWM) or **with intermittent long
    blasts** (SR 4.50, manned crossings) from the board until the engine has passed
    the crossing. Some zones add an RW/L board nearer the crossing: intermittent
    whistle from W/L to RW/L, continuous from there.

### What drivers actually do (and what was chosen)

- **Level crossings.** In practice it is a series of long blasts from the W/L board,
  the last one as the engine nears the gate; in Kerala, where crossings come every
  few hundred metres, the horn is nearly continuous. Chosen: **three long blasts**,
  at the board, 300 m before the crossing (when the board is far enough out for
  it), and 80 m before it. The board's distance is the mapped board's on the
  approach side (`data/terrain/level_crossings.json`: 296 of 299 crossings have
  boards, mostly at 600 m, some at 250-500 m), otherwise 600 m. The same for
  manned and unmanned: Kerala's crossings are all manned now, and the boards are
  mapped at every one.
- **Running through a station without stopping.** The code says intermittent or
  continuous whistle; practice is a long horn on the approach and another as the
  engine runs along the platform, to warn people on and near the platform edge.
  Chosen: **three long blasts**, 500 m and 250 m before the station's centre and at
  the centre; not below 10 km/h.
- **Arriving to stop.** Not in the rule book. In practice MEMUs and passenger trains
  usually give one blast entering the platform. Chosen: **one long blast** 350 m
  before the station's centre (about where the platform begins), only above
  15 km/h (a train creeping in under caution is quiet).
- **Before starting.** Left to the simulation: the AI's two departure calls
  (`sim/departure_cues.gd`, played by `game/engine_audio.gd`), with traction
  released only after them. The practice never doubles them: anything due while
  they sound waits until they have finished.
- **Tunnels.** "Constantly whistle when approaching and entering". Chosen: **two
  long blasts**, 250 m before the portal (where a W board would stand) and entering
  it. The map has six tunnels (`data/terrain/tunnels.json`), all on the line south
  of Thiruvananthapuram, from Nemom towards Nagercoil.
- **Curves and cuttings.** The rule wants a whistle where the view is obstructed,
  behind W boards. The map has no W boards and no list of blind curves, so none is
  sounded: drivers on the coast line rarely whistle for curves in practice.
- **Held at a signal.** The code still lists it, but with walkie-talkies and the
  control phone it is now heard mostly from a train held long at an outer signal.
  Chosen: **one long blast** after a train has stood **two minutes** at a signal out
  in the section (not at a booked call, not on a platform road), once a hold.
- **People or cattle near the line.** Frequent short blasts. The game has no
  trespassers or cattle on the line, so this is not sounded.
- **Trains meeting.** No rule; IR drivers do not exchange horns as a habit. Not
  sounded: each train sounds only for its own crossings and stations, so two
  trains converging on one crossing each whistle for it, as they really do.
- **Night.** The rules are the same at night (there are no quiet zones on IR) and
  drivers whistle for crossings all night. Nothing changes at night.

## How it decides

- **Where things are.** Level crossings and tunnels are read once from the map files
  (on a worker thread, as a journey starts) and kept sorted by chainage. Stations
  are the world's (`world.stations`, chainage `s`). Every track piece carries its
  chainage, so a piece of track knows which crossings, stations and tunnel portals
  lie along it; a crossing is taken only if its mapped point lies within 45 m of
  the track walked (not a road crossing a parallel line).
- **The way ahead.** For each heard train the way ahead is followed as the points
  lie, 1.4 km on, and every blast is laid out as an odometer reading. A walk is done
  when the head moves onto another piece of track, when the call being made for
  changes, after 400 m, or when the train is first heard; at most one walk a poll.
  Between walks a poll compares the odometer with the next blast's place.
- **Slow trains.** Crossings are whistled for at any speed on the move; a train
  standing on its place waits to move off. Station blasts are left out below their
  speed (10 km/h through, 15 km/h arriving).
- **A crossing just beyond the stop** being made for is not whistled for while
  running in to the stop: one blast on moving off again, after the departure calls.
- **Crossings close together.** Blasts of one train stay at least 2.4 s apart (the
  recorded blast is 1.9 s): one due sooner waits, and is dropped if it would sound
  more than 4 s late. Close crossings so give the near-continuous horn heard in
  Kerala, never overlapping restarts.
- **First heard inside the board.** Places already passed are not sounded late; a
  crossing seen first with all its blast places behind gets one blast at once.
- **A time skip or a jump** leaves blasts far behind: dropped, never played late.
- **Saved games.** Nothing is saved; after a load the practice starts afresh.

## Playing it

`game/traffic_presentation.gd` polls the practice ten times a second for the trains
that have sound (within 3.2 km) and are within 650 m of the ear (refreshed every
0.4 s; the horn itself carries 600 m, `engine_audio.gd` `HORN_RANGE`). A due blast
is `platform_audio.horn()`, exactly your H key's horn: the same recording
(`assets/sounds/horn_1.ogg`), the same player on the leading cab, the same
`TrainHorn` channel and slider, distance and direction as before. It is never
called for a train that is not automatic, and the engine already stops a timed
horn when the player takes over. One blast is one `play()` (with the reparent the
horn always does); nothing is called while nothing sounds. The horn itself sounds
exactly as before.

## Cost

Measured with the shipped day (`tools/probe_horn_practice.gd`, every one of 70
active trains treated as heard, the worst case): a walk of the way ahead
0.08 ms (median) to 0.23 ms (worst); a poll of all 70 trains 0.6-1.0 ms mean, so
about 10-15 µs a train. In play only the trains within 650 m are looked at (one
to a few), ten times a second, with at most one walk a poll. In the game (`tools/check_horn_practice.gd`): 44-100 µs a poll,
worst 0.37 ms, 3-21 µs a frame averaged.

The dear part is the horn's own start, about 0.65 ms a blast: the recording is Ogg
Vorbis and every `play()` sets up a decoder (`instantiate_playback()` alone measured
640-690 µs). The departure calls and the H key pay the same. Due blasts are therefore
queued and started one a frame, never in a frame that polls, and the player is not
moved when it already hangs on the driving cab. Storing the horn as WAV (the decoded
recording, the same to the ear) would take that cost out of every horn.

## Whistle boards at the lineside

The W/L boards are drawn: `game/level_crossing_view.gd` `build_whistle_board()`
builds a yellow board with "W/L" on a black post at each mapped board position,
built by `game/lineside_furniture_view.gd`. What is missing against the IRPWM
drawing: the bilingual board pair (W/L in English and सी/फा in Hindi, and in
Kerala usually a Malayalam one too), the post's black-and-white 300 mm bands (it
is plain black), the 600 mm board at 2.1 m to its underside (it is 0.62 m at
about 2.1-2.8 m: close), and W boards for tunnels. Adding them would be lineside
geometry (another agent's files tonight): a second board face on the same post
(Hindi letters need a font with Devanagari, or a small texture) and a banded post
material; a W board 250 m before each tunnel portal, placed from
`data/terrain/tunnels.json` chainages.

## Sources

The rule-book PDFs could not be opened tonight (an expired certificate, scanned
pages); their wording above comes from search excerpts of them and from the crew
lobby's transcription of SR 4.50, which agree with each other. Worth checking
against a current Southern Railway G&SR copy.

- IRFCA FAQ, Signs, whistle codes, flag and hand signals:
  https://irfca.org/faq/faq-signal5.html
- SR 4.50 whistle codes as kept by a Southern Railway crew lobby (Kayamkulam):
  http://sgtlobby.blogspot.com/2017/12/whistle-codes-sr-450.html
- General Rules for Indian Railways (Open Lines) 1976, GR 4.50:
  http://irot.in/pdf/snt/General%20Rules%20for%20Indian%20Railways%20(Open%20Lines)%201976%20(SnT).pdf
- Southern Railway G&SR Chapter IV (SR 4.50):
  https://railnet.in/sr/mdzti/content/files/Chapter-4.pdf
- IRPWM, level crossings, whistle indicator (as reproduced):
  https://engineeringpway.blogspot.com/2018/03/level-crossing.html and the
  Railway Board's IRPWM chapter IX:
  https://indianrailways.gov.in/railwayboard/uploads/codesmanual/IRPWM/PermanentWayManualCh9_data.htm
- Railway Board letter on whistling at curves, cuttings and level crossings, 2016,
  and the DFC General Rules' locomotive whistle code (Rule 192), cited in search
  results; East Coast Railway safety circulars on W/L boards.
- Popular accounts of the horn codes (OrissaPOST, "11 types of horns in Indian
  Railways") for the continuous horn through stations; treated as practice, not
  rule.
