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
- Real test (10 nights, no window): `powershell -NoProfile -ExecutionPolicy Bypass -File tools\run.ps1 battle -Headless --autotest --nights=10`.
  Prints one `NIGHT` line per night (horde size, kills, losses, keep hp, logic ms avg/peak) and `AUTOTEST END/DONE`.
- Screenshots (window off-screen, never covers his screen): `tools\run.ps1 battle --autotest --shot=<folder>`
  (prepare, night close, night east of the keep, night far, dawn) and `tools\run.ps1 main --shot=<folder>` (menu).
  Look at them after UI changes.
- Field test (battlefield foundation): `tools\run.ps1 field_test -Headless --autotest` (3 min game time, wall over the
  ramp at 100 s; prints `FIELD` lines + `FIELD DONE` with logic ms) and `tools\run.ps1 field_test --shot=<folder>`
  (overview, bridge, ramp, mound, walled walker/breaker field, crowd, breach).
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
- Still hard-coded (legacy): the old milestone-1 battle (`battle.gd` / `BattleSim`, Thornwick) keeps its own constants
  until it is moved onto the new engine. JSON files must be added to export filters when exporting.
- Lab scene: `lab.tscn` + `scripts/lab/lab.gd` (sandbox on `Session.lab_map`, map dropdown reloads the scene, pause,
  Step = one full 30 Hz tick, speed 0.25x-4x, spawn tool Q with type + count (click/drag), wave N, clear, build Z-B,
  stats) and `scripts/lab/lab_panel.gd` (`LabPanel`: generated tabs, search, changed only, R per value, presets,
  reset, write, A/B). Main menu button "Lab (dev)" only in debug builds.
- Combat in `UnitEngine` (new): soldiers (team 0) hold position and hit/shoot the nearest enemy (reach > 40 px =
  arrows via `Towers.shoot` with height bonus); enemies with a soldier in reach stop and hit (melee only at the same
  `eh`, ranged from below gets wall-walk cover). Stats: `dmg_src` per source (`SRC_*`), `kills_kind`, `ttk_sum`,
  `keep_damage`.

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
- `scripts/session.gd` (autoload `Session`): map path, length choice, test flags from `-- --autotest --nights=N --shot=<dir>`.
- `data/maps/*.json`: one file per map (size, keep rect + hp, rocks, spawns with `from_night`, start resources and
  regiments, dawn rewards, horde curve: base/growth/hp_growth/runner share/spawn seconds, `nights`).
  `scripts/map_data.gd` (`MapData`) loads it; `night_plan(map, n, total)` stretches the curve so the last night is
  always the map's last night whatever the length option.
- `battle.tscn` + `scripts/battle.gd`: one battle. Phases PREPARE (build, recruit, move) -> NIGHT (spawning, fight)
  -> DAWN (rewards, `dawn_reinforce`) -> next PREPARE; WON after the last night, LOST when the keep falls. Camera,
  input (build tools Q/E/T/X, drag lines of palisade, click gate to open/close, box/shift select, right-click move
  with side-by-side formation), drawing (ground/structures redrawn only on change, overlay every frame), speed
  1x/2x/3x as extra steps of max 0.05 s, autotest + screenshot mode at the bottom.
- `scripts/battle_sim.gd` (`BattleSim`, RefCounted, no nodes): tile grid (24 px; empty/rock/palisade/gate/tower/keep,
  hp per tile), all units in packed arrays (MAX_UNITS 12000, free list, `n_hi`), regiments (`BattleSim.Regiment`,
  max 24, per-regiment BFS route in `rdist`/`rnext` slices), towers + keep shooting, arrows. Horde route map:
  weighted 8-direction Dijkstra (bucket queue) from the keep; walls cost `1 + hp/8` per tile so the horde goes
  around if there is a gap and breaks through if the detour is too long. Building -> full rebuild (~25 ms, done at
  latest when the night starts: `flush()`); a wall breaking or gate opening only lowers distances, spread over frames
  (`_lower_cell`/`_spread_lower`, LOWER_BUDGET cells per step). `hnext`/`hdir` are computed lazily per cell (-2 =
  unknown); `hdir` is a smooth slope direction, plus a per-unit sine weave so the horde moves as a band.
  Unit stats, building costs and regiment defs are the arrays/consts at the top (one place to tune).
- `scripts/battle_hud.gd` (`BattleHud`): top bar, build/recruit/start buttons, help line, messages, centre panel.
  `scripts/minimap.gd` (`Minimap`): Image of the tile grid, units as pixels 4x/s, click/drag to move the camera.
- `stress_test.tscn` + `scripts/stress_test.gd`: phase 0 stress test (from the menu; Esc returns to menu). Auto-ramps
  units from 2000 (+1000 per ~7 s) while fps >= 57, then shows "RESULT: about N units at 60 fps". VSync is off in
  `project.godot` so fps shows real headroom.
- **Battlefield foundation** (branch `feature/battlefield-foundation`, milestone 1 steps 1-3; the old `battle.gd` /
  `BattleSim` still use the flat milestone-1 code until the battle is moved onto these):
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

## To-do list
The later list lives in `docs/todo.md` (ideas and tasks not yet decided). Add to it when the owner asks; move items to
`docs/design.md` when decided.
