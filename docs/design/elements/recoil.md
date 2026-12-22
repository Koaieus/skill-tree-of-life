---
status: exploring
---

# Elements — recoil, shelved: the stacks a throw would leave on its own source

> Part of the elements design set; hub and file map: [../elements.md](../elements.md).
> A parked idea, in no build: the price of a thrown element is the pool ([pool.md](pool.md)). Owner calls are dated and quoted; a pass reading says so.

## Shelved (owner, 2026-12-22)

Recoil is parked. The price of a thrown element is the pool, and a throw
leaves nothing on its source ([pool.md](pool.md) § Recoil is shelved). Owner,
2026-12-22: *"Recoil would indeed need to be revised -- it was designed mostly
provisionally with a big "if" in there being dependent on the governing shape
of Elemental budget, which is what this session effectively threw up in the
air and ideally grounds in a better shape -- the carry over shape!"*; then,
asked what is left for it once a banked pool pays for every thrown point:
*"Shelve it but we keep in mind how recoil as a way to manage (or mess up)
your own nodes' terrain state is still a mechanic we might want to include one
way or the other, just maybe not like current"*.

## The idea

**Recoil is the terrain stacks an attack's own source node takes for the
element it throws**, in a fixed direction (owner, 2026-12-11: *"Casting a
spell that requires heat, draws it from the caster by adding equal count of
Cold stacks. Or vice versa for cold requirements adding heat. Charge has no
opposite element so I guess charge is its own antiparticle and leaves charge
when charge is required"*). Heat and Cold are one signed `t`
([terrain.md](terrain.md) § Temperature), so a Heat throw lowers its source's
`t` and a Cold throw raises it. Charge has no negative, so a Lightning throw
adds Charge and no cast takes it off again. The concept, the word and the
alternatives weighed for Charge are recorded in ADR
[0102](../../adr/0102-a-casts-source-node-takes-recoil-the-opposite-temperature-stack-and-charge-for-charge-with-no-cast-venting-it.md),
which ADR [0103](../../adr/0103-an-element-count-is-an-income-into-a-banked-pool-spent-at-the-strike-the-only-price-of-a-thrown-element-and-recoil-is-shelved.md) supersedes: that record shelves recoil.

## Where it could come back (pass readings, 2026-12-22, none the owner's)

- **The "manage" half is what a siphon effect would do.** A spell effect
  that draws the stacks off a node you hold into your pool
  ([pool.md](pool.md) § Siphon is not a base verb) cools a Burning hub and
  thaws a Frozen one.
- **The "mess up" half fits a throw past the pool.** The owner's sketches of
  2026-12-11, neither of them a call, had the node pay only what a budget did
  not: *"2nd spell: no budget, pay with your terrain"*, and for ranged *"if
  not supplied from some currency investment they take it out of the nodes
  themselves, potentially debuffing/priming themselves if overused /
  overexerted"*. A build let to throw more than its pool holds would take the
  missing points as recoil. That needs a bound: with 2 AP, Fire then Ice
  from one node nets to zero at any size.
