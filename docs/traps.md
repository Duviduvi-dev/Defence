# Traps – catalogue (draft 2, 2026-11-29)

Traps are the most important defence system. Walls steer the horde, traps punish the route.
Reference for the feel: Orcs Must Die. Our own traps, names and look, nothing copied.
All numbers live in data files (one TrapDef per trap) and are tuned later.

## Building blocks

**Placement types**
- **Floor:** on a ground cell the horde walks over (1x1 or 2x2).
- **Wall:** mounted on the face of a stone wall, hits the corridor in front of it (needs a stone wall, not a palisade).
- **Overhead:** in a gatehouse or on a wall walk, hits the cells below.
- **Edge:** on a cliff edge, ramp or bridge; uses the map's height.

**Enemy weight** (decides how traps affect them)
- **Light** (Husks, Runners): fall into pits, get thrown far, caught by nets.
- **Medium** (Climbers, Sappers): partly affected.
- **Heavy** (Brutes, siege beasts): too big for pits and nets, barely pushed, and they **smash floor traps** they walk over.

**Triggers** (how a trap fires)
- **Pressure:** fires when an enemy steps into its area (most floor traps).
- **Sensor:** fires when an enemy is in its line or cone (wall traps, arrow slits).
- **Timer:** fires on a rhythm whether anyone is there or not (fire grate, pendulum).
- **Manual:** the player clicks to release it, once per night or with a long reload (rockslide, cut bridge,
  collapsing floor). Gives the player something to do during a night without micro.

**Statuses** (traps add these; combos come from them, not from special cases)
- **Slowed**, **Held** (cannot move), **Soaked** (tar or oil, flammable), **Burning** (damage over time, spreads
  to Soaked neighbours), **Bleeding** (damage over time), **Stunned** (cannot attack or move briefly),
  **Thrown** (pushed in a direction; landing in a pit, ravine or tar applies that cell's effect).

**General rules**
- Each trap has a **trigger** (when an enemy enters its area), a **cooldown** and **wear** (durability that drops
  each time it fires; repaired at dawn; a worn-out trap stops working).
- Built in the prepare phase and at dawn (stone/timber + silver). Free refund before the first night.
- Each trap has **2 upgrade branches** (pick one), like regiments.
- Multi-kills from one trap or a combo give a small silver bonus.
- Later nights: enemies start to avoid a trap type they have seen many times that night.

## The catalogue

### Floor traps
| Trap | Does | Strong vs | Branch A | Branch B |
| --- | --- | --- | --- | --- |
| **Spike Field** | Spikes shoot up when stepped on: damage to all on it | Crowds of light enemies | **Barbed Spikes**: adds Bleeding | **Deep Spikes**: Held for 1 s |
| **Pitfall** | Trapdoor: light enemies fall in and die, medium are Held; closes after N victims, reopens after cooldown | Light swarms | **Stake Pit**: also damages heavy | **Deep Pit**: more victims before it closes |
| **Caltrops** | Cheap: Slowed + light damage, wears fast | Runners | **Iron Caltrops**: lasts much longer | **Tarred Caltrops**: also Soaked |
| **Snare Net** | Throws a net over an area: Held for 3 s | Runners, medium enemies | **Weighted Net**: can hold heavy | **Wide Net**: bigger area |
| **Tar Pool** | Slowed + Soaked; burns if fire touches it (Burning for all in it) | Everything, with fire | **Pitch**: burns longer and hotter | **Bog Tar**: much stronger slow |
| **Fire Grate** | Burst of flame from the floor every few seconds: Burning | Soaked enemies | **Bellows**: bigger burst | **Ember Bed**: burns constantly, lower damage |
| **Tipping Board** | Hinged board flips enemies sideways: Thrown (set the direction when building) | Throwing into pits, ravines, tar | **Long Throw**: throws further | **Double Board**: fires twice |
| **Bear Trap** | Iron jaws: one enemy Held for a long time + damage. The only floor trap heavy enemies do **not** smash: it bites them instead | Brutes, siege beasts | **Serrated Jaws**: Bleeding | **Chain Anchor**: holds longer, resets faster |
| **Collapsing Floor** | Manual: a 3x3 area caves in once per night; light and medium on it fall (die), heavy are Stunned. Leaves a hole that acts as a pit until dawn | A packed crowd on a chokepoint | **Stake Bottom**: heavy take big damage too | **Shored Up**: can be released twice per night |
| **Blade Spinner** | Low spinning blades in the floor: constant small damage to all on it, wears while it spins | Slow, packed queues (Held + Spinner) | **Grinder**: more damage, faster wear | **Low Blades**: also Slowed |
| **Slick Oil** | Oiled floor: enemies slide on in the direction they walk (short Thrown) and are Soaked | Sliding crowds into pits, or setting up fire | **Pitch Slick**: Soaked lasts longer | **Steep Slick**: slides further |

### Wall traps (on stone walls)
| Trap | Does | Strong vs | Branch A | Branch B |
| --- | --- | --- | --- | --- |
| **Swinging Mace** | Heavy spiked ball on a chain sweeps across the corridor: damage + Thrown sideways | Lines of enemies in a corridor | **Spiked Mace**: adds Bleeding | **Twin Maces**: two sweeps in a row |
| **Arrow Slits** | Fires bolts along a line | Long straight corridors | **Fire Bolts**: Burning | **Piercing Bolts**: hit several in a line |
| **Scythe Wall** | Blades sweep close to the wall: high damage, short reach | Enemies hugging the wall (climbers!) | **Bloodied Blades**: Bleeding | **Long Scythes**: longer reach |
| **Ram Block** | Stone block slams out of the wall: big Thrown across the corridor | Pushing into a pit or tar on the other side | **Heavy Block**: Stunned too | **Quick Block**: shorter cooldown |
| **Flame Vent** | Cone of fire from the wall: Burning | Soaked crowds | **Long Flame**: longer cone | **Wide Flame**: wider cone |
| **Spear Wall** | Rows of spears thrust out of the wall: damage + Held (pinned) for a moment | Holding enemies in front of other traps | **Long Spears**: two cells deep | **Barbed Spears**: Bleeding |
| **Grinding Wheel** | Spiked wheel in the wall turns non-stop: pulls nearby light enemies in (short Thrown toward the wall) and grinds them | Clearing the edge of a corridor | **Big Wheel**: stronger pull | **Toothed Wheel**: more damage, faster wear |

### Overhead traps (gatehouse and wall walk)
| Trap | Does | Strong vs | Branch A | Branch B |
| --- | --- | --- | --- | --- |
| **Murder Holes** | Rocks drop on the gate passage below | Anything at the gate | **Hot Sand**: Stunned | **More Holes**: bigger area |
| **Oil Cauldron** | Pours boiling oil: damage + Soaked; needs a refill (slow cooldown) | Breakers at the wall | **Pitch Cauldron**: Soaked lasts longer | **Twin Cauldrons**: two pours |
| **Portcullis** | Iron grille slams down in a gate: crushes those under it and splits the horde | Cutting a wave in two | **Spiked Grille**: more crush damage | **Fast Grille**: drops and lifts faster |
| **Pendulum Axe** | Huge blade swings along the corridor under a wall walk or gatehouse (timer): very high damage in a line | Lines of enemies, heavy too | **Twin Pendulum**: two blades, offset rhythm | **Weighted Axe**: Thrown along the swing |
| **Crusher** | Stone block drops on a 2x2 area: huge damage, the best trap against heavy; long reload | Brutes, rams at the gate | **Spiked Crusher**: Bleeding for survivors | **Quick Winch**: shorter reload |
| **Net Drop** | Net falls from above on a 2x2 area: Held, also works on heavy (shorter) | Stopping breakers at a gate | **Tarred Net**: also Soaked | **Iron Net**: holds heavy as long as light |

### Edge traps (use height)
| Trap | Does | Strong vs | Branch A | Branch B |
| --- | --- | --- | --- | --- |
| **Rolling Logs** | Logs released down a ramp, flatten everything in a line; reload at dawn | Hordes climbing a ramp | **Spiked Logs**: Bleeding | **Log Pile**: 2 releases per night |
| **Rockslide** | Collapses a cliff edge on a big area once per night | Big crowds in a valley | **Landslide**: bigger area | **Boulders**: also blocks the route for a while |
| **Cut Bridge** | Collapses a bridge over a ravine: all on it fall | A whole wave on a bridge | **Rebuildable**: rebuilt free at dawn | **Burning Bridge**: Burning before it falls |
| **Stake Ravine** | Sharpened stakes at the bottom of a ravine or pit: everything that falls or is thrown in dies, heavy too | Making every knockback deadly | **Deep Stakes**: double multi-kill bonus | **Tarred Stakes**: fallen enemies burn and light Soaked neighbours |

### Lures
| Trap | Does | Strong vs | Branch A | Branch B |
| --- | --- | --- | --- | --- |
| **Bait Fire** | Light enemies within range walk toward it | Pulling commons into a kill zone | **Bonfire**: bigger pull range | **Oil Lure**: Soaks those who reach it |

## Which trap answers which weight
| Weight | Weak to | Shrugs off |
| --- | --- | --- |
| **Light** | Pitfall, Collapsing Floor, Tipping Board, Slick Oil, Grinding Wheel, Spike Field, nets | Little, but they come in huge numbers, so traps wear out |
| **Medium** | Spear Wall, Swinging Mace, Pendulum Axe, Arrow Slits, fire | Pits only hold them; short throws |
| **Heavy** | Bear Trap, Crusher, Net Drop (short), Pendulum Axe, Stake Ravine, fire | Smash most floor traps, too big for pits, barely thrown |

So no single trap holds a late night: a kill zone needs at least one answer per weight class.

## Combos (examples the statuses produce)
- **Tar Pool + Fire Grate / Flame Vent / Fire Bolts** = burning field.
- **Snare Net or Deep Spikes (Held) + Swinging Mace or Spike Field** = repeated hits on a crowd that cannot escape.
- **Tipping Board / Swinging Mace / Ram Block + Pitfall, ravine or Tar Pool** = enemies thrown into the effect.
- **Oil Cauldron + Fire Bolts** = burning breakers at the wall.
- **Bait Fire + Rockslide** = pull a crowd under the cliff, then drop it.
- **Portcullis + Murder Holes** = cut the wave and punish the half stuck in the gate.
- **Bear Trap / Net Drop + Crusher** = pin a brute, then drop the block on it.
- **Slick Oil + Pitfall or Stake Ravine** = the crowd slides into the hole by itself (and is Soaked for a fire trap).
- **Spear Wall (Held) + Pendulum Axe** = pinned enemies stand in the axe's swing.
- **Grinding Wheel + Blade Spinner** = enemies pulled toward the wall land on the blades.
- **Bait Fire + Collapsing Floor (manual)** = gather the crowd, then drop the floor.

## First batch to build
Spike Field, Pitfall, Swinging Mace, Tar Pool, Fire Grate, Snare Net, Arrow Slits, Tipping Board, **Bear Trap**.
Covers damage, control, throwing, falling and the fire combo, plus one answer to heavy enemies (Bear Trap), so the
"heavy smashes floor traps" rule has a counter from day one.

## Second batch (after playtesting the first)
Collapsing Floor (first manual trap), Crusher, Pendulum Axe, Spear Wall, Slick Oil, Stake Ravine.
Then the rest: Caltrops, Blade Spinner, Grinding Wheel, Scythe Wall, Ram Block, Flame Vent, Murder Holes,
Oil Cauldron, Portcullis, Net Drop, Rolling Logs, Rockslide, Cut Bridge, Bait Fire.

## Built so far (2026-11-29, branch `feature/traps`)
All 9 traps of the first batch are in the new engine (field test and Lab), with wear, cooldown, heavy smashing,
statuses and the combos tar + fire, net + mace, tipping board into a pit or ravine, bear trap + mace.
Upgrade branches can be switched per trap in the Lab (value "Upgrade branch"); not built yet: Twin Maces,
Ember Bed, Double Board. Not built yet: lures and "enemies learn to avoid a trap type".
