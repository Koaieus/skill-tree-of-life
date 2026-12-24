---
id: 0106
title: A blade vertex pops only through an element's primed state, with no pop budget; an edge carries no stats, and a bunker breaks an edge, never a vertex
status: accepted
date: 2026-12-05
deciders: owner (the pop budget dies, the elements cover the anti-blade face, `swing_drag` goes); pass (the wording of what is kept from 0005)
supersedes: [0005]
superseded-by: null
revisit-when: null
sources:
  - "#1862"
  - "#1855"
  - "#1369"
  - "docs/adr/0005-blade-parts-and-counters-are-orthogonal.md"
  - "docs/adr/0063-a-rigid-break-snaps-the-contact-elements-edge-or-a-jammed-vertexs-pivot-ward-edge.md"
  - "docs/adr/0094-element-corrections-a-go-off-fires-once-per-hit-catalyst-is-an-aspect-status-converting-the-landing-stacks-the-elemental-slots-sit-outside-the-cap-and-a-vertex-pops-only-a-node-still-frozen-after-its-riders.md"
  - "docs/domain/melee-blade-sim.md"
tags: [combat, melee, blade, elements]
---

# ADR 0106 — A blade vertex pops only through an element's primed state

## Context
ADR 0005 gave each blade part one counter: a spike popped a vertex, by draining the defender's `spikes` pool against the vertex's `blunting`, and a bunker broke an edge. The elements then brought a second pop, on Ice's primed band (ADR 0081, ADR 0088, ADR 0094 §7), which needs no pool. #1855 deleted the `spikes` pool, `spike_regen`, `blunting` and the `swing_drag` stat, so 0005's spike half describes nothing that exists, while its edge and bunker half still holds.

## Decision drivers
- **One source for a vertex pop:** the elements already answer a blade.
- **Rigidity and offence stay separate build choices** (0005): a node adds damage, an edge adds structure.

## Decision
1. **The pop budget is retired.** Owner, 2026-10-16 (#1369): *"Spike Ring becomes Bleeding × Addon (#1437). The pop budget, `spike_regen` and Blunting die."* A node carrying a Spike Ring is an ordinary hit target to a blade.
2. **A vertex pops only through an element's primed state, and no aspect owns an anti-blade face** (owner, 2026-11-19, picked *The elements cover it*). Today that is Ice's primed band, Frozen and Deep freeze, in two ways: a vertex touches a node that is still Frozen after the contact's riders (ADR 0094 §7, which stands), whoever holds the node; or the vertex is itself the copy of a Frozen node, and pops on its first admitted contact. Neither drains a budget. The pivot never pops.
3. **`swing_drag` is no stat** (owner, 2026-12-05, #1855, picked *Delete it*). No stat feeds drag to a blade's swing.
4. **Kept from 0005, and now held here:**
   - Nodes deal damage, edges give rigidity. An edge carries no stats, derived or its own; its capsule geometry still derives from its endpoints, because geometry is physics.
   - A contact never severs an edge. A bunker breaks an edge and never pops a vertex. A spike never broke one.
   - *Which* edge a bunker breaks is ADR 0063's pick, which stands: the contact element's own edge, or a jammed vertex's live edge toward the pivot. 0005's "most strained" edge does not come back.
   - An edge that deals damage is an exception that must argue against this record.

## Consequences
- A blade loses a vertex to primed Ice, not to a defender's addon. A Bunker costs it an edge and no vertex.
- A pop has no pool to read, refill or balance, and a vertex has no resistance to one.
- How many vertices one node can pop follows from its ice: it pops while it is Frozen and stops once broken or thawed.
- A comment or doc that cites 0005 for the edge or bunker half stays right through its superseded-by link.

## Alternatives considered
### Keep the pop budget (0005)
A second source for the same event, with a pool, a regen and a counter-stat of its own. Lost on *one source for a vertex pop*. Dead.
### An aspect owns an anti-blade face
Not picked on 2026-11-19: a struck node's primed state answers the blade. Lost on the same driver.
### Keep `swing_drag` as a stat
Not picked on 2026-12-05: temperature owns blade speed.
### Edge stats derived from the endpoints; a bunker that pops the vertex it touches
Both rejected by 0005 and not reopened: the first lost on *rigidity and offence stay separate* and is dead, the second would give the bunker both jobs.
