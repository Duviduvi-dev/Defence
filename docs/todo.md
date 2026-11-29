# To-do list (later list)

Things to design or build later. Newest first. Move items into docs/design.md when they are decided.

## Layered defences (added 2026-11-29)
Goal: the player should build defences **in layers** (outer, middle, inner), not one wall. The game must make
layers both possible and necessary: one layer alone should never hold a late night.

### Tried and trusted ways
1. **Range layering:** traps furthest out, then palisades/ditches, then walls with archers, towers behind with the
   longest range. Each layer is covered by the one behind it.
2. **Concentric castle:** inner wall higher than the outer one, so inner defenders shoot over the outer wall with
   full height bonus (fits our height system directly).
3. **Killing ground between walls:** when the outer wall falls, the horde is trapped between two walls under fire
   from both.
4. **Gate defence in depth:** barbican in front of the gate, a winding approach, murder holes, an inner gate.
5. **Ditch / moat in front of walls:** slows the horde right where your archers hit hardest.
6. **Mazing and funnels:** walls force a long route past towers and traps into choke points.
7. **Flanking towers:** towers sticking out from the wall line so they shoot along the wall (enfilade).
8. **Reserves and fall-back:** a mobile regiment that plugs breaches; units retreat to the next ring in time.
9. **Enemy mix that beats single layers:** runners slip through gaps, breakers open walls, climbers take empty
   walls, wings skip walls. Each layer stops a different threat.

### New ideas (ours)
1. **Rings the game recognises:** when walls fully enclose an area, it becomes a ring (shown in the UI).
   Each ring gives a bonus (e.g. inner ring: steadier troops, faster repairs; outer ring: cheaper traps).
2. **Light against the Gloam:** units outside lit areas get weaker. Braziers and Lamplighters create lit zones.
   Outer lights burn out during the night, so the lit area shrinks inward: a natural rhythm of falling back.
3. **Burn the bailey:** prepare the outer area as a sacrifice (tar, oil, wood). When you give it up, light it,
   and the horde that follows you in burns. Rewards planning to give ground.
4. **The creeping Gloam:** each night the Gloam takes outer map cells. Buildings inside it weaken, and dawn only
   pushes it partly back. Over a map, you are forced to invest in inner layers.
5. **Supply through the walls:** towers and wall sections connected by wall walks share ammunition/supply from the
   keep. A breach cuts off the outer section until it is repaired or reconnected.
6. **Ring-only buildings:** some pieces (war machines, smiths, healers) can only be built inside an enclosed ring,
   so building inner rings unlocks power.
7. **Bait walls:** breakers go for the cheapest wall to break. Build a deliberately weak outer wall in front of a
   trap pocket, and you choose where they break in.
8. **Rising heights per ring:** each ring inward can be built one level higher (needs more stone), with a
   "line of fire" preview showing which inner units can shoot over which outer walls.
9. **Sappers and tunnels:** later nights have sappers that dig and come up inside the outer ring, so the inner
   ring must be able to fight on its own.
10. **Garrison rotation:** units on the outer wall get tired over the night; rotating them through inner rings
    keeps them fresh. Inner layers become rest areas, not just backup walls.
11. **Rubble becomes the next layer:** a fallen wall leaves rubble that can be rebuilt cheaply into a palisade at
    dawn, so the defence changes shape over the map's nights.

### Cost and test plan
- **Comes almost free** with walls, height, traps and regiments already planned: range layering, concentric castle,
  killing ground, ditch/moat, mazing, flanking towers, enemy mix, bait walls, reserves. These are mostly map design
  and balance, not new systems.
- **Medium (days each):** deep gate (barbican, murder holes), rings the game recognises, ring-only buildings,
  rising heights per ring with line-of-fire preview, sappers/tunnels, rubble to palisade, burn the bailey
  (shares the fire system with tar + fire traps).
- **Big (a week or more each):** light against the Gloam, the creeping Gloam, supply through the walls.
- **Probably cut:** garrison rotation and supply lines add micromanagement, which goes against the pillar
  "command, not micro". Test only if the game feels too passive.
- **How to test:** every new mechanic gets an on/off switch in one data file plus a dev menu toggle, and a run log
  records which switches were on and how each night went. Test a few at a time, keep the winners, cut the rest.

### Recommended first picks
- **Concentric castle + height** (trusted, uses what we already have).
- **Bait walls** (new, almost free: it uses the breaker "cheapest point" rule).
- **Light against the Gloam** (new, gives the setting a mechanic and a natural fall-back rhythm).
- **Rings the game recognises** (new, makes layering visible and rewarding).
