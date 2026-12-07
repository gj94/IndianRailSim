# R69 release notes (29 November 2026)

R68 plus a hang watchdog. No gameplay or graphics changes.

- R68 froze once (V012, head-out view, through PYD P1 at 103 km/h, ~20 min into
  the session, after a time skip at NCJ). The main thread was waiting with the
  GPU idle and no script error; it did not reproduce from the autosaves.
- The game now records any main-loop stall over 4 s to
  `%APPDATA%\Godot\app_userdata\Train Game\logs\hang.jsonl`: the frame stage it
  stopped in (renderer "draw", streaming activation with the tile id, trains,
  walker, HUD...) and whether it recovered. Diagnostic bundles include it.

## What to test
- Play as normal. If the game ever freezes again, leave it for ~10 s before
  closing it, then tell me; the hang log says where it stopped.
