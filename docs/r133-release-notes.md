# R133 - working cabs, lighter trains far away (27 December 2026, local)

Everything in R132 (`docs/r132-release-notes.md`), with the changes below. The timetable is the same made day:
**saves from R132, R131, R130, R129 and R128 load.**

## Working cabs
Eleven vehicles, every one the timetable uses: **WAP4, WAP5, WAP7, WDM3A, WDM3D, WDP4, WDP4B, WDP4D, Vande Bharat, MEMU, DEMU**.
New desks and rooms, made after photographs, films and railway training books, and they follow what the train does, whoever drives:

- speedometer, power and brake handles, reverser, horn button, headlight and wiper switches where their place is known;
- screens in the WAP7, Vande Bharat, WAP5, MEMU, DEMU and WDP4D: speed, direction, power, brake, time;
- lamps: only those the game knows the truth of. The amber of the alerter, brakes on, emergency.
- the driver's eye, the seat, the cab lamp (I) and the floor you walk on fit the new rooms;
- upright bars before the windscreens of WAP4, WAP5 and the WDP4 family; a larger corner window on the WDM3A and WDM3D.

**What the game does not work out stands still:** air pressures, voltage, current and engine figures rest at zero, or show `--`.
Nothing is made up. What is sure, likely and guessed is written down for each class in `docs/cabs/`.

## Other trains
- Far away (beyond about 200 m at 4K) a vehicle is one light shape with its own look, 2,000 to 2,900 triangles in place of about 100,000 or more. Your own train and
  trains near you are as before. At a busy Ernakulam the other trains cost 1.2 ms of graphics time a frame, 2.2 before (`docs/other-trains.md`).

## Also
- Rain no longer shows on the ceilings and walls inside cabs.

## Known
- Handle angles and many sizes are guesses. The WDP4D's horn button and its two dark screens, and the DEMU's horn and light switches, are not known.
- Changing ends stands still for up to a second, as before.
- The WAP4's and WDM3's books could not be had; these two rest on photographs and films.

## To playtest
1. **Sit in each cab** (services: WAP7 M124, Vande Bharat V011, WAP4 S019, WAP5 S005, WDM3A L007, WDM3D S061, MEMU L097, DEMU L096, WDP4 S059, WDP4B S020, WDP4D S052). Is the view right? Can you
   read the speed? Is the seat too high or low?
2. **Drive by hand:** do the handles go the way you expect, and at the right pace?
3. **Night:** gauges and screens readable, not too bright? Cab lamp with I.
4. **Walk about** in a cab, leave by the door and come back.
5. **An oncoming train**, by day and by night, at 350 to 150 m: do you see it change? And a standing train at a station as you roll in?
6. **Rain:** look up and round inside the cab.
7. **Take another train** in play: its new desk comes behind the loading screen.
