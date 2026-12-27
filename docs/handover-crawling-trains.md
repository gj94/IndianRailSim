# Handover to the second PC: trains that crawl into stations

At the user's word, 27 December 2026. Start from the current `main` of gj94/Train-Game-Work (a7d0d3308, R130), on a branch
`next/<topic>`. Nothing under `sim/`, `tools/native/`, `persistence/` or the day's data has changed on the first PC since.

**The fault.** A train that has braked on its way into a station never goes faster again than its lowest speed since, until it
stands at the platform. Only a complete stand (under 0.08 m/s, more than 60 m from the berth) frees it. If the signal before the
station clears when the train is nearly but not quite standing, it crawls in at about 7 km/h, for up to 20 minutes.

**Where.** `sim/automatic_control.gd` `arrival_target()` (`t.station_approach.ceiling`), and the same in C++ in
`tools/native/railcore/src/rail_track.cpp` ("AutomaticControl.arrival_target"). Both have to change alike. The zone is the
platform's length + 250 m, 900 m at least, or the platform's own track; the floor is 2 m/s.

**On the normal day** (06:25 to 11:30 looked at, longer than 3 minutes at 3 to 12 km/h; the rest of the day not looked at). Found by
the shape of the movement, not each followed to its cause:

| Train | From | Minutes | Before |
|---|---|---|---|
| L103 | 07:20 | 8 | Ochira |
| M042 | 07:48 | 8 | station code WKI |
| S016 | 08:56 | 10 | Aluva |
| L033 | 10:11 | 7 | station code CYN |
| M100 | 10:25 | 7 | PNQ, before Thrissur |
| M041 | 10:39 | 11 | Coimbatore |

**What is wanted.** A train whose signal clears speeds up again as a driver would, and then brakes once, smoothly, for its berth.
The rule is there so that an ordinary arrival does not speed up and brake by turns: that must stay so.

**What worked as a stopgap** (chaos mode on the first PC, no change in `sim/`): every 5 seconds, a train under 5 m/s with such a
ceiling, more than 150 m from its berth, with no red signal before the berth and not driven by hand, is given
`station_approach.restarting = true` and `ceiling = max_speed`. The native core reads it from the same dictionary. S019 at Kollam
then reached the platform at 07:34 instead of 07:51. A cleaner rule in `sim/` is welcome.

**Tests to have**
- The signal clears when the train is nearly standing, about 2 km before the berth: no crawl.
- A second red signal between train and berth: it is not freed, and the signal is never passed.
- A berth 152 to 200 m away: no overrun.
- A train driven by hand is not touched.
- An ordinary arrival brakes once and does not speed up in between.
- Script and native core give the same.

**The day.** This changes how trains run: re-make the day (`CLAUDE.md`, "How much to test"). As a measure, the stopgap alone moved single
trains by up to 17 minutes later and 26 earlier in one morning, so compare the whole day: all services finish, Vande Bharats within 10
minutes, mean lateness, longest wait, and a list of crawls over 3 minutes before and after (none should be left).

**Say in the report:** whether R131's saves still load; the day's figures before and after; anything else changed in `sim/`. Do not
merge other `sim/` work into the same re-make without naming it. When it is in, the first PC takes its stopgap out of
`disruptions/chaos.gd` (`_roll_on()`).
