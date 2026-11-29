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
- **Traps:** stakes, pits, caltrops, oil ditches you can ignite, collapsing bridges.
- **Terrain:** dig ditches, flood a field, burn a forest, block a road to force a longer route (maze building).
- **Regiments:** formations that hold a gap or a wall, or move to where the line breaks.

Different builds should all work: a stone fortress, a long maze of traps, or a mobile army that meets the horde in the field.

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
1. **First playable battle:** one map, palisade + gate + archer tower, Levy spears + Archers, Husks + Runners,
   prepare/night/dawn loop, keep that can fall.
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
