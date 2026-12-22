---
status: settling
---

# Elements — recoil: the source pays for what it throws

> Part of the elements design set; hub and file map: [../elements.md](../elements.md).
> A target model, not built: what is built is in `docs/domain/`. Owner calls are dated and quoted; a pass reading says so.
> The settled calls (the concept for a cast, the word, Charge as buildup) are ADR [0102](../../adr/0102-a-casts-source-node-takes-recoil-the-opposite-temperature-stack-and-charge-for-charge-with-no-cast-venting-it.md).

## Recoil (owner, 2026-12-11)

**Throwing an element draws it from the node that throws it.** Owner,
2026-12-11: *"Casting a spell that requires heat, draws it from the caster by
adding equal count of Cold stacks. Or vice versa for cold requirements adding
heat. Charge has no opposite element so I guess charge is its own antiparticle
and leaves charge when charge is required"*. The stacks an attack's own source
node takes are its **recoil** (owner, 2026-12-11: *"Recoil is a good concept.
We should adopt it in this design"*). The word was weighed against a balance
or symmetry word (*"It's more of a physical/chemical balance or symmetry"*)
and kept once Charge settled as buildup (owner, 2026-12-11: *"Keeping Recoil
sounds good"*): for Lightning it is plain pressure on yourself, and for
temperature it is a kick you can aim (§ What follows).

Heat and Cold are one signed `t` ([terrain.md](terrain.md) § Temperature), so
"adds Cold" and "draws Heat" are one write: a Heat cast lowers its source's
`t`, a Cold cast raises it, and a node drawn past zero holds the opposite
element. It is the owner's lean of 2026-11-22 on #1847 from the other side:
*"if a spell applies heat (thematically, or literally, ideally both), it is
drawn from the caster node"*, *"a seesaw from hot to cold could be the
result"*. Charge has no negative, so its recoil is more Charge (§ Charge
builds up).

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

## Charge builds up (owner, 2026-12-11)

**A Lightning cast adds Charge to its source, and no cast removes it.** Owner,
2026-12-11: *"Under B, Fire and Cold casts pose a limited danger to your own
nodes. Manageable. If you alternate casts, you can stay about even. While
casting lightning always pressures yourself, it just builds up. It's the
chaotic one that guarantees hits when Shocked spreads, whereas Burning AoE
blasts have no such guarantees. And each go-off reduces the total amount on
the map anyway"*; *"You want to keep casting lightning? At your own risk..."*
("B" was the buildup reading: every stack thrown leaves its opposite behind,
and Charge is its own.)

Picked over two others, in the owner's words the same night. A **capacitor**
(a cast spends Charge the node already holds): *"The problem of A is
imbalance in Charge creation for your own nodes: only consumption"*; *"Problem of
B is then: no consumption, only creation. Might be the lesser problem of the
two"*. A **mirror at zero** (the cast spends the node's Charge first and the
shortfall is left as new Charge, N − n when N ≥ n, else n − N): *"So you walk
in a store, buy something worth 100€, by paying one 20€ note and then get 80€
cash back from the cashier?"*; and signed Charge, which that reading invites:
*"then we need to regulate polarity for all sources which also kinda finnicky
and would likely complicate things not in a fun way"*.

What takes the Charge off again (pass reading of the set, not new): decay, 1
per charged node per world turn below the first band
([terrain.md](terrain.md) § Cooling), and the go-off. A Shocked source that
is hit arcs to every neighbour, voids 1 and moves 1 to each neighbour it
reaches ([go-offs.md](go-offs.md) § The trigger and what a go-off pays;
[terrain.md](terrain.md) "An arc moves its Charge"). So one go-off takes 1 off
the map and spreads the rest over the source's neighbours, mostly your own
nodes, where decay then works on 1 + D nodes instead of one. How much a go-off
voids is still a knob (owner, 2026-12-11: *"The exact mechanics for how much
is voided at a go-off is still up for tweaking but we got *some* designs for
it now that are at least somewhat decent"*), so buildup's brake is tuned
there and in the decay rates, not in recoil.

## What follows (pass readings, 2026-12-11, none the owner's)

- **A seesaw, and a vent, for temperature only.** Fire then Ice from one node
  nets to zero. Casting the element a node already holds removes it: a hub an
  enemy froze thaws when it casts Ice, a Burning one cools when it casts
  Fire. Charge has no such vent (§ Charge builds up), so what a Lightning
  caster can do about it is spread its casts over several casters (§ Open,
  "Who pays for a cast"), wait, or take the arc.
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
- **Nothing reaches a blade's source through its copy.** A swing never writes to its source (ADR
  [0098](../../adr/0098-a-go-offs-cost-and-effect-are-separate-every-primed-party-voids-its-own-solo-bill-and-each-reached-node-gets-1-a-blade-copy-is-billed-like-a-node-at-the-hit-node.md)),
  and the owner holds it as a standing law for every mechanic (2026-12-11):
  *"Melee *copies* nodes which then swing but these don't mutate state through
  spooky action back to their originals. many, MANY such options (for
  phantom/blade nodes affecting their originals in a proposed mechanic by an
  agent) arose in design sessions, i shot down all of them because if you let
  one in, it opens the gate"*. The one link is forward: the source's state
  copied onto the vertex (the bullet above). What melee pays for an element,
  if anything, is open (§ Open, "The unit").
- **Recoil is not a hit** (tentative): like a generator's mint
  ([counts.md](counts.md) § Acquisition) it writes terrain and sets nothing
  off, whatever band the write crosses.

## Open

Nothing below is decided.

- **The unit.** "Equal count" of points loaded (known at the forge) or of
  stacks landed (a ride lands at every landing, and a shaped ride over its
  whole disc)? And does a shape point pay, or the ride alone?
  Owner's lean, 2026-12-11, for the points loaded, through one authored
  field: *"Leaning 2. Would need just 1 field per spell unless we want to spec
  each element specifically"*; and on what the price should track, for every
  attack mode: *"how do we cost the forge? Or elements on arrows? Or ..
  whatever for melee we might think of. Should
  likely scale with the total effectiveness of your investment. If the payoff
  is on-hit then many-hits spells should cost more or get less for the same
  input i guess"*. Whether that field is an amount (what the spell itself
  requires) or a rate on the loaded points is not picked. Pass option for
  "get less": the cost stays flat (one point is one unit of bill, on a spell
  and on an arrow) and what a point buys is authored per attack, the int:int
  intake ratio spells already carry (ADR 0060), thin for a many-hit spell.
- **The rate.** Counts are meant to reach 20–50 while T stays 2 × degree
  ([counts.md](counts.md) § The count is supply), so a fixed 1:1 primes any
  source late; an int:int rate (ADR 0060) per spell or ammo type is the
  house shape.
- **The innate element.** Does a spell's authored element pay recoil, or only
  what the forge adds on top?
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
  pick deep/far targets last"*); that is #1887.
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

  **The count as relief** (owner's sketch, 2026-12-11, a consideration, not
  a call): *"what if you have 0, 1..3, 4..5, or 10 Fire Element … If you have
  0, you can't bring much to the table. You'd need to.. pay with your nodes'
  terrain state in full. If you got 1 or 2 you might feel some relief. Maybe
  at 5 (or like "at max") you can reliably cast Fire loaded spells with no
  lasting effects on your side of the board"*; as a per-turn budget: *"what's
  the budget like if i have 5 fire element? 5 to spend per turn? Then of the 2
  (default AP cap) spells i could cast say i spend 5 on the first, no cost.
  2nd spell: no budget, pay with your terrain"*. That is the allowance size
  above, read from the count. Its open edge is the vent: *"this hypothetical
  fire cast being recoil-free at high Fire Element, is that good or bad or
  like, would maybe still need to offer a way to still get the recoil else
  venting becomes impossible. Or maybe that's the risk of being very Fire
  attuned..?"*, which the owner then answered: *"It is only free if you decide
  to spend your points on it, nobody's forcing you"*. So the budget is spent
  by choice per cast and a caster vents by holding it back. Open under the
  sketch (pass): is the count still a cap on one cast's load? Budget only, so
  any build loads any element and the node pays what the budget does not
  (the 0 Fire case above; the bound is then the node's cap or nothing), or
  budget and cap, where 0 Fire loads no Fire and only a spell elemental by
  nature bills it.

  **The banked size, with holdover** (owner's lean, 2026-12-22, put with
  *"thoughts?"*, not a call): *"i think in this way, carryover between turns
  (basically a "current: X; per turn gain: Y" …) makes more sense, and also
  limits the (often quite large) impact the Elements may have and make
  choosing it (for either the first, or second attack …) more of a tactical
  decision whereas Aspects then function more as a "slap these on whenever,
  go crazy bro; when you got it, flaunt it" type of deal"*. The cases it has
  to answer, same message: *"say you have 3 fire, none of the others; do you
  keep stacking? or have to spend it each turn? or when you got 1 of each,
  the 1 might be largely unusable at first until it becomes 2 or 3 (or in
  some cases might be usable at 1 directly; but then should it be usable at
  "1" more than once per turn or does the first usage "spend" it for that
  turn until replenished?)"*; and ranged: *"do we alter the just described
  mechanics to be inactive for Ranged's Reload mechanic BUT instead be
  active for Ranged actually firing?"*, since *"they can do many small
  attacks so long their quiver is not empty"*. On the class: *"Elements are
  the stronger, more concentrated version of Aspects, and mostly relate to
  proliferation (or concentration) when applying damaging or status effects
  on Hit"*.

  Pass readings of that lean (2026-12-22, none the owner's):
  - It is the shape ADR 0045 retired, a per-entity pool with a per-turn
    gain, once per element, so #1375's bar is the test. What differs from
    mana: every attack mode can spend the one coin, and the sink always buys
    more (a shape's points ladder, [casting.md](casting.md) § Shape and
    ride), so a small income is a slow fuse and a full pool is never idle.
  - Its throughput does not scale with the number of attacks: +count a turn
    whatever the swings, casts or arrows, where a per-action cap gives
    count × actions. That is what lets one rule cover a volley.
  - "Budget only" with the node paying an unbounded rest is degenerate: with
    2 AP, Fire then Ice from one node nets to zero at any size. The unpaid
    part needs a bound.
  - An income of 20–50 a turn buys the top of the ladder on turn one; the
    banked size presumes the 0–5 scale ([counts.md](counts.md)) or a rate.
  - Spending at the shot instead of the reload would revisit the element
    ammo types a reload mints ([forge.md](forge.md) § The forge).

  Earlier calls nearby: #1248 (owner, 2026-10-01, *"I think C"*: mint on
  reload, picked over a per-turn refill pool and over charges held on the
  source nodes, for aspect supply) and #1583 (owner, 2026-10-12: *"so i
  think no pool for now … can always revisit this"*, the shared per-cast
  points pool).

## A banked pool, drawn out (pass options, 2026-12-22, none the owner's)

What the lean of 2026-12-22 (§ Open, "The banked size, with holdover") would
be as a whole mechanic. Every line is an option put to the owner and not yet
answered; "Flux" is still the placeholder word.

- **The class.** An aspect is a rate: every AP-costing action reads the whole
  count and nothing is consumed (owner, 2026-10-01, #1289: *"nothing was
  really consumed, the budgets just indicate the max"*). An element would be
  an income: +count a turn into a pool that holds over, and a loaded point is
  spent. Aspects then scale with how many actions a build takes, elements
  with how long it waits. Aspects are the payload a hit carries; elements are
  the geometry it lands in (the disc, the arcs, the concentrate).
- **What a point buys.** One coin for every attack mode at a flat price; the
  yield is the shape ladder already authored (1 / 3 / 6 / 10 points). The
  owner's cases under it: 3 Fire alone buys the 3-point disc every turn or
  holds two turns for the 6; 1 of each throws a 1-point shape (already a
  neighbour cast), which spends it until the next turn start, or holds for
  the 3. A cap ends the stacking.
- **Where each mode spends.** Magic at the forge. Ranged at the shot, not the
  reload: reload stays the aspect verb, and points ride the arrows of a
  volley on top of whatever aspect each arrow carries. That is the spread
  #1847 says ranged lacks, and it takes elements out of the quiver. Melee by
  igniting a swing: the pool is on the entity, so paying it makes this
  swing's vertex count as primed with no write to its source (ADR 0098
  holds).
- **How it meets recoil.** The pool is the clean wallet and the throwing node
  the other one: a point paid from the pool leaves no recoil, a point thrown
  unpaid is recoil (the owner's sketch of 2026-12-11, *"2nd spell: no budget,
  pay with your terrain"*). The bound the unpaid part needs could be the
  count, per turn. The vent stays: a Frozen hub thaws by casting Ice unpaid.
- **Other ways in.** A go-off returns what it voids to the pool of whoever
  set it off; a siphon verb draws stacks off a held node into the pool, so a
  generator keystone (#1787) becomes a well; kills, pickups, keystones.
- **Three temperaments on one shape**, from the owner's lore sketches
  ([../lore.md](../lore.md)): Cold keeps (the deepest cap), Heat feeds on
  what its disc catches (a refund), Lightning will not wait (a shallow cap
  whose overflow lands as Charge on the holder). Knobs on one shape, not
  three mechanics.
- **The foils.** A per-turn ration with no holdover (the 2026-12-11 sketch):
  a 1 never becomes a 3, and unspent points are lost, so it is spent every
  turn. One elemental strike per element per turn: the first-or-second-attack
  choice with nothing to store and nothing to save toward. The ground as the
  only bank (Flux: none): nothing new is stored, but the budget scales with
  how many nodes throw. A pool fed only by play: fights build and nothing
  fills while idle, at the price of a slow first exchange.
