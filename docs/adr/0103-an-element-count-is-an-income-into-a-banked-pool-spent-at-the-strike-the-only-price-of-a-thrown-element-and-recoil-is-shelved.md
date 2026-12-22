---
id: 0103
title: An element count is an income into a banked per-element pool spent at the strike, and the pool is the only price of a thrown element — the per-attack cap is lifted, a spell's built-in element is free and recoil is shelved; supersedes 0102, and 0073 §5, 0081 §7 and 0094 §6 in part
status: accepted
date: 2026-12-22
deciders: owner (income, holdover and spending; the per-attack cap lifted; the 0 to 5 scale; spent at the strike; recoil shelved; the built-in element free; mana's slot; siphon as content); pass (the pool's cap at the ladder's top rung, a short pool trimming ride first, built-in points counting as already loaded — tentative)
supersedes: [0102, 0073, 0081, 0094]
superseded-by: null
revisit-when: "the pool fails ADR 0045's bar in play (it sits full or empty across a count's range, or one attack mode never spends it); the flat cap of 10, the ride-first trim on a short pool or built-in points counting as already loaded (the pass picks) reads wrong to the owner; or throwing an element should again manage or mess up the thrower's own terrain (recoil's parked half)"
sources: ["#1847 (the comment of 2026-12-22)", "#1375", "docs/design/elements/pool.md", "docs/design/elements/recoil.md", "docs/design/elements/casting.md", "docs/adr/0102", "docs/adr/0045", "docs/adr/0057"]
tags: [elements, pool, recoil, mana, spells, ranged, turn, balance]
---

# ADR 0103 — An element count is an income into a banked pool spent at the strike; recoil is shelved

## Context
An element count (Fire, Ice, Lightning) was a cap: every attack read it whole and consumed nothing (ADR 0073 §5, ADR 0094 §6), so loading an element was free (#1847: *"its free so i slap it on anyway"*). ADR 0102 priced a cast in recoil on its source node while the shape of the budget itself was still open, and ranged reached an element only through arrows a reload minted from the count (ADR 0081 §7). ADR 0045 had retired mana, a pool that always capped or was always available and was dead in two of three attack modes; #1375 held the slot for a cross-turn resource that clears that bar. ADR 0057 makes every per-turn budget a stat replenished at turn start.

## Decision drivers
- **Elements are a class apart from aspects:** concentrated, and chosen at the strike. Owner, 2026-12-22, of choosing an element: *"more of a tactical decision whereas Aspects then function more as a "slap these on whenever, go crazy bro; when you got it, flaunt it" type of deal"*.
- **A price that binds at every count** (ADR 0045's bar, held by #1375): a count of 1 is usable and can reach a higher rung, and a full pool still has something to buy.
- **Live in every attack mode:** one coin that a cast, a volley and a swing all spend.
- **Throughput independent of the number of attacks,** so one rule covers a volley of many arrows.
- **One price a player can read:** a point costs a point whoever throws it, from one wallet.
- **No forced spend and no pay for being hit:** a build is not billed for what a spell is, nor paid for terrain an enemy put on it.

## Decision
1. **An element count is an income.** Each element is a pool on the entity: at turn start it gains the element's count, what is unspent holds over, and a point loaded onto an attack is spent. Owner, 2026-12-22, of the pass's table setting an aspect (a rate every action reads whole) against an element (an income into a pool): *"I agree fully with your analysis, for giving Elements their characteristic shape different from Aspects, including the costs model"*.
2. **The count no longer caps one attack's load; what the pool holds does.** Owner, 2026-12-22: *"the hard per turn cap is lifted and replaced by actually having higher rungs be reachable at all (at worst waiting some turns to save up enough)"*. In that costs model a point costs one point whoever throws it, and buys the ladder a shape already has.
3. **The scale is 0 to 5, with exceptions to 10.** Owner, 2026-12-22: *"The 0..5 magnitude shape does still work, though saving it means some exceptions (e.g. up to 10 for ultra late game or rare specialisations / Keystones) might also not be the worst"*.
4. **A point is spent at the strike, never while preparing.** For ranged that is the shot: a reload mints no element arrows, so the element leaves the quiver and the reload stays an aspect verb. Owner, 2026-12-22: *"the Element interaction with Ranged needs a revision but i think that is a welcome revision and can only relieve stress/friction the 11-09 designs still held"*.
5. **Recoil is shelved:** the pool is the only price of a thrown element, and a throw leaves nothing on its own source. Owner, 2026-12-22: *"Recoil would indeed need to be revised -- it was designed mostly provisionally with a big "if" in there being dependent on the governing shape of Elemental budget, which is what this session effectively threw up in the air and ideally grounds in a better shape -- the carry over shape!"*; *"Shelve it but we keep in mind how recoil as a way to manage (or mess up) your own nodes' terrain state is still a mechanic we might want to include one way or the other, just maybe not like current"*.
6. **A spell's built-in element is free on every cast; the pool pays for what the forge adds, and for a different element swapped in.** Owner, 2026-12-22: *"i think free and swappable, and also extendable e.g. maybe there's cases where achieving rung 3, given the player's budget, would be doable if the spell starts out at 1~2 (1~2⇒3) but not if it starts off with 0 (cost of 0⇒3 too high for budget perhaps)"*.
7. **The pool takes the slot ADR 0045 left for mana's successor** (owner, 2026-12-22, picked *the pool is it* over a cross-link and a different thing). ADR 0045 stands: mana stays deleted.
8. **No verb every build has feeds the pool:** drawing a held node's stacks into it (siphon) is a spell effect. Owner, 2026-12-22: *"maybe Siphon would be best kept as a spell effect of some sorts"*.

**Pass picks, tentative** (2026-12-22, none the owner's): the pool is capped, flat, at the ladder's top rung (10, a knob); a pool too short for a remembered loadout trims the ride before the shape (the owner's *"Ride first"* of 2026-11-11, said of a count that drops, read onto a short pool); a spell's built-in points count as already loaded, so extending it pays only the difference to the rung.
**Falls:** ADR 0102 whole; 0073 §5's cap by the count, 0094 §6's "bounded by its element's count" and 0081 §7's mint of element arrows per reload. **Stands:** the rest of each, 0094 §6's one budget shared by shape and ride included (it is the pool). **Not fixed here:** how a volley or a swing lays out what it pays for (so whether 0094 §4's element ammo types remain), the starter count, the pool's name and its data shape.

## Consequences
- Aspects scale with how many actions a build takes, elements with how long it waits: a count of 1 reaches any rung by waiting, and a turn's element throughput is the count however many attacks are made.
- Loading an element stops being free and stops costing terrain. Gone with recoil: the vent (Fire then Ice from one node, a Frozen hub thawed by casting) and Lightning's self-pressure; a build no longer manages or wrecks its own nodes by throwing.
- ADR 0045's three spell gates stand: the pool prices what is loaded onto a cast, never the cast. ADR 0057 stands: the pool adds no phase and is spent by the attack that loads it; unlike 0057's budgets, which are replenished, it accrues and holds over.
- It costs one more banked quantity per element on every entity, to save, sync and show, and an AI that has to weigh spending against holding.

## Alternatives considered
### Recoil as the price: always on (ADR 0102), or an overdraft for points thrown past the pool — most likely to be revived
Lost on *one price a player can read*: beside a pool it is a second wallet (the owner's sketch of 2026-12-11: *"2nd spell: no budget, pay with your terrain"*), and unbounded it nets to zero, since with 2 AP Fire then Ice from one node cancels at any size. The owner parked it and kept the idea (Decision 5).
### A per-turn ration that refills with no holdover (the owner's sketch of 2026-12-11)
Lost on *a price that binds at every count*: a 1 never becomes a 3 and an unspent point is lost, so it is always spent. The owner replaced it with carryover.
### The per-action cap as it was (the count read whole by every action, nothing consumed)
Lost on *a class apart from aspects* and *throughput independent of the number of attacks*: it is the aspect's shape (owner, 2026-10-01, #1289: *"nothing was really consumed, the budgets just indicate the max"*), it gives count × actions, and it left loading an element free.
### Billing a spell's built-in element
Lost on *no forced spend*. Owner, 2026-12-22: *"Billing introduces a "required" min amount"*.
### Siphon as a card every build has
Lost on *no pay for being hit*. Owner, 2026-12-22: *"i think manage is too powerful -- enemy applies terrain to you (spikes some burn or cold or charge stacks) then you on your own turn just simply eat them up AND gain something for it? that's way too good of a deal."* Dead as a base verb; it lives on as content (Decision 8).
### A go-off refunding what it voids to whoever set it off; a different cap and overflow per element
Two more of the pass's extras (the second: Cold the deepest cap, Heat a refund, Lightning a shallow cap spilling Charge onto its holder). Neither was picked (owner, 2026-12-22, picked *Siphon* alone); no ground was given, so neither is dead.
