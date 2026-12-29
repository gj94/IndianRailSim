# Goods locomotives in the timetable

Two uses, both only a kind of train in `sim/stock/ported_stock.gd` (`CHOICES`):

| Kind | What | Book at most |
|---|---|---|
| `icf_wag9`, `lhb_wag9` | a WAG-9 before passenger coaches | 100 km/h, written as `speed_limit_kmh` |
| `wag9` | a WAG-9 alone, 20.6 m | 100 |
| `wag12` | a WAG-12B alone (both halves), 38.6 m | 120 |

A WAG-9 before coaches takes the mass, pull and top speed of the rake it stands in for, as every
engine in `LOCO_VARIANTS` does. The rake's own 110 or 140 km/h would be too much for the real engine,
so the timetable has to give the limit.

## A light engine run

An engine alone needs nothing special in the timetable: `Stock.light_engine(kind)` tells it by its
kind. It is a service with `journey.category` `local`, the priority of a local, `scheduled_entry` true
and two stops, the platform roads where it starts and ends. An operating wait is a stop like any other.

- **Nobody aboard.** `t.passengers` stays empty (`sim/passenger_service.gd`): no doors, no exchange, no crowd.
- **No board and no announcement** (`game/station_board.gd`). A station at which only light engines call
  stays quiet (`game/station_calls.gd`), and nobody on the platform steps forward for one.
- **Troubles:** nobody pulls the alarm chain or is taken ill on it. An engine failure can meet it.
- **From yard to yard by itself:** `sim/depot_starts.gd` brings it out before departure and
  `sim/depot_workings.gd` puts it away after its last stop, as for every train. This needs a depot at
  both ends that leads the right way. A depot road itself cannot be booked as a stop.
- **In the browser** both uses are under "Goods locomotives and light engines".

## Not there yet

- **Walking in the engine:** since R135 the driver can stand up in the cab and reach its side doors (`game/cab/floors.gd`);
  there is no way through to the machine room. Both cabs of either engine have working desks, gauges and handles
  (`game/cab/wag9.gd`, `wag12b.gd`; `docs/cabs/`), not yet seen on a screen from a train of the timetable.

Tests: `tests/test_light_engines.gd`, and the two lists in `tests/test_ir_stock.gd`.

## For the main PC: a patch that must go in

`docs/whole-map/main-pc-goods-engines.patch` changes two files that belong to the main PC, so it is
not applied on this branch. Apply it with
`git apply docs/whole-map/main-pc-goods-engines.patch` when this branch is merged.

- `game/main.gd`, `_has_passengers()`: a light engine has none. Without this line, pressing V and
  then Page Down in a light engine freezes the game.
- `game/launch.gd`, `STOCK`: the names of the four new kinds.
