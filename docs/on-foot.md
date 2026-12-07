# On foot: tied to no train

The user, 6 December 2026: "I'd rather the passenger travel mode not do this. Just let the
pax do whatever they want. Dont tie them down. If they board a train, you can mark them tied
to the train. Come up with a proper logic", and, once the design below was agreed: "Do it.
Ensure everything is doable from controller POV. Not just keyboard".

Before this, Explore by time → a station → **Visit** made the train nearest the station
"yours": its speed and signal panel, the line-ahead card, the journey card, the cab and
passenger keys and its sound all belonged to a random train, and only that train could be
boarded from the platform.

## The states

| State | Reached by | Tied to a train |
| --- | --- | --- |
| ON FOOT | a platform start (Visit); stepping off a train; the trackside start | no |
| WATCHING | free camera, map overview, dispatcher desk | keeps whatever tie there was |
| PASSENGER | boarding any train at a platform door | yes, the one you are in |
| DRIVER | a cab: walking to its controls, or Dispatch → Take control | yes |

`main.gd` keeps `player_tied` (saved as the session's optional `tied`). WATCHING does not
change the tie: a driver watching his train from the free camera is still its driver, and
someone on foot who opens the free camera, the map or the desk is still on no train.

## The rules

1. **Untied unless inside a train.** `main.gd` still holds a `train` (about 250 references
   need one), but on foot it is only an *anchor*: the next train due at your platform, else
   at your station, else the nearest (`game/on_foot.gd` `anchor`, used by Explore by time's
   Visit and the development launcher's `platform:` view). The anchor is drawn like any other
   train; nothing on screen or heard belongs to it. Every few seconds it is replaced if it
   has left the railway or is more than 5 km away, so no far train is kept loaded.
2. **Board any train.** On a platform, every stopped train standing at your platform face
   offers its doors (`game/platform_walk.gd`): the prompt says *Board Coach S4 · M136 to
   Ernakulam Jn*. Boarding makes that train the session's (`main.gd` `_board_train`): AI
   drives it (no manual service), you are its passenger inside the coach you entered,
   tied, and its panels return.
3. **Stepping off unties.** At a stop, a door onto the platform puts you on foot again
   (`_untie`); the train is left to the AI and leaves without you.
4. **On foot the HUD shows the station, not a train.** The driving panel, the line-ahead
   card and the dispatcher's notice give way to the platform panel (`game/platform_panel.gd`,
   built from `game/menu_theme.gd`): the station's nameboard, the platform number, the clock,
   and the next five trains at this platform from the station boards' data
   (`game/station_board.gd`): booked time, id, name, from → to, arrival and departure, how
   late, and STANDING HERE on the one at the platform now, in the order of the time shown
   (departure, or arrival where the train terminates), as a station display lists them.
   Off a platform (free camera, trackside) it lists the nearest station's trains with their
   platforms (AT PLATFORM, ARRIVED for one in and going no further). A terminated train can
   still be boarded; its door says "M100, terminated here". The toolbar's
   Progress becomes **Boards**; F12 / hold View opens the station's full departure and
   arrival boards. The pause menu's heading says *On foot · Station · Platform n*, its card
   the next train here. Dispatch and the map work as always; no train is marked YOU, and
   **Take control** needs no handover: it puts you in that train's cab (DRIVER).
5. **Train keys explain themselves.** On foot, the cab, head-out, passenger, seat and follow
   keys do not jump into the anchor (`game/on_foot.gd` `refuse`). With a train standing at
   your platform, they take you to its nearest door, facing it, and say "A boards"; with none,
   they say which train is due next. Drive inputs (W/S, arrows, triggers, X, Space, H, O, R…)
   do nothing, with a reminder at most every six seconds. Tab (keyboard) is the free camera
   and back; 4 from the free camera is back on foot where you stood.
6. **Saves remember it.** A save made on foot reloads on foot at that platform, untied; one
   made in the free camera reloads there, untied. The session field `tied` is optional:
   saves without it (all before 7 Dec 2026) load tied, as they always did (`save_load.gd`
   `session_tied`; `save_validation.gd` refuses only a `tied` that is not true/false).
   Time skip on foot offers only a clock time and puts you back where you were.
7. **Streaming and sound follow the person.** On a platform or in the free camera the scenery
   streams around you, not the anchor. The anchor's cab and interior sound are off, its
   wind rush and traction are not "yours", and every train is heard from outside.

## Controls on foot

| Action | Keyboard / mouse | Xbox controller |
| --- | --- | --- |
| Walk / look / run / crouch | WASD / right-drag / Shift / C | LS / RS / hold RT / L3 |
| Board any stopped train at a door | Left click at the doorway | A at the doorway |
| Go to a standing train's nearest door | 4, Q, V, E, Home, End, Alt+1/2/3, PgUp/PgDn | hold D-pad ←/→, D-pad ↑/↓ (tap or hold), Y |
| Sit after boarding | Left click / E at a seat; Menu → Passenger coaches → Find an empty seat | A at a seat; Menu → Passenger coaches |
| Step off at a stop (unties) | Left click at an exterior doorway | A at an exterior doorway |
| Departure and arrival boards | F12 (again closes) | hold View; LB/RB, D-pad, X platform, B close |
| Dispatch (Take control = drive any train) | 9 on foot, D elsewhere | tap View |
| Free camera | Tab | hold R3 + D-pad ▲ (or Menu → Cameras & walking → Free camera) |
| Back on foot from the free camera or a viewed train | Tab or 4 | click R3, or hold D-pad ←/→ |
| Headlamp | L | D-pad → or RB |

The pause menu, the Train & view actions and Cameras & walking pages show the train's own
actions greyed out on foot, with the reason; Passenger coaches and the seat entries wait for
a train. Every page is navigated with the D-pad / LS, A and B as before.

## Where it lives

- `game/on_foot.gd`: the anchor, the platform panel's facts, `key_action` (the key → action
  table the keyboard path uses), `refuse` (what an untied player's train action does), the
  nearest-door offer, returning on foot, the on-foot F1 page.
- `game/main.gd`: `player_tied`, `_untie`, `_tie`, `_adopt_train` (the train switch shared
  by boarding, Take control and the anchor), `_board_train`, `own_train_id`; the gates in
  `_unhandled_input`, `_ui_action`, `_available_train`, `_physics_tick` (drive input) and
  `_toggle_progress`.
- `game/platform_walk.gd`: doors of every standing train, `nearest_door`, `step_to`.
- Controller: `controller_tsw.gd` (X, Y, hint bar), `controller_camera.gd` (D-pad taps and
  holds, presets), `controller_camera_shift.gd` (R3 and its chords) ask `refuse` with the
  same action names as the keys; `tests/test_on_foot.gd` checks each pairing.

## Not done (for later)

- Walking between platforms over the footbridges: on foot you stay on the platform face you
  started on or stepped onto (the free camera and "back on foot" move you elsewhere).
- `train` is still never null: the anchor stands in for it.
- A train's wind rush is only ever heard from the train you are in, as before; on foot no
  train has one.
