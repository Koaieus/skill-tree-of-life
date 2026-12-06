---
id: 0099
title: A hit's aspect riders land as one payload per landing entry at `OutcomeApplier.drain`'s held-rider release; a defender status reacts to the payload through a pure `StatusDef` hook asked only on the landing host's rows before anything applies; its row deltas are recorded on the payload's first rider and replayed flat
status: accepted
date: 2026-12-06
deciders: owner (drain's release as the home, a defender hook as the rule's owner); pass (hook name and reaction shape, the first rider as the record carrier — tentative)
supersedes: []
superseded-by: null
revisit-when: "an aspect rider ever needs to react before its beat's damage lands (it would move to stage one, ADR 0082's revisit), or a second hit-level grouping appears beside drain's hold"
sources: ["#1459", "#1734", "docs/domain/status-effects.md", "docs/design/aspect_matrix.md", "docs/design/elements/hit-resolution.md", "attack/outcome/outcome_applier.gd", "attack/outcome/status_instance.gd", "effects/status/status_def.gd", "combat/status_host.gd", "attack/outcome/attack_record.gd", "docs/adr/0092-within-a-beat-all-damage-lands-before-any-aspect-rider-so-the-ice-reads-the-floater-and-a-depleted-node-takes-no-aspect-riders.md", "docs/adr/0082-a-hit-resolves-in-two-stages-terrain-gathers-the-target-set-then-payload-lands-per-target.md", "docs/adr/0002-host-authoritative-sync-not-lockstep.md", "docs/adr/0049-a-rider-is-any-hit-instance-gated-by-its-paired-hit-and-land-mask.md"]
tags: [combat, on-hit, status, sync, determinism, architecture]
---

# ADR 0099 — A hit's riders land as one payload at drain's release; a defender reacts through a pure hook

## Context
Greed reacts to a whole hit: it amplifies the debuffs the hit lands and spends its own stacks once per hit. But each rider lands through its own `StatusInstance.land_on`, so `StatusHost` hard-codes `GREED_ID` and rebuilds "same hit?" from a `hit_key` memo. That memo memoises only success, so rider order decides the result (#1734), and a peer re-derives the spend on replay. Since then, ADR 0092 made `drain` hold every aspect rider of a beat until the beat's damage has landed. That hold is where the cracked-core fall-through and the dud on a depleted node are decided. Separately, ADR 0082 §2 puts aspect riders in stage two.

## Decision drivers
- **One grouping:** a hit's riders are grouped in one place, never in a second parallel structure.
- **After damage:** a reaction sees the host the beat's damage left (fall-through, duds).
- **Nothing names a status but the status:** no `GREED_ID` outside its own def.
- **A peer receives, never re-decides** (ADR 0002, ADR 0049).

## Decision
1. **The payload lands at drain's release** (owner, 2026-12-06: *"option 1 sounds cleanest. advisor pass to verify"*). When the held riders release, `drain` partitions them in queue order into one payload per landing entry; a go-off copy is its own entry. Each rider's power resolves (fold, crit, block); the landed counts are summed per status id; then the payload lands.
2. **A defender status reacts through a pure `StatusDef` hook** (owner, 2026-12-06, picked *"Defender hook"*). It is shaped like `_on_crit_taken`. It is asked once per row of the payload's landing host only, against the rows as they stood before the payload. It returns extra stacks per def and its own row delta. Landings apply first, then the deltas.
3. **Replayed flat:** each rider's landed power and the payload's row deltas are recorded, and a rebuilt payload never asks the hook.
4. **Pass picks, tentative:** the hook's name and the shape it returns; the payload's first rider in queue order carries the deltas, since every rider is recorded, a blocked or dud one included.

## Consequences
- Rider order inside a hit cannot matter: a payload has no order to depend on.
- `StatusHost` knows nothing of Greed or hits. `hit_key` stays (`HitQueue.group()` reads it).
- A lone rider is a one-rider payload, so `land_one`'s callers do not change.
- A direct `apply_status` (turn-start effects, Midas Mark) is not a hit and never reaches the hook.
- ADR 0067's consequence line "Greed still spends at the rider's land" now reads as: at the payload's land.

## Alternatives considered
### A build-time payload in `HitLanding.place()`
Fold a landing's riders into one new object when it is built. Lost on **one grouping**: it duplicates drain's hold, and it would need re-teaching the after-damage order. Spell exert and keyless blade contacts bypass `place()`. **Most likely to be revived** if drain's hold is ever removed.
### A stage-one decision in `HitGather`
Lost on **after damage**: stage one runs before the beat's damage, so a core is not yet cracked and no rider can fall through. Row ops hold node rows only. It would also supersede ADR 0082 §2.
### A pure `GreedRule` static, looked up by id
Lost on **nothing names a status**: it moves `GREED_ID` from `StatusHost` into the outcome layer.
### Keep the per-rider arm and memo failures too (#1734's first spec)
Lost on **a peer receives**: the spend is still re-derived on replay, and the memo is the reaching this record removes.
