# Xbox controller

Current source controls. Xbox 360, One, Series and Elite use Godot's
standard layout. Elite paddles follow the controller's own assigned buttons.

Open **Pause → Reference → Controller layout** for separate **Driving**, **Walking**,
**Cameras**, **Menus** and **Journeys** pages. LB/RB switches tabs, RS scrolls, A selects and
B returns to the caller. Controller preferences retain deadzone, look sensitivity,
vertical inversion and vibration. Old layout preferences migrate to this scheme.

## Driving

| Input | Action |
| --- | --- |
| RT / LT | Increase / decrease the combined power/brake handle |
| B | Horn, including following exterior views |
| Tap X | Give driving to AI |
| Hold X (0.65 s) | Take manual control at coast; release inputs before driving |
| Y | Stand up; AI takes over |
| A | Context interaction / confirm; driving at a stop with Automatic doors off, open / close the doors ([doors.md](doors.md)) |
| RB | Reduce power toward coast; never applies braking |
| LB | Release braking toward coast; never applies power |
| Menu | Pause, save/load, settings and remaining actions |
| Tap View / hold View | Dispatch / service progress |
| Hold R3 + RB / LB | Windscreen wipers a step on / back: auto, off, intermittent, slow, fast (keyboard Z / Shift+Z; [windshield-rain.md](windshield-rain.md)) |

Hold a bumper to reduce its matching range; release to hold. Bumpers stop at
coast, override simultaneous triggers and never take control from AI. Walking
keeps RB as the torch; headlights no longer use a driving bumper.

Released triggers hold the selected handle. LT wins simultaneous trigger input.
Crossing zero pauses at coast for 0.24 seconds with a light vibration. Continue
holding to cross, or release/re-pull to cross immediately. Triggers never silently
take driving from AI. There is no emergency-brake face/bumper binding; it remains
in Pause → Train & camera → Driving actions and on keyboard Space.

## Walking and passenger seats

| Input | Action |
| --- | --- |
| LS / RS | Walk and strafe / look |
| Hold RT / L3 | Run / toggle crouch |
| A | Interact, sit in an available passenger seat, use private doors, board or alight |
| Y | Stand from a seat, or sit at nearby driver controls |
| D-pad Right or RB | Headlamp |
| D-pad Down / Up | Next carriage toward tail / locomotive, only where no gangway lets you walk (WAP-7 to coach) |
| Hold either Up/Down (0.65 s) | Return to locomotive standing |

Getting up, changing carriage and entering free observer view give driving to AI.
Returning to the driver's seat leaves AI enabled until explicit takeover. Taking
manual control is blocked on foot or in a passenger viewpoint. D-pad transfers
work in a moving WAP formation despite the lack of a physical locomotive gangway.
The end of the rake does not wrap. Vertical order follows the active driving end.
Connected passenger gangways are crossed by walking with LS; no A press or
viewpoint transfer is needed. You can turn back while between coaches.

At a passenger seat, D-pad Left/Right cycles the row's left head-out, interior and
right head-out. It preserves the selected coach and seat. Y stands up. At a stopped
platform, use A at the appropriate doorway to board/alight.

## On foot, on no train (7 December 2026)

A platform start (Explore by time → Visit), stepping off a train and the trackside start
leave you on no train ([on-foot.md](on-foot.md)). Every train is the AI's; the top-left
panel lists the next trains at your platform.

| Input | Action |
| --- | --- |
| A at a doorway | Board any stopped train standing at your platform: you ride it as its passenger, AI driving |
| A at an exterior doorway (aboard, at a stop) | Step off: on foot again, the train leaves without you |
| Hold D-pad ←/→, D-pad ↑/↓ (tap or hold), Y | Go to the nearest door of a train standing here (or hear which train is due) |
| Hold View | The station's departure and arrival boards (LB/RB, D-pad, X platform, B close) |
| Tap View | Dispatch: **Take control** puts you in any train's cab |
| Hold R3 + D-pad ▲ | Free camera |
| Click R3 / hold D-pad ←/→ (free camera) | Back on foot where you stood |
| LS / RS / hold RT / L3 / D-pad → or RB | Walk / look / run / crouch / headlamp |
| Tap or hold X, R3 + D-pad ◀, R3 + Y | No train to drive or sit in: a short reminder (RT still runs on foot; in the free camera RT/LT set its speed) |

After boarding, walk to a seat and press A, or Menu → Passenger coaches → Find an empty
seat. Menus show the train's own actions greyed out on foot.

## Cameras

From pilot, the first D-pad Right is right head-out and the first Left is left
head-out. Subsequent horizontal taps cycle only these following views:

Right head-out → close exterior → far exterior → rear of train → left head-out.

The cycle wraps; holding either horizontal direction returns to pilot. It does
not visit passenger or free cameras. These camera changes preserve driver/handle.
LS changes distance and angle in a following exterior view without detaching.
RS looks/orbits. Up/Down enters carriage walking as described above.

### Train Sim World style camera (29 November 2026)

Follows Dovetail's published TSW Xbox layout
([controls guide](https://support.dovetailgames.com/hc/en-us/articles/36105734473234-Train-Sim-World-Controls-Guide)):

| Input | Action |
| --- | --- |
| RS | Look around inside; orbit a following camera |
| LS up/down | Zoom in the cab and passenger views (following views: distance/angle) |
| Click R3 | Switch between the inside view you are in and the last outside camera |
| Hold R3 + LS | Zoom (the cab view from an 82 to a 24 degree field of view) |
| Hold R3 + LT / RT | Lower / raise the camera (inside views up to 0.4 m; outside the pitch) |
| Hold R3 + L3 | Reset zoom, height and look |
| Hold R3 + D-pad Left | Cycle inside cameras: driver → passenger → head-out left → head-out right |
| Hold R3 + D-pad Right | Cycle outside cameras: chase → far chase → rear → free |
| Hold R3 + D-pad Up | Free camera |
| Hold R3 + D-pad Down | Hide/show the HUD (photo view) |
| Hold R3 + Y | Return to (or, seated, remember) your passenger seat |
| Hold R3 + RB / LB | Wipers a step on / back (see Driving) |

While R3 is held the triggers never move the power/brake handle and LS never
walks. Holding R3 shows a card listing these chords; a long hold released with
nothing pressed does nothing. On foot, as in TSW: hold RT to run, click L3 to
crouch, D-pad Right toggles the headlamp (RB still works).

Sitting remembers the passenger seat automatically; R3 + Y while seated updates
it and saves the current look direction. Each service has its own seat, included in saved
journeys. End returns and Shift+End remembers on keyboard. Skip forward can
return you to the same passenger seat; change this on the skip menu or in its
settings. If the service finishes, you return to the platform instead.

Free observer view is under Pause → Train & camera → Cameras & walking. It starts
at the nearest station platform; LS moves, RS looks; RT flies faster and LT slower (1 to 400 m/s, kept between uses; the triggers were the zoom until 6 Dec 2026). AI drives.
Hold horizontal D-pad to return to pilot. Holds execute without first firing taps;
focus loss, pauses and reconnects cancel incomplete gestures.

## Menus and dispatch

Pause has five sections: Journey, Train & camera, Settings, Reference and Session.
LB/RB changes section and remembers your last action in each. D-pad/LS moves,
A selects, B returns one level or resumes from the hub. Keyboard Q/E changes
sections, arrows/Enter navigate, and Esc follows the same submenu parent.

Dispatch has four focus areas: map/timetable, services, inspector and activity.
LB/RB moves between them; each remembers its last visible control. X (also L3)
returns to **your assigned train**, clears filters that might hide it and centres
the map at a useful local zoom. Y toggles following the **inspected** train and
returns to the map. Moving the map stops following. View switches the timetable.

On the map, LS pans, LT/RT zooms and D-pad chooses a visible target; A inspects.
In the other areas, D-pad/LS navigates controls and RS scrolls that area's content.
Your train is blue and marked YOU; other trains are amber, with their full occupied
length shown. Service filters offer Active, Waiting and All. Dispatch tools expand
inside the inspector. Viewing another train preserves assignment; taking control
and deleting a train retain separate confirmation screens.

The HUD indicates AI/manual ownership. A hold-progress panel explains pending
X, View and D-pad gestures. Disconnect/focus loss pauses; release controls before
resuming. Keyboard and mouse remain available.

Home and departure browsers use the same A/B and LS/D-pad navigation. In a
stock, timetable, sort or station dropdown, A commits, B cancels and LB/RB page
through the available choices. Shoulder presses stay inside that dropdown.
Explore by time: LB/RB steps five minutes when no picker is open; X finds the
selected service, Y fits the route. D-pad right from the roster enters the map;
left from the map returns to the roster. Near station filters services within
15 km along the railway. A on a roster inspects before an explicit boarding action.

Passenger menus include Choose coach (class/free seats), Find an empty seat and
Return to saved seat. Choosing a carriage stands you in its aisle with AI driving.
See [journey library](journey-library.md) for Home settings, favourites, passenger
boarding, recovery feedback and playtest steps.

## Signal HUD

Pause → **Settings → HUD, recovery & tools → Next-signal HUD** chooses
**Aspect + distance** (existing default) or **Distance only**. Distance-only mode
has a neutral distance readout with no aspect word/colour. It also suppresses
proceed notifications/chimes and automatic return to ×1 on clearance, which would
otherwise reveal the hidden aspect. Dispatch remains a complete operational view.
The preference persists independently of saved journeys.

## Validation and playtest

The current source-scene regression is `tools/check_controller_qol.gd`, supporting
`--fleet=lhb`, `icf`, `vb8` and `vb16`. The camera/navigation entry points delegate
to it. Walking geometry/acoustics retain their separate fixture. Headless tests
cover handle shaping/detent, ownership, menu parents and signal presentation.

On a physical controller: cross coast slowly in both directions; check the vibration
and hold duration. Stand with Y, walk, tap Down through coaches, sit using A and
try both row head-outs. Hold Up to the loco, Y to sit and X to take over. Check that
following views retain manual driving. Read all guide tabs and try distance-only
signals in daylight/night. Synthetic event tests do not validate physical pad feel.
