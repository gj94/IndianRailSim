# Train Game Project — Handoff Brief

_Prepared 27 Sep 2026 for continuing on a Windows PC session with Claude (Claude Code or Claude Desktop). Paste or attach this file at the start of the new session._

---

## 1. What I want to build

A **3D train game** where I can be either a **dispatcher** or a **driver**, and switch between them at will.

### Core requirements
- **24 Nov 2026 lively timetable and dispatcher rework:** resume the incremental
  179-service day, aiming to be as true to life as possible. Lower-priority trains
  get sidelined organically into loops while expresses pass them, and VB has even
  higher priority. Do a targeted dispatcher rework (keep interlocking/safety, rework
  priority aging so a lower category never outranks a higher one, look further ahead
  for passes, protect VB single-line turns), not a full rewrite. Long passenger
  waits are fine: Indian passenger schedules have large waits built in. Replace
  the strict wait gates with true-to-life ones. Use a lighter evidence process:
  tests plus normal/delayed runs per step, repeatable, no hash/archive ritual.
  Roster stays179. GitHub gets code + small assets only.
- **30 Oct 2026 incremental timetable rebuild:** construct a separate new day
  one train at a time, calculating achievable arrivals at every call before
  fitting the next working against shared capacity. VB has fewest calls and
  actual fast acceleration; superfast has more calls, mail/express more again,
  and passengers call throughout their route. Preserve physical constraints,
  plan crossings and overtakes explicitly, and check individual journeys.
  See `incremental-timetable-2026-10-30.md`; R48 remains available during this work.
- **29 Oct 2026 optional timetable release:** the user explicitly asked to publish
  despite excess waits because other timetables remain selectable. R48 ships the
  fully completed179-service V2 day with a visible long-wait disclosure. Keep
  all safety, complete-call/departure, terminal-clearance and population checks;
  retain the original failed wait audits and an explicit release exception.
  Both later177 experiments are archived; do not continue cutting or optimizing
  to meet the waived wait gates. Publication and primary-source integration are complete.
- **28 Oct 2026 additional trimming authorization:** the user said, "Cut a few
  more services later if needed." Modest further cuts below200 are authorized
  for future V2 candidates based on actual outcomes. This supersedes the former
  200-service floor; retain every acceptance gate and all retained service fields.
- **27 Oct 2026 overnight continuation:** after an unrelated PC restart, the user
  asks to continue overnight until ready and permits trimming a few services.
  Target200 by removing eight evening mails from208; preserve all remaining
  service records, K1, V2-only scope and every safety/wait/physical/recovery gate.
  The original at-least200 floor was subsequently superseded on28October.
- **26 Oct 2026 Network208 scope correction:** the user explicitly says not to
  bother with Classic dispatcher for208. Validate, prepare and install Network208
  for V2 only: normal baseline plus the delayed-driver recovery run. Preserve
  certified Classic Standard/Intensive choices and historical Network evidence.
  All other Network acceptance gates remain unchanged.
- **26 Oct 2026 continuation:** the user explicitly resumed the realism work
  beyond 10:00 until ready. Plan the 208-service day around the finite capacity
  of single-line sections, including opposing flows and full-tail clearance;
  double-track departure spacing cannot simply be reused. Preserve the original
  gameplay scope and acceptance gates.
- **26 Oct 2026 passenger and traffic realism:** work until 10:00 AM Singapore
  on continuous passenger gangways, position-dependent coach-end bogie sound,
  reliable passing-train sound when looking around, and safe boundary portals.
  Build a new representative timetable with at least 200 services across day
  and night, including credible long-distance identities beyond the map.
  Locals, mails, superfast and VB should differ through stops and physical
  performance, with natural overtakes. See `realism-work-2026-10-26.md`.
- **24 Oct 2026 predictive dispatcher V2:** retain selectable Classic dispatch;
  Compare both train ETAs and following versus overtaking order explicitly by
  projected priority-train punctuality gain versus lower-priority delay. Balance
  Kollam's six passenger roads three per direction for now; this is a reconstructed
  interim layout, not a claim that its real crossover network is reproduced.
  Rebuild compatible Classic and V2 prepared states after the layout change.
  add asynchronous multithreaded forecasts comparing future overtakes using
  train/line speeds, traction, braking, booked dwell, platform compatibility and
  full-rake clearance. Consider onward running when the slower train can reach
  a suitable next loop before delaying its follower. Validate detached proposals
  against live state through existing interlocking. Prepare tested V2 timetable
  starts/time states/encounters, with a revised Intensive day spreading K1 passes
  along the corridor. Preserve Classic variants. Work at least six further active
  hours from 24 Oct 22:33:56 Singapore and past 04:00 the next morning.
  See `dispatcher-v2-work-2026-10-24.md` for the fixed window and evidence.
- **24 Oct 2026 overnight map refinement:** improve terrain relief, graded
  paths/roads and coherent Indian countryside around the unchanged railway.
  Remove floating/abruptly ending scenery; preserve simulation and prepared
  timetables. Work at least six hours and until at least 10:30 AM Singapore time.
  See `overnight-map-2026-10-24.md` for the fixed window and validation scope.
- **22 Oct 2026 travel QoL:** a lightweight game home with pre-journey settings;
  bounded hidden scenery lookahead for fast-forward; service-specific passenger
  seat bookmarks with controller recall and optional return after all time skips.
  Preserve simulation/timetable data. Publish first, then continue a separate
  two-hour minimum QoL pass.
- **22 Oct 2026 menu QoL:** a consistent pause hub with Journey, Train & camera,
  Settings, Reference and Session sections navigable by LB/RB; remember focus
  and submenu parents. Dispatcher needs explicit own-train locate, follow,
  logical controller focus areas and clear train occupancy. Explain loading
  stages and preserve main-thread scene ownership. No simulation/timetable
  changes or full-day regeneration for this presentation release.
- **21 Oct 2026 departure/branch correction:** complete both AI departure horn
  calls before moving, including the player's service after handover. Manual
  takeover cancels the ceremony even while paused. Depot restrictions apply
  only to the selected branch and remain until the full rake clears it; shared
  station-to-junction running track retains the adjoining line's limit.
  Validate both full operating days and a delayed run before release.
- **21 Oct 2026 event skip:** advance the actual railway until the earliest
  enabled stop approach (1 km or earlier comfort braking), one-minute warning
  before crossing/overtaking/being overtaken, or a holding signal permitting
  movement. Persist separate event switches. Show a read-only dispatcher locked
  to the player's train, with bounded snapshot overhead and 3D/audio disabled.
  Preserve safe cancellation, AI ownership and the existing clock/stop choices.
- **21 Oct 2026 Epic graphics:** integrate `codex/extreme-visual-fidelity` as an
  optional Epic preset. Preserve High as default and R39 road/OHE corrections;
  verify native visuals and the five-loaded-train case, then publish full and
  incremental downloads without repeating timetable rehearsals.
- **21 Oct 2026 scenery consistency:** connect OHE registration equipment to
  its supports/wires, reduce gaps in wire shadows, and keep roads clear of
  station compounds, platforms and open waterways. Give bridges connected
  approaches and visible supports. Preserve railway operation; the user
  explicitly excludes timetable reruns for these graphical changes.
- **21 Oct 2026 updater throughput:** batch and pipeline verified LAN blocks
  while retaining signature/hash checks and recoverable installation writes.
  Existing installations should be able to adopt the faster small launcher
  without downloading another full game ZIP.
- **20 Oct 2026 wait comfort:** slow passengers may accumulate substantial delay
  while giving way. Aim for at least 70% of meaningful extra waits under ten
  minutes, 90% under twenty, 98% under thirty and all under forty-five. Ten
  minutes is not a hard maximum. Do not hide lateness by padding the passenger
  schedule. Share one ready-to-depart age across successive express overtakes,
  keep booked dwell/passenger exchange separate, and retain physical route
  protection.
- **20 Oct 2026 detailed sound and alternate operating days:** independently mix
  rolling hiss, joint clacks, squeal, own wind, passing air, floor thumps, rattles,
  traction, fans, horns, compressor, ventilation, footsteps, doors and brake air.
  Preserve existing settings when splitting shared channels. Investigate the
  B042/B002 reverse overtake and correct its schedule in a separate, larger
  selectable timetable. Keep the original day; require at least ten distinct
  overtakers of the slowest through passenger in the audited AI baseline,
  without speed caps, forced passes or weaker interlocking.
- **20 Oct 2026 manual departure horns:** automatic paired departure horns apply
  only to AI driving. Taking manual control stops an automatic call and cancels
  the queued second call; the player's horn button remains independent.
- **20 Oct 2026 forward dispatch:** admit a following train against a protected
  future platform vacancy even when the automatic vacater is already overdue.
  Preserve the opposing arrival, full-rake clearance and the vacater's escape
  berth. Prepare station arrivals across clear automatic blocks earlier, report
  the full continuous clearance, and validate the complete busy timetable plus
  delayed driving before refreshing the prepared departures and traffic preview.
- **20 Oct 2026 smaller updates:** preserve exported resource fidelity while
  splitting stable bulk assets from code/UI; compress update transfers and
  automatically choose the smaller of missing blocks and the full ZIP. Keep
  signed integrity, interruption recovery, old-installation migration and saves.
- **20 Oct 2026 service traffic preview:** show every baseline-simulated crossing
  and completed overtake for the selected home-page service, with approximate
  time, location and the other train. Keep selection instant, show reciprocal
  overtake roles, support controller scrolling, and distinguish the baseline
  from dynamic outcomes after manual driving.
- **20 Oct 2026 stationary visuals and controls:** smooth outside-world shadows
  on stationary trains, consolidate duplicate speed boards without changing
  operating limits, and map RB to power reduction / LB to brake release, both
  clamped at coast. Remove the driving-bumper headlight action.
- **19 Oct 2026 controls and signals:** context-based Xbox controls with RT/LT
  combined handle/coast detent, B horn, tap X AI / hold X takeover, automatic AI
  when standing, exterior-only camera cycling and independent carriage walking.
  Add separate controller-reference pages, optional distance-only next-signal HUD
  and detailed, legible lineside signals without through-object markers.
- **18 Oct 2026 controller QoL:** expose frequent driving actions without nested
  menus or memorised combinations; show contextual shortcut and hold feedback.
  Preserve the requested camera buttons, fix camera-cycle traps, return through
  menu parents with remembered focus, and prevent held-input or passenger-seat
  transitions from accidentally taking control of the train.
- **18 Oct 2026 journey realism:** smoothly brake AI station arrivals without
  a power burst when entry restrictions end; recover normally after a full red
  stand. Sound two automatic horn calls a few seconds apart on every booked
  platform departure (AI only since 20 October). Preserve safety and save/load.
- **18 Oct 2026 sound and QoL:** position-dependent compartment transmission,
  passing-train motion/air, own-car structure response and contextual foley;
  preserve the approved reference. Add layer controls/presets, rotating recovery
  saves, proceed alerts, route-ahead guidance, camera bookmarks and local diagnostics.
- **11 Oct 2026 service selection:** land on a controller-friendly timetable
  browser; start any bundled service directly at its prepared departure state,
  including night departures, with the full railway history and AI traffic
  intact. Offer saved journeys and a confirmed return to selection. Precompute
  and validate starts before release rather than replaying the day on launch.
  Show every booked stop and sort by scheduled average speed including dwell.
  Also offer every five-minute baseline time, with a read-only dispatcher preview
  and explicit entry to an active AI-driven service or any open station platform.
  Keep current-save time skipping distinct from starting a new baseline journey.
- **11 Oct 2026 day/night:** make the world dark at night and transition through
  dawn/day/dusk using the timetable clock. Preserve pause, fast forward,
  save/load and rendering-free skip behavior. Provide readable local station
  and train lighting with bounded rendering cost; distinguish a representative
  daily cycle from seasonal/weather/astronomical simulation.
- **11 Oct 2026 multicore simulation:** try actual parallel work within one
  railway, beyond separating skip from its UI. Preserve deterministic signalling,
  live occupancy and passenger/timetable results; compare worker counts against
  the serial path from identical state, with 60 wall seconds per run. Keep an
  experimental strategy opt-in unless measurements justify enabling it.
- **11 Oct 2026 threaded skip:** let the simulation advance independently of the
  progress UI on a worker; preserve ordered signalling/occupancy and existing
  stop/cancel behaviour. Compare original and threaded progress from identical
  busy-timetable state with 60 wall seconds each, including an uncapped control
  and deterministic state-equivalence checks. Report measured gains honestly.
- **10 Oct 2026 through traffic:** retain 100 services, with many full ERS–NCJ
  workings and exactly two Vande Bharats, one in each direction, serving major
  stations. Use distinct passenger/intercity/express calling patterns, junction
  dwell and staggered departures, with dynamic priority overtakes and full-day
  baseline/late-driver audits. Clearly identify authored timetable adaptations.
- **10 Oct 2026 skip forward:** choose a future clock time or scheduled stop;
  disable 3D rendering and presentation updates while the real railway advances
  under AI. Return to the same train when available, or to a station platform;
  keep AI driving until the user chooses to take over. Allow cancellation.
- **10 Oct 2026 busy timetable:** design 100 services with dynamic dispatch,
  scheduled entry, full-rake platform clearance and terminal/depot turnover.
  Audit a full operating day and delayed driving; measure and reduce rehearsal
  CPU bottlenecks without relaxing signalling protection.
- **10 Oct 2026 AI driving:** build braking gradually and early for station
  stops, signals and upcoming lower speed limits. Avoid rapid power/coast/brake
  switching; retain immediate protection and full-rake speed-limit clearance.
- **10 Oct 2026 camera/rendering bounds:** limit 3D camera height and view
  distance, concentrating scenery along the railway instead of rendering broad
  districts. Preserve nearby stations, water, cab movement and full-route
  simulation/dispatcher navigation; validate the five-occupied-train case.
- **10 Oct 2026 crowded-scene performance:** port the remote Kerala scenery
  collection; preserve close detail and use authored LODs, baked impostors and
  view-aware interior/passenger culling. Benchmark five occupied full formations
  together, including pilot, passenger, platform and overview cameras. Stream
  AI presentation incrementally; never couple passenger simulation to visibility.
- **9 Oct 2026 scenery variety:** research the Kerala coastal landscape and add
  considered architectural, agricultural, shoreline and planting variety. Keep
  mapped geography and rail clearance; avoid repeating one generic house/forest
  kit or importing unrelated hill-station scenery. See `kerala-scenery.md`.
- **9 Oct 2026 speed limits:** default services use formation equipment limits,
  with no artificial slow-passenger cap. Add directional caution/start/release
  boards from track limits, with full-rake clearance and branch identification.
- **9 Oct 2026 station setting:** grounded station compounds with controlled
  entrances, connected pedestrian/vehicle circulation and precast concrete
  boundary fencing matching the supplied reference. Dense Kerala planting and
  nearby 3D grass must respect actual tracks, platforms and mapped obstacles,
  with distance transitions to contain the rendering cost.
- **9 Oct 2026 camera flow:** pilot by default; left/right from pilot enters the
  matching head-out before cycling. Up/down moves one coach toward loco/tail
  without wrapping. LS moves continuously inside the cab or selected passenger
  coach without a separate stand command; RS looks, and the eye follows the
  individual carriage through motion/curves. Free camera starts at passenger
  eye height on the nearest open platform, with triggers for optical zoom;
  holding RS toggles driving triggers with a neutral-input gate.
- **9 Oct 2026 coastal station assets:** use the new reviewed route-wide masters,
  retaining station-specific architecture, furnished interiors and sign detail;
  preserve CSV operating layouts, source provenance and runtime performance.
- **9 Oct 2026 Save/Load:** resume the complete railway and assigned service,
  including interlocking/dispatch commitments, timetable and passenger progress,
  depot workings and onboard/platform viewpoint. Provide controller-accessible
  save slots, quick save, safe replacement/backup and paused restoration.
- **9 Oct 2026 passengers and display:** carry visible passengers in trains,
  with destination-based boarding/alighting at scheduled platform stops. Keep
  simulation independent of crowd rendering, respect capacity and platform side,
  and prevent departure during exchange. Provide prominent fullscreen controls
  on keyboard and controller, with a remembered display preference.
- **9 Oct 2026 depots and station masters:** finished passenger workings unload
  and run as empty stock to a reserved depot berth. Normal interlocking and
  full-tail clearance remain mandatory; retain passenger results and the player
  assignment. Port the pinned `1585bc2` ERS/TVC/NCJ architecture and interiors,
  preserving source detail and the CSV-authoritative operating platform totals.
- **9 Oct 2026 station inventory and rakes:** apply the user's CSV platform totals
  across all 56 stations; keep running roads/loops/storage separate from reported
  yard totals. Closed Tirunettur has no passenger call. Long WAP formations use
  homogeneous ICF or LHB stock, with full-rake platform/signal clearance.
  Go to passenger coach must work in motion, retaining the service and controls.
- **8 Oct 2026 controller camera revision:** D-pad left/right cycles all available
  cameras in either direction; left-stick click returns to pilot and right-stick
  click selects detached external free camera. Apply consistently in both layouts
  and on foot, retaining menu/dispatcher navigation. This supersedes camera chords.
- **8 Oct 2026 forward dispatch:** consider safe future platform clearances,
  reserve the vacating train's exit and receiving berth, hold the opposing train
  until the incoming train clears the approach, and retain physical signal
  protection. Permit confirmed deletion of blocking AI services from the desk,
  including their occupancy, reservations and presentation resources.
- **8 Oct 2026 journey HUD and traffic:** replace the persistent camera label
  with the next scheduled stop, metres remaining and estimated in-game minutes.
  The default stopping scenario has 32 scheduled services, with 31 under AI
  when driving K1. Detailed train presentation streams near the observer.
- **8 Oct 2026 walking:** leave driver/passenger seats and walk inside the moving
  train, step onto Kerala platforms at a stand, and board another carriage of
  the same service through source-located exterior doors. Electric traction/
  auxiliary sound and horn are restored.
  Interiors follow the articulated vehicles. Default Xbox bindings follow TSW immersive contexts, with
  legacy layout selectable. Continuous collision-aware aisles, prompted interior
  doorway/gangway transitions, seat selection, crouch and headlamp; see walking.md.
- **8 Oct 2026 gameplay:** default to the slow Kerala Coast passenger (K1).
  Dynamic service priorities arrange overtakes and first-arrival crossing loops;
  show the other service's name in live wait advice. Progress/F12 shows completed
  and remaining calls plus the next stop and a qualified arrival estimate.
  Whole-world fast forward supports ×1 through ×32. Fleet is limited to detailed
  WAP-7 + ICF/LHB and full-size enhanced Vande Bharat 8/16.
- **7–8 Oct 2026 geographic route:** the user requested Ernakulam Junction to
  Nagercoil Junction via TVC, explicitly choosing Alappuzha and the coastal
  backwaters. This supersedes the earlier exclusion of huge real-world maps.
  Preserve full scale and train detail, stream scenery, support the dispatcher
  and service editor, and distinguish mapped geography from reconstructed yards
  and architecture. See `docs/kerala-coast.md` for the playable route and limits.
- **5 Oct 2026 visual direction:** realistic trains and permanent way; the earlier
  cartoon/low-poly target is superseded. Detailed track profiles, sleepers/fasteners,
  moving pointwork and visible joints must match the axle sound positions. Improve
  train geometry/materials, using background Blender where needed. See `docs/track.md`.
- **30 Sep 2026 route/dispatch update:** expand the route, double-track the main
  line, provide multiple full-length platforms, sensible merging throats and
  signalling, and a matching dispatch view. Test several trains arriving together.
  Improve trackside scenery toward real Southern Railway surroundings.
  Implemented fictional corridor: about 22 km, four platform faces per station,
  six scheduled services; see `docs/dispatching.md`.
- **30 Sep 2026 visual/scale update:** stations must visibly follow actual Indian
  station references, with real metre-scale vehicles and station capacity. User
  selected Kumbakonam, Mayiladuthurai Junction and Thanjavur as architectural
  references. The WAP-7/LHB quality is the benchmark. See `docs/stations.md` for
  evidence, reconstructed features and the limits of the fictional route.
- **Dispatcher mode:** an overview of the rail network (top-down 3D and/or schematic panel). Set routes, throw switches, clear signals, manage AI trains against a timetable.
- **Driver mode:** take control of any train. Throttle, brake, reverser, obey signals and speed limits.
- **Cab view on demand:** from dispatcher mode I can jump into the cab of any train, drive it, and jump back out. The transition should be seamless.
- **Graphics (updated 30 Sep):** recognisable Indian railway architecture and believable real-world proportions, with the detailed WAP-7/LHB assets as the quality benchmark. The earlier generic low-poly station approach no longer meets the user's requirement.
- **Platform:** Windows PC, standalone build (.exe).

### Not required (at least initially)
- Survey-perfect real-world routes
- (Superseded 7 Oct: huge real-world maps are now requested.)
- Economy / city-building (Transport Fever-style economy is out of scope unless added later)
- Multiplayer
- Mod support

---

## 2. Honest feasibility assessment (agreed baseline)

**Achievable:** a real, playable dispatcher/driver game with cab view, working signaling, AI trains, simple low-poly 3D, save/load and a Windows build.

**Not achievable by Claude alone:** a commercial-quality, Transport-Fever-scale game (content volume, art polish, big maps, editor, economy, mods).

### Claude's strengths for this project
- Simulation logic: track graph, switches, block signals, interlocking, route setting, timetables, AI train behaviour
- Train physics: acceleration, braking curves, speed limits, optional train protection (auto-stop at red)
- Procedural track meshes along curves, cameras, UI, save/load, build scripts
- Automated tests for the signaling/interlocking logic

### Known weak spots / risks
1. **Original art:** can't produce detailed hand-crafted models or textures. Mitigation: procedural shapes, CC0 packs (Kenney, Quaternius, Poly Pizza), Blender connector for simple low-poly props.
2. **Game feel:** Claude can see screenshots but can't really play in real time. **I (the user) am the playtester.**
3. **Scope creep / scale:** big networks, hundreds of trains, map editor, economy each become their own projects.
4. **Long-project coherence (biggest risk):** Claude doesn't remember between sessions. Mitigation: git repo, this design doc, a `CLAUDE.md` in the project root, automated tests, small commits.
5. **GUI-driving is slow:** prefer shell + engine MCP tools over clicking through the editor by screenshots.

---

## 3. Research findings (as of late Sep 2026)

### Official engine / tool integrations
- **Unity — official Claude Code plugin (9 Sep 2026).** First-party plugin that installs Unity's engineering skills (29 at launch, growing), the Unity CLI, and Unity's MCP server for live Editor control. One-command install, no per-project config. **Requires Unity 6.0+.** Its purpose is to stop agents from using outdated forum/tutorial code. A Codex version followed on 16 Sep.
- **Unreal — MCP plugin in UE 5.8 (June 2026).** Lets agents spawn actors, wire Blueprints, edit materials and run tests, but it is **Experimental**, and only for 5.8.
- **Blender — official MCP connector.** Part of Anthropic's "Claude for Creative Work" launch. Maintained by Blender developers, and Anthropic is a Blender Development Fund patron. Setup: Claude Desktop → Customize → Connectors → add Blender, then install the MCP add-on inside Blender and start its server. Not to be confused with the older third-party `ahujasid/blender-mcp`. That one is also useful: it can search and download CC0 low-poly models from Poly Pizza, Poly Haven assets, and more.

### Godot
- **No built-in or official AI** in the Godot editor (as of mid-2026). Community MCP servers fill the gap, and their quality varies:
  - **Godot AI** (from the MCP for Unity team). Feature-rich, but its store listing is marked unstable.
  - **godot-mcp-bridge.** Edits the *live* editor tree when a scene is open, so unsaved changes survive and Ctrl+Z works. Many other Godot MCPs write straight to `.tscn` files and can clobber unsaved work. Install: `claude mcp add godot -- npx -y godot-mcp-bridge` (Node 18+).
  - Others: Coding-Solo/godot-mcp (launch/run/debug output), Godot MCP Pro (commercial), GDAI MCP.
- Godot's structural advantage for AI work: scenes are readable text (`.tscn`), GDScript is small, and the engine is a light download.

### How people are actually building games with Claude
- **Vibe Jam 2026 winner** (capybara delivery game): the developer spent most of the time planning and playtesting, and ran 2–3 Claude Code sessions in parallel on separate areas. Fresh sessions for new features, one long session for bug fixing. Used plan mode and project rules.
- **RetroStyle Games live game:** human owned design and balance, and Claude wrote all the code. Claude ran tens of thousands of simulated fights to propose rebalances.
- **3D dogfight game:** about 20 hours and 500 prompts. Real games are many small iterations, not one prompt.

### Recurring failure modes reported
- First builds arrive fast but with inverted controls, broken UI navigation, buggy pickups and balance issues. These need human playtesting.
- Projects can get broken badly by later AI changes. You need git discipline and tests.
- Blender MCP output is prototype-grade and still needs manual work for production assets.
- Survivorship bias: success stories are visible and abandoned projects aren't. Many "guides" are vendor marketing.

---

## 4. Recommended stack (decision pending — see §7)

| Option | Pros | Cons |
|---|---|---|
| **Godot 4.x** (slight lean) | Text scenes, light engine, easy headless tests of sim logic, good fit for code-first low-poly sim | No official AI support; community MCPs vary in stability |
| **Unity 6** | Official Claude Code plugin + MCP, fewer outdated-API errors, Splines package for track | Heavier engine and editor, more GUI-centric, Unity licensing terms |

Plus, for either:
- **Blender** + official Blender connector (low-poly locos, stations, props → export glTF)
- **git** (mandatory), optionally a GitHub remote for backup
- **CC0 asset packs:** Kenney, Quaternius, Poly Pizza

---

## 5. PC setup checklist

- [ ] Install **git**
- [ ] Install **Node.js 18+** (needed by most MCP servers)
- [ ] Install **Python 3** (some MCPs / tooling)
- [ ] Install **Claude Code** and/or **Claude Desktop**
- [ ] Install chosen engine: **Godot 4.x** *or* **Unity 6 (via Unity Hub)**
- [ ] Install engine AI bridge:
  - Godot: `godot-mcp-bridge` (or Godot AI), enable the plugin in Project Settings → Plugins
  - Unity: official Unity Plugin for Claude Code (from Claude's plugin directory)
- [ ] Install **Blender** + official Blender MCP add-on; add Blender connector in Claude Desktop
- [ ] Create project folder, `git init`, and add this file as `docs/design-brief.md`
- [ ] Create `CLAUDE.md` in project root (conventions, how to run, how to test)

---

## 6. Phased plan

### Phase 1 — Core prototype
- Single line with one passing loop and a terminus
- Track as a graph (nodes, edges, switches) with spline-based track meshes
- A few block signals
- One drivable train: throttle, brake, basic physics
- Cameras: orbit/overview + cab view, toggle between them
- **Exit criteria:** I can drive a train from A to B through a switch, stopping at a red signal.

### Phase 2 — Dispatcher
- Route setting and interlocking (no conflicting routes, no routes through occupied blocks)
- Signal aspects driven by block occupancy
- AI trains that follow timetables and obey signals
- Dispatcher UI (schematic panel and/or clickable 3D)
- Switch into the cab of any train and back out
- Delays, conflicts, basic scoring
- **Exit criteria:** several AI trains running a timetable; I can dispatch and take over any one of them.

### Phase 3 — Content & polish
- More layouts / stations
- Low-poly art pass (Blender + CC0)
- Sound (engine, brakes, horn, signals)
- Menus, settings, save/load
- Windows export
- **Exit criteria:** a complete scenario playable start to finish.

### Phase 4 — Optional
- Layout editor, larger networks, train protection systems, better art, more scenarios

---

## 7. Open decisions (answer at start of new session)

> **Decided 27 Sep 2026:** Godot 4.x · South India, present-day Indian Railways · simple 3-aspect colour-light ·
> middle-ground tone · both 2D schematic + 3D overview · small fictional first layout (passing loop + terminus).

1. **Engine:** Godot 4.x or Unity 6?
2. **Setting:** country/region and era (affects signaling style, rolling stock, look)
3. **Signaling style:** simple colour-light blocks, or a specific system (e.g. UK, German, US, Japanese)?
4. **Tone:** arcade-friendly or closer to a simulator?
5. **Dispatcher view:** 3D overview, 2D schematic panel, or both?
6. **First layout:** fictional small line, or loosely based on a real one?

---

## 8. Working conventions for Claude (put in CLAUDE.md)

- Work in small, testable increments. Commit after each working step with clear messages.
- Keep simulation logic (track graph, signaling, interlocking, timetables, physics) **separate from rendering**, so it can be unit-tested headless.
- Write automated tests for interlocking rules and signal logic before expanding them.
- Keep this design brief and a `docs/progress.md` up to date. At the start of each session, read both. At the end, update progress and next steps.
- Prefer engine MCP tools and the shell over GUI clicking. Use screenshots only to verify visuals.
- After each playable build, list exactly what the user should test.
- Don't pull in assets without confirming the licence (CC0 preferred). Record sources in `docs/assets.md`.
- Ask before large refactors or scope changes.

---

## 9. Sources

- Unity blog — Unity Plugin for Claude Code: https://unity.com/blog/unity-plugin-for-claude-code
- PocketGamer.biz — Unity official Claude Code plugin: https://www.pocketgamer.biz/unity-launches-official-claude-code-plugin-with-29-built-in-engine-skills/
- GameDev.net — Official Unity Plugin for Claude Code: https://gamedev.net/news/5637-official-unity-plugin-for-claude-code/
- The Decoder — Unity plugins for Claude Code and Codex: https://the-decoder.com/unity-launches-official-plugins-for-claude-code-and-openai-codex-to-stop-ai-agents-from-using-outdated-tutorials/
- MakeGameWithAI — Unity official agent plugin: https://makegamewithai.com/news/unity-official-agent-plugin
- GPTS24 — Unity vs Unreal agent integrations: https://www.gpts24.com/en/news/unity-ships-first-party-skills-for-claude-code-and-codex-to-replace-forum-sourced-code
- Claude Academy — Using the Blender Connector: https://academy.claude.com/tutorials/using-the-blender-connector-in-claude
- Eigent — Claude Blender MCP connector guide: https://www.eigent.ai/blog/claude-blender-mcp
- ahujasid/blender-mcp: https://github.com/ahujasid/blender-mcp
- MindStudio — Claude + Blender MCP limits: https://www.mindstudio.ai/blog/claude-blender-mcp-real-world-performance
- Summer Engine — Does Godot have AI?: https://www.summerengine.com/blog/does-godot-have-ai
- Godot AI (Asset Store): https://store.godotengine.org/asset/dlight/godot-ai/
- godot-mcp-bridge (Asset Library): https://godotengine.org/asset-library/asset/5369
- Coding-Solo/godot-mcp: https://github.com/Coding-Solo/godot-mcp
- Ziva — Vibe coding games, what ships and what breaks: https://ziva.sh/blogs/vibe-coding-games
- Vibe Jam 2026 winner write-up: https://leocoout.medium.com/how-i-made-25k-in-15-days-with-a-game-built-entirely-by-claude-code-94b3b817f0ce
- RetroStyle Games case study: https://retrostylegames.com/blog/claude-code-game-dev-case-study/
- MindStudio — Vibe coding a 3D game in a day: https://www.mindstudio.ai/blog/librarian-2-vibe-coded-3d-game
- GameDev AI Hub — How to vibe code a game: https://gamedevaihub.com/how-to-vibe-code-a-game-the-step-by-step-guide-2026/
- Chier Hu — AI coding tools for game dev: https://chierhu.medium.com/ai-coding-tools-for-video-game-development-a-first-principles-analysis-of-what-actually-works-90dfa10edd13

### R42 arrival and departure decisions

A train still approaching its booked berth is arriving, even if its next signal
is already the platform starter. Temporary occupancy of the incoming approach
must not be mistaken for a departure deadlock and cancel a planned overtake.
After arrival/dwell, ordinary departure priority and capacity checks apply.
The K1/B024 Alappuzha sequence must retain the express-first departure order.
