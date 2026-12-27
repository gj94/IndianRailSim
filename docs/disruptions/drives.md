# Short drives

A player with half an hour finds something to do: 20 to 45 minutes of the real day, each with a
purpose, reached from Home → **Short drives**. (Notes of branch `next/gw-drives`, 25 December 2026.)

## What the player gets

- **Home → Short drives**: the day's list, all or by kind, with the length, the hour, the rake and
  what came of it before. Beside it: what is asked, from where to where, what counts.
  Up / Down choose, Left / Right (LB / RB) turn to another kind, Enter / A starts, Esc / B goes back.
- **The start** is quick: the recorded state of the day, run on at most 90 seconds. The train stands
  at a station with its people nearly all aboard, in the player's hands, half a minute to two and a
  half before it leaves. What is asked is shown once more first.
- **On the way** a small card at the bottom left has the next time asked for and what is left of it. It
  goes with the rest of the HUD (F4).
- **At the goal** the drive ends by itself, a few seconds after the stop (or as the train passes the edge
  of the map), with the journey report cut to the drive: each goal met or not and why, then the four
  areas, the calls and the waits as always. The first choice is the **next drive**, one press; then
  this one again, the list, or *Carry on with this train*.
- **Remembered** in the logbook like any journey; the list shows the best of each. *Restart* in the
  pause menu starts the drive again, not its service.

## How a drive is found

`persistence/drive_finder.gd`, from plain values: the day (`drive_day.gd`: the services, the recorded
states, `starts/traffic.json`'s crossings and overtakes, and the made day's real times from
`audit.json`) and the map (`drive_map.gd`: stations with heights, sections with their tracks,
bridges). No train, station or line is named in any of them.

A stretch is two calls of one service, at least 20 minutes from leaving the first and at most 45 from
taking over to reaching the last (or the edge of the map). It must begin at a stand at most 90 s after
a recorded state (one of the five-minute states, or the service's own prepared start), the train
no more than 3 minutes late. Then each kind asks its own question:

| Kind | Found when | What is asked |
| --- | --- | --- |
| Let the express by | the train stands at a call while another overtakes, 2½ to 11 minutes | in the loop a minute or more before the other is due; then the end in time |
| Crossings on single line | it stands at a call, on single line this train uses, while another passes the other way | as above |
| Overtaking | it overtakes, not in the first four minutes | the end in time |
| Busy junctions | it ends where three ways meet and 7 or more trains call within a quarter of an hour | the end in time |
| Stopping trains | 6 calls or more, 5½ minutes apart or less | the end in time, every stop, none hard |
| Fast runs | a Vande Bharat, 85 km/h or more on average, two stops on the way at most | the end in time, within the limits |
| Hills and high ground | 90 m or more between the ends, up or down | the end in time |
| Long bridges | two bridges or more of 150 m, 550 m together, by day | the end in time |
| By night | the sun 8° down all the way | the end in time, every stop, none hard |
| Dawn and dusk | dark at one end, light at the other | as above |
| In the rain | any plain run for which the weather map has a seed with rain at least half the way at that place and hour | as above; the drive brings its own weather |

Every drive also asks that no signal is passed at danger. The titles and sentences are filled in from
the same facts. From the thousands of stretches found, each kind in turn takes its best, and another
train, rake, line, hour or place is worth more than a little more of the same.

**The time asked** is the later of the booked time and the made day's own, with the allowance the
journey report gives a good driver (2 minutes at least, 4 an hour), on the next whole minute.

## Whose delay it is

`game/drive_goals.gd` uses the record's facts and ledger, never the marks or the wording of the report. A time that was missed still counts as met when the
player's *own* loss (lost less won back, as `docs/journey-report.md` divides it) is within that allowance;
for getting clear of the main, 45 seconds. So a late start, a red signal or a train ahead never fails a
drive. The loss is taken at the call itself, not what came after. In time by running through a stop, or by more than
a minute an hour (or 12 km/h) over the limit, is not in time. If the AI drove or a skip passed over
more than a minute, the drive is told but not counted.

What the other train did (*You were passed by S014 at 23:12*) is told and never judged. If the
dispatcher changed its plan because of how the player drove, the page says so.

**Where this meets `next/gw-brakes`** (the brake that takes time, the protection, version 2 of the rules):

- No goal rests on a mark or a sentence that branch changes. *No signal passed at danger* reads the
  record's `signals` and `incidents`: a warning not acknowledged, or the protection braking in time, does
  not fail a drive. Its rule that time won by speeding or a missed stop is not time kept is matched here
  by a rule of this file's own, from `speed.over_s`, `speed.worst` and the calls.
- What does follow the report's verdict is the step from *Done* to *Done, and well driven*, and the four
  areas shown under the goals: stricter there, stricter here. That is intended.
- Its wait for control after a signal passed counts as the player's, as there.
- **The drives were proved with the old brake first, then again with the new one** and the protection at *Standard*
  (`join.md`). The proof tool now has the cab equipment in the railway, and the protection having to brake counts as a failure.
- `tools/check_short_drive.gd` sets the protection to beginner when it is there.
- Both change `game/launch_home.gd`: near each other at `navigate()`, not in the same lines.

**The result:** *Done, and well driven* (every goal, and the report's own verdict good), *Done*, or *Not
this time: 2 of 3 met*. Best first; ties go to the least time lost.

## When it is worked out

- The build: `tools/prove_drives.gd -- --find --prove --install` writes `starts/drives.json` beside the
  day (the export already takes `starts/*.json`). It carries the day's stamp: the SHA-256 of the two
  catalogues and the traffic record.
- **After the day is made again**, run it again. Until then the stamp does not fit,
  `tests/test_short_drives.gd` says so, and the game finds a list for itself the first time the page
  is opened, on a thread with a line saying so, and keeps it in `user://drives` (those are found but not
  proved, and in the packaged game from booked times, since `audit.json` does not ship). The same
  serves a user's own day from the timetable builder.
- **What it costs:** found in 5 to 10 seconds on this PC (0.3 s to read the day, 0.6 s the map, about 1.4 s
  the rules, the rest looking for rain in the weather map), once for a day. With the shipped list the
  page only checks three hashes and reads 57 kB. Driving all 60 to prove them took about 1¾ hours, two
  at a time (3½ minutes each, 13 s of it loading), with other work on the PC.

## With a failure on the way

Twenty drives of fifteen kinds of trouble, one or two of each, every one driven on commit `c2e5cbe2` with the trouble met (25 December). Of 40 driven, 24 were good;
16 dropped out: the trouble cost next to nothing, found no place, or held the train too long. No proved drive exists for
points failure, track shown occupied, line damaged, crossing gate failed and train failed on the line; they come in *A few* and *A bad day* only.
The 49 without a trouble keep their earlier proofs of the same day.

`persistence/drive_troubles.gd`; how it is offered, placed, proved and judged is in `join.md`. A drive's
`disruption` is `{}` (none) or `{kind = "<the kind's id>", title = "<plain words>", seed = <n>}`; a drive with a kind this
build does not have is left out of the list. It is saved whole with the journey, and the trouble with the railway.

## Files

New: `persistence/drive_day.gd`, `drive_map.gd`, `drive_finder.gd`, `short_drives.gd`; `game/drive_goals.gd`,
`drive_session.gd`, `drive_card.gd`, `drive_views.gd`, `drive_page.gd`; `tools/prove_drives.gd`,
`capture_drives.gd`, `check_short_drive.gd`; `tests/test_short_drives.gd`; the list
`data/timetables/round_the_clock/starts/drives.json`.

Changed: `game/journey_book.gd` (owns the drive: takes it at the start, ends it, saves it, the report's
choices; filing a report is now one function), `journey_pages.gd` (the briefing, the goals on the
report), `launch_home.gd` (the choice and the page), `tests/journey_drive.gd` (its driver can now drive any
train: `Hand`).

## Hooks for the other PC

None needed. `main.gd` takes a drive as any prepared start; the book reads the drive itself; the page
loads the railway on its own thread and sets `launch.gd`'s `starting` as that file does, so that what was
read ahead is kept for the journey.

Two things would be neater with a line of theirs, and work without:

- `main.gd`, the notice of a prepared start says *YOUR SERVICE: …*. For a drive:
  `if _prepared.has("short_drive"):message="SHORT DRIVE: "+str(_prepared.short_drive.title)` after the line
  that sets `message`.
- The pause menu's *Restart* asks "Restart the current services from the beginning"; for a drive it starts
  the drive again.

## Proof

- **All 60 drives found (49 kept for the list, 11 spare) were driven, headless, each from its own recorded
  state**, by hand through the handle (`automatic` false, the dispatcher told so; the driver of the journey
  tests, 0.2 s steps, forecasts in step). All 60 started standing at the right call, reached their end within
  the time asked and met every goal; every one of the overtakes and crossings promised by those that name
  one happened, at the call named, with the player's train standing in it (or passing, for *Overtaking*).
  The most lost by the driver was 175 s; the most the railway cost on the way 626 s, forgiven as it should be.
  Last column of the list below. (One, M024, was first called a failure by the tool itself, which waited for
  the other train's tail; it looks for the fronts now, and M024 was driven again.)
- **In the real game scene**, headless (`tools/check_short_drive.gd`, 16 checks): Home by controller, the page,
  the railway loaded, the briefing, the card, driven to the end, the report, one press, the next one loading,
  given up, the result in the list.
- **Tests:** `tests/test_short_drives.gd` (16); with the seven files that touch the same code, 81 pass: the finder on a made-up day of eight stations, whose delay it
  is, a drive through the journey book with a save in the middle, the shipped list fits the day.
- **The normal game:** without a drive chosen no line of this runs but a null check in the journey book's
  look and one more choice on Home. Nothing under `sim/`, `data/routes/` or `tools/native/` is touched:
  `node tools/reseal-day.mjs --check` answers *sealed*. No reseal is needed.

## Assumed, not verified

- Nobody has seen a drive on the screen in play. The pages were drawn alone at 1280x720 and 1600x900
  (`tools/capture_drives.gd`), with the card over an empty HUD: whether it is in the way of something there
  at some moment (the walking hints, a subtitle) is not known.
- In play the forecasts run beside the game, not in step, so a dispatcher's choice may fall differently from
  the proof. The page then says the plan changed, and the goal is judged on the player's part alone.
- The player's own doors (closed until opened, the default) cost some seconds a stop more than the proof's
  automatic ones. The allowance covers 20 s a stop on the six-stop drives.
- "The line rises 321 m" is the difference of the two stations' heights in the map. The game's trains feel no
  gradient, so a climb is scenery and speed, not effort.
- "Trains call within half an hour" counts booked calls at that station, not trains running through.
- That a slow train is put into the loop for a faster one, and trains cross at stations on single line, is
  the railway's ordinary practice; nothing else about practice is claimed.

## Left out

- **More than one junction by day**, and a dusk drive: the rules find them, the spread preferred others.
- A drive never begins on the run or at the edge of the map: taking over a moving train is a poor start.
- The weather step before a journey is not shown for a drive; the settings' weather holds, except in the rain.

## The list for the shipped day

| Drive | Train and stock | From, to | Starts, length | What is asked | Driven to prove it |
| --- | --- | --- | --- | --- | --- |
| **When things go wrong** | | | | | |
| Animals on the line on the way to Edavai | L056, WAP-7 + ICF | Murukkampuzha to Edavai | 20:25, 34 min, 24 km, 6 stops | Somewhere between Murukkampuzha and Edavai something goes wrong: animals on the line. Drive by what you are told, stop where you must, and wait for control's word. Be at Edavai by 21:03, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 21:00, asked by 21:03; Animals on the line between Akathumuri and Kadakavur from 20:39; it cost 40 s, the driver's own loss -122 s |
| Alarm chain pulled on the way to Ettumanur | M014, WAP-4 + LHB | Thrippunithura to Ettumanur | 06:00, 33 min, 40 km, 2 stops | Somewhere between Thrippunithura and Ettumanur something goes wrong: alarm chain pulled. Drive by what you are told, stop where you must, and wait for control's word. Be at Ettumanur by 06:37, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 06:37, asked by 06:37; Alarm chain pulled on the train itself from 06:07; it cost 229 s, the driver's own loss -11 s |
| Heavy rain on the way to Ernakulam Town | M133, WDM-3D + ICF | Piravom Road to Ernakulam Town | 00:15, 28 min, 29 km, 2 stops | Somewhere between Piravom Road and Ernakulam Town something goes wrong: heavy rain. Drive by what you are told, stop where you must, and wait for control's word. Be at Ernakulam Town by 00:45, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 00:44, asked by 00:45; Heavy rain between Mulanturutti and Kanjiramittam, km 17.2 to 19.8 from 00:18; it cost 71 s, the driver's own loss -56 s |
| Passenger taken ill on the way to Turavur | L087, WDM-3A + ICF | Ernakulam Junction to Turavur | 17:40, 33 min, 23 km, 4 stops | Somewhere between Ernakulam Junction and Turavur something goes wrong: passenger taken ill. Drive by what you are told, stop where you must, and wait for control's word. Be at Turavur by 18:16, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 18:18, asked by 18:16; Passenger taken ill on the train itself from 17:47; it cost 317 s, the driver's own loss -38 s |
| Signal post without power on the way to Vaniyambalam | L213, Three-phase MEMU | Pattikkad to Vaniyambalam | 19:30, 33 min, 22 km, 4 stops | Somewhere between Pattikkad and Vaniyambalam something goes wrong: signal post without power. Drive by what you are told, stop where you must, and wait for control's word. Be at Vaniyambalam by 20:06, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 20:13, asked by 20:06; Signal post without power  from 19:36; it cost 634 s, the driver's own loss -63 s |
| Power off in the overhead line on the way to Kayamkulam Junction | S004, WDP-4D + LHB | Tiruvalla to Kayamkulam Junction | 06:25, 31 min, 29 km, 2 stops | Somewhere between Tiruvalla and Kayamkulam Junction something goes wrong: power off in the overhead line. Drive by what you are told, stop where you must, and wait for control's word. Be at Kayamkulam Junction by 06:58, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 07:01, asked by 06:58; Power off in the overhead line between Tiruvalla and Mavelikara from 06:31; it cost 580 s, the driver's own loss -1 s |
| Signal failure on the way to Kaniyapuram | L045, WDM-3D + ICF | Varkala Sivagiri to Kaniyapuram | 10:21, 33 min, 24 km, 6 stops | Somewhere between Varkala Sivagiri and Kaniyapuram something goes wrong: signal failure. Drive by what you are told, stop where you must, and wait for control's word. Be at Kaniyapuram by 10:57, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 10:59, asked by 10:57; Signal failure between Akathumuri and Kadakavur from 10:29; it cost 318 s, the driver's own loss -138 s |
| Signal without a light on the way to Mavelikara | M044, WDP-4B + LHB | Changanassery to Mavelikara | 15:45, 28 min, 29 km, 3 stops | Somewhere between Changanassery and Mavelikara something goes wrong: signal without a light. Drive by what you are told, stop where you must, and wait for control's word. Be at Mavelikara by 16:17, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 16:21, asked by 16:17; Signal without a light between Changanassery and Tiruvalla from 15:46; it cost 403 s, the driver's own loss -45 s |
| Speed restriction on the way to Aluva | L133, DEMU | Chalakudi to Aluva | 08:00, 31 min, 25 km, 6 stops | Somewhere between Chalakudi and Aluva something goes wrong: speed restriction. Drive by what you are told, stop where you must, and wait for control's word. Be at Aluva by 08:33, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 08:33, asked by 08:33; Speed restriction between Angamali for Kaladi and Chovvara, km 27.1 to 25.3 from 08:16; it cost 180 s, the driver's own loss -35 s |
| Engine short of power on the way to Ernakulam Junction | M074, WAP-4 + LHB | Angamali for Kaladi to Ernakulam Junction | 01:56, 31 min, 29 km, 3 stops | Somewhere between Angamali for Kaladi and Ernakulam Junction something goes wrong: engine short of power. Drive by what you are told, stop where you must, and wait for control's word. Be at Ernakulam Junction by 02:30, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 02:28, asked by 02:30; Engine short of power on the train itself from 02:03; it cost 55 s, the driver's own loss -26 s |
| Engine fault on the way to Turavur | L087, WDM-3A + ICF | Ernakulam Junction to Turavur | 17:40, 33 min, 23 km, 4 stops | Somewhere between Ernakulam Junction and Turavur something goes wrong: engine fault. Drive by what you are told, stop where you must, and wait for control's word. Be at Turavur by 18:16, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 18:14, asked by 18:16; Engine fault on the train itself from 17:47; it cost 103 s, the driver's own loss -33 s |
| Passenger taken ill on the way to Ernakulam Junction | M074, WAP-4 + LHB | Angamali for Kaladi to Ernakulam Junction | 01:56, 31 min, 29 km, 3 stops | Somewhere between Angamali for Kaladi and Ernakulam Junction something goes wrong: passenger taken ill. Drive by what you are told, stop where you must, and wait for control's word. Be at Ernakulam Junction by 02:30, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 02:34, asked by 02:30; Passenger taken ill on the train itself from 02:03; it cost 459 s, the driver's own loss -97 s |
| Power off in the overhead line on the way to Vaniyambalam | L213, Three-phase MEMU | Pattikkad to Vaniyambalam | 19:30, 33 min, 22 km, 4 stops | Somewhere between Pattikkad and Vaniyambalam something goes wrong: power off in the overhead line. Drive by what you are told, stop where you must, and wait for control's word. Be at Vaniyambalam by 20:06, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 20:03, asked by 20:06; Power off in the overhead line between Angadippuram and Melattur from 19:32; it cost 100 s, the driver's own loss -104 s |
| Cracked rail on the way to Ernakulam Town | M133, WDM-3D + ICF | Piravom Road to Ernakulam Town | 00:15, 28 min, 29 km, 2 stops | Somewhere between Piravom Road and Ernakulam Town something goes wrong: cracked rail. Drive by what you are told, stop where you must, and wait for control's word. Be at Ernakulam Town by 00:45, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 00:53, asked by 00:45; Cracked rail between Mulanturutti and Kanjiramittam from 00:18; it cost 627 s, the driver's own loss -56 s |
| Signals out between stations on the way to Kayamkulam Junction | S004, WDP-4D + LHB | Tiruvalla to Kayamkulam Junction | 06:25, 31 min, 29 km, 2 stops | Somewhere between Tiruvalla and Kayamkulam Junction something goes wrong: signals out between stations. Drive by what you are told, stop where you must, and wait for control's word. Be at Kayamkulam Junction by 06:58, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 06:58, asked by 06:58; Signals out between stations between Tiruvalla and Chengannur from 06:27; it cost 478 s, the driver's own loss -71 s |
| Signal without a light on the way to Koratti Angadi | L174, DEMU | Idappally to Koratti Angadi | 04:15, 34 min, 29 km, 6 stops | Somewhere between Idappally and Koratti Angadi something goes wrong: signal without a light. Drive by what you are told, stop where you must, and wait for control's word. Be at Koratti Angadi by 04:53, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 04:54, asked by 04:53; Signal without a light between Aluva and Kalamassery from 04:19; it cost 360 s, the driver's own loss -125 s |
| Speed restriction on the way to Mavelikara | M044, WDP-4B + LHB | Changanassery to Mavelikara | 15:45, 28 min, 29 km, 3 stops | Somewhere between Changanassery and Mavelikara something goes wrong: speed restriction. Drive by what you are told, stop where you must, and wait for control's word. Be at Mavelikara by 16:17, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 16:20, asked by 16:17; Speed restriction between Changanassery and Tiruvalla, km 81.1 to 82.6 from 15:46; it cost 377 s, the driver's own loss -86 s |
| Lightning trips the overhead line on the way to Pattikkad | L208, Three-phase MEMU | Vaniyambalam to Pattikkad | 03:25, 33 min, 22 km, 4 stops | Somewhere between Vaniyambalam and Pattikkad something goes wrong: lightning trips the overhead line. Drive by what you are told, stop where you must, and wait for control's word. Be at Pattikkad by 04:02, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 03:58, asked by 04:02; Lightning trips the overhead line between Melattur and Vaniyambalam from 03:31; it cost 85 s, the driver's own loss -87 s |
| Train may only run slowly on the way to Edavai | L056, WAP-7 + ICF | Murukkampuzha to Edavai | 20:25, 34 min, 24 km, 6 stops | Somewhere between Murukkampuzha and Edavai something goes wrong: train may only run slowly. Drive by what you are told, stop where you must, and wait for control's word. Be at Edavai by 21:03, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 21:07, asked by 21:03; Train may only run slowly on the train itself from 20:34; it cost 352 s, the driver's own loss 4 s |
| Engine short of power on the way to Tirur | M085, WAP-5 + LHB | Kozhikode to Tirur | 10:25, 33 min, 41 km, 3 stops | Somewhere between Kozhikode and Tirur something goes wrong: engine short of power. Drive by what you are told, stop where you must, and wait for control's word. Be at Tirur by 11:02, or as soon after it as the railway lets you: what the trouble costs is not yours. | there 11:05, asked by 11:02; Engine short of power on the train itself from 10:33; it cost 310 s, the driver's own loss -39 s |
| **Let the express by** | | | | | |
| Clear of the main line at Kazhakuttam | M041, WAP-5 + LHB | Thiruvananthapuram North to Kadakavur | 03:40, 31 min, 25 km, 2 stops | The Ernad Express (S035) is coming up behind. Be standing in the loop at Kazhakuttam by 03:52; it is due past at about 03:53, and then the road is yours again. | there 04:11, asked by 04:14; S035 went by at 03:53, 214 s after this train stood |
| Clear of the main line at Aluva | L132, Three-phase MEMU | Idappally to Angamali for Kaladi | 05:35, 30 min, 20 km, 4 stops | The Dhanbad Express (M099) is coming up behind. Be standing in the loop at Aluva by 05:50; it is due past at about 05:51, and then the road is yours again. | there 06:05, asked by 06:08; M099 went by at 05:53, 365 s after this train stood |
| Clear of the main line at Kazhakuttam | K1, WAP-7 + ICF | Chirayinkeezh to Veli | 11:15, 33 min, 19 km, 5 stops | The Jan Shatabdi Express (M058) is coming up behind. Be standing in the loop at Kazhakuttam by 11:39; it is due past at about 11:40, and then the road is yours again. | there 11:48, asked by 11:51; M058 went by at 11:41, 242 s after this train stood |
| Clear of the main line at Podanur Junction | M036, WAP-7 + LHB | Coimbatore Junction to Madukkarai | 13:30, 25 min, 16 km, 2 stops | The Aronai Express (S010) is coming up behind. Be standing in the loop at Podanur Junction by 13:42; it is due past at about 13:44, and then the road is yours again. | there 13:55, asked by 13:58; S010 went by at 13:44, 393 s after this train stood |
| Clear of the main line at Mavelikara | L035, DEMU | Cheriyanad to Ochira | 17:10, 34 min, 20 km, 3 stops | The Jamnagar Express (S038) is coming up behind. Be standing in the loop at Mavelikara by 17:21; it is due past at about 17:26, and then the road is yours again. | there 17:44, asked by 17:47; S038 went by at 17:26, 518 s after this train stood |
| Clear of the main line at Ochira | L002, WDM-3A + ICF | Karunagapalli to Cheppad | 20:51, 35 min, 21 km, 3 stops | The Porbandar Express (M079) is coming up behind. Be standing in the loop at Ochira by 21:03; it is due past at about 21:04, and then the road is yours again. | there 21:25, asked by 21:29; M079 went by at 21:05, 322 s after this train stood (with the old brake) |
| Clear of the main line at Vaikom Road | L169, Three-phase MEMU | Mulanturutti to Kaduturutti Halt | 22:50, 29 min, 21 km, 4 stops | The Bengaluru Express (S014) is coming up behind. Be standing in the loop at Vaikom Road by 23:11; it is due past at about 23:12, and then the road is yours again. | there 23:18, asked by 23:21; S014 went by at 23:12, 211 s after this train stood |
| **Crossings on single line** | | | | | |
| Meet the superfast S070 at Amaravila | L068, WAP-7 + ICF | Kulitturai West to Neyyattinkara | 11:31, 28 min, 18 km, 4 stops | The line is single here. Be in the station at Amaravila by 11:53, so that the Tiruchirappalli Intercity (S070) coming the other way is not kept waiting; it is due through at about 11:55. | there 11:59, asked by 12:02; S070 crossed at 11:54, 298 s after this train stood |
| Meet the superfast S069 at Dhanuvachapuram | M024, WAP-7 + ICF | Thiruvananthapuram Central to Parassala | 13:05, 34 min, 30 km, 3 stops | The line is single here. Be in the station at Dhanuvachapuram by 13:31, so that the Tiruchirappalli Intercity (S069) coming the other way is not kept waiting; it is due through at about 13:33. | there 13:39, asked by 13:42; S069 crossed at 13:32, 335 s after this train stood |
| Meet the passenger train L211 at Melattur | L206, Three-phase MEMU | Tuvvur to Angadippuram | 17:15, 31 min, 19 km, 3 stops | The line is single here. Be in the station at Melattur by 17:27, so that the Shoranur Junction–Nilambur Road MEMU (L211) coming the other way is not kept waiting; it is due through at about 17:29. | there 17:45, asked by 17:49; L211 crossed at 17:30, 387 s after this train stood (with the old brake) |
| Meet the superfast S020 at Mararikulam | L088, WAP-7 + ICF | Tumboli to Cherthala | 19:10, 30 min, 20 km, 4 stops | The line is single here. Be in the station at Mararikulam by 19:25, so that the Raptisagar Express (S020) coming the other way is not kept waiting; it is due through at about 19:27. | there 19:40, asked by 19:43; S020 crossed at 19:27, 340 s after this train stood |
| Meet the passenger train L213 at Melattur | L216, Three-phase MEMU | Tuvvur to Cherukara | 19:25, 40 min, 26 km, 4 stops | The line is single here. Be in the station at Melattur by 19:37, so that the Shoranur Junction–Nilambur Road MEMU (L213) coming the other way is not kept waiting; it is due through at about 19:39. | there 20:04, asked by 20:09; L213 crossed at 19:40, 387 s after this train stood (with the old brake) |
| **Overtaking** | | | | | |
| Past the passenger train L111 | M022, WAP-5 + LHB | Ettumanur to Tiruvalla | 09:10, 34 min, 36 km, 3 stops | The Ernakulam Junction–Kayamkulam Junction MEMU (L111) should be standing aside for you at Kottayam at about 09:23. Keep to your time, or it waits longer and so does all behind you. | there 09:43, asked by 09:47; passed L111 at 09:24, at Kottayam (with the old brake) |
| Past the express M015 | S009, WDP-4D + LHB + Vistadome | Thiruvananthapuram Central to Varkala Sivagiri | 16:22, 36 min, 41 km, 1 stop | The Gurudev Express (M015) should be standing aside for you at Kazhakuttam at about 16:39. Keep to your time, or it waits longer and so does all behind you. | there 16:59, asked by 17:02; passed M015 at 16:40, near Kazhakuttam |
| Past three slower trains | S012, WAP-7 + LHB | Kayamkulam Junction to Kollam Junction | 19:25, 31 min, 41 km, 1 stop | The Shalimar Express (M036) should be standing aside for you at Karunagapalli at about 19:35, and two more after it. Keep to your time, or it waits longer and so does all behind you. | there 19:56, asked by 20:00; passed M036 at 19:36, near Karunagapalli (with the old brake) |
| Past the passenger train L152 | M055, WDM-3A + ICF | Ernakulam Town to Chalakudi | 20:50, 36 min, 41 km, 3 stops | The Ernakulam Junction–Thrissur MEMU (L152) should be standing aside for you at Aluva at about 21:04. Keep to your time, or it waits longer and so does all behind you. | there 21:26, asked by 21:30; passed L152 at 21:06, near Aluva (with the old brake) |
| Past the express M139 | S023, WDP-4 + LHB | Chengannur to Kottayam | 23:05, 30 min, 35 km, 2 stops | The Amritha Express (M139) should be standing aside for you at Chingavanam at about 23:28. Keep to your time, or it waits longer and so does all behind you. | there 23:35, asked by 23:37; passed M139 at 23:29, near Chingavanam |
| **Busy junctions** | | | | | |
| Into a busy Kayamkulam Junction | S004, WDP-4D + LHB | Tiruvalla to Kayamkulam Junction | 06:25, 31 min, 29 km, 2 stops | Nine trains call at Kayamkulam Junction in the half hour around your arrival. Watch for a slow signal on the way in, and be there by 06:58. | there 06:55, asked by 06:58 |
| Into a busy Shoranur Junction | M048, WAP-7 + LHB | Tirur to Shoranur Junction | 08:50, 37 min, 45 km, 3 stops | Eight trains call at Shoranur Junction in the half hour around your arrival. Watch for a slow signal on the way in, and be there by 09:30. | there 09:26, asked by 09:30 (with the old brake) |
| Into a busy Punkunnam | M131, WAP-7 + ICF | Chalakudi to Punkunnam | 21:40, 33 min, 32 km, 3 stops | Eight trains call at Punkunnam in the half hour around your arrival. Watch for a slow signal on the way in, and be there by 22:17. | there 22:14, asked by 22:17 |
| Into a busy Palakkad Junction | M015, WDM-3A + ICF | Ottappalam to Palakkad Junction | 22:06, 21 min, 32 km, 1 stop | Seven trains call at Palakkad Junction in the half hour around your arrival. Watch for a slow signal on the way in, and be there by 22:31. | there 22:27, asked by 22:31 (with the old brake) |
| **Stopping trains** | | | | | |
| Six stops to Koratti Angadi | L174, DEMU | Idappally to Koratti Angadi | 04:15, 34 min, 29 km, 6 stops | Six calls in 33 minutes. Make every one, stop gently, and be at Koratti Angadi by 04:53. | there 04:49, asked by 04:53 (with the old brake) |
| Six stops to Aluva | L133, DEMU | Chalakudi to Aluva | 08:00, 31 min, 25 km, 6 stops | Six calls in 30 minutes. Make every one, stop gently, and be at Aluva by 08:33. | there 08:30, asked by 08:33 |
| Six stops to Kaniyapuram | L045, WDM-3D + ICF | Varkala Sivagiri to Kaniyapuram | 10:21, 33 min, 24 km, 6 stops | Six calls in 32 minutes. Make every one, stop gently, and be at Kaniyapuram by 10:57. | there 10:54, asked by 10:57 |
| Six stops to Edavai | L056, WAP-7 + ICF | Murukkampuzha to Edavai | 20:25, 34 min, 24 km, 6 stops | Six calls in 33 minutes. Make every one, stop gently, and be at Edavai by 21:03. | there 20:59, asked by 21:03 (with the old brake) |
| **Fast runs** | | | | | |
| Shoranur Junction to Palakkad Junction, 45 km at speed | V011, Vande Bharat · 8 cars | Shoranur Junction to Palakkad Junction | 06:55, 27 min, 45 km, 1 stop | Vande Bharat: 45 km in 26 minutes, 101 km/h on average without a stop on the way. Run up to the limit, never over it, and be at Palakkad Junction by 07:27. | there 07:22, asked by 07:27 (with the old brake) |
| Kayamkulam Junction to Alappuzha, 43 km at speed | V009, Vande Bharat · 8 cars | Kayamkulam Junction to Alappuzha | 11:40, 25 min, 43 km, 1 stop | Vande Bharat: 43 km in 24 minutes, 109 km/h on average without a stop on the way. Run up to the limit, never over it, and be at Alappuzha by 12:09. | there 12:04, asked by 12:09 (with the old brake) |
| Kayamkulam Junction to Kottayam, 55 km at speed | V015, Vande Bharat · 16 cars | Kayamkulam Junction to Kottayam | 15:00, 36 min, 55 km, 1 stop | Vande Bharat: 55 km in 35 minutes, 93 km/h on average without a stop on the way. Run up to the limit, never over it, and be at Kottayam by 15:40. | there 15:35, asked by 15:40 (with the old brake) |
| Kottayam to Kayamkulam Junction, 55 km at speed | V002, Vande Bharat · 16 cars | Kottayam to Kayamkulam Junction | 19:15, 35 min, 55 km, 1 stop | Vande Bharat: 55 km in 34 minutes, 97 km/h on average without a stop on the way. Run up to the limit, never over it, and be at Kayamkulam Junction by 19:56. | there 19:50, asked by 19:56 (with the old brake) |
| **Hills and high ground** | | | | | |
| The climb to Coimbatore Junction | L197, WDM-3D + ICF | Walayar to Coimbatore Junction | 12:15, 40 min, 32 km, 4 stops | The line rises 202 m in 32 km. Keep the train moving on the grade and be at Coimbatore Junction by 12:58. | there 12:54, asked by 12:58 (with the old brake) |
| Down to Palakkad Junction | V012, Vande Bharat · 8 cars | Coimbatore Junction to Palakkad Junction | 14:35, 43 min, 55 km, 1 stop | The line falls 335 m in 55 km. Hold the speed on the way down and be at Palakkad Junction by 15:24. | there 15:17, asked by 15:24 (with the old brake) |
| The climb to Podanur Junction | M007, WDM-3A + ICF | Palakkad Junction to Podanur Junction | 17:10, 43 min, 52 km, 1 stop | The line rises 321 m in 52 km. Keep the train moving on the grade and be at Podanur Junction by 18:00. | there 17:53, asked by 18:00 (with the old brake) |
| Down to Kanjikode | L204, Three-phase MEMU | Madukkarai to Kanjikode | 21:15, 41 min, 25 km, 3 stops | The line falls 226 m in 25 km. Hold the speed on the way down and be at Kanjikode by 22:01. | there 21:56, asked by 22:01 (with the old brake) |
| **Long bridges** | | | | | |
| Four long bridges to Kozhikode | S035, WDP-4 + LHB | Tirur to Kozhikode | 08:40, 27 min, 41 km, 1 stop | Four long bridges on the way, the longest 280 m, between Vallikunnu and Kadalundi. Daylight all through; be at Kozhikode by 09:10. | there 09:07, asked by 09:10 |
| Four long bridges to Tirur | M085, WAP-5 + LHB | Kozhikode to Tirur | 10:25, 33 min, 41 km, 3 stops | Four long bridges on the way, the longest 280 m, between Kadalundi and Vallikunnu. Daylight all through; be at Tirur by 11:02. | there 10:58, asked by 11:02 (with the old brake) |
| Three long bridges to the edge of the map | M086, WAP-4 + LHB | Parappanangadi to the edge of the map | 12:05, 28 min, 28 km, 2 stops | Three long bridges on the way, the longest 280 m, between Vallikunnu and Kadalundi. Daylight all through; be off the map by 12:37. | out 12:32, asked by 12:37 (with the old brake) |
| Four long bridges to Turavur | L087, WDM-3A + ICF | Ernakulam Junction to Turavur | 17:40, 33 min, 23 km, 4 stops | Four long bridges on the way, the longest 930 m, between Kumbalam and Aroor. Daylight all through; be at Turavur by 18:16. | there 18:12, asked by 18:16 (with the old brake) |
| **By night** | | | | | |
| Vaniyambalam to Pattikkad in the dark | L208, Three-phase MEMU | Vaniyambalam to Pattikkad | 03:25, 33 min, 22 km, 4 stops | Night all the way: signals, station lamps and your own headlight. Four stops to make, gently, and be at Pattikkad by 04:02. | there 03:58, asked by 04:02 (with the old brake) |
| Guruvayur to Thrissur in the dark | L218, WDM-3A + ICF | Guruvayur to Thrissur | 03:40, 29 min, 23 km, 3 stops | Night all the way: signals, station lamps and your own headlight. Three stops to make, gently, and be at Thrissur by 04:11. | there 04:09, asked by 04:11 |
| Irinjalakuda to Wadakkanchery in the dark | M103, WAP-4 + LHB | Irinjalakuda to Wadakkanchery | 23:16, 38 min, 40 km, 3 stops | Night all the way: signals, station lamps and your own headlight. Three stops to make, gently, and be at Wadakkanchery by 23:58. | there 23:54, asked by 23:58 (with the old brake) |
| Piravom Road to Ernakulam Town in the dark | M133, WDM-3D + ICF | Piravom Road to Ernakulam Town | 00:15, 28 min, 29 km, 2 stops | Night all the way: signals, station lamps and your own headlight. Two stops to make, gently, and be at Ernakulam Town by 00:45. | there 00:43, asked by 00:45 |
| **Dawn and dusk** | | | | | |
| Daybreak on the way to Haripad | L029, WDM-3D + ICF | Alappuzha to Haripad | 05:48, 39 min, 30 km, 5 stops | Away in the dark, there in daylight. Five stops to make, gently, and be at Haripad by 06:31. | there 06:26, asked by 06:31 (with the old brake) |
| Daybreak on the way to Angadippuram | L205, Three-phase MEMU | Vadanamkurissi to Angadippuram | 05:55, 31 min, 23 km, 4 stops | Away in the dark, there in daylight. Four stops to make, gently, and be at Angadippuram by 06:29. | there 06:25, asked by 06:29 (with the old brake) |
| Daybreak on the way to Ettumanur | M014, WAP-4 + LHB | Thrippunithura to Ettumanur | 06:00, 33 min, 40 km, 2 stops | Away in the dark, there in daylight. Two stops to make, gently, and be at Ettumanur by 06:37. | there 06:32, asked by 06:37 (with the old brake) |
| Daybreak on the way to Idappally | L173, DEMU | Karukutty to Idappally | 06:00, 28 min, 25 km, 5 stops | Away in the dark, there in daylight. Five stops to make, gently, and be at Idappally by 06:31. | there 06:28, asked by 06:31 |
| **In the rain** | | | | | |
| Rain on the way to Guruvayur | L217, WAP-7 + ICF | Thrissur to Guruvayur | 06:08, 26 min, 23 km, 3 stops | The weather map is set for this drive: rain all the way. Look for the signals early, make three stops gently, and be at Guruvayur by 06:37. | there 06:34, asked by 06:37 |
| Rain on the way to Mavelikara | M044, WDP-4B + LHB | Changanassery to Mavelikara | 15:45, 28 min, 29 km, 3 stops | The weather map is set for this drive: rain all the way. Look for the signals early, make three stops gently, and be at Mavelikara by 16:17. | there 16:13, asked by 16:17 (with the old brake) |
| Rain on the way to Vaniyambalam | L213, Three-phase MEMU | Pattikkad to Vaniyambalam | 19:30, 33 min, 22 km, 4 stops | The weather map is set for this drive: rain all the way. Look for the signals early, make four stops gently, and be at Vaniyambalam by 20:06. | there 20:03, asked by 20:06 |
| Rain on the way to Ernakulam Junction | M074, WAP-4 + LHB | Angamali for Kaladi to Ernakulam Junction | 01:56, 31 min, 29 km, 3 stops | The weather map is set for this drive: rain all the way. Look for the signals early, make three stops gently, and be at Ernakulam Junction by 02:30. | there 02:27, asked by 02:30 |
