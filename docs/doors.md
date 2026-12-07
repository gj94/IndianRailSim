# Doors the player works (4 December 2026)

The user asked: "Allow players to control the door open and close. Consider a stop
done as long as doors are open for a minimum period. Don't apply this to AI trains
as that will need a day remake."

## How it plays

- **Assist:** Home → Settings → Assists (or Pause → Assists) → *Doors · Automatic
  doors*. **Off by default** (the Realistic preset): you open and close the doors of
  the train you drive. On, they work by themselves as before. *Everything on* turns
  them back to automatic; *Everything off* leaves them to you.
- **O** (controller **A** while driving; also Pause → Train controls → Open / close
  doors) opens the doors when the train is stopped at a booked stop with the whole
  train on the platform. The side is chosen for you: the platform side. **O** again
  closes them.
- People get off and on as before while the doors are open. When everyone is
  through, the doors **stay open** until you close them.
- **The stop counts** once the doors have been open **20 seconds**
  (`MIN_DOORS_OPEN` in `sim/passenger_service.gd`), summed over every opening at
  that stop.
- **Closing earlier:** the stop is not counted yet; open again to finish it. If you
  leave anyway, the stop shows **NOT SERVED** in the timetable and counts among the
  skipped calls in PROGRESS (F12); a notice says so as you leave.
- **Closing after 20 s but before the exchange is done:** the stop counts. Anyone
  already at or through a doorway carries on through; the rest stop where they are:
  boarders stay on the platform (they walk off along it), and passengers who had
  not yet reached a door sit down again and get off at the next stop. Opening again
  at the same stop lets only those left on the platform board.
- **No traction while the doors are open** (as before, and as on Indian Railways'
  EMU, MEMU and Vande Bharat door interlocks): power is cut until they are closed,
  and a notice says why if you try.
- **At the terminus** the train waits for you to open the doors and unload before
  it goes to the depot (the status says so).
- **Doors stay automatic** while AI drives your train, and while you ride as a
  passenger (seated). Handing your train to AI with the doors open lets AI close
  them once the exchange is done; handing over before you opened them lets AI do
  the exchange.

## The HUD

While you are stopped at a booked stop, or the doors are not shut, the driver's
strip has a **DOORS** row (`game/hud_strip.gd`, parts from `game/menu_theme.gd`):

- the state as a chip: CLOSED, OPENING, OPEN · LEFT/RIGHT, CLOSING;
- a bar filling towards 20 s, gold while it fills, green once the stop counts;
- the words: *Open them to serve the stop*, *Counts in 12 s*, *Stop counted ·
  exchange done* (or *N still moving*), *Closed early · 12 of 20 s*, the reason
  the doors cannot open (*The whole train must be on the platform*), and how
  many were left on the platform;
- the key cap and what it does now: **O open** / **O close** (**A** with a
  controller).

## Only the player's train

`RailWorld.door_control_train` names the one train whose doors are manual; the game
sets it every frame (`game/door_control.gd`): the train you drive, by hand, with
the assist off, not seated as a passenger. `Passengers.manual(w, t)` is true only
for that train while `t.automatic` is false. Every other train — and every AI
train in the native driver, which never reaches the script for an automatic
train's doors — runs exactly the code it ran before:

- the door slice only adds `if p.has("held")`, a key only a manual-door train has;
- the automatic opening only asks `manual()` (false at `not t.automatic` for AI)
  and erases `door_call`, which only a manual-door train has;
- `Timetable.observe` asks `Passengers.unserved()` at a departure (false without
  `door_call`); the depot asks `awaiting_doors()` (false for AI).

Proof: `tools/compare_state_hash.gd -- --clock=08:00|22:00 --minutes=5 --sync
--hz=30` before and after, native core: identical SHA, `a165fd1147dc6cc9` at
08:00 and `575b79d6b6e88803` at 22:00 (5 minutes at 30 Hz, all trains AI). The
prepared day needs re-sealing because `sim/` changed (`tools/reseal-day.*`), not
re-making.

## The record

All kept in the passenger record (`t.passengers`, saved with the train), and only
on the player's train:

| Key | Meaning |
|---|---|
| `door_call` | the call whose doors are the player's |
| `held` | the player is holding the doors open |
| `open_call`, `open_total` | seconds open at that call, summed |
| `served` | the call that has had its 20 s |
| `natural` | when the exchange itself would end (F12 countdown) |
| `left` | boarders left on the platform by the last closing |

A call left unserved gets `skipped` and `unserved` in the timetable's stop.

## Tests

`tests/test_manual_doors.gd`: shut until opened; open after the exchange until
closed; closing before 20 s (unserved, reopen boards only those left, time summed);
closing after 20 s (served, exchange stopped, nobody walks through shut doors);
alighters not yet at a door ride on to the next stop; open refused moving, off a
booked stop or without a platform; NOT SERVED and PROGRESS counts; AI and other
trains byte-for-byte as before; handing to AI with the doors held, and before
opening.
