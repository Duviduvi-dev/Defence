# Defence (working title)

A defence game made in **Godot 4.7, GDScript**: part tower defence, part strategy with movable units.
Inspired by the *feel* of "We March As One" (simple shapes, huge numbers of units on screen, deep unit
upgrades), but the player **defends** instead of attacking: build defences in many different ways, place and
move units, survive the horde. **No heroes** in this game.
The owner is a Norwegian founder, not a programmer. He tests the game and gives feedback; Claude does the building.
Sister project (same owner, same way of working): `C:\Dev\ironwood-siege` (see its CLAUDE.md for reusable parts:
graphics settings `Gfx`, UI kit `shared/ui/`, test runner `tools/run.ps1`, dev-tool rules).

## How to talk to the owner
- **Reply in English**, even when he writes Norwegian (unless he asks for Norwegian).
- He is not a developer: explain results in plain words, no code in replies unless asked.
- Keep replies short: what changed, how to test it, anything uncertain.

## Workflow (do this every time)
1. Make the change.
2. **Check every script for errors with Godot before handing back** (see "Checking for errors").
3. Fix anything that fails, then check again.
4. Tell him in 2–5 lines what changed and how to test it.
5. Commit with a short message describing the change, then push.
If the session cannot run Godot or Git on his PC (cloud session), say so plainly and ask him to run the check.

### Git (not set up yet)
- Plan: repo = this folder only (not `C:\Dev`), private GitHub repo under `Duviduvi-dev`, branch `main` = prod,
  feature branches = test. Same Git setup as ironwood-siege (GitHub Desktop's git.exe, `GCM_INTERACTIVE=always`).

### Checking for errors
- Godot path: `C:\Users\andre\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`
- `<godot.exe> --headless --path . --editor --quit` and read the output for `SCRIPT ERROR` / `Parse Error`.
- Real test: `<godot.exe> --headless --path . res://stress_test.tscn --quit-after 600`.

## Decisions so far
- Own world, **not** part of The Hunter's Road universe (ironwood-siege). Do not reuse its names or lore.
- Structure: **both** a campaign of separate maps and an endless mode.
- No heroes.
- Large maps with camera pan/zoom + minimap. Pause any time (orders while paused), speed 1x/2x/3x.
- Nights per map live in map data (default 10, varies per map) + a campaign length option. Never hard-code it.
- Setting: **dark fantasy kingdom** (simple shapes read as soldiers, walls, siege beasts). Design: `docs/design.md`.

## Architecture rule (most important)
The game lives or dies on unit count (target: several thousand units fighting at 60 fps).
- **Never one node per unit.** Units are rows in packed arrays (`PackedVector2Array`, `PackedFloat32Array`, ...).
- Draw all units with one `MultiMesh` (2D buffer: 8 floats transform + 4 floats colour per instance; write the
  buffer directly, never `set_instance_*` per unit).
- Pathing: one shared flow field (BFS from the goal), rebuilt only when walls change. No per-unit pathfinding.
- Neighbour lookups: grid hash rebuilt per frame (counting sort), one per team.
- Spread expensive work over frames (retarget every N frames, staggered by index).
- Battle tick: each unit's logic runs at 30 Hz (`TICK_GROUPS = 2`: half the units per frame, dt doubled; hash rebuilt
  on group 0 frames). Towers and projectiles still run every frame. Decided by the owner 2026-11-29.
- If GDScript becomes the bottleneck, move only the battle loop to C# or a GDExtension; keep the rest in GDScript.
- Graphics options never touch gameplay (same rule as ironwood-siege).

## Project layout
- `stress_test.tscn` + `scripts/stress_test.gd`: phase 0 stress test (main scene for now). Defenders behind a wall
  with three gaps and six towers, attackers follow the flow field to the keep on the left and respawn. Auto-ramps
  units from 2000 (+1000 per ~7 s) while fps >= 57, then shows "RESULT: about N units at 60 fps". VSync is off in
  `project.godot` so fps shows real headroom.
- `LES-MEG.md`: the owner's readme in Norwegian (keep it updated when features change).

## Conventions
- All in-game text in **English**. Code comments in **Norwegian** (the owner reads them).
- Avoid identifiers that clash with Godot (`ready`, `name`, `theme`, `type`, `new`). Use explicit types instead of `:=` with Variants.
- No special glyphs (arrows, boxes) in UI text: the font may lack them.
- Support 1080p–4K and windowed/borderless/fullscreen (reuse ironwood-siege's `Gfx` settings later).

## Rules that must not be broken
- **Legal:** only original content. Never copy art, music, names, UI or specific designs from other games
  (including We March As One). Borrow the genre feel, not the game. Godot's licence notice must be in the credits.
- **Cultural respect** (if a setting with real-world echoes is chosen): enemies are never a people, ethnicity or religion.

## Status
- 2026-11-29: project created, stress test run on the owner's PC (debug run from the editor, 4K screen):
  2000 units 274 fps / 3.2 ms logic, 4000 134 fps / 6.9 ms, 6000 82 fps / 11.5 ms, 7000 66 fps / 14.5 ms,
  8000 55 fps / 17.3 ms. RESULT about 7000 units at 60 fps. Game logic is ~all of the frame time (about 2 ms per
  1000 units, linear); drawing is not the bottleneck. Zero break-throughs, wall + gaps + flow field work.
  After 30 Hz tick (TICK_GROUPS=2): 2000 392 fps / 2.2 ms, 4000 194 / 4.6, 6000 118 / 7.8 ms (~1.3 ms per 1000).
  Manual 16000 units: 18 fps / 54 ms (superlinear: dense chokepoint cells make _find and separation expensive;
  defender slots also wrap and stack). Estimated limit ~10-11k at 60 fps in debug. Later fixes if needed: cap
  checks per cell in _find, cheaper crowd separation, release build, C# battle loop.
