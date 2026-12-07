# Coach doors and the last vehicle (1 December 2026)

Drawing only. Nothing the simulation reads changed: formations, lengths, door
times (`sim/passenger_service.gd`, three seconds to open, three to close) are as
before. Saves and the operating day are unaffected.

## Side doors

Before: the doorway was a hole cut by the body shader that grew from the middle of
the door as it opened, so the model's own door melted away, and a flat stand-in
panel swung outwards (Vande Bharat: slid over the body). On the gj94 stock the cut
never worked at all (most of its surfaces are standard materials), so the stand-in
covered a door that stayed shut.

Now (`game/coach_side_doors.gd` says how each kind moves; `game/passenger_portals.gd`
does it):

- **ICF and LHB:** the model's own leaf (`DOOR_*_PIVOT`) swings 86 degrees inwards
  on its hinge, into the vestibule.
- **Vande Bharat:** the model's own plug door (`DOOR_*_SLIDE`) steps 4.5 cm out,
  then slides along the outside of the body towards the middle of the car.
- **gj94 stock** (Amrit Bharat, Tejas, Humsafar, Garib Rath, Antyodaya, pantry,
  double-decker; MEMU, DEMU, EMU): the door is drawn as part of the body, so the
  doorway is cut out of the body and drawn again on a leaf of its own: one leaf
  swinging in on the coaches, two leaves parting into the wall on the unit cars.
  Doorways were measured from the models (`DOORWAYS` in `coach_side_doors.gd`;
  0.79 by 1.85 m leaves on the coaches, 1.2 to 1.5 m double doorways on the units).
  So that the body can be cut, its standard materials are drawn with
  `game/shaders/door_cut_body*.gdshader`, which reproduce the features they use
  (colour, texture, normal map, emission, alpha glass); a closed door looks as
  before.
- The body is cut the full width of the doorway as soon as the door starts to move,
  and the leaf covers it until it has moved away. Leaves move eased.

Cost: a gj94 leaf is only the body's triangles in its doorway (400 to 900), cut once
per coach type the first time one is built: 55 to 80 ms on the main thread, once
a session per type (about 150 ms more for the very first, loading the shaders).
Doing it on the build queue's worker thread deadlocked (reading mesh data there
waits on the main thread), so it is not done there. Leaves are drawn within 60 m
of the camera; a unit-car leaf that has slid fully into the wall is not drawn.

## Ends of the rake (`game/coach_ends.gd`)

- A gangway with no coach beyond it (the coach behind the engine) is shut: ICF
  coaches have their own end door; LHB and gj94 shells are given a steel end door.
- The last vehicle's rear is closed off flush with its gangway frame, in the end's
  colour, and carries the last-vehicle marks as photographed on running Indian
  trains: a tall, narrow **X in plain yellow paint** on the closed end, and the
  small **red LV board with white letters** low on the right, by the buffer. End
  wall and frame positions were found by casting rays at the models.
- Vande Bharat and the unit cars end in cabs and carry neither. The rear of the
  train is the end of the formation away from the engine.

## Checked

- `tests/test_coach_doors.gd` (9): leaves swing inwards on either side, ease, plug
  then slide, unit leaves part, the ICF/LHB/VB leaves are the models' own, a gj94
  door is cut out and moved and its body can be cut, a converted material keeps its
  values, only the last vehicle is marked (also when turned), VB carries no marks.
- Pictures from a scene of single coaches (`.local/doors/capture_doors.gd`):
  ICF, LHB, Vande Bharat, Amrit Bharat, MEMU, double-decker at 0, 25, 50, 75, 100%
  open, and both ends. Some in `art/ui/coach-doors/`.

## Not done

- The red tail lamp (flashing at night) is the model's own lamps as before.
- The double-decker's leaf carries a strip of the yellow body band beside it.
- Not looked at in the running game, at a platform, or at night.
