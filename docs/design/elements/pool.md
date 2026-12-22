---
status: settling
---

# Elements — the pool: an element is an income you bank and spend

> Part of the elements design set; hub and file map: [../elements.md](../elements.md).
> A target model, not built: what is built is in `docs/domain/`. Owner calls are dated and quoted; a pass reading says so.

## An element count is an income (owner, 2026-12-22)

**Each element is a pool on the entity: at turn start it gains the element's
count, what is unspent holds over, and a point loaded onto an attack is
spent.** Owner, 2026-12-22, the lean: *"carryover between turns (basically a
"current: X; per turn gain: Y" …) makes more sense, and also limits the
(often quite large) impact the Elements may have and make choosing it (for
either the first, or second attack …) more of a tactical decision whereas
Aspects then function more as a "slap these on whenever, go crazy bro; when
you got it, flaunt it" type of deal"*; and the call, once the shape was drawn
out: *"I agree fully with your analysis, for giving Elements their
characteristic shape different from Aspects, including the costs model"*.
The pool's working name is **Flux** (owner, 2026-12-11: *"Elemental "Flux"
(or whatever name) as a currency. Like can be gained and spent, e.g. an
entity has N fire element (stat) then on turn start gets +N Fire flux"*); the
name is not a call.

It is what sets the class apart from aspects. Owner, 2026-12-22: *"Elements
are the stronger, more concentrated version of Aspects, and mostly relate to
proliferation (or concentration) when applying damaging or status effects on
Hit"*. An aspect is a cap read whole by every action (owner, 2026-10-01,
#1289: *"nothing was really consumed, the budgets just indicate the max"*).
The pass's table, which the owner agreed to on 2026-12-22:

| | Aspect | Element |
|---|---|---|
| The count is | a rate: every AP-costing action reads it whole and nothing is consumed | an income: +count a turn into a pool that holds over |
| Scales with | how many actions a build takes | how long it waits |
| Decided | while preparing (a reload, a swing's upgrades) | at the moment of the strike |
| Buys | the payload a hit carries | the geometry it lands in: the disc, the arcs, the concentrate |

- **One coin, a flat price, every attack mode.** A point costs one point
  whoever throws it; what it buys is the ladder a shape already has
  ([casting.md](casting.md) § Shape and ride).
- **A banked point buys the throw itself.** The count no longer caps one
  attack's load. Owner, 2026-12-22: *"the hard per turn cap is lifted and
  replaced by actually having higher rungs be reachable at all (at worst
  waiting some turns to save up enough)"*. So 1 in an element throws a
  1-point shape, which spends it until the next turn start, or holds for the
  3; 3 in one element buys the 3-point shape every turn or holds a turn for
  the 6.
- **The pool has a cap** (a pass pick inside the analysis the owner agreed
  to; the value is a knob): flat, the top rung of the ladder (10), so every
  count reaches every rung by waiting and none hoards past it. The owner on
  banked element stock, said of element arrows in a quiver: *"storing 1000
  heat arrows sounds like bad juju"*.
- **The scale is 0–5.** Owner, 2026-12-22: *"The 0..5 magnitude shape does
  still work, though saving it means some exceptions (e.g. up to 10 for
  ultra late game or rare specialisations / Keystones) might also not be the
  worst"* ([counts.md](counts.md) § The count is supply).
- **Throughput does not scale with the number of attacks** (pass reading):
  +count a turn whatever the swings, casts or arrows, where a per-action cap
  gives count × actions. One rule covers a volley.
- **Why it is not mana again** (pass reading; ADR 0045 retired a per-entity
  pool with a per-turn gain, and #1375 holds the bar): every attack mode
  spends the one coin, and the ladder always sells a bigger shape, so a small
  income is a slow fuse and a full pool is never idle. It is also the revisit
  the owner left room for on #1583 (2026-10-12, of a shared per-cast points
  pool: *"so i think no pool for now … can always revisit this"*).

## What a spell is built with is free (owner, 2026-12-22)

A spell's authored element is part of the spell: free on every cast, and the
forge may swap it or extend it. Owner, 2026-12-22: *"i think free and
swappable, and also extendable e.g. maybe there's cases where achieving rung
3, given the player's budget, would be doable if the spell starts out at 1~2
(1~2⇒3) but not if it starts off with 0 (cost of 0⇒3 too high for budget
perhaps). like "a Firecracker spell? likely loads Fire on it by default.
adding more? synergy! due to.. cost reduction‽ oh you want to take out the
fire and make it Lightning instead? interesting choice, now it will.. do
zappy things instead boom-y things" (or whatever)"*.

- **The pool pays for what the forge adds**, and for a different element
  swapped in ([forge.md](forge.md) § The forge, "A spell carries at most one
  element").
- **Extending is cheaper than starting** (pass reading of how the owner's
  *"cost reduction"* prices): the built-in points count as already loaded,
  and the forge pays the difference to the rung it wants. A spell built with
  3 points of Fire (rung 2) reaches rung 3 (6 points) for 3.
- **Not taken:** billing the built-in element. Owner, 2026-12-22: *"Billing
  introduces a "required" min amount (and if adding an option to remove it
  for a cast, might as well include nothing by default)"*.

## Recoil is shelved (owner, 2026-12-22)

The pool is the only price of a thrown element; a throw leaves nothing on its
own source. The owner's words and what is kept of the idea:
[recoil.md](recoil.md).

## Ranged spends at the shot, by the volley (owner, 2026-12-22)

The element leaves the quiver: a reload mints no element arrows, and the pool
is spent when a volley is fired. Owner, 2026-12-22: *"the Element interaction
with Ranged needs a revision but i think that is a welcome revision and can
only relieve stress/friction the 11-09 designs still held"*. It answers the
owner's own question of the same day: *"do we alter the just described
mechanics to be inactive for Ranged's Reload mechanic BUT instead be active
for Ranged actually firing?"*. Reload stays the aspect verb.

- **The volley is the unit that pays**, not the arrow (owner, 2026-12-22,
  asked per arrow, per volley or part of one: *"per volley sounds best or..
  it depends"*).
- **What it depends on is open**, the owner's own framing: *"IFF adding Fire
  should mean "these arrows now naturally explode" then option 2 sounds
  best. but IFF adding fire should mean each arrow gains 1 or more Heat
  rider stacks, then option 1 sounds best. see what i mean with this subtle
  but major difference in mechanics?"* Option 2 was a load that covers the
  whole volley; option 1 a load that is one more card in the volley's order
  and covers the arrows behind it. And on an arrow whose subtype is the
  element: *"say a pure "fire reach" arrow exists, would it carry heat too by
  default? or just "explode" on hit causing a small amount of damage (1
  single arrow = low dmg) and 0 other riders [because the subtype would then
  be smth like Fire, not Poison? or could it be both?] to be spread over the
  resulting AoE-explosion disk? doesn't sound that good i think"*. Asked
  whether ranged gets reach, stacks or both: *"depends how we would
  structure these, see the prev answer. both might still be best bet?"*
- **A structure that answers both halves** (pass option, 2026-12-22, not the
  owner's): reach is the volley's and stacks are arrows. Reach is never an
  arrow subtype: it is one setting on the volley, an element and a rung paid
  by the ladder at the shot, and every arrow in the volley lands on the
  target and on the shape around it with its own riders, so poison arrows
  spread poison. Stacks stay what the shipped element arrow is, one arrow
  and one stack with its own place in the order; it is paid 1 point at the
  shot, and the pool is its quiver. An arrow is then still an aspect subtype
  or an element, never both.
- **What a price should track** (owner, 2026-12-11, a lean): *"Should likely
  scale with the total effectiveness of your investment. If the payoff is
  on-hit then many-hits spells should cost more or get less for the same
  input i guess"*. Pass reading: a reach paid once per volley is worth more
  the bigger the volley, so what a rung yields on a volley is its own knob,
  below a cast's if play asks for it.
- **Why a turn's volleys are capped** is in
  [../combat_system.md](../combat_system.md) § Open Questions, item 17. A
  bill per volley leans the same way as that cap: splitting one volley into
  two pays the ladder twice.

## Siphon is not a base verb (owner, 2026-12-22)

Drawing the stacks on a node you hold into your pool was picked from the
pass's extras, and turned down as a card every build has. Owner, 2026-12-22:
*"i think manage is too powerful -- enemy applies terrain to you (spikes some
burn or cold or charge stacks) then you on your own turn just simply eat them
up AND gain something for it? that's way too good of a deal. maybe Siphon
would be best kept as a spell effect of some sorts"*. So it is content, an
effect a spell may carry (the forge's uses are an open set,
[forge.md](forge.md) § The forge), and no part of the pool's rules. Not
taken, from the same extras: a go-off returning what it voids to whoever set
it off, and a different cap and overflow per element.

## Open

Nothing below is decided.

- **How reach and stacks meet a volley** (§ Ranged above).
- **What a swing pays.** A blade's element is an addon per element today
  ([forge.md](forge.md) § The forge); whether its price draws the pool, and
  whether a swing has a reach of its own, is not picked.
- **Harvesting the board's cooling.** Owner, 2026-12-22, an idea: *"the
  board naturally "cools"/"heats" to net 0 for heat-cold temperature, like
  e.g. 1 towards 0 each gaia/world tick, adding a mechanic that harvests
  that 1 when it happens to nodes you control might be something we could do
  something with, like some stored energy. but translating it into Fire/Ice
  budget might be tricky to get right"*. Pass readings of what makes it
  tricky: it pays a holder for being hit, the deal turned down for siphon,
  at a trickle; its size follows how much of a holder's land is warm, not
  the count, so thirty warm nodes would be thirty points a world turn
  against an income of 0–5; and one signed temperature
  ([terrain.md](terrain.md) § Cooling and reading the terrain) yields Fire
  from a node cooling and Ice from one warming, which may be why the owner
  says *"some stored energy"* and not a pool.
- **The name**, and whether this pool fills the slot #1375 holds.
- **The data shape** is deferred (owner, 2026-12-22: *"whatever we can
  decide on later is the **cleanest** data-wise and type-safety wise"*). The
  stat system already has a pool that adds a companion rate stat each turn
  and clamps to a cap.
