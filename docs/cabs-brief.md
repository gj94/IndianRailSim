# Driver's cabs: detail and working controls (for later)

Given by the user on 27 December 2026 as "Work for later using several agents". Not started. The text below is the
user's, word for word.

---

Improve the driver's cabs in Train Game, and make the instruments and controls work. Use Opus agents with high effort for the work and supervise them. Keep yourself free for my messages.

HOW IT IS NOW (read from the code on the second PC at d626770e, not looked at on screen; please check)
- The player's cab comes from game/ported_train_view.gd and the models in assets/models/ported/. Each cab interior is one joined mesh, so no needle, lever or screen moves in any train, including the WAP7 and Vande Bharat.
- Two older cabs do have working parts: game/wap7_cab_view.gd (wap7_cab.glb) and game/cab_view.gd (memu_cab.glb). They have needles for speed, power and brake, a throttle that turns, lamps, and a screen on the WAP7. The game no longer seems to use them, but they are a good pattern. game/cab_brake.gd gives power and brake effort; the train has speed, controller and emergency.
- Triangles, roughly: WAP7 234,000 per cab, Vande Bharat 135,000, WAG9 26,000. WAP4, WAP5 and the Amrit Bharat WAP5 have 23,000-36,000 and the diesels (WDM3A, WDM3D, WDP4, WDP4B, WDP4D) 16,000-23,000, both including the machine room. MEMU, DEMU and EMU have about 30,000 including the passenger area. WAG12B has about 9,000.

1. RESEARCH FIRST
For each class, research the real cab before modelling it: desk layout, which side the driver sits, the gauges and their scales, the type and position of the throttle/master controller, the brake handles, reverser, horn, switches, screens, seats, colours, windscreen and view. Use several sources per class (photos, cab-ride videos, manuals, enthusiast sites), and note differences between batches and builders.
- Write it up in docs/cabs/<class>.md with source links, and mark each point as confirmed, likely or guessed. Never present a guess as fact.
- Use photos only as reference. Do not copy photos, textures or models into the game unless the licence allows it and I have agreed.
- Ask me before any download or install. Never buy anything. Keep my personal details out of outside requests.

2. MAKE THE CONTROLS WORK (WAP7 and Vande Bharat first)
- Speedometer, power and brake gauges, throttle, brake handle, reverser, warning lamps and speed screen follow the real state of the train, with the keyboard, the controller and the automatic driver. If the real cab has screens instead of dials, make the screens work.
- Use the scale of the real gauge. If the game does not simulate a value, such as air pressure or motor current, do not invent a reading; leave it still and list it for me.
- Needles and handles move smoothly, and must be right from both ends of the train and after changing ends.
- Build it as one shared system with a small description per class, so a new train only needs its own description.

3. REBUILD THE WEAKER CABS
Order: MEMU and WAP4, then the diesels, then WAP5 and Amrit Bharat WAP5, then WAG9, WAG12B, DEMU and EMU. Judge them from the driver's seat: desk, gauges, windscreen frame, side windows, seats, wall behind. Put the detail where the driver looks. Skip or postpone any class no service uses, and tell me.

4. PERFORMANCE
- Moving parts and detailed cabs exist only for the cab I am sitting in. Other trains must cost nothing extra.
- Load them without a hitch when I enter a cab, change ends or change trains.
- Update screen text only when it changes. Avoid extra shadow-casting lights and per-frame material changes.
- Measure frame time and memory before and after in the same place, by day and at night, including a busy station. Give me the numbers. If there is a real loss, fix it before going on.

5. DO NOT BREAK
Seat adjustment per train class, assistant's seat and other views, wipers and rain on the glass, cab lamps (I), night instrument lights, doors, walking through the train, coupling and run-round views. Change nothing in sim/, the timetable or the dispatcher: the second PC is working on those, and saves and the replay check must stay as they are.

HOW TO WORK
- Work in gj94/Train-Game-Work on a next/<topic> branch from the current main, never in Train-Game-Backup.
- Add tests: each needle and handle at zero, middle and full, both cabs, emergency brake, and that a train the player is not in has no moving cab parts.
- Check every cab by screenshot from the driver's seat, by day and at night, beside what the research says.
- After the WAP7 and Vande Bharat controls work, stop and show me screenshots and the performance numbers before rebuilding the other cabs.
- Report in short, plain language: what changed in the game, what is accurate, what is guessed, and what is left.
