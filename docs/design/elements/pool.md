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
- **Reach is the volley's, never an arrow's** (owner, 2026-12-22, of reach
  as one setting on the volley: *"the idea is sound though"*): an element
  and a rung, paid by the ladder at the shot, and every arrow in the volley
  lands on the target and on the shape around it with its own riders, so
  poison arrows spread poison. No arrow has reach as its subtype; the owner
  on such an arrow: *"say a pure "fire reach" arrow exists, would it carry
  heat too by default? or just "explode" on hit causing a small amount of
  damage (1 single arrow = low dmg) and 0 other riders … doesn't sound that
  good i think"*.
- **How a volley plants stacks is open between two shapes** (owner,
  2026-12-22, of a volley with a 1-point reach and two 1-point Heat arrows:
  *"consider that volley but also 30 plain arrows in there. the 1 Fire point
  spent to add fire reach does ∞ more than the two spent on gaining 2 Heat
  arrows"*). Either a point buys several element arrows (*"1 Fire spent on
  Heat arrows would give >1 arrows, like N (ballpark.. 5 or so?) per Fire
  spent? or a dynamic value, or whatever feels right"*), or (*"heat arrows
  don't exist but the Fire could instead be spent on +Fire Reach for the
  whole volley, or +Heat stacks riding each arrow in the volley. most
  symmetric option and no 1:N cost tuning needed for Fire -> (separate) Heat
  arrows"*). Pass readings of the second: it gives a volley the cast's two
  element fields as they are and removes the element ammo types outright; an
  arrow then carries its aspect and the element's stacks; and a point of
  ride on a 30-arrow volley is 30 stacks on the target, so the node's cap
  ([terrain.md](terrain.md) § The threshold model) and what a point yields
  on a volley are what bound it.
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

## A swing: reach on the swing, stacks as addons (owner, 2026-12-22)

A swing gets the split a volley has. Reach is one setting on the swing: every
contact lands in the shape, at the ladder's price once per swing. Stacks are
the element addons ([forge.md](forge.md) § The forge), paid 1 point each. The
free copy of a primed source node stays as it is. Owner, 2026-12-22, picking
this over addons alone and over leaving it: *"option 1. but possible also
needs their own design issue to work out the remaining details"*. One law
then covers the three attack modes (pass wording): reach is the attack's, a
cast's, a volley's or a swing's, and stacks belong to its pieces.

## The pool takes the slot mana left (owner, 2026-12-22)

#1375 holds the slot ADR 0045 left for mana's successor, and the pool takes
it: the issue closes when the pool ships. Owner, 2026-12-22: *"option 1 where
i'm not sure if starter builds get 1 each or 0 (during dev we might put it at
any number, likely higher than final just to see it in action more while
playtesting)"*. So the starter count is undecided, and a dev value above the
final one is expected.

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

- **How a volley plants stacks** (§ Ranged above).
- **A swing's remaining details**: what a rung yields on a swing, and how a
  swing's reach meets a vertex that already copies a primed source.
- **The starter count**: 1 in each element or 0.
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
- **The name.** Flux is a working name.
- **The data shape** is deferred (owner, 2026-12-22: *"whatever we can
  decide on later is the **cleanest** data-wise and type-safety wise"*). The
  stat system already has a pool that adds a companion rate stat each turn
  and clamps to a cap.
