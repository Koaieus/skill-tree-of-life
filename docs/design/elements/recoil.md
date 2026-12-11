---
status: settling
---

# Elements — recoil: the source pays for what it throws

> Part of the elements design set; hub and file map: [../elements.md](../elements.md).
> A target model, not built: what is built is in `docs/domain/`. Owner calls are dated and quoted; a pass reading says so.

## Recoil (owner, 2026-12-11)

**Throwing an element draws it from the node that throws it.** Owner,
2026-12-11: *"Casting a spell that requires heat, draws it from the caster by
adding equal count of Cold stacks. Or vice versa for cold requirements adding
heat. Charge has no opposite element so I guess charge is its own antiparticle
and leaves charge when charge is required"*. The stacks an attack's own source
node takes are its **recoil** (the pass's word; owner, 2026-12-11: *"Recoil is
a good concept. We should adopt it in this design"*).

Heat and Cold are one signed `t` ([terrain.md](terrain.md) § Temperature), so
"adds Cold" and "draws Heat" are one write: a Heat cast lowers its source's
`t`, a Cold cast raises it, and a node drawn past zero holds the opposite
element. It is the owner's lean of 2026-11-22 on #1847 from the other side:
*"if a spell applies heat (thematically, or literally, ideally both), it is
drawn from the caster node"*, *"a seesaw from hot to cold could be the
result"*. Charge has no negative, so what its recoil is stays open between
two readings (§ Open, "Charge: buildup or capacitor").

**A firing leaf would pay the same way** (owner's lean, 2026-12-11, not a
call: *"I think it might fit the vibe for ranged: if your leaf nodes launch
Fire arrows they need to pay for that heat and if not supplied from some
currency investment they take it out of the nodes themselves, potentially
debuffing/priming themselves if overused / overexerted"*). The adoption above
is of the concept; how ranged pays is open (§ Open).

**Recoil is a price; the count stays the cap** (pass reading). Every element
budget today caps and consumes nothing: the forge's shape and ride
([casting.md](casting.md) § Shape and ride), an element arrow bin
([forge.md](forge.md) § The forge), an element addon, all read through
`AspectCurrency` ([counts.md](counts.md) § The count is supply). That is the
*"its free so i slap it on anyway"* of #1847; recoil is what a loaded point
costs, and it changes no cap.

## What the source risks (owner, 2026-12-11)

The price is the primed state the recoil builds on your own node. Owner:
*"Frozen is a debuff: if shattered, damages lands as ×3. Crits guarantee a
shatter and default crit mult is ×2 meaning a crit generally hits ×6. Sharp 0D
(single target) damage. Being on fire (Burning) damages the node but also
proliferates next hit into a circular AoE disk, a 2D risk to your own nodes
Shocked (enough Charge) does the same but across edges - 1D hit proliferation
to neighbors. Besides that some other interactions e.g. primed node with blade
nodes"*.

Set beside what each element does on a cast ([casting.md](casting.md) § Shape
and ride), recoil swaps the dimension (pass reading of the quote):

| You throw | You deal | Recoil on the source | An enemy hit there |
|---|---|---|---|
| Fire | 2D, a disc | Cold, then Frozen | 0D: ×3, ×6 on a crit |
| Ice | 0D, the concentrate | Heat, then Burning | burns it, and 2D: a disc over your nodes |
| Lightning | 1D, arcs | Charge, then Shocked | 1D: arcs to your neighbours |

Pass reading, tentative: no extra rule is needed to make a self-primed node
cost something, since the primed state is the cost. Whether recoil stops at
the cap k × T or runs into the overflow ([counts.md](counts.md)) is
undecided.

## What follows (pass readings, 2026-12-11, none the owner's)

- **A seesaw, and a vent.** Fire then Ice from one node nets to zero. Casting
  the element a node already holds removes it: a hub an enemy froze thaws
  when it casts Ice, a Burning one cools when it casts Fire. Charge under
  "leaves Charge" has no such vent; it leaves by an arc or by decay.
- **Hot ground is stored Fire.** A generator keystone's Heat (#1787) is what
  the next Fire cast from it draws, and an enemy's Cold on your node spends
  your Fire.
- **Where it lands sets the price.** A volley pays on leaves, where a ×3 hit
  severs nothing and a disc or an arc reaches few of your nodes; a cast pays
  on the caster, which the `min_degree` gate makes a hub and often a cut
  vertex. That tilts the cost towards magic, the direction #1847 asks for.
- **A blade's source can be primed on purpose.** A vertex copies its source
  node's primed state ([forge.md](forge.md)), so a cast from that node chooses
  the vertex: Ice for Burning, Fire for the Frozen one-shot, Lightning for
  Shocked.
- **Recoil is not a hit** (tentative): like a generator's mint
  ([counts.md](counts.md) § Acquisition) it writes terrain and sets nothing
  off, whatever band the write crosses.

## Open

Nothing below is decided.

- **The word.** Owner, 2026-12-11, after adopting it: *"Tho is recoil the
  perfect word? It's more of a physical/chemical balance or symmetry"*. So
  the concept stands and its name is provisional. "Recoil" reads as a kick,
  a penalty, which the vent (§ What follows) contradicts. Two physical
  pictures fit, identical for Heat and Cold and different for Charge, so the
  word half-picks Charge's reading (pass reading): **conservation** (a fixed
  amount moves from the source to the target; the owner's own verb is
  *"draws"*, and Charge is the capacitor) or **pair creation** (every stack
  thrown leaves its opposite behind; the owner's *"its own antiparticle"*,
  and Charge is the buildup). Candidates: Draw, Exchange, Counterpart,
  Reaction, or Recoil kept.

- **The unit.** "Equal count" of points loaded (known at the forge) or of
  stacks landed (a ride lands at every landing, and a shaped ride over its
  whole disc)? And does a shape point pay, or the ride alone?
- **The rate.** Counts are meant to reach 20–50 while T stays 2 × degree
  ([counts.md](counts.md) § The count is supply), so a fixed 1:1 primes any
  source late; an int:int rate (ADR 0060) per spell or ammo type is the
  house shape.
- **The innate element.** Does a spell's authored element pay recoil, or only
  what the forge adds on top?
- **Charge: buildup or capacitor.** Two competitors, both the owner's
  (2026-12-11: *"leaves charge when charge is required"*, then *"Charge
  capacitor also noteworthy competitor"*). Buildup: the source gains Charge,
  nothing blocks the next cast, and there is no vent. Capacitor: the cast
  draws Charge the node already holds, so a Shocked source vents by casting
  as a hot one does, and what a cast from an uncharged node does (refused,
  free, or falls back to buildup) needs an answer.
- **Catalyst on the source.** Does recoil landing on a node holding Catalyst
  convert its store ([terrain.md](terrain.md) § Catalyst)?
- **Who pays for a cast.** A non-aimed cast picks its strongest caster
  silently ([forge.md](forge.md) "Overqualified casting"). With recoil that
  pick primes a hub: the default pick could prefer the caster holding the
  most of the element, the forge could warn, or the source choice earns its
  own control.
- **Who pays within a volley.** A volley's waves already spread shots evenly
  over the reaching leaves, nearest first, and ammo types are dealt along
  that order, so card order decides which leaves take the recoil. Owner,
  2026-12-11: *"some fire ordering dependence we kinda don't want to
  introduce"*. Charging the volley's recoil evenly over the leaves that
  fired, whatever each launched, removes the lever. Beside it, and not an
  element question: the split itself drains the nearest leaves first (owner,
  2026-12-11: *"also kinda annoying that your closest nodes run out fastest
  now that i think about it, makes targeting order punish player if they
  pick deep/far targets last"*); it has no issue yet.
- **A ranged element toggle.** Owner, 2026-12-11: *"what if they get a toggle
  too for picking an element just like spells can at the "forge""*. It meets
  the one-type-per-element bins and "an aspect subtype *or* an element, never
  both" ([forge.md](forge.md)). Two shapes: the toggle turns plain arrows
  into that element's arrows at recoil price, the bin staying as prepaid
  stock; or it rides every arrow, which gives ranged the spread #1847 says it
  lacks and breaks never-both.
- **Flux**, a currency that pays the recoil. Owner, 2026-12-11: *"Elemental
  "Flux" (or whatever name) as a currency. Like can be gained and spent, e.g.
  an entity has N fire element (stat) then on turn start gets +N Fire flux"*;
  *"IFF we adopt it. Bc single values spendable per turn and no holdover
  (like Aspect stat values are) are easier to maintain … But otoh gains and
  losses and flows in and costs out, if tweaked correctly, can feel really
  smooth"*; and for ranged, *"maybe using 1 fire flux then negates 1 Cold
  stack being added for each firing node?"*. Three sizes:
  - **None**: the node's own temperature pays and decay is the regen. Nothing
    new is saved, synced or drawn.
  - **An allowance, no holdover**: the first F points a turn are free, F read
    from the count; per leaf for arrows (the owner's negation: a turn counter
    beside `shots_fired_this_turn`, giving leaves × F free element arrows a
    turn), per entity for casts. It vanishes once F reaches a leaf's shots
    unless it is rated.
  - **A banked pool**: a mint per turn, a cap, extra sources (events,
    rewards, addons, keystones). It costs a snapshot row and a save-format
    bump, a gauge per element and an AI habit, and it must clear the bar
    #1375 sets for mana's successor (ADR 0045). The house shape for a banked
    supply is the quiver bin: mint = count, cap = a multiple of the mint.

  Earlier calls nearby: #1248 (owner, 2026-10-01, *"I think C"*: mint on
  reload, picked over a per-turn refill pool and over charges held on the
  source nodes, for aspect supply) and #1583 (owner, 2026-10-12: *"so i
  think no pool for now … can always revisit this"*, the shared per-cast
  points pool).
