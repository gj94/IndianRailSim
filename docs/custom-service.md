# Custom service

Journeys, **Custom service**: the player picks a train from a fixed list, puts the stops in order, sets times, service type and priority, and runs it as one more train of the day.

## What is checked

Everything is looked at again after each change, on a thread; half are done within 40 ms. No railway is run.

| Check | Result when it fails |
|---|---|
| Are the stops connected in this order, for a train of this length and power | Says which leg; offers a station where the train can turn round |
| Can the times be kept with every signal green, plus 5 % | The arrival moves later, the stand is kept, the asked time stays shown |
| Is there time to turn round (5 min, or 15 with a run-round) | The stand gets longer |
| Is the start platform free at the departure, by what the day's trains really did | Offers the next free time and other free platforms |
| Does the train fit the start platform | Offers other platforms |

Not checked: other trains on the way, and platforms at later stops. They are the dispatcher's. The page says so in one line.

A new service opens with WAP-7 + LHB at the station last started from (Ernakulam at first) and the next full five minutes by the clock of the PC.

A journey starts and ends at stations with signals; halts can be stops between. It leaves between 00:02 and 23:59, lasts at most a day, and may run past midnight.

## How it starts

1. The day's last five-minute state at least two minutes before the departure is loaded.
2. The railway runs on for a second, so that its dispatcher has looked round once.
3. The train is put on its platform when `ServiceLifecycle.can_enter` and `way_out.shut_in` allow it. Until then the railway runs on under AI, at the latest to a minute before the departure. If the platform is still held then, the page says by whom, and its check knows it from then on and offers another time or platform.

Nothing in the day's files changes, so there is no reseal. A saved journey holds the custom train like any other. **Restart** starts it as it was last played, also when it has been deleted from the list since.

## Files

| File | What |
|---|---|
| `game/custom/rules.gd` | The decisions: spare time, priorities by type, whether any train may have 90 or more, stands, limits |
| `game/custom/consists.gd` | The trains on offer |
| `game/custom/check.gd` | The checks. Plain data in and out |
| `game/custom/routing.gd`, `running.gd` | Copies of the timetable builder's (`tools/tt_builder/check/`), which many of its tools load. `test_custom_service.gd` fails when they drift apart |
| `game/custom/road_model.gd` | Stations, platform roads and the ways between them, from the railway |
| `game/custom/start_roads.gd` | Who stands where and when, from the day's last state |
| `game/custom/start.gd` | The loading thread's part |
| `game/custom/services.gd` | My services, in `user://custom_services.json`; stations by code, so the list outlives a new day |
| `game/custom/page.gd`, `picker.gd` | The page and its lists |

`tools/prepare_railway.gd` writes the road model to `data/prepared/custom_roads.bin` with the build (`--roads-only` for it alone). From source without that file it is worked out once (3 to 11 s) and kept in `user://`.

A new day or a new line needs nothing here: the start table comes from the day, the roads from the build.

## Trying it

- `--script res://tests/run_tests.gd -- --filter=custom`
- `--script res://tools/check_custom_service.gd [-- --case=halt]` drives five services to their yards under AI: a halt, a reversal, past midnight with a diesel, a long run, a run-round. Some minutes each.

## Left for later

At nine stations, in one direction each (Dindigul, Walayar and others), there is no yard to go to: the empty train stays on its platform after the last stop; the page does not say so yet.

Start in the depot; a map beside the stops; beginning from a service of the day with another train; passing a station without stopping to choose the way; freight.
