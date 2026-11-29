# Traps – catalogue (draft 1, 2026-11-29)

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

### Wall traps (on stone walls)
| Trap | Does | Strong vs | Branch A | Branch B |
| --- | --- | --- | --- | --- |
| **Swinging Mace** | Heavy spiked ball on a chain sweeps across the corridor: damage + Thrown sideways | Lines of enemies in a corridor | **Spiked Mace**: adds Bleeding | **Twin Maces**: two sweeps in a row |
| **Arrow Slits** | Fires bolts along a line | Long straight corridors | **Fire Bolts**: Burning | **Piercing Bolts**: hit several in a line |
| **Scythe Wall** | Blades sweep close to the wall: high damage, short reach | Enemies hugging the wall (climbers!) | **Bloodied Blades**: Bleeding | **Long Scythes**: longer reach |
| **Ram Block** | Stone block slams out of the wall: big Thrown across the corridor | Pushing into a pit or tar on the other side | **Heavy Block**: Stunned too | **Quick Block**: shorter cooldown |
| **Flame Vent** | Cone of fire from the wall: Burning | Soaked crowds | **Long Flame**: longer cone | **Wide Flame**: wider cone |

### Overhead traps (gatehouse and wall walk)
| Trap | Does | Strong vs | Branch A | Branch B |
| --- | --- | --- | --- | --- |
| **Murder Holes** | Rocks drop on the gate passage below | Anything at the gate | **Hot Sand**: Stunned | **More Holes**: bigger area |
| **Oil Cauldron** | Pours boiling oil: damage + Soaked; needs a refill (slow cooldown) | Breakers at the wall | **Pitch Cauldron**: Soaked lasts longer | **Twin Cauldrons**: two pours |
| **Portcullis** | Iron grille slams down in a gate: crushes those under it and splits the horde | Cutting a wave in two | **Spiked Grille**: more crush damage | **Fast Grille**: drops and lifts faster |

### Edge traps (use height)
| Trap | Does | Strong vs | Branch A | Branch B |
| --- | --- | --- | --- | --- |
| **Rolling Logs** | Logs released down a ramp, flatten everything in a line; reload at dawn | Hordes climbing a ramp | **Spiked Logs**: Bleeding | **Log Pile**: 2 releases per night |
| **Rockslide** | Collapses a cliff edge on a big area once per night | Big crowds in a valley | **Landslide**: bigger area | **Boulders**: also blocks the route for a while |
| **Cut Bridge** | Collapses a bridge over a ravine: all on it fall | A whole wave on a bridge | **Rebuildable**: rebuilt free at dawn | **Burning Bridge**: Burning before it falls |

### Lures
| Trap | Does | Strong vs | Branch A | Branch B |
| --- | --- | --- | --- | --- |
| **Bait Fire** | Light enemies within range walk toward it | Pulling commons into a kill zone | **Bonfire**: bigger pull range | **Oil Lure**: Soaks those who reach it |

## Combos (examples the statuses produce)
- **Tar Pool + Fire Grate / Flame Vent / Fire Bolts** = burning field.
- **Snare Net or Deep Spikes (Held) + Swinging Mace or Spike Field** = repeated hits on a crowd that cannot escape.
- **Tipping Board / Swinging Mace / Ram Block + Pitfall, ravine or Tar Pool** = enemies thrown into the effect.
- **Oil Cauldron + Fire Bolts** = burning breakers at the wall.
- **Bait Fire + Rockslide** = pull a crowd under the cliff, then drop it.
- **Portcullis + Murder Holes** = cut the wave and punish the half stuck in the gate.

## First batch to build
Spike Field, Pitfall, Swinging Mace, Tar Pool, Fire Grate, Snare Net, Arrow Slits, Tipping Board.
Covers damage, control, throwing, falling and the fire combo. The rest come after playtesting.
