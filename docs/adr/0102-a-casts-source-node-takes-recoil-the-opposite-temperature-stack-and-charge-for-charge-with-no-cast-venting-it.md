---
id: 0102
title: A cast's source node takes recoil for the element it throws — the opposite temperature stack for Heat and Cold, and Charge for Charge, which no cast vents
status: superseded
date: 2026-12-11
deciders: owner
supersedes: []
superseded-by: 0103
revisit-when: "Charge buildup leaves a Lightning caster no workable counterplay once recoil's size is built and played"
sources: ["#1847", "docs/design/elements/recoil.md", "docs/design/elements/terrain.md", "docs/adr/0098"]
tags: [elements, recoil, terrain, spells, balance]
---

# ADR 0102 — A cast's source node takes recoil: the opposite temperature stack, and Charge for Charge

## Context
Every element budget capped and consumed nothing, so loading an element onto an attack was free (#1847: *"its free so i slap it on anyway"*). Heat and Cold are one signed temperature per node; Charge is a separate stack with no negative. A price paid on the attacker's own terrain had to say what each element leaves behind, and Charge had no obvious opposite.

## Decision drivers
- **One sentence for all three elements** that a player can predict without reading a number.
- **No new supply side:** nothing new has to exist to put an element on your own node before you may cast.
- **No polarity:** terrain stays unsigned per element apart from temperature's existing sign.
- **Each element keeps its own risk:** temperature manageable, Lightning dangerous.
- **A swing never writes to its source** (ADR 0098).

## Decision
1. **The source node of a cast takes terrain stacks for the element it throws, called recoil.** Owner, 2026-12-11: *"Casting a spell that requires heat, draws it from the caster by adding equal count of Cold stacks. Or vice versa for cold requirements adding heat."*; *"Recoil is a good concept. We should adopt it in this design"*; on the word, after weighing a balance or symmetry word: *"Keeping Recoil sounds good"*.
2. **Temperature recoils as its opposite, one write on the signed number:** a Heat cast lowers its source's temperature, a Cold cast raises it.
3. **Charge recoils as Charge, and no cast removes it.** Owner, 2026-12-11: *"While casting lightning always pressures yourself, it just builds up."*; *"You want to keep casting lightning? At your own risk..."*. It leaves by decay and by going off.

This fixes the direction of the write for a cast, not its size, and not what an arrow or a blade swing pays. Whatever those pay, nothing reaches a blade's source through its copy (ADR 0098; owner, 2026-12-11: *"Melee *copies* nodes which then swing but these don't mutate state through spooky action back to their originals."*).

## Consequences
- Fire then Ice from one node nets to zero, and casting the element a node already holds removes it: temperature has a vent, and a self-primed node is the price.
- Lightning has no vent by casting. A caster's remedies are other casters, time, and taking the arc; an enemy's Charge on your node is only a liability.
- The primed state does the punishing (Frozen, Burning, Shocked on your own node), so no separate penalty rule exists.

## Alternatives considered
### Charge as a capacitor (a cast spends Charge the node already holds) — most likely to be revived
Lost on *no new supply side*. Owner, 2026-12-11: *"The problem of A is imbalance in Charge creation for your own nodes: only consumption"*, against buildup's *"no consumption, only creation. Might be the lesser problem of the two"*. It would give Lightning the vent temperature has; the owner had called it a *"noteworthy competitor"*.

### Charge mirrored at zero (spend the node's Charge first, the shortfall left as new Charge)
Lost on *one sentence a player can predict*. Owner, 2026-12-11: *"So you walk in a store, buy something worth 100€, by paying one 20€ note and then get 80€ cash back from the cashier?"*. With one coin the debt reads as stock. Dead.

### Signed Charge (positive and negative)
Lost on *no polarity*. Owner, 2026-12-11: *"then we need to regulate polarity for all sources which also kinda finnicky and would likely complicate things not in a fun way"*. Dead.

### A balance or symmetry word in place of "Recoil" (Draw, Counterpart, Exchange, Reaction)
"Draw" stopped covering Charge once Charge was buildup; the others named only the temperature half. The owner kept Recoil.
