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
(or whatever name) as a currency"*); the name is not a call.

It is what sets the class apart from aspects (the pass's table, which the
owner agreed to on 2026-12-22):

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
  count reaches every rung by waiting and none hoards past it.
- **The scale is 0–5.** Owner, 2026-12-22: *"The 0..5 magnitude shape does
  still work, though saving it means some exceptions (e.g. up to 10 for
  ultra late game or rare specialisations / Keystones) might also not be the
  worst"*.
- **Throughput does not scale with the number of attacks** (pass reading):
  +count a turn whatever the swings, casts or arrows, where a per-action cap
  gives count × actions. One rule covers a volley.
- **Why it is not mana again** (pass reading; ADR 0045 retired a per-entity
  pool with a per-turn gain, and #1375 holds the bar): every attack mode
  spends the one coin, and the ladder always sells a bigger shape, so a small
  income is a slow fuse and a full pool is never idle.

## Recoil is shelved (owner, 2026-12-22)

The pool is the only price of a thrown element; a throw leaves nothing on its
own source. Owner, 2026-12-22: *"Recoil would indeed need to be revised -- it
was designed mostly provisionally with a big "if" in there being dependent on
the governing shape of Elemental budget"*; then, asked what is left for it
under a pool: *"Shelve it but we keep in mind how recoil as a way to manage
(or mess up) your own nodes' terrain state is still a mechanic we might want
to include one way or the other, just maybe not like current"*. What recoil
was is ADR 0102.

## Ranged spends at the shot (owner, 2026-12-22)

The element leaves the quiver: a reload mints no element arrows, and the pool
is spent when a volley is fired. Owner, 2026-12-22: *"the Element interaction
with Ranged needs a revision but i think that is a welcome revision and can
only relieve stress/friction the 11-09 designs still held"*. Reload stays the
aspect verb.

## Siphon (owner, 2026-12-22)

A way to draw the stacks on a node you hold into your pool is wanted (owner,
2026-12-22, picked *Siphon* from the pass's extras). Not taken, the same
answer: a go-off returning what it voids to whoever set it off, and a
different cap and overflow per element.

## Open

Nothing below is decided.

- **The unit a volley pays in.** Owner, 2026-12-22, asked what a point spent
  on an arrow can do: *"Question back first: spend it per arrow, or per
  volley (=many arrows)? Or partial of volley? And still need to consider:
  let players add a reach effect, or add e.g. Heat stacks riders, or both,
  and how are those budgeted?"*
- **A spell's built-in element.** Owner, 2026-12-22, thinking, not a call:
  *"built in free can also mean users can toss it out for another one that
  *does* cost. Billing introduces a "required" min amount (and if adding an
  option to remove it for a cast, might as well include nothing by
  default)"*.
- **Where siphon shows up.** Owner, 2026-12-22: *"Not sure where Siphon
  would show up though"*.
- **What a swing pays.** A blade's element is an addon per element today
  ([forge.md](forge.md) § The forge); whether its price draws the pool, and
  whether a swing has another route, is not picked.
- **The name**, and whether this pool fills the slot #1375 holds.
- **The data shape** is deferred (owner, 2026-12-22: *"whatever we can
  decide on later is the **cleanest** data-wise and type-safety wise"*). The
  stat system already has a pool that adds a companion rate stat each turn
  and clamps to a cap.
