Read CLAUDE.md, docs/design.md and docs/traps.md (draft 2). Build the trap system and the first batch of traps on a
new feature branch.

0. Base branch. The Lab (`feature/lab`) is not merged yet and already has `data/traps/*.json`, `TrapDef`
   (`scripts/data/trap_def.gd`) and the enemy `weight` value. If the Lab is not on main yet, ask me whether to merge it
   first. If `feature/3d-prototype` is still undecided, ask me which one to build on (2D or 3D). Build traps in the
   new engine (`UnitEngine`, `Terrain`, `FlowField`), not in the old `battle.gd` / `BattleSim`.

1. Trap system in the simulation (not in the view), data-driven:
   - Extend the existing trap JSON files + `TrapDef` (JSON through `GameData`, not Godot Resources): placement type,
     size, area, trigger (pressure / sensor / timer / manual), damage, statuses, cooldown, wear, cost, weight rules,
     two upgrade branches (data only). All numbers in the data files so they show in the Lab; add a "Traps" stats
     section to the Lab (kills, damage, fires, wear per trap).
   - Placement types: floor, wall (on a stone wall face, facing the corridor), overhead (wall walk / gate), edge.
     Validate placement (wall traps only on stone walls, no floor traps on ramps or stairs, no overlap). Traps never
     block the route (flow fields unchanged), except a Pitfall hole while it is open: light enemies walk in and die.
   - Weight classes light / medium / heavy are already on the enemy files: use them. Heavy enemies smash floor traps
     they walk over (except the Bear Trap, which bites them instead).
   - Statuses on units in packed arrays (timer per status per unit, like everything else): Slowed, Held, Soaked,
     Burning (spreads to Soaked neighbours through the hash), Bleeding, Stunned, Thrown (knockback over a few ticks;
     landing on a pit, ravine/chasm or tar applies that cell's effect). Combos must come from statuses and cell
     effects, never special cases between two named traps.
   - Trigger, cooldown and wear (a worn-out trap stops and looks broken; repaired at dawn). Multi-kill silver bonus
     (count kills per trap fire within a short window).
   - Traps found through a trap grid (cell -> trap index) plus the existing unit hash, so 300 traps against 5000
     enemies stays fast. Keep the 30 Hz tick; a trap only does work when its area has enemies or it is animating.

2. First batch (9): Spike Field, Pitfall, Swinging Mace, Tar Pool, Fire Grate, Snare Net, Arrow Slits, Tipping Board
   (with build direction, R to rotate), Bear Trap (new data file).

3. Clear placeholder visuals, all in one or a few MultiMeshes / batched draws (not one node per trap): spikes popping
   up, trapdoor opening, mace swinging, flames, net, board flipping, jaws closing, worn-out look. Visible statuses on
   enemies (tint or small marker: burning, soaked, held, stunned). Placement preview showing the trap's area,
   green/red for valid/invalid, and its direction.

4. Building traps in the field test: a Traps button row + dev keys (number keys or a small menu), free placement and
   free removal in the prepare phase / before the first night, right drag removes.

5. A dev tool scene `trap_test` (runs through tools/run.ps1 in the background, headless or off-screen, never saves).
   One straight corridor per test, built from stone walls so wall traps can mount. Send waves of light, medium and
   heavy enemies through each trap alone and through the combos in docs/traps.md (tar + fire, net + mace, tipping
   board into pit, bear trap + mace on a heavy). Print one `TRAP` line per test (kills per weight, statuses applied,
   fires, wear left) and `CHECK` lines that must be true: heavy smashes a floor trap, bear trap holds a heavy,
   worn-out trap stops, burning spreads to soaked neighbours, thrown enemy lands in the pit and dies, cooldown is
   respected. End with `TRAP DONE N/N`. `--shot=<folder>` takes a screenshot of each trap mid-animation and of each
   combo; look at them yourself. Perf test: 300 traps and 5000 enemies, print logic ms avg/peak; target under
   8 ms avg in debug. Also run the existing field test and Lab checks to make sure nothing broke.

6. Update CLAUDE.md (layout, how traps work, the new test commands) and LES-MEG.md (Norwegian: how to build and
   test traps). Mark which traps are built in docs/traps.md.

Tell me in a few lines what to test and which numbers feel off.
