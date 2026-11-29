# Defence – Design document (draft 1)

As of 2026-11-29. All names are **working names**; check every final name (name alone, name + "game", Steam) before use.

## One-line pitch
The last walled towns of a dying kingdom hold out against an endless dark horde. Build the defences, command
thousands of soldiers, and decide how each town survives the night.

## Pillars
1. **Thousands on screen.** Huge, readable battles made of simple shapes (target: up to ~10,000 units at 60 fps).
2. **Your defence, your way.** Walls, towers, traps, terrain and soldiers can be combined in many ways. No single right build.
3. **Command, not micro.** You move whole regiments, never single soldiers.
4. **Grow the army.** Unit types level up and branch, like the deep upgrade feel of We March As One, but built for defending.
5. **The dark gets worse.** Every wave is bigger and stranger, until the screen is full.

## World (own setting, not The Hunter's Road)
- **The kingdom of Vellmark** (working name) is shrinking. Each year **the Gloam**, a creeping dusk from the east,
  swallows more land and sends hordes of twisted creatures against what is left.
- The player is the **Warden**, the commander who holds the remaining towns, keeps and passes. No hero on the field:
  the Warden is the player.
- Tone: grim, dark fantasy, but defiant. Torchlight, palisades, ash, bells in the night.
- Enemies are creatures of the Gloam, never a people, culture or religion.

## Look
- Simple shapes that read as an army: small blocks for soldiers, regiment banners, triangles for archers, long
  shapes for pikes. Walls and towers are bold, chunky shapes.
- Dark palette, warm torchlight around the defences, cold colours on the horde.
- One colour family per side, so 10,000 units stay readable.
- Sound matters: horns, bells, arrow volleys, wall impacts, a rising drone as the Gloam gets closer.

## The core loop (one battle)
1. **Prepare** (no time pressure): build and upgrade defences on a grid, recruit regiments, place them.
2. **Night falls** (a wave): the horde comes along one or more routes, in real time. You move regiments, open or
   close gates, and use a few command abilities (e.g. signal fire, burning oil, rally bell).
3. **Dawn**: collect rewards, choose upgrades, repair, expand. Next night is bigger.
4. You lose when the keep falls. You win the map by surviving its last night (campaign) or as long as you can (endless).

## Ways to defend (the heart of the game)
- **Walls and gates:** palisade, then stone; gates let your regiments sally out and back.
- **Towers:** archer tower, ballista (pierces lines), catapult (area), brazier (light that weakens Gloam creatures).
- **Traps:** floor, wall, gatehouse and height traps that combine into kill zones (see Traps).
- **Terrain:** dig ditches, flood a field, burn a forest, block a road to force a longer route (maze building).
- **Regiments:** formations that hold a gap or a wall, or move to where the line breaks.

Different builds should all work: a stone fortress, a long maze of traps, or a mobile army that meets the horde in the field.

## Elevation and castle building (core feature, decided 2026-11-29)
Height is part of every map and every defence. Inspired by the castle building of Cataclismo and Stronghold:
build real castles piece by piece, then fight from them. Our own system and look, nothing copied.

**Height levels** (each cell on the map has a height):
- **Ground** (0), **raised ground / wall walk** (1), **tower top / high cliff** (2). More levels can be added later.
- **Cliffs and ravines:** natural height steps the horde cannot climb (like the blockers in the stress test).
  Only **ramps and slopes** connect levels. Maps use them to create natural choke points and high ground.

**Building pieces:**
- **Palisade:** cheap, quick, blocks the way. Nobody can stand on it. A weak early defence.
- **Stone wall:** strong, and has a **wall walk** on top (height 1) where regiments can stand.
- **Stairs / ramps:** let your regiments get up on walls and high ground. Where you put them matters: the horde
  can use them too if it gets inside.
- **Towers:** height 2, connect to walls, hold a small regiment or a war machine.
- **Gatehouse:** gate plus wall walk above it.
- Pieces snap together on the grid (walls, corners, stairs, towers), so you can draw a whole castle.
- Walls have hit points. Rams and brutes damage them. A destroyed section becomes a **breach** with rubble
  (passable but slow), and soldiers standing on it fall and take damage.

**Benefits of height** (all numbers in data files, tuned later; starting values):
- Shooting down: **+15 % range and +10 % damage per level** above the target.
- Shooting up: **-10 % damage per level** below the target.
- Units on a wall walk take **25 % less damage from ranged attacks** from below (battlements).
- Melee enemies **cannot reach** soldiers on walls unless they climb, use ladders, or break the wall.
- Towers and high cliffs see further: they reveal more of the map in fog (on maps with fog).

**How the horde treats walls** (walls redirect, big creatures break):
- **Common enemies** (Husks, Runners, Climbers' escorts) never attack walls. Walls **redirect** them: they follow
  the open route around, through gaps, gates left open, or breaches. Building walls is how you steer the horde
  into kill zones.
- If there is **no open route** (castle fully closed), common enemies march to the wall point closest to the keep
  and **crowd there**, pressing against it. They do no wall damage, but they pile up as a target for your archers
  and give climbers and ladders something to work with.
- **Wall breakers attack walls and gates:** Brutes, Rams and other siege beasts, Sappers. They choose the
  **cheapest point to break** (the pathing for them treats walls as passable at a cost based on the wall's
  strength). When they open a breach, the common enemies' route updates and they pour through it.
- **Climbers** scale walls that have nobody on them. **Ladders and siege towers** (mid / late nights) let the horde
  reach the wall walk. **Wings** fly over everything.
- So the danger shifts: early nights test your layout; later nights test whether your walls hold against breakers.

**Technical notes:**
- Height lives in the map grid next to "blocked". Two flow fields for the horde, rebuilt only when a piece is
  built or destroyed:
  - **Walker field** (common enemies): walls are solid. If the keep cannot be reached, it leads to the wall point
    closest to the keep.
  - **Breaker field** (wall breakers): walls are passable at a cost based on wall strength, so breakers head for
    the cheapest point and attack the wall piece in front of them.
- Player regiments use the same grid with height, so they can walk up stairs onto wall walks.
- Look: height shown with lighter tops, darker sides and drop shadows, so it stays readable when zoomed out.

## Traps (core feature, decided 2026-11-29)
Reference for the feel: Orcs Must Die (turning corridors into kill zones with combined traps). Our own traps,
names and look, nothing copied.

**Idea:** walls steer the horde, traps punish the route. The best defences combine walls, traps, height and soldiers.

**Full catalogue, statuses and first batch: `docs/traps.md`** (supersedes the short list below).

**Trap types** (first list, working names):
- **Floor traps** (placed on route cells): spike field (damage), caltrops (slow, light damage), pitfall (small
  enemies fall in and die, big ones are slowed), tar pool (slows, burns if lit), snare nets (hold enemies in place).
- **Wall traps** (mounted on a wall face, hit the corridor in front of it): arrow slits, swinging blades,
  flame vents, grinding stones. Only on stone walls, so castle layout and traps go together.
- **Wall-walk and gatehouse traps:** murder holes over the gate, stone droppers, boiling oil poured from the wall walk.
- **Height traps:** rolling logs down a slope, rockslides from a cliff, a bridge you cut. Use the map's elevation.
- **Lures:** banners, bonfires or noise that pull common enemies toward a kill zone (and away from a weak spot).

**Combos** (traps that work together are the point):
- Tar pool + anything with fire (flame vent, fire archers, brazier) = burning field.
- Snare / slow + spikes or blades = everything in the corridor gets hit many times.
- Knockback (swinging log, grinding stone) near a **ravine or pit** = enemies pushed off the edge.
- Rockslide or rolling logs down a narrow ramp the horde must climb.
- Multi-kills from one trap or combo give a small silver bonus, so building clever kill zones pays off.

**Rules:**
- Traps are built in the prepare phase and at dawn (cost stone/timber, some silver). Free refund before the first night.
- Each trap has a **cooldown** after firing and **wear**: it loses durability as it fires and must be repaired at dawn.
- Traps level up and **branch** like regiments (e.g. spike field -> poisoned spikes or deeper spikes that hold).
- Common enemies walk into traps. **Breakers** smash floor traps they walk over. Later enemies can **avoid** a
  trap type they have seen many times that night, so you cannot rely on one trick forever.
- Traps are stored like units (arrays per trap, checked through the same proximity grid), so hundreds of traps
  firing into thousands of enemies stays fast.

## Regiments and upgrades
- You recruit **regiments** (blocks of 20–200 soldiers), not single units. Orders: move, hold, fall back, man the wall.
- Starting types (working list): **Levy spears**, **Archers**, **Shieldbearers**. Unlocked later: **Pikes**,
  **Crossbows**, **Riders** (fast sallies), **Engineers** (repair and build during a night), **Lamplighters**
  (carry light that slows and weakens the horde).
- Each type has its own upgrade line: more soldiers, better stats, then at a set level it **branches**
  (e.g. Archers become *Longbows* for range or *Fire archers* that ignite oil and burn crowds).
- Upgrades are chosen at dawn from a few offered cards, so every run grows differently.
- Our own system, not a copy: no painting troops onto the field, no shapes-vs-shapes theme.

## Resources
- **Silver:** recruit and upgrade regiments. Earned from kills and each survived night.
- **Stone and timber:** build and upgrade defences. Earned at dawn and from buildings (quarry, lumber camp).
- Keep it to these two (three at most) so the game stays easy to read.

## The horde (creatures of the Gloam)
- **Husks:** slow fodder in huge numbers.
- **Runners:** fast, weak, try to slip through gaps.
- **Brutes:** slow, tough, break lines.
- **Rams / siege beasts:** go for walls and gates.
- **Climbers:** scale walls if no one is on them.
- **Sappers:** burst against walls.
- **Wings** (late): ignore walls, must be shot down.
- **A great creature** at the end of each campaign map.

## Game modes
- **Campaign:** a map of Vellmark with around 12–15 towns, passes and keeps, unlocked one by one as the Gloam pushes
  west. Each map has its own layout, routes and one special rule (fog, river, collapsing wall, no stone, ...).
  Finishing maps unlocks new regiment types, buildings and traps. Up to 3 stars per map for replay.
- **Endless:** pick an unlocked map and survive as many nights as possible. Score and (later) leaderboards.
- **Progression between battles** (both modes): the **Warden's Hall** with small permanent upgrades and unlocks,
  so a lost battle still moves you forward.

## Scale targets (from the stress test)
- Late nights: 4,000–7,000 horde units on screen, the player's army 1,000–3,000 soldiers.
- Keep total units under ~10,000 at once. Spread routes and gaps so the horde doesn't crowd into one point
  (crowding is what makes the simulation slow).

## What we take from We March As One, and what we don't
- **Take:** the feel of a huge army of simple shapes, and deep unit upgrades that change how you play.
- **Don't take:** its names, look, UI, specific upgrades or mechanics. Our game is about defending a place, with
  building and terrain, which WMAO does not have.

## Build order (milestones)
1. **First playable battle:** one large map with a cliff/ravine and a ramp, palisade, stone wall with wall walk,
   stairs, gate, archer tower, height bonuses, Levy spears + Archers, Husks + Runners, prepare/night/dawn loop,
   keep that can fall. (Height is in from the start, because everything else builds on it.)
   Plus one floor trap (spike field) and one wall trap (arrow slits) to prove the trap system.
2. **Economy and upgrades:** silver and stone, recruiting, upgrade cards with the first branches.
3. **Defence variety:** traps, terrain, more towers, more enemy types.
4. **Campaign map** with the first 3 maps, then the Warden's Hall.
5. **Endless mode.**
6. **Look and sound pass**, options (1080p–4K, window modes), then a demo.

## Decided (2026-11-29)
- **Large maps** with a camera: pan (WASD / arrow keys / screen edge / middle mouse drag) and zoom (mouse wheel),
  plus a minimap. Zoomed out you see the whole battle as a sea of shapes; zoomed in you see regiments and banners.
  Large maps also help performance: the horde spreads over several routes instead of crowding one gap.
- **Pause is allowed at any time**, also during a night, and orders can be given while paused (Space = pause).
  Game speed 1x / 2x / 3x for the calm stretches.
- **Nights per map are data, not code.** Each map's data file sets its own number of nights (default 10, can vary,
  e.g. 6 for a short map, 14 for a final stand). An option in the menu scales campaign length (Short / Normal / Long)
  without touching the map files. Night size and enemy mix are also per-map data, so balance is tuned in one place.
