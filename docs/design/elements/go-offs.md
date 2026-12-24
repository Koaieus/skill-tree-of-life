---
status: settling
---

# Elements — go-offs: the trigger, the reach rule, derived states

> Part of the elements design set; hub and file map: [../elements.md](../elements.md).
> The target model for the #1716 drop, not built: what is built is in `docs/domain/`. Owner calls are dated and quoted; a pass reading says so.

## The trigger and what a go-off pays (owner, 2026-11-08)

**The trigger is a hit on a primed node**, a copy included, so a chain needs
no rule of its own:

| State | A hit on it | Also |
|---|---|---|
| **Burning** | explodes: a disc, power = the excess, a little damage ∝ power, the triggering hit's payload copied over the disc | burns its holder each world turn ∝ the excess, side-blind (owner pick, 2026-11-08) |
| **Shocked** | arcs to **every** neighbour (owner: *"it will arc to *all its neighbors* each time it is hit"*) | its arc is Lightning's line-maker: a line of Shocked nodes is a wire (§ Derived states) |
| **Frozen** | denies: a copy under the break threshold (on a node with no holder, any copy that does not crit) is absorbed (no damage, no aspect riders, and it brings none of its hit's element stacks), a path ends (0D) — only if the node is still Frozen when the generation's arrivals are read (owner, 2026-11-11); a direct hit lands (owner, 2026-11-09, picked *absorbed* over *lands, then stops*); a hit that breaks it lands and walks on | a blade snaps on it if it is still Frozen after the touch's riders (below) |

**What a go-off pays (owner, 2026-11-08): 1 per node it reaches.** One law
across the triad: a trigger pays 1 stack per target its reach touches —
Shocked 1 per neighbour struck (*"charge is more travel-across-edges-ey"*),
Burning 1 per node its disc covers (picked over 1 per blast, whose big disc
underpays a shock — *"at some explosion size, fire would hit basically "all
its nbs" like equalling a shock to each nb"* — and over a radiating transfer,
which mirrors the diffusion flow), Frozen the 0D case turned inward: one
target, the whole store ([frozen.md](frozen.md) § A blade on Frozen). **On top
of that, every go-off voids a floor of 1** (owner, 2026-11-20: *"void AT LEAST
1, always. it's the condition that things can settle at all"*; ADR 0097 §2):
a degree-D node at N that arcs or blasts all D neighbours ends at N − D − 1,
and **each reached node gets +1** of the element's terrain (*"a blast is hot.
a discharge is charged."*), so the next decay tick works on 1 + D nodes. Cost
and effect are separate (owner, 2026-11-20): the node's whole bill is voided,
stopping at 0, and every reached node takes its +1 whether or not the payer
covered it. **A node that already went off in this hit takes no +1, and the
payer still pays for reaching it** (owner, 2026-12-24: *"B loses 1 Heat for
catching A in its explosion but A doesn't receive it because it went off (via
Fire) during that very Hit resolution."*; ADR 0105). Pass readings, tentative:
a node going off in the same generation takes nothing either, and "went off"
is read per element. **A blade vertex's primed copy is billed like a node at the hit
node** (ADR 0098): the copy and the hit node are two parties of ONE go-off
whose reach sums their sizes, every primed party pays its own solo bill (the
floor plus 1 per node inside its own reach, measured from the hit node; the
copy pays through its own store, never the source node's), and every node
the combined reach touches takes +1 once, except the node the copy was
copied from: a swing never writes to its source, cost or effect. A stamped shape is listed beside the
copy (ADR 0104, tentative) but pays nothing, and alone (on an unprimed node) it only reaches: the effect
needs a primed party. Void and move are per-element balance knobs (ADR 0097 §3), as is
the floor (owner, 2026-12-11: *"The exact mechanics for how much is voided at
a go-off is still up for tweaking but we got *some* designs for it now that
are at least somewhat decent"*). A Burning node whose disc reaches no *other* node makes no entry
yet still voids its floor (ADR 0097 §5, tentative knob): a hit with no Heat
rider beats a tiny fire down, and a 1-Heat hit on a sub-reach node nets 0,
so the 1-Heat ramp below stalls at excess 1 while that knob is on (open for
the owner).
A spend pays its full cost even when
that digs under T (owner picked *dig below T* over clamping at T: a degree-4
node at 9 Charge arcs all four neighbours at cost 4 and drops to 5 — *"would
decharge more rapidly"*). **Primed-ness and power are both read after the
triggering hit's element riders land** ([hit-resolution.md](hit-resolution.md) § Landing resolution; owner,
2026-11-10, replacing the pre-hit read of 2026-11-09): the hit that tips a
node over T sets it off itself. The Heat a hit lands joins its own blast: 1-Heat hits on a
sub-reach node charge it hit by hit until the disc first catches a neighbour
— the owner's ramp (*"heat builds up as arrows land, critical at some point,
then explodes spreading, then heat up again, more explosion"*) — and a capped
degree-5 hub pays out as roughly 20 → 10 → 5 → 3 → 1, the volley (*"explode
for size(F), size(F-1), …, size(1)"*) in topology-sized steps. Only the triggering hit's riders ride the copies. **Copies carry the hit's
damage, aspect stacks and crit**, chained links flat (owner, 2026-11-08:
*"everything rides yeah, LET IT RIDE! can change that later if it becomes too
much"*), **and none of its elemental stacks**: those plant by contact only
(owner, 2026-12-24; § The reach rule), so a go-off spreads the hit's damage
and aspect stacks, its own damage and its +1, never the hit's Heat, Cold or
Charge. The spend, the cap and decay are the brakes. **A chain has no depth limit** (owner, 2026-12-24: *"Yes unbounded"*):
a go-off's victim that is itself primed goes off in the same hit, each node at
most once.

**Size.** Burning's disc is Euclidean, radius = A × (√power + B) × node
radius with A = 2 and B = 1, power = the excess (owner, 2026-11-10, picked
A=2, B=1 over a flat ×3, A=2 B=2 and a 1:1 fit; the form is the owner's:
*"`r(p) = A*(sqrt(p) + B) * node_radius` … edge hops have no min distance.
euclidean has. so this might help?"*). The offset keeps a small blast alive:
on 150 px spacing power 1 / 2 / 3 / 4 reaches 0.7 / 2.1 / 3.0 / 3.6 other
nodes and covers every neighbour from power 3 (`tools/disc_reach.py`). It is
one radius with three readers (owner: *"burning's go-off would be the same
AoE radius here, as burning's light source, as well as the proposed "Fire
reach" part of a spell"*): the go-off's disc, Burning's light, and a Fire
shape on a cast ([casting.md](casting.md) § Shape and ride). **Every disc is sized by the node it
originates from** (owner, 2026-11-11: *"Fire disc and burning disc are
basically one and the same. Each disk originating from a node uses that
node's radius for sizing"*): a go-off's by its own node's radius, a Fire
shape's by its seed node's. A and B are knobs, a starter feel and not
a fit to the map (owner: *"we are not here to settle on a shape based on the
procgen settings, we just want to set a good feel of an explosion size, and
if we change procgen node spacing settings later we might or might not tune
the explosion size with it"*). Shocked's hops: level
L at count > L² × T (owner: *"T = 1 hop, 4T = 2 hops, 9T = 3 hops"*). Knobs.

## The reach rule (owner's atomics, 2026-11-04)

**A hit landing on a primed node sets it off, and the go-off copies the
hit's payload to every node it reaches at one share** — Burning over a disc,
Shocked to every neighbour; Frozen denies. The owner's atomics (2026-11-04),
each a tiny unit of play the rule must produce, all need the node primed:

1. *"a ranged poison arrow can hit a fueled up, volatile node and have its
   poison payload be applied amongst the blast radius instead of just the one
   node"* — the node is Burning (Heat past T); the arrow is the trigger; the
   disc's power is the excess; any Catalyst the node held was already turned
   into Heat when Heat first landed there (that is how it got Burning so
   fast); the poison lands on the target and a share on the disc.
2. *"take poison spell, craft an AoE effect on it by picking Explosive
   infusion, and watch each hit turn into an AoE hit"* — the infusion plants
   Heat (or is a bespoke shape use, [forge.md](forge.md) § The forge): early hits warm their
   nodes, and once a node is past T each later hit there blasts, so the AoE
   ramps in rather than arriving with the first hit.
3. *"A Curse arrow hits a Charged (lightning) node and it applies curse to the
   target *and* to 1..N neighbors"* — the node is Shocked (Charge past T);
   the curse arcs to every neighbour, and further hops as the Charge climbs
   the size ladder.

Reach reads the same for an arrow, a blade vertex and a spell hit: the struck
node's own, widened by the attack's when it has one (a swing's reach,
[pool.md](pool.md); a cast's shape, [casting.md](casting.md); a volley has
none). **Planting** (a goo arrow laying Catalyst, an ice spell laying
Cold on a chokepoint — the player control #1716 asks for) is a ride row like
any rider, and a planting hit is a hit: on a primed node it sets it off like
any other.

**Chains** need no rule of their own: a copy landing on a primed node is a
hit there, once per node per *hit* — per arrow, per spell wave, as
`HitGather`'s per-hit `visited` set holds it. Every link carries the root hit's payload
flat — `damage × s`, aspect riders `ceil(r × s)`, never `s^k` (owner, 2026-11-05,
#1735 fork 1: *"I am tempted to say: LET IT RIDE. The hit, all rider, no
decay. Maybe raise you: for charge arcs hitting charged nodes also just keep
arcing (and consuming a stack ofc) and concatenating hits."*). That is how it
is built (#1735's finding), so #1735 closes with a doc line.

The gather never ends a chain by itself: what ends one is the Frozen absorb
and the pairs mute, the cap on go-offs per node per hit, and the spend, which
digs below T and stops a node going off again.

**A go-off with no parent hit** is a **terrain hit** (owner, 2026-11-05:
*"option 1"*): its copies carry only the blast's own damage (∝ power), no
riders, no crit, side-blind. Nothing triggers one yet: a generator keystone's
minting is not a hit (owner, 2026-11-09: *"just adding those isn't a hit so
also triggers no go-off"*), so the terrain hit is a defined shape with no
caller until something earns it.
**The attacker is the sided party in the reaction**: the Heat's latest
applier (a `NodeStatus` already records `applier_id`). No new fact lands on
side-less terrain. **Sync by determinism**: a terrain cascade has no crit and
no pick, so every peer reproduces it as it reproduces diffusion today, never
a host-minted record (owner, 2026-11-05: *"no crit on unallocated nodes doing
things. but even if they did, we shouldve found a way to sync the seed
(perhap during turnmanager ticks) such that it is deterministic anyway"*).

**A hit's stacks are of two kinds, elemental and aspect: the elemental ones
plant by contact only, the aspect ones still ride every copy** (owner,
2026-12-24: *"stacks is 2 types really, elemental or aspect. Elemental stacks
should be limited to contact only, aspect stacks can still apply via go
offs"*; ADR 0105). Elemental stacks are the Heat, Cold and Charge a hit
plants; aspect stacks are its other riders (poison, curse and the rest). The
owner reached it in three answers that day. Of a volley: *"Main target gets
the heat, surroundings only get it from being on the receiving end of
explosions but do not get the Heat riders of the OG arrow"*. Asked whether
that holds for volleys only or for every attack, the owner picked *Every
attack*.
Asked where a wide Fire spell's stacks go, a spell's shape and a swing's reach
being go-offs too, the owner picked *Contact node only* over the shape
planting them
whole or at a share. So it is one rule for an arrow, a blade contact and a
cast's arrival, and a landing a cast's shape or a swing's reach adds is a copy
like a go-off's victim ([casting.md](casting.md) § Shape and ride): each takes
the hit's damage and aspect stacks at the go-off's share, never the hit's
Heat, Cold or Charge. The +1 is a primed party's (§ The trigger and what a
go-off pays): a primed node's victims take it, and a shape or a reach on a
node that is not primed gives none (owner, 2026-11-21, *"No, ride plants"*;
ADR 0098 §4). A hit carrying Cold onto a Shocked node plants its Cold
there and lays none along the arcs, an arc's copy replants none of its hit's
Charge, and a poison arrow on a Burning node still poisons the disc (atomic 1
above). **On ground that is not primed, a shape or a reach lays its element
on the hit node alone**: the nodes it covers take no +1 and none of the
ride's stacks, so a Fire cast on unprimed ground heats one node, and the fire
spreads only once that node burns, goes off and pays (owner, 2026-12-24,
asked whether a wide Fire spell on cold ground should put Heat on the contact
node only, picked *Yes, contact only stands* over the shape sharing the
contact's stacks, 1 per covered node, and over the shape giving each covered
node 1 free; ADR 0105). Pass reading, tentative: the go-off's own +1 is the
go-off's stack, never the hit's, so "contact only" leaves it standing, as the
first of the three answers has it and as the option picked last reads (an
element is laid where the hit lands, and spreads only when terrain goes off
and pays for it). The spend, the k × T cap and decay stay the bounds on
what does land: **no terrain stack ships without a decay**, and its rate is
the knob that tunes buildup.

**A copy lands raw.** `ceil(r × s)` of the hit's payload *as cast* — after a
cast-time shape (an Ice concentrate) put its mass on the cast, before any
per-landing fold — so `stacks_per_hit` never multiplies with reach (#1733
R2). A hit's copies take the hit's own target mask (the shipped bolt filters
to hostile); only a terrain hit is side-blind, so terrain is side-less but a
landing's copies are not. A copy carries its parent's crit ([hit-resolution.md](hit-resolution.md) § The hit).

**A go-off picks its nodes by shape alone, at every level** (owner,
2026-11-10: *"option 1"*, then *"so far just keep it shape blind always"*):
Burning's disc takes every node inside it and a Shocked arc every node within
its L hops, allocated or not, whoever holds them; the hit's mask then decides
who the copies hurt. So an arc's transferred Charge ([terrain.md](terrain.md), "An arc moves its Charge") lands on empty
ground too, and a wire can be laid across it. Kept as a backup, not built
(same answer: *"if we so want later we can define it like "allocated only at
lv1, whole graph at lv 2+" for both fire and lightning, could make
interesting gameplay"*): if it is ever wanted it is one rule for Fire and
Lightning together, never Lightning alone.

**Damage type: none.** Elements change reach (through the terrain they lay),
aspects change payload, damage stays one number. Movers get
`<mover>_resistance` as any status does. If a fourth type ever earns its
place it is one word, "elemental" (owner, 2026-11-04: *"if it gets one, its
just 'elemental' (opposing physical or magic or true)"*).

## Derived states: Frozen, Burning, Shocked (owner, 2026-11-06)

A state is its terrain stack past T, remembers nothing, and is side-less like
its stack. **Shocked** is #1733 round 3's *critical Charge* (every neighbour
struck) under its name; Burning's landing verb is the blast (§ The trigger and what a go-off pays).

**Modelled as bands on the `Element` def, never as status rows** (owner,
2026-11-09: *"iff these 3 statuses are a special case (or subclass) by virtue
of all being `elemental/reach-y/go-off`-ey, option 1 seems cleanest"* — they
are: a status row is sided, records its applier and clears on death, while a
state is side-less, sits on unowned nodes, survives death and is rewritten by
the diffusion pass on every node at once). An element holds an ordered list
of bands; a band is a threshold as a multiple of T (1, k, …), an `Identity`
for the name and look, and what the band answers (*go off*, *admits*, travel
verb, decay rate, light) — so the `GoOff` sits on its element's band. A
node's state is the highest band its count passes, one pure function of the
int and T; nothing stores it. **A new band is earned only when behaviour
changes in kind**; a change in size is the excess curve (blaze, inferno are
display names on it). Pass picks, tentative: the crossing is announced by
the node — the one write path to a terrain int compares the band before and
after and emits one `terrain_band_changed(element, from, to)`, which the
capacity bar, the glow and vision's light source listen to; no stack, status
or entity knows about bands (terrain is owner-blind; a holder only receives
damage through the ordinary path), and a go-off's moment is the attack
record's blast table, not this signal.

**The travel cell completes the triad** (owner, 2026-11-06: *"picture A
sounds very good. also in some sense: elec - hops -> 1D (lines); fire - discs
-> 2D; cold - point -> 0D. it checks out"*). Each element is one mode's
native reach made terrain, and its state is that reach's verb on travel:

| State | Dimension | Travel verb | Spends |
|---|---|---|---|
| **Frozen** | 0D, a point | a path **ends**: hops, chains and arcs stop here, unless an arrival of its generation breaks the ice ([frozen.md](frozen.md) § What breaks the ice; a Frostbite pack, #1444, is the one other exception: cold passage) | nothing |
| **Shocked** | 1D, a line | a path **conducts**: its arc carries a hit's payload on to every neighbour, and a Shocked neighbour arcs in turn — a line of Shocked nodes is a wire for anyone's magic; a spell walk spends a hop there as anywhere else | what its arc pays (§ The trigger and what a go-off pays) |
| **Burning** | 2D, a disc | a disc **spreads**: a blast's copy landing on a Burning node sets it off in turn (the trigger) | what a go-off pays (§ The trigger and what a go-off pays) |

A leaf (T 2) primes cheaply and a degree-5 hub (T 10) rarely does, so
corridors arc and chain and hubs do not. Both verbs are side-less: the
enemy's wire arcs your own cast along it, your own blast sets off your own
Burning node. Rejected for v1 (offered as picture B): Burning denying
allocation while it burns, Shocked self-discharging on the tick.

**Burning is a light source** (owner, 2026-11-06: *"burning being a light
source does sound clever, could be one of the cells filled by burning"*): a
Burning node is visible through fog to every entity and reveals its
neighbours — a VisionSystem fact, no combat rule. A Shocked "crackle"
revealing charged nodes within its arc reach is parked as minor (owner:
*"likely minor?"*, *"more related to the `sensor_range` system, just not sure
how"*).

Burning's light radius is the disc formula (§ Size), read from the same
function, so a node's light grows with its excess as its blast does (owner,
2026-11-10: *"light radius same formula as explosion size would"*).

**The overflow: past the cap** (owner, 2026-11-06: *"a 2nd "post cap" state
sounds good too … the excess is there but burns off quickly. like over-limit
portion either triggers some collapse / expunge trading it for damage (or
nothing if unallocated) or it spreads out, or gets chunked for bonus damage
next incoming hit … or a mix of all of these, each fitting to the status
effect"*). The cap k × T is **soft**: stacks past it are the overflow, decay
fast (the overflow band's own rate, knob) and are only stacks above a
threshold, so a state still remembers nothing. The owner's ladder (*"ramping
up fire der states to blaze to inferno"*) is Burning's power growing with the
excess, so Fire and Lightning need no overflow verb. Lead call, tentative
(no owner sentence): for them the overflow band keeps the primed band's
go-off and travel verb, and only its decay differs. Ice keeps one, **deep freeze** (owner:
*"deep-freeze stacks dealing bonus damage on breaking ice and get removed
along with it"*): the shatter spends the overflow with the rest of the excess
(§ The trigger and what a go-off pays). "Chunked for the next incoming hit" is lawful only
as the stack itself being the stored amount, as deep freeze is; a separate
charged-up bonus would be a count, not a state.

### Open edges

- **Past the cap.** A build must give the overflow band the primed band's go-off
  and travel verb (the lead call above, tentative): a band list that leaves
  them off makes a node past k × T neither go off nor travel, for Burning as for
  Shocked.
- **A row with `plants` unset** defaults to Fire's terrain (Heat). That is
  undefined once Frostbite lands (#1444), which needs a row that names its own
  terrain.
- **Two rows of one concept** (a spell's authored row and a forged ride of the
  same element): who builds the walk over both is not pinned; casting.md's
  budget rule gives an element one budget, its pool, and a spell's
  authored row does not draw it ([pool.md](pool.md) § What a spell is built
  with is free).
- **An arc released by a blade weight-break** (the vertex heavy enough to
  break the ice, [frozen.md](frozen.md) § A blade on Frozen): what the released arc
  carries is not pinned.

## The reach triad (pass proposal, 2026-11-04; owner asked for the shape)

Owner, 2026-11-04: *"1. Melee - STR - AoE - explosive (fuel = AoE) - fire …
2. Ranged - DEX - single target - … - …ice? … 3. Magic - INT - edge hops based
propagation (like 90% of the time) - lightning. Make sense? Canonicalize this
somehow? What shape is this here exactly?"*; later: *"the vibes are: fire -
AoE spread - euclidean - melee; lightning - edge-hop spread - edge-hops-based
- magic; ice - single-target - pinpoint / 0-D - ranged"*.

The shape: **each element is one attack mode's native reach, made terrain.**
There are three reaches a hit can have on a graph — a disc, a path, a point —
and each attack mode is born with one. An element lays its reach on the
board, where any mode's hit sets it off (Fire, Lightning) or is stopped by it
(Ice).

| Mode | School | Native reach | Element | What its primed terrain does to a hit |
|---|---|---|---|---|
| Melee | STR | **disc** — a blade sweeps a hurtbox | Fire | Burning copies it over a disc |
| Ranged | DEX | **point** — a target is 0-dimensional | Ice | Frozen denies its reach and ends its path; a blade vertex on it snaps unless its own riders thaw it ([frozen.md](frozen.md) § A blade on Frozen), so melee meets Ice in the counters; on a cast, concentrate ([casting.md](casting.md) § Ice on a cast) |
| Magic | INT | **path** — projectiles are graph automata over edges | Lightning | Shocked copies it to every neighbour, and a wire of Shocked nodes arcs it down a line |

Ice reads as ranged's nature turned into terrain: the kiter's gift is
denial, freezing the chokepoint so the sweeper and the hop-caster cannot
reach back. It is the counter-element, anti-reach; the other two are reach.

This is a **school assignment**, the same thread every aspect already has
(Poison under DEX, Greed under WIS, § Attributes and pairs in
[aspect_matrix.md](../aspect_matrix.md)), and it carries the same rule: a school
**never scales** what it houses (ADR 0059; owner 2026-09-28). The triad couples
by geography, colour, persona and which inner-tree sector holds the element —
never by a fold. Two orthogonal threads then spread the content out: aspects
hang off all six attributes, elements off the three attack schools. Owner,
2026-11-04: *"It really shapes up the game content to be somewhat.. spread
out, instead of a burning focus on just 1 group of features. which is a
feature on it's own"*.

## Display cues the go-offs still need

Looks the doc does not specify, each riding its mechanic: the blast rendered
from the record's blast table; a stagger so a cascade reads as a chain; a
damage number per copy; the disc's effect sized by √power; the burn tick; the
arc's flash per hop.
