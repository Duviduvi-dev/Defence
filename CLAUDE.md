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

### Git
- Repo: this folder only (not `C:\Dev`), branch `main` = prod, feature branches = test.
- Git is not on PATH. Use GitHub Desktop's copy: `$env:LOCALAPPDATA\GitHubDesktop\app-3.6.11\resources\app\git\cmd\git.exe`
  (the version folder changes when GitHub Desktop updates; search for `git.exe` under `GitHubDesktop` if it moves).
- Remote: `origin` = https://github.com/Duviduvi-dev/Defence (private). Pushing uses Git
  Credential Manager; set `$env:GCM_INTERACTIVE = "always"` so its sign-in window can appear.

### Checking for errors
- Godot path: `C:\Users\andre\Desktop\Godot_v4.7.2-stable_win64.exe` (moved from Downloads; no console exe any more,
  so output only comes through `--log-file <file>`; `tools/run.ps1` does this for you).
- `<godot.exe> --headless --path . --editor --quit --log-file <log>` and read the log for `SCRIPT ERROR` / `Parse Error`.
- Real test (10 nights, no window): `powershell -NoProfile -ExecutionPolicy Bypass -File tools\run.ps1 battle -Headless -TimeoutSec 900 --autotest --nights=10`
  (add `--length=short|long` for the campaign length). Plays a simple defence (stone wall + stairs + 2 towers over
  the east ramp, palisades over the north/south ramps upgraded to stone when stone allows, fixed traps, archers man
  the walls, spears inside; recruits up to 18 regiments). Prints one `NIGHT` line per night (horde mix, peak, slain,
  fled, damage share towers/soldiers/traps, trap kills, soldiers lost, regiments, keep hp + how many reached it,
  walls broken, seconds, logic avg/peak) + a resources line, then `AUTOTEST END/DONE`.
- Screenshots (window off-screen, never covers his screen): `tools\run.ps1 battle --autotest --shot=<folder>`
  (prepare, wall close-up, night close, night east, night far, dawn, night 5 far + north ramp) and
  `tools\run.ps1 main --shot=<folder>` (menu).
  Look at them after UI changes.
- Field test (battlefield foundation): `tools\run.ps1 field_test -Headless --autotest` (3 min game time, wall over the
  ramp at 100 s; prints `FIELD` lines + `FIELD DONE` with logic ms) and `tools\run.ps1 field_test --shot=<folder>`
  (overview, bridge, ramp, mound, walled walker/breaker field, crowd, breach).
- A packed array put in a list (`for arr in [a, b]`) or cast with `as` is a copy: resize/write members one by one.
- Every MultiMesh that draws units needs `custom_aabb` covering the whole map, or Godot hides all units when their
  first position is off-screen (bug found 2026-11-29).
- Lab: `tools\run.ps1 lab --shot=<folder> [--size=1920x1080|3840x2160] [--labmap=res://data/maps/<map>.json]`
  screenshots every Lab tab + a search, after a 130 s demo fight; prints `LAB SHOTS` (kills, damage per source) and
  `LAB CHECK` (live change, reset, snapshot/A-B, write format round trip: expect all true and N/N). Never saves.
- Trap test: `tools\run.ps1 trap_test -Headless --autotest` runs every trap alone and every combo in a corridor
  (`data/maps/trap_corridor.json`, stone walls built by the test) with light/medium/heavy waves; prints one `TRAP` line
  per case, `CHECK` lines (expect all true), `PERF` (300 traps + 5000 enemies in the valley map, logic avg/peak) and
  `TRAP DONE N/N`. `tools\run.ps1 trap_test --shot=<folder>` saves a placement-preview shot + one shot per case mid
  animation (no perf run). Never saves data (Lab values changed for a case are reset after it).
- `--check-only --script` cannot see autoloads (GameData, Session): it reports false errors. Use the editor check
  plus a real run. The editor check also misses some errors (e.g. a method named `_set`): always run the scene.

## Decisions so far
- Own world, **not** part of The Hunter's Road universe (ironwood-siege). Do not reuse its names or lore.
- Structure: **both** a campaign of separate maps and an endless mode.
- No heroes.
- **Elevation + castle building** (Cataclismo / Stronghold feel, nothing copied): height per grid cell, cliffs the horde
  can't climb, palisades (no walkway) vs stone walls with wall walks, stairs, towers, breakable walls. Height gives
  range/damage bonuses. Details in `docs/design.md`.
- Walls **redirect** common enemies (they never damage walls; if fully enclosed they crowd at the wall point nearest
  the keep). Only breakers (brutes, rams/siege beasts, sappers) attack walls, at the cheapest point. Two flow fields.
- **Traps** (Orcs Must Die feel, nothing copied): floor, wall, gatehouse and height traps, combos (tar + fire, slow +
  spikes, knockback into ravines), cooldown + wear, upgrade branches. Traps are the most important defence system. Catalogue: `docs/traps.md`.
- Large maps with camera pan/zoom + minimap. Pause any time (orders while paused), speed 1x/2x/3x.
- Nights per map live in map data (default 10, varies per map) + a campaign length option. Never hard-code it.
- Setting: **dark fantasy kingdom** (simple shapes read as soldiers, walls, siege beasts). Design: `docs/design.md`.

## Architecture rule (most important)
The game lives or dies on unit count (target: several thousand units fighting at 60 fps).
- **Never one node per unit.** Units are rows in packed arrays (`PackedVector2Array`, `PackedFloat32Array`, ...).
- Draw all units with one `MultiMesh` (2D buffer: 8 floats transform + 4 floats colour per instance; write the
  buffer directly, never `set_instance_*` per unit).
- Pathing: shared flow fields for the horde (weighted Dijkstra from the keep), rebuilt only when walls change:
  walker field (walls solid) + breaker field (walls cost by hp). Regiments get one BFS each per move order.
  No per-unit pathfinding.
- Neighbour lookups: grid hash rebuilt per frame (counting sort), one per team.
- Spread expensive work over frames (retarget every N frames, staggered by index).
- Battle tick: each unit's logic runs at 30 Hz (`TICK_GROUPS = 2`: half the units per frame, dt doubled; hash rebuilt
  on group 0 frames). Towers and projectiles still run every frame. Decided by the owner 2026-11-29.
- If GDScript becomes the bottleneck, move only the battle loop to C# or a GDExtension; keep the rest in GDScript.
- Graphics options never touch gameplay (same rule as ironwood-siege).

## Game data and the Lab (no hard-coded gameplay values)
- Every gameplay value for the new engine lives in `data/<category>/*.json`, one file per group, loaded at start by
  the autoload `GameData` (`scripts/data/game_data.gd`). Categories = Lab tabs: `enemies`, `soldiers`, `towers`,
  `pieces`, `height`, `traps`, `waves` (one file per map, field `"map"`).
- File shape: plain fields (`id`, `label`, `order`, `desc`, `size`, `rules`, ...) + `"values": {key: {"value", "min",
  "max", "step", "label", "desc", optional "unit", "type": "color" (value "#rrggbb"), "options": [...]}}`.
  `"rules": true` = settings file, not a unit type (e.g. `enemies/_crowd.json`, `pieces/_rules.json`).
- **To add a value:** add a line under `"values"` with the metadata, then read it in code with
  `GameData.num(cat, id, key)` / `GameData.flat(cat, id)`. It shows in the Lab by itself. **New enemy/soldier type:**
  add a file to `data/enemies/` or `data/soldiers/` (same keys as walker/archer); `UnitEngine` builds its kind table
  from `GameData.unit_groups()` (enemies first, by `order`; walker must stay order 1, breaker 2 for `K_WALKER/K_BREAKER`).
  New trap: a file in `data/traps/` with plain fields `placement` (floor/wall), `behaviour` (spikes, pit, mace, tar,
  fire, net, slits, board, bear = what the code does), `trigger` (pressure/sensor/passive), `smashable`, `size`,
  `branches` + values (`branch` none/A/B, `cooldown`, `wear`, `damage`, ...). A new trap that reuses a behaviour needs
  no code. Shared trap rules: `traps/_rules.json`. New Lab tab = new category in `GameData.CATEGORIES` + `TAB_LABELS`.
- Live changes: `GameData.version` goes up on every change; `UnitEngine.sync_data()`, `Towers._sync()`,
  `Terrain.sync_data()` (piece height) and `FlowField` (breaker wall cost at each rebuild) re-read when it moves.
  Height bonus formula: `HeightRules`. Waves: `WavePlan.plan(eng, wave_id, n)` (size = base x growth^(n-1), mix from
  each enemy's `wave_share` / `from_night`).
- Presets: `user://lab_presets/<name>.json` (only values changed from the defaults). "Write to game data" rewrites the
  data files in the same one-line-per-value format (debug builds only, after a confirm dialog).
- Regiment values live in the soldier files (`regiment` label, `regiment_size`, `cost_silver`, `chase`) +
  `soldiers/_regiments.json` (spacing, widest front, rows on a wall walk, arrived share). Enemies have `aggro`
  (walk to a soldier this close, same height, no wall between) and `silver` per kill. The keep shoots
  (`towers/keep.json`, only when `Towers.keep_shoots` is on = the battle). Refund for older pieces/traps:
  `pieces/_rules.json` `refund_late`. Waves file: `nights`, `keep_hp`, `dawn_after` (seconds after the last arrival
  before the rest flees at dawn). JSON files must be added to export filters when exporting.
- Lab scene: `lab.tscn` + `scripts/lab/lab.gd` (sandbox on `Session.lab_map`, map dropdown reloads the scene, pause,
  Step = one full 30 Hz tick, speed 0.25x-4x, spawn tool Q with type + count (click/drag), wave N, clear, build Z-B,
  stats) and `scripts/lab/lab_panel.gd` (`LabPanel`: generated tabs, search, changed only, R per value, presets,
  reset, write, A/B). Main menu button "Lab (dev)" only in debug builds.
- Combat in `UnitEngine`: soldiers (team 0) hit/shoot the nearest enemy (reach > 40 px = arrows via `Towers.shoot`
  with height bonus; ranged soldiers shoot while marching). In a regiment they walk to their slot; melee soldiers not
  marching/holding chase enemies within `chase` of their slot (same height, no wall between: `_melee_path`). Without
  a regiment (`ureg` -1, Lab) they stand still. Enemies hit a soldier in reach and walk toward one within `aggro`
  (melee only at the same `eh`, ranged from below gets wall-walk cover). Targets are checked for team as well as
  alive (unit slots are reused). Stats: `dmg_src` per source (`SRC_*`), `kills_kind`, `ttk_sum`, `keep_damage`,
  `reached`, `silver_earned`. Evicting units from new pieces: enemies from any occupied cell, soldiers only from
  palisades (they may stand on walls, towers, own gates).

## How traps work (`scripts/engine/traps.gd`, `Traps`, RefCounted, no nodes)
- Traps are rows in packed arrays (`tr_*`, free list, `n_hi`, max 4000), like units. Defs from `data/traps/` cached
  in `d_*` arrays, re-read on `GameData.version` (`sync_data`). `cell_trap` (cell -> floor trap) and `wall_trap`
  (stone-wall cell -> wall trap). `can_build(def, cell, dir)` validates (floor: no chasm/ramp/piece/keep/spawn/other
  trap, flat; wall: on `P_STONE`, facing an open lower cell, picks a valid side if the asked one is not), `place`,
  `remove`, `remove_at`, `clear`, `repair_all` (dawn), `_validate` on `t.walls_version` change (traps under new
  pieces / wall traps without a wall are removed). Traps never change the flow fields.
- Every horde unit checks its cell each 30 Hz tick: `UnitEngine.step` -> `traps.on_enemy(tr, i, dt)` (pressure
  trigger, tar slow/soak/burn, open pit, bear bite, heavy smash = wear `smash_rate x full wear` per second on
  `smashable` traps). `Traps.step(dt)` runs every frame: cooldowns, state timers (pit open, tar lit, net, jaws), pressure
  fire, sensor traps poll their area every 3rd frame (staggered) via `UnitEngine.query_circle/query_rect` (unit hash,
  result in `eng.qbuf`). Wear 0 = stops (grey X; `tr_smashed` = smashed by heavy). Kills credited per trap
  (`credit_kill`, also for ravine falls from a throw) -> multi-kill window 1 s -> `silver_bonus` (no economy yet).
- Weight per enemy kind: `UnitEngine.k_weight` from the enemy file (`W_LIGHT/MEDIUM/HEAVY`). Enemies: walker light,
  brawler medium (order 3), breaker heavy.
- Statuses live in `UnitEngine` packed arrays (`s_*_t` timers, `s_any` skip flag): Slowed, Held (can fight, can't
  walk), Soaked, Burning (DoT; every 4th tick spreads to Soaked units within `spread_reach` in its hash cell), Bleeding,
  Stunned (nothing), Thrown (`throw_unit`: flies at `throw_speed`, distance x `throw_medium/heavy`; landing in a chasm
  = dead, off a cliff = fall damage per level, against a wall = stops; landing on a trap cell = that trap acts).
  `apply_status(i, st, dur, amount)`, counters `st_count[st*3+weight]`, `burn_spread`, `falls`. Status tint written to
  the unit colour only when the mask changes (`_tint`; burning flickers, thrown units drawn 1.6x).
- Branches: value `branch` (none/A/B) per trap, switchable in the Lab; built: spikes A/B, pit A/B, mace A, tar A/B,
  fire A, net A/B, slits A/B, board A, bear A/B (mace B, fire B, board B are text only).
- Drawing: `scripts/engine/trap_view.gd` (`TrapView`, one `_draw` per frame, culled to the camera) + `draw_preview()`
  (footprint green/red + hit area) used by the field test and the Lab trap tool (T / buttons, E turn, Y repair,
  right drag removes traps first).

## Project layout
- `main.tscn` + `scripts/main_menu.gd`: main menu (campaign length Short/Normal/Long, Start battle, Stress test,
  Credits with `Engine.get_license_text()`, Quit). Main scene.
- `scripts/session.gd` (autoload `Session`): map path, length choice, test flags from
  `-- --autotest --nights=N --length=short --shot=<dir>`.
- `data/maps/*.json`: one file per map: terrain (`size`, `base_height`, `layers`), `keep`, `spawns` as
  `{"rect": [x, y, w, h], "from_night": n}` (Terrain keeps `spawn_from`), `start` (silver, timber, stone, regiment
  soldier ids), `dawn` rewards (+ per night). Nights, wave size/mix and keep hp are in `data/waves/<map>.json`.
  `scripts/map_data.gd` (`MapData`): `base_nights(path)`, `night_count(path, mult)`, `curve_night(n, total, base)`
  stretches the curve (Short/Long) so the last night always matches the map's last night; `WavePlan.plan` takes it.
- **Thornwick Ford** (`data/maps/thornwick.json`, 160x100): keep on a plateau (height 1) in the west with three ramps
  (east = main road at y 46-53, north at x 16-21 y 24-27, south at x 16-21 y 72-75), hills (height 2) NW/SW,
  river gorge (chasm) at x 66-70 with crossings y 13-18 / ford y 46-53 / y 82-86, the Grey Ridge (height 1, crests
  height 2) at x 92-103 with a road over it (ramps y 44-51) and ramps up to the crests, boulders. Spawns east middle
  (night 1), north-east (3), south-east (5), north edge (7), south edge (8).
- `battle.tscn` + `scripts/battle.gd`: one battle on the new engine (Terrain, 3 FlowFields, UnitEngine, Towers with
  `keep_shoots`, Traps, Regiments, TerrainView, TrapView, BattleCamera). Phases PREPARE (build, traps, recruit,
  place) -> NIGHT (WavePlan spawns at active spawns, fight) -> DAWN (rewards, traps + standing walls repaired,
  `regs.reinforce()`) -> next PREPARE; WON after the last night, LOST when keep hp (waves `keep_hp`) hits 0
  (enemies reaching the keep: `eng.keep_damage`). Night ends when all spawned and none left, or `dawn_after` s after
  the last arrival (the rest flees). Building only in PREPARE: Z/X/C/V/B pieces (line drag for palisade/stone),
  T traps (T again = next, E turn), Q remove (full refund if built this prepare phase, else `refund_late`); costs
  from the data files (timber/stone). Regiments: click/box/shift select, 1-9 select (twice = camera), right click =
  move (side by side, facing the move; on a wall walk/tower = man it), H hold, F fall back, M man the wall. In PREPARE
  orders place them instantly; at night they march. Space pause (orders work while paused), F1-F3 speed (steps of max
  0.05 s), Esc cancel/deselect/pause menu. Field work once per frame like the field test (`_flush_fields` at night
  start). Autotest + screenshot mode at the bottom.
- `scripts/engine/regiments.gd` (`Regiments`, RefCounted): max 24 regiments, soldiers are UnitEngine rows with
  `eng.ureg` (regiment) + `eng.slot` (formation place). Per regiment: goal, facing, center, `r_march` (moving: no
  chasing), `r_hold`, `r_wall` + `r_run` (wall-walk cells it mans), `r_dist` (BFS from the goal over
  `Terrain.slinks`, stops once all its soldiers are reached; recomputed one regiment per frame when walls change, or
  when a soldier ends up outside it). Slots: rows across the facing, pulled in toward the goal if the straight line
  leaves standable ground / changes height (`_fit`); on walls 3 per row and cell, front row first (`_wall_run`
  picks a straight run through the nearest wall cell, tower = its 4 cells, face = away from the keep). Soldiers
  (`UnitEngine._soldier_move`) go straight to their slot when within `r_near` steps of the goal, else follow the
  BFS. `reinforce()` at dawn: empty regiments lost, others healed, refilled to `regiment_size`, regrouped.
- `Terrain.slinks`: soldier steps (like `plinks`, but own gates open even when closed); `can_move(a, b, soldier)`.
- `scripts/battle_hud.gd` (`BattleHud`): top bar (phase, silver/timber/stone, keep, horde), rows built from data
  (pieces, traps, recruits with costs; HFlowContainer rows that wrap), orders + selection text, start night, help,
  messages, centre panel. `scripts/minimap.gd` (`Minimap`): Image of heights/pieces/keep/spawns (rebuilt on
  `walls_version`), units as pixels 4x/s, click/drag to move the camera.
- `stress_test.tscn` + `scripts/stress_test.gd`: phase 0 stress test (from the menu; Esc returns to menu). Auto-ramps
  units from 2000 (+1000 per ~7 s) while fps >= 57, then shows "RESULT: about N units at 60 fps". VSync is off in
  `project.godot` so fps shows real headroom.
- **Battlefield foundation** (the new engine; the battle, Lab, field test and trap test all use it):
  - `scripts/engine/terrain.gd` (`Terrain`): 24 px grid with `height` (0/1/2), `chasm`, `ramp` (1 + uphill dir),
    `keep`, `spawn`. Loaded from map JSON: `size`, `base_height`, `layers` (height rects, `chasm` rects, then `ramp`
    rects with `up` e/s/w/n; ramp height = cell beyond its top edge - 1), `keep`, `spawns`, `test_wall`.
    `links` = terrain-only 8-bit step mask (same height, or one level via a ramp pointing that way; diagonals only on
    flat 2x2). Also reads old maps: `rocks` = height-2 blocks, spawns as `{"at": [x, y]}`. **Building pieces**
    (`data/pieces/*.json` via `GameData`: hp, height = lift, size, cost; lifts re-read live by `sync_data()`;
    tower shooting in `data/towers/`, height bonus in `data/height/`): `piece` (P_PALISADE/P_STONE/P_STAIRS/P_GATE/P_TOWER), `wall` = hp of breakable pieces,
    `stair` dir, `gate_open`, `tower_at` + `towers` (2x2, anchor = top-left). Effective height `eh` = height + lift
    (stone wall 1 = wall walk, tower 2). `plinks` = legal steps with pieces (palisade/closed gate block; stairs work
    like ramps toward a neighbour one level up; tower<->stone wall connect), used by walkers and `can_move`.
    `blinks` = breaker steps (into/out of breakable pieces by terrain links). `can_place` / `place_piece` (sets
    `walls_changed`, `placed`) / `remove_piece` (adds to `opened`; stairs -> `walls_changed`) / `toggle_gate` /
    `damage_wall` (0 hp -> remove). Gates can replace a wall/palisade cell. Links refreshed locally (`_refresh_area`).
  - `scripts/engine/flow_field.gd` (`FlowField`): Dial bucket-queue Dijkstra from the keep, 10/14 step cost, over
    `plinks` (WALKER), `blinks` (BREAKER, entering a breakable piece costs 1 + hp/20) or `links` (NO_WALL, built once).
    Front arrays (`dist`, smooth `dir`, `next`, `crowd_*`) are what units read; a **full rebuild** (piece built) runs
    in back arrays `_b*` as a resumable state machine (`request_build` + `step_build(ms)`: keep run, crowd flood,
    crowd run, dirs, swap), so building never stutters (~90 ms total spread over ~17 frames at 3 ms per field).
    Arrays must be members written directly (a packed array inside another object is copied on every write).
    Enclosed walker regions lead to the wall cells nearest the keep by NO_WALL distance (spread up to 10 cells).
    A **piece that disappears** only lowers distances in front: `wall_removed(c)` + `update_step(budget)` (min-heap,
    600 cells per frame), `_finish_crowd`, `needs_full`. A removal during a running rebuild restarts it.
  - `scripts/engine/towers.gd` (`Towers`): archer towers shoot the nearest horde unit via `find_nearest`, with height
    bonus (levels = tower `eh` - target `eh`: range +15 %/level, damage +10 %/level down, -10 %/level up); arrows in
    packed arrays + `pbuf` for one MultiMesh.
  - `scripts/engine/unit_engine.gd` (`UnitEngine`): packed arrays, free list, `ubuf` for one MultiMesh, counting-sort
    hash per team (`HASH_CELL` 40), TICK_GROUPS 2, separation, density slowdown (`CROWD_CAP`: walkers slow when the
    hash cell ahead is full, so crowds queue backwards), breakers hit the wall in `next`, `find_nearest` for later
    combat, `damage`/`kills`, `evict_from(placed cells)` (units on wall walks stay). Kinds: walker, breaker (consts at the top).
  - `scripts/engine/battle_camera.gd` (`BattleCamera`): WASD/arrows/edge/middle drag, wheel zoom to cursor,
    clamped to the map, works while paused. `scripts/engine/terrain_view.gd` (`TerrainView`): ground drawn once
    (lighter tops per height, rock faces on south edges, east shadows, rim lights, ramp steps, ravines), walls on change.
  - `field_test.tscn` + `scripts/field_test.gd`: test scene on `data/maps/valley_test.json` (menu: "Field test (dev)").
    3000 horde (4 % breakers) stream from the east spawn, reaching the keep respawns them. Build tools Z/X/C/V/B +
    buttons (palisade, stone wall, stairs, gate, archer tower), straight-line drag for walls, click a gate to toggle,
    right drag removes (traps first), G = stone wall across the ramp, R = remove all, F = field overlay, PgUp/PgDn units,
    HUD. Traps: button row + T (next trap) / E (turn) / Y (repair all), free placement, preview from `TrapView`.
    `--autotest`: 3 min, builds a demo castle at 60 s (palisade line with gate over the valley + stone wall, 2 towers,
    stairs at the ramp top), opens the gate at 120 s, route work spread per frame like the game. `--shot`: same castle.
  - `trap_test.tscn` + `scripts/trap_test.gd`: trap dev test on `data/maps/trap_corridor.json` (no menu button; see
    "Checking for errors"). The corridor map also shows in the Lab map list for trying traps by hand.
- `tools/run.ps1`: runs a scene in the background (off-screen window or `-Headless`, log printed, timeout).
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
- 2026-11-29: Git repo created locally (branch `main`). Milestone 1 built: Thornwick Ford map, palisade/gate/archer
  tower, Levy spears + Archers regiments, Husks + Runners, prepare/night/dawn loop, keep that can fall, camera,
  minimap, pause, 1x/2x/3x. Autotest (simple ring defence, no player skill) survives 8 of 10 nights; logic 2.2 ms
  avg / 7 ms peak at ~1400 horde. Nights take ~130-160 game seconds (long walk from the east edge).
  Not checked by the owner yet: feel, balance, controls.
- 2026-11-29: owner reported no units visible: MultiMesh culling (fixed with `custom_aabb`). Design changed to elevation,
  redirecting walls and two flow fields. Battlefield foundation built on `feature/battlefield-foundation`: 3000 horde
  units ~3.5-4 ms logic (debug, headless), walkers crowd along a closed wall and queue down the ramp, breakers break
  the wall at the cheapest point, then the horde pours through. Checked by the owner: works; wall-break stutter fixed
  (local update). Merged to main.
- 2026-11-29: milestone 1 step 2 (castle pieces) on `feature/castle-pieces`: palisade, stone wall with wall walk,
  stairs, gate, 2x2 archer tower with height bonus, build tools in the field test, full route rebuild spread over
  frames (peak frame 12.6 ms with 3000 units, was ~94 ms). Not checked by the owner yet.
- 2026-11-29: castle pieces merged to main (owner chose: Lab in 2D on main). **Lab** on `feature/lab`: all new-engine
  values in `data/` with metadata (138 values, 23 files incl. 8 trap defs from `docs/traps.md`), `GameData` autoload,
  Lab scene with generated panel, spawner, waves, live stats, presets, A/B, write to data. Simple soldier combat added
  to `UnitEngine`. Field test unchanged in behaviour (logic ~3.2 ms, 3000 units). Not checked by the owner yet.
- 2026-11-29: Lab merged to main. **Traps** on `feature/traps`: trap system (`Traps`, statuses in `UnitEngine`,
  weight classes, wear, heavy smash, multi-kill bonus), 9 traps (Spike Field, Pitfall, Swinging Mace, Tar Pool, Fire
  Grate, Snare Net, Arrow Slits, Tipping Board, Bear Trap), new medium enemy Brawler, `TrapView` visuals, trap tool in
  field test and Lab, `trap_test` scene (22/22 checks; 300 traps + 5000 enemies 5.7-5.8 ms logic avg, peak ~10 ms,
  trap step ~0.1 ms). Field test unchanged (3.1 ms). Not checked by the owner yet.

- 2026-11-30: **Real battle on the new engine** on `feature/real-battle` (branched from `feature/traps`, which was
  not yet approved for main): regiments (`Regiments`: select, box, 1-9, move in formation with facing, hold, fall back,
  man the wall via stairs, march through own gates), full prepare/night/dawn loop with nights and waves from the
  waves file, Short/Normal/Long stretch, keep hp + keep shooting, traps and walls repaired at dawn, silver per kill,
  stone as a third resource, Thornwick Ford rebuilt with height. Old `BattleSim` deleted (stress test kept, it is
  self-contained). Autotest (simple defence) survives 9 of 10 nights on Normal (keep falls on night 10 after a wall
  breach, ~2400 horde, logic avg 3.6 ms / peak 5 ms); Short: falls on night 6 of 6. Silver piles up (nothing to
  spend it on past 18 regiments yet). Field test 3.4 ms, trap test 22/22 (perf 6.1 ms), Lab checks all true.
  Not checked by the owner yet.

## To-do list
The later list lives in `docs/todo.md` (ideas and tasks not yet decided). Add to it when the owner asks; move items to
`docs/design.md` when decided.
