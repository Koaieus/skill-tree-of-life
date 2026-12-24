---
status: settling
---

# Elements — terrain: the threshold, Catalyst, cooling, temperature

> Part of the elements design set; hub and file map: [../elements.md](../elements.md).
> The target model for the #1716 drop, not built: what is built is in `docs/domain/`. Owner calls are dated and quoted; a pass reading says so.

## The threshold model (owner, 2026-11-08)

Owner, 2026-11-08: *"make them all inert before some threshold T is passed.
when "elemental terrain-reach stacks" (== cold/heat/charge stacks) exceed T,
then they become primed -- the derived status … this derived effect has a
"trigger" and if triggered it performs (generally) a reach-based action, and
finally, each triggering has a stack-cost … this derived status IS the reach
face of the element. without it, no reach effects"*.

**One terrain stack per element, inert up to T.** Heat (Fire), Cold (Ice) and
Charge (Lightning) are side-less terrain, owner-blind. At or under T they
only *feel*: Cold drags a blade and Heat speeds it, one curve of the signed
`t = heat − cold` (owner: *"maybe cold stacks slowing blade nodes sweeping
over them (and heat stacks... should speed them up a lil?)"*; pass knob,
2026-11-08: sweep-speed × `clamp(1 + c × t / T, 1 − c, 1 + c)`, `c` exported
on the blade def, default 0.5 — tentative, easy to change). Past T the node
is **primed**: Burning, Frozen, Shocked. **T = 2 × graph degree**, primed at
count > T (owner: *"T = 2*graph_degree, so a leaf node fits 2 stacks of any
without any effects, the third would be 3"*), a knob. The **excess** is
count − T; the band above the cap k × T is the **overflow**.

**Terrain gives reach by itself.** A hit is damage plus riders, and a primed
node it lands on spreads it. Owner, 2026-11-08, on Charge: *"Think that charge settles it in favor of the
"there's 1 and its just the terrain stacks": if 1 "charge as direct arc
reach" is infused it reintroduces "which one neighbor then?" While a system
where "charge Level = 1" means you got enough to hit *all* nbs."* An attack
can add a reach of its own: a cast's Fire or Lightning shape
([casting.md](casting.md)), a swing's reach setting
([pool.md](pool.md)); a volley has none. What an
element infusion does is an open set of uses (ADR 0070's swappable
`LoadUse`; owner, 2026-11-08: *"spell infusions may also do bespoke stuff
instead of simply adding riders, we are free to design what feels useful and
fun to have"*). A ride row planting Heat or Charge is one use, so an infused
AoE spell ramps: its early hits warm the ground, its later hits blow it. A
bespoke `shape` use is another, as Firecracker's blast waves and Ice
concentrate are; it may shape the cast (Ice trading hops for payload at cast
time). ADR 0075 records the threshold model, ADR 0084 a cast's shape and
ADR 0104 a swing's reach, ADR 0105 that a volley has none.

**Sweep speed acts per contact** (owner, 2026-11-10, picked *option 1*, "seems
best"): the temperature factor scales the speed the existing speed-to-damage
curve reads on the node a contact touches, so a Cold node blunts a blade's hit
and a hot one sharpens it, contact by contact. Parked aside, not decided:
*"also maybe easiest: tune the PBD weight?"* The cost of that alternative: it
changes the blade's whole swing, not the one contact on the cold ground.

## Catalyst: a converter, in no family (owner, 2026-11-09)

**Catalyst is a converter, in no family.** Owner, 2026-11-09, on where Fuel
sat: *"so my relevation yesterday was: maybe we should move Fuel OUT of Fire,
and turn it into smth like "Catalyst" instead, and let it act on any incoming
elemental-terrain status (Heat, Cold, Charge)"*, and on the trade: *"like "3
Catalyst" has incoming hit of "2 Heat" and it turns it into "5 Heat" doing a
1:1 Catalyst→{incoming element} trade."* Catalyst is one **aspect status**,
inert and colourless: it never counts toward T, never primes, never goes off
and has no derived state, and it lives on allocated nodes only, clearing with
its holder as Poison does (owner, 2026-11-09: *"i think catalyst only sits on
allocated nodes like most/all Aspect statuses (but we can always make an
exception and make it owner-agnostic)"* — taken as settled: it is exactly the
shape every aspect status has,
and a blast's copies land on hostile allocated nodes anyway). **Catalyst
converts the element stacks that land with it** (owner, 2026-11-11: *"On
second thought i think catalyst should not pay attention to primary
attributes and *only* consider cold heat charge stacks landing as siblings
… So just those riders or however else such a stack lands."*): when Heat,
Cold or Charge stacks land on a node holding Catalyst — a hit's or a copy's
riders, an arc's transferred Charge, however else a stack lands — the node's
whole Catalyst store converts 1:1 into them (ratio 1:1 a knob), so 3
Catalyst plus an incoming 2 Heat is 5 Heat on the node. Stacks of more than
one element split the store **pro rata** over the landing stacks, largest
remainder first, so the parts sum to the store and no stack is minted
(owner, 2026-11-11: *"And besides that exactly as option 1, good remainder
distribution setup except what if 3 catalyst (or 1) gets hit by N:N ?"*):
1 Heat + 2 Charge landing on 3 Catalyst converts it 1:2. **A tied leftover
stays Catalyst** (owner, 2026-11-11, picked *odd stack stays Catalyst*):
what divides evenly converts, and a leftover stack whose remainders tie
stays on the node as Catalyst, so 1 Catalyst hit by 1 Heat + 1 Charge
converts nothing, and 3 Catalyst hit by the same converts to 1 Heat + 1
Charge with 1 left. The converted stacks join the stacks they came with,
and only stacks that land count: a shape plants nothing ([casting.md](casting.md) § Shape and ride), so a
Fire-shaped cast riding Charge turns the store into Charge, and a hit with
no Heat, Cold or Charge rider converts nothing. The conversion happens in
the **land** phase, so [hit-resolution.md](hit-resolution.md) § Landing resolution's order stands: the converted
stacks count toward this hit's primed-ness and power. **Colouring** (owner,
2026-11-09: *"option 1. or: also when "igniting"? in
the broadest sense like when enough Heat turns into Burning (through flow,
hits already covered), or when Cold turns into Frozen, or when Charge turns
into Shocked? still element-symmetric right?"*). Owner call, 2026-11-09,
picked *hits and priming*: the store converts when element stacks land on
its node (above, land phase) and when the node primes, its stack crossing T
into Burning, Frozen or Shocked by any route, read at settle, the whole
store into that element. Flow below T never colours it: diffusion is not a
landing. Priming stays beside the pro-rata landing rule (owner, 2026-11-11,
picked *landing + priming*: a node crossing T converts its whole store into
the element it primed into; flow below T still never converts). The rule is symmetric; in practice only temperature reaches T without a hit, since Charge never flows and an arc's
copy is a hit, which is Charge's "stays put" character, not a rule. A
landing that splits the store and also primes the node (tentative, not the
owner's): the split happens at land, and the priming at settle converts the
whole store still left, a tied leftover, into the element it primed into. A goo
arrow landing on an already-primed node lands no Heat, Cold or Charge and
converts nothing: it is an ordinary trigger, the blast goes off at the node's current excess
and its copies carry the Catalyst rider over the disc (barrels laid where the
blast reached), while the Catalyst on the node itself waits for the next
element. **The trade** (owner, 2026-11-09: *"this is turning into a real
chemistry question. both options have something going for them. i think
option 1 sounds best for now. option 2 is more like the Greed's "slice"
mechanics but that was mostly needed to make multi-status payloads play nice.
and iff we decide a hit can have at 0 or 1 Element associated with it then we
don't need the "slice" part and can just consume all"*): the whole store, 1:1,
no slice, split pro rata only when stacks of several elements land. It is the
element analogue of Greed: Catalyst multiplies incoming element stacks the way
Greed multiplies aspect stacks, and Greed must not (owner, 2026-11-09: *"in
essence this is almost like what Greed is for Aspect Statuses, but for
Elements (i think Greed shouldn't multiply incoming Heat/Cold/Charge stacks,
but Catalyst may?)"*). Catalyst stays put (no flow) and decays slowly, per
world turn (owner, 2026-11-11, accepted when asked; the rate a knob);
the map's barrels are the Catalyst addon on map nodes
(`skill_node/addons/defs/catalyst_barrel_addon.tscn`). **Catalyst is an
aspect, the Explosive aspect retagged** (owner, 2026-11-09: *"yeahhh exactly
option 1. w/visually like purple crystals or smth instead of black goo"*; the
line behind it: *"Aspects do anything else"*): one status,
count `catalyst_aspect`, school DEX, facets
`catalyst_stacks_per_hit` (no resistance). The goo arrow plants it, a
plain arrow with a Catalyst rider (owner, 2026-11-11: *"Catalyst arrow is
just a regularly hitting arrow with catalyst rider. It plants catalyst
stack(s). Not much different from a poison arrow."*). Two orders of landing: Heat hits
sustain, each landing adding its own stacks; Catalyst-then-Heat makes the
first Heat landing a big one (3 Catalyst plus 1 Heat on a leaf, T 2, is
Burning at once with excess 2). A volley plants Heat as stacks riding every
arrow ([pool.md](pool.md) § Ranged spends at the shot, by the volley), after
the goo arrows that fire first. No node holds Catalyst at a go-off that
matters: it converts at landing (a tied leftover stays inert), so no
world-tick fuse exists.

Pass picks, tentative, not the owner's: a "round" for Catalyst's decay is one
holder turn end on a one-carrier board, which closes one world turn, and it
loses no more per cycle than the Fire band's decay rate. Priming converts the
store inside the world-turn settle and is never hooked on
`terrain_band_changed`, which is display only ([go-offs.md](go-offs.md) § Derived
states). A payload with two or more element riders splits the store pro rata,
as above; only a payload with none converts nothing.

**A death converts the leftover** (owner, 2026-12-06, #1604): *"death blast
should still occur when a node with Catalyst stacks on it dies"*, clarified
as *"leftover catalyst get triggered into becoming terrain stacks"*. The
store goes whole to the larger of |temperature| and Charge; a tie, the bare
node (0 / 0) included, picks at random (*"volatile vibe: RNGesus TAKE THE
WHEEL!"*). No go-off of its own: past T the corpse is primed and the next hit
sets it off. An elemental killing hit already converted at landing, so the
rule never reads the hit.

## Cooling and reading the terrain (owner, 2026-11-08/09)

**Cooling.** Heat is terrain, so it rests on unallocated ground as Cold does;
every warm or cold node decays 1 toward zero per world turn (owner: *"if we
make each node lose e.g. at least 1 heat/cold (towards net 0) per tick, it
should eventually cool off"*), Charge likewise. That 1 is the element's rate
below its first band (owner, 2026-11-11, accepted when asked), a knob like
every decay rate; each band
above it answers its own rate ([go-offs.md](go-offs.md) § Derived states), the overflow's fast.
Catalyst decays per world turn too, slowly, its rate a knob. The
Metropolis step is the discrete graph-Laplacian step; its integer floor is a
dead band, and the decay clears it. Every warm node loses one, so spread heat
cools faster than a lump: no board-wide budget is needed.

**Overflow decay and the burn** (owner, 2026-11-10, late: *"butn 1 per stack,
light radius same formula as explosion size would. overflow decay idk yet 2 or
3 or proportional"*). Burning burns its holder 1 per stack above T. The
overflow band's own decay rate is a knob at 2, undecided between 2, 3 and
proportional to the stack: a faster flat rate shortens the owner's ladder
(blaze, inferno), and a proportional one drops a huge overflow fastest but
never reaches zero by itself.

**Reading it: a capacity bar on hover** (owner idea, 2026-11-08: *"neat UIs
of "element capacity" in blocks e.g. when hovering nodes. Hover leaf node and
see N*degree empty blocks for heat/cold and maybe sparkles inside for
counting blips of Charge (same threshold? Tho excess.. can make this
messy)"*). Pass proposal: **one block = degree stacks** (one arc's cost; a
blast pays per disc node).
With T = 2 × degree every node's bar then has the same shape: 2 inert blocks,
then 2(k − 1) primed blocks to the cap (4 on bare ground, +2 per stake), and
each lit block reads "one more blast left". On a leaf a block is one stack, so
the blips count exactly; on a hub a block fills in fractions. Heat and Cold
share one bar, filling red or blue, since they net and a node holds only one
sign; Charge gets a second bar of the same shape with sparkles; Catalyst, which never counts toward T, is a crystal layer
under both bars (owner, 2026-11-09: *"purple crystals or smth instead of
black goo"*), violet until it takes the colour that lands. The overflow
is a few blocks past the frame that flicker and fade, so the fast decay is
visible and the bar never grows unbounded. Same thresholds for all three, so
the messiness the owner flagged stays in the overflow tail.

**Where it sits and what it reads** (owner, 2026-11-09). The terrain bars sit
at the **south side of the skill node** (*"since these are terrain
properties, something tells me UI bars for these should be at the south side
of the skillnode"*), apart from the status icons, which are rows. The label
is **one entry per element, updated in place**: the band's name with the
total count against T (*"show total with different name, and tooltip
indeed"*) — `Heat 6/6`, then `Burning 7/6`, back to `Heat 5/6` after a
blast — and the tooltip gives the excess and the power it buys. Never a
second entry beside the first: the node holds one number.

## Temperature: Heat and Cold are one flow (owner, 2026-11-04/05/08)

Exactly one pair nets: **Heat against Cold**. Owner, 2026-11-05, on whether
the two enter one formula literally: *"option 1, 100%. hell yeah"*. Each
world turn every node has a signed temperature `t = heat − cold`; the
Metropolis rule of #1660 round 2 (`floor((t_i − t_j) / (max(d_i, d_j) + 1))`
per edge, one snapshot, integer dead band) runs on `t`, and the result is
written back as Heat where positive and Cold where negative. A hot node
beside a frozen one exchanges along the edge and cancels on both sides, so
the netting is the diffusion itself; the per-landing `min(heat, cold)` at
settle is the same rule applied to a rider. Both signs rest on unallocated
ground, and the flat decay cools the board (§ Cooling and reading the terrain). Frozen
ends when Cold drops back to T; **Burning** is its mirror — Heat past T, same
T, derived, never saved — and **Burning is what ignites** (owner, 2026-11-05:
*"Burning ignites"*, picked over "any Heat ignites" of #1660 round 2)). A
leaf (T 2) lights at three Heat, a degree-5 hub needs eleven, so hubs are
hard to blow and tips burn bright. The door the owner kept open (*"a bespoke
twist or tweaked T value later for Burn. or extinguish mechanics"*) stays
open.

**An arc moves its Charge, it does not void it** (owner, 2026-11-10: *"knob,
transfer by default"*, reasoning: *"decay is 1 per charged node. if it voids
4, they are gone. if it spreads them to 0 charge nodes, they are gone by next
tick. if more charge is at play, more things can happen, chain effects,
priming mid hit or after, all reads as *very* STATIC DISCHARGE i must
say"*). A Shocked go-off still pays 1 per node reached, but each spent stack
lands on the node it reached (+1 there, in the same commit as the -1 on the
source: the beat's one set of sums, so no timing is added). It lands on a
Frozen node too, where the arc's copy is absorbed: it moves with the spend,
before that node's admit (owner, 2026-11-10, night: *"it resolves before
right? The charge before the frozen check? Should be good so it still applies
any terrain stacks (cold heat charge)"*). Where the spent
Charge goes — the reached node, or the void — is one exported choice on
Lightning's edge go-off, transfer by default. It is Lightning's exception to
the one spend law (ADR 0081 §1, whose rejected "radiating transfer" was
weighed for Burning's disc, where it mirrors diffusion; ADR 0084 §7 records
the reversal for arcs). Consequence to tune against: an interior node
of a wire gets back what it gives, so decay is what ends a wire. Pass
readings, tentative: a transferred stack is treated exactly like the Charge rider an arc
copy lands (same commit, same primed-ness read); Burning and Frozen keep the
void.
**The arc pays for what it reaches** (owner, 2026-11-11, picked *spend
follows landings*): a level-2+ arc that stops at a ring node whose path
ends (a Frozen node that holds, say) spends and transfers Charge only for
the nodes it actually reaches. The Charge of the hops it never makes is not
spent and is not lost into the wall; it stays on the source.

**The transfer's bookkeeping** (pass readings, tentative, not the owner's): the
spend and the transfer count nodes the walk has already visited this hit, so a
node reached twice is paid once. A transferred stack is spend, not a terrain
rider, so the once-per-node cap on terrain riders does not bound it: a Charge
rider an arc copy lands on the node the transfer also reached lands both. The
go-off's landing on its own node costs no Charge and transfers none. When the
reached node is Frozen and absorbs the copy, the stack has already landed with
the spend (above), so nothing is lost. What an arc released by a blade
vertex's weight-break carries is not pinned yet ([go-offs.md](go-offs.md) § Open edges).

**Charge stays put** (owner, 2026-11-08: *"charge staying put sounds
good"*): static charge. Its travel is the arc it fires when hit, and since
copies carry everything, an arc's Charge rider moves Charge outward. Fire
spreads, Ice creeps (the shared flow), Lightning is placed.

**The world clock.** Diffusion, decay of terrain and the terrain settle run
on the world turn as built (owner, 2026-11-05: *"option 1"*) — today it fires
once every N played turn ends, N = living initiative carriers, reproduced on
every peer. Steps per world turn is an exported knob (pass default 1). The
owner wants the world turn's own rate revisited: *"possibly revise the rate
at which the world clock ticks. like maybe speed it up with the number of
entities (but not linearly? idk)"* — pass knob: a world turn every
`ceil(sqrt(N))` played turn ends instead of every N (2 entities: every 2; 4:
every 2; 9: every 3), tentative, easy to change, and it moves the turnless
hosts and lingering rows that already ride that clock. Rejected: an
initiative clock (a new seam in TurnManager plus a resync row), per-node
staggered clocks (the one-snapshot Metropolis rule needs one snapshot).

**The rate is a rule on the turn manager** (owner, 2026-11-10, *"Same rule,
linear default"*): an exported rate rule, per carrier (today's: a world turn
every N played turn ends) or integer `ceil(sqrt(N))`, default per carrier. The
`ceil(sqrt(N))` above is the other setting and not the default, and ADR 0055
stands, so the pass changes no behaviour until someone flips the rule.
Built (#1795): `TurnManager.world_clock` (`PER_CARRIER` default, `CEIL_SQRT`
the option, an integer loop, never a float `sqrt`) and
`terrain_steps_per_world_turn` (default 1).

**Build note (pass, not an owner call; the owner asked, 2026-11-08;
corrected 2026-11-10).** Terrain is two ints with no write-turn field, so
decay is a tick in the world-turn pass, not a read: Heat, Cold and Charge all
decay there (owner, 2026-11-10; Catalyst is an aspect status row, not node
state: it keeps its own decay rule, per world turn at its own slow rate).
Charge decays but never flows; only the Heat/Cold diffusion moves terrain
between nodes. It is **one** pass over the signed `t`, over the terrain index
(nodes holding any terrain, `t ≠ 0` or Charge, the `_lingering` registry's
shape), on packed arrays, never a walk of the graph (the arrays are the
pass's scratch, gathered from the indexed nodes' state and written back; the
index is live-only, since no shadow world runs a world turn). Worst case is a fully
hot 3k-node board at mean degree 3: ~9k integer edge updates once per world
turn, not per frame. A GDExtension only if a profile says so. The native
toolchain already exists (the XPBD solver is C++), so the cost is a C++
implementation that must stay the **only** implementation (never a GDScript
mirror), not a new build.

**Charge decays in the same pass** (owner, 2026-11-10, picked *Charge decays in
the world-turn pass with Heat and Cold* over decay on read). Terrain is exactly
two ints on the node: the signed `t` and Charge. The cost is one more decrement
per Charge-holding node in the pass; it buys one place where terrain changes
(the pass and the beat's settle), no timestamp per node, and a shadow world
that clones two ints and nothing else. Decay on read is dead. Built (#1795):
`CombatWorld.flow_temperature` runs the steps and the decay sweep, and
`TerrainSettle` commits them.

Everything else coexists. Catalyst and Cold coexist: Catalyst under a Frozen
node stays colourless until Heat, Cold or Charge lands there; a Cold hit or copy deepens the
freeze (an absorbed copy's Cold still lands, converting the store with it), a Heat hit thaws harder. Heat never touches a Frostbite
pack (owner, 2026-11-04: *"Heat & Cold don't make sense together. frostBITE
is an ailment"*). Charge has no opposite. Rejected: Catalyst damped by Cold
(terrain fighting terrain with nobody acting).

## Display cues the terrain still needs

The bar, label and tooltip above are specified; these looks are not, and each
rides the mechanic it shows (a small look rides its unit, a large display
surface is its own): a node glow per band; labels for Frozen and Shocked and
the blaze and inferno display names on Burning's excess curve; the bar on
unowned nodes too; Charge trapped under ice readable as such; a cue for heat
spreading on the world turn; a cue for a blade speeding or dragging on a
temperature; the crystal layer's pulse when Catalyst converts.
