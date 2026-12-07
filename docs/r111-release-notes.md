# R111: traffic on the roads, yards at work, the dry Palakkad gap, and a developer start (6 December 2026)

Everything in R111 is drawn or started differently; the railway, the timetable and saves are
R110's (the day's 64-replay seal is unchanged). Saves from R110 load.

## The world
- **Road traffic** on the map's own roads near you (`road-traffic.md`): hatchbacks, saloons,
  MPVs, autos, motorbikes and scooters, lorries, Tata Ace mini-trucks, red-and-yellow KSRTC
  buses and private buses in Kerala's colours (blue mofussil, green city, maroon limited-stop;
  private buses in Tamil Nadu). They keep left, thin out at night and show their lamps.
  **Level crossings:** the road lamps flash about 10 s before the barriers come down; traffic
  stops at the STOP line and queues on both sides until the train has passed and the barriers
  lift. Graphics -> Road traffic: Off / Light / Busy (Busy by default; Light on the
  Performance preset).
- **Yards at work** (`yard-scenery.md`): stabled rakes on Ernakulam Jn's pit lines (an LHB
  rake; ICF coaches with a WDM-3D shunter) under a steel pit-line shed with a washing apron, and
  on Shoranur Jn's yard roads (LHB with a WAP-7, a MEMU, a WAG-9 with ICF coaches) beside a yard
  office. High masts light both at night. Scenery only: no train ever uses those roads.
- **The Palakkad gap and Tamil Nadu** (`palakkad-gap-scenery.md`): the land dries gradually
  from Palakkad to Walayar: clumps round wells and villages with open fields between, tamarind
  and neem along roads, palmyra palms, red-brown ground, Tamil-style houses from Kanjikode.
  Wind turbines turn at Kanjikode (KSEB's and KINFRA's farms) and on the plains towards
  Coimbatore, with red lamps at night; the distant plain is khaki under green hills.
- **Nothing stands in a track any more** (`lineside-clearance.md`): signals (over 2,000 backplates
  inside a track's gauge, worst in Kayamkulam's narrow six-foot), work-site rails lying across
  the line, an OHE drop tube at Chengannur, station nameboards on a neighbouring track, the depot
  workshop over depot roads, platform ramps at Kayamkulam and Palakkad, the shed fittings on
  Varkala's and Mayyanad's narrow islands, and an elephant fence at Madukkarai. Level-crossing
  boom discs no longer glow at night with no train near.

## Trains
- **Run-rounds are drawn** (`train-ends.md`, `reversing.md`): when a hauled train reverses at
  Ernakulam or Shoranur, its coaches stay where they stopped while the locomotive uncouples,
  runs out, crosses over, runs back past the rake, crosses back and couples on (11-14 minutes of
  the 15-minute turn), then drives from its other cab. Your own train at a booked reversal still
  changes ends at once.
- **The back of a train** as Indian Railways mark it: hauled rakes carry the yellow "X" (LV)
  board and a flashing LED tail lamp; MEMUs, DEMUs, Vande Bharats and a trailing push-pull loco
  show steady red tail lamps. (They showed white head lamps at the rear, and MEMU cabs coupled
  face to face inside a train had theirs lit.)
- **Sleepers** in full sun read weathered grey-brown with rust at the fastenings, not near white.

## Developer start (`dev-launcher.md`)
- One command starts a journey with no menus: a save, or a service at any time (to the second),
  in the view you ask for (cab, head out, a passenger view or seat, a platform, beside any track,
  free, tied, outside, the dispatcher's desk), with the AI or you driving, at any speed:
  `tools/dev-launch.ps1 -Service V011 -Time 07:20 -View headout:right:back -Speed 8` from source,
  or `TrainGame.exe -- --dev-service=V011 --dev-time=07:20 --dev-view=headout:right:back`.
- **Ctrl+D on Home** opens the same choices as a page, with the matching command to copy.

## Dispatcher
- The straightened diagram drew Ernakulam's yard line 289 km long, so a rake on it showed near
  Karuvatta; every depot and yard track is now checked on both maps.
