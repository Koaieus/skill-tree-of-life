---
id: 0100
title: A death's Catalyst conversion rides the killing hit's row and terrain ops; its random pick is a pure hash of node state
status: accepted
date: 2026-12-06
deciders: owner+agent
supersedes: []
superseded-by: null
revisit-when: "replay order (row/terrain ops applied at gather, before the peer's flush) diverges from the authority's end state, or a turn-side death gains a record"
sources:
  - "#1604"
  - "#1211"
  - "docs/domain/catalyst.md"
  - "combat/combat_world.gd"
  - "attack/outcome/hit_gather.gd"
tags: [catalyst, multiplayer, attack-record, terrain]
---

# ADR 0100 — A death's Catalyst conversion rides the killing hit's row and terrain ops; its random pick is a pure hash of node state

## Context
A killed node's leftover Catalyst now converts into terrain instead of burning (#1604): the larger of |temperature| and Charge takes it, and a tie is picked at random. A death's spill runs at `CombatWorld.flush_removals`, after the killing hit has been recorded. Peers *receive* an attack's results (ADR 0077) but *compute* turn-side deaths (DoT ticks, Burning's self-burn) themselves. The flush's record, `SettleOp`, carries status transfers and topples only: no element, no terrain write. Its doc held that a whole-entity death's unrecorded strips were world-identical because every Mine transfer burns. A conversion is not a burn, so that no longer holds.

## Decision drivers
- **One record shape per take**: a Catalyst take already ships as a hit's row op (with its converted-by-element columns) and a terrain op; a second carrier would split one fact across two shapes.
- **Peers replay, never re-derive** (ADR 0077) for an attack; a turn-side death has no record, so its pick must be reproducible.
- **No new wire columns** unless an existing one cannot carry it.

## Decision
1. **The killing hit carries it** (owner, 2026-12-06, picked *"Ride the killing hit"*; *"ride the killing hit sounds good"*). At an attack's flush, the conversion is appended to the beat's recording hit as a Catalyst row op and a terrain op. `HitGather.feed` replays both. A whole-entity death's strips inside an attack ride the same hit.
2. **The pick is a pure hash** (pass, tentative) of the node's `stable_id`, its Catalyst store, `terrain_t` and `charge`. It is never a live RNG and never the procgen seed. Every peer computes a turn-side death's pick alike.

## Consequences
- Buys: no new record kind or columns. The conversion cue replays through the existing row-op path. A shadow world computes the same conversion, so a later beat of the attack sees the primed corpse.
- Costs: on a peer, the ops apply at the hit's gather, before its flush, which is earlier than on the authority. Only the end state is pinned equal. The pick is deterministic per state: two identical nodes in identical states pick alike.
- `flush_removals`' world-identical claim for unrecorded strips is retired. Those strips are now recorded on the killing hit.

## Alternatives considered
### Widen SettleOp with a terrain-write kind
Replay order would match the flush exactly. Lost on *one record shape per take*: a Catalyst take would be recorded as row ops for land conversions and as settle ops for deaths, which also needs new columns. **Most likely revived** if the replay order of decision 1 bites.
### Carry it on each DeallocEntry
Lost on *no new wire columns*, and a whole-entity death's strips have no entry, so they would need entries first.
### A live RNG rolled by the authority
Lost on *a turn-side death has no record*: peers could not reproduce it.
