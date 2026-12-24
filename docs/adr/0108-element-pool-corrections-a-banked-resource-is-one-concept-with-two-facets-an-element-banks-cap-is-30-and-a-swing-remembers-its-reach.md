---
id: 0108
title: Element pool corrections — a banked resource is one concept with two facets, its gain and its bank, each a stat a modifier can target, and a pool finds its gain through its concept; an element bank's cap is 30 and its `current` still never passes the pool's value; a swing remembers its reach as a volley remembers its stacks — fills 0103's open data shape and supersedes 0103 and 0104 in part
status: accepted
date: 2026-12-24
deciders: owner (one concept with two facets and its two fixes; a high cap on a bank, 30 his number, and an uncapped pool stat a smell; a swing remembering its reach); pass (30 read over "no cap", how a concept names its gain facet, `health` keeping its rate by name — tentative)
supersedes: [0103, 0104]
superseded-by: null
revisit-when: "the owner wants no cap on a bank after all, or 30 reads wrong in play (a bank that sits full, or hoarding that decides fights); a banked resource needs its gain and its max read or moved as one number, or a stored stat whose value is not its max gets a second user beside the elements; a remembered reach spends points the player did not mean to spend often enough to ask for a reset per swing; or a pass pick reads wrong to the owner (how a concept names its gain facet, `health` keeping `core_healing` by name)"
sources: ["#1930 (the owner calls of 2026-12-24)", "#1927 (the owner calls of 2026-12-24)", "#1847", "docs/design/elements/pool.md", "docs/design/info_gating.md", "docs/domain/stat-upkeep-and-combat.md", "docs/domain/stat-knobs-and-bins.md", "stats_system/pool_stat_def.gd", "stats_system/pool_stat.gd", "stats_system/stat_def.gd", "stats_system/stat_board.gd", "stats_system/defs/fire_pool.tres", "stats_system/defs/xp.tres", "systems/armed/armed_stack.gd", "ui/hud/command_tray/bodies/melee_body.gd", "docs/adr/0103", "docs/adr/0104", "docs/adr/0054", "docs/adr/0029"]
tags: [elements, pool, stats, turn, melee, architecture, balance]
---

# ADR 0108 — Element pool corrections: one concept with two facets, a cap of 30, and a swing that remembers its reach

## Context
ADR 0103 made an element count an income into a banked pool, left "the pool's name and its data shape" not fixed, and capped the pool, as a tentative pass pick, at the ladder's top rung (10). The build shipped two stats an element, a pass pick of 2026-12-22 held only in `docs/design/elements/pool.md`: the count `fire_element` (`StatDef.Role.COUNT`, ADR 0054) and the pool `fire_pool` (`Role.POOL`), a `PoolStat` whose value is the cap and whose `current` is what is banked. A pool's turn-start fill is declared on its def (`PoolStatDef.per_turn_mode`) and run by one sweep (`StatBoard.apply_per_turn_upkeep`); an adding pool names its gain by a stat id, written out (`fire_pool` names `fire_element`, `health` names `core_healing`) or, left empty, taken from the name `<id>_per_turn` (`xp` reads `xp_per_turn`). `current` never passes a pool's value, an invariant no mode switches off; budget over the max is a separate bin outside it (`SurplusPoolStat`, movement's 5/3), overwritten each turn. ADR 0104's tentative pass picks had a swing's reach set per swing, while a cast remembers its shape and ride and a volley its stacks (`ArmedStack`). On 2026-12-24 the owner, asked on #1930 who reads a pool, described it as one composite stat with *"no true cap to the amount you can bank"*, which the build is not, and was asked on #1927 whether a swing remembers its reach.

## Decision drivers
- **A gain and its bank are one thing to author and to read.** Owner, 2026-12-24: *"a X_per_turn stat has no reason for existing if `X` didn't exist, and less so the other way around"*.
- **A stat is a target** (ADR 0029): each number a modifier moves is a stat with its own bins, read typed, so "+1 Fire" and a bigger bank are authored apart.
- **No turn-start add written by hand.** Owner, 2026-12-24: *"writing the same "add this to that on turn start" is besides tedious a wasteful risk duplicated logic"*.
- **A pool's value means one thing, its max,** to every reader, and `current` stays inside it. Owner, 2026-12-24: *"a pool stat not capping is a real smell"*.
- **One rule for what an attack remembers,** on a cast, a volley and a swing.

## Decision
1. **A banked resource is one concept with two facets, its gain and its bank, each a stat a modifier can target.** Owner, 2026-12-24, shown three shapes: *"One concept, two facets (Recommended)"*. The option, as put to him: as built, with two fixes; a modifier moves the gain ("+1 Fire") or the bank's max separately, and the screen reads one thing ("4 banked, +3 a turn"). This fills what ADR 0103 left not fixed, and makes the pass pick of 2026-12-22 his.
2. **A pool finds its gain through its concept, never through the `_per_turn` name, and `xp` with `xp_per_turn` is tied the same way.** The option's second fix, so the same pick.
3. **An element bank's cap is 30, a knob, and the clamp stays:** `current` never passes the pool's value. Owner, 2026-12-24, asked whether banked points should have a cap: *"no cap. or a high cap like 30."* The pass read 30, since the same answer calls an uncapped pool a smell (the driver above), and put it back to him as the picked option's first fix (the max goes from 10 to 30 as a knob). ADR 0103's revisit trigger for its pick of 10 ("the flat cap of 10 … reads wrong to the owner") fired.
4. **A swing remembers its reach as a volley remembers its stacks:** a new blade starts with the reach last set, as far as the pools pay it. Owner, 2026-12-24, on #1927: *"Yes, as a volley does (Recommended)"*. ADR 0104's revisit clause names the case ("re-setting a reach every swing proves a chore").

**Firm:** Decisions 1, 2 and 4, and a high cap that holds (Decision 3). **Pass picks, tentative** (2026-12-24, none the owner's): the cap as 30 and not as none, he having named both; how a concept names its gain facet (an element's is its COUNT; `xp_per_turn` needs a role of its own); `health` keeps `core_healing` by its written id, that rate being named for a mechanic.
**Falls:** ADR 0103's pass pick of a cap "at the ladder's top rung (10, a knob)", value and ground; ADR 0104's pass pick "a swing's reach is set per swing and not remembered". **Stands:** the rest of both, a flat cap (one for every element) and 0103's other two pass picks included, and 0104 as ADR 0105 left it; ADR 0054, whose roles are the facets; ADR 0029; ADR 0057. **Not fixed here:** who reads a pool, which is game design (`docs/design/info_gating.md`), and how a screen shows a bank of 30.

## Consequences
- The gain and the bank stay separately moddable and typed, and a reader that wants "banked, +N a turn" composes two reads by concept. Every board keeps two stats an element.
- A rate named for its pool becomes a facet of the pool's concept, so the tie no longer hangs on a name or an id string and a rename cannot detach it. A rate named for a mechanic keeps its written id, so two ways of finding a gain remain.
- At 30 a full bank holds three throws of the top rung, where 10 held one: every count still reaches every rung by waiting, and hoarding is bounded three times looser. A row of ten cells an element cannot show a bank of 30.
- A remembered reach spends pool points on the next swing if the player forgot it was set, so the socket has to be glanced at. A swing's addons are still placed per swing.

## Alternatives considered
### One bank stat an element, whose value is the gain (the owner's composite) — most likely to be revived
What he took the build to be, 2026-12-24: *"the current (secret always) and the "cap" (secret unless revealed) that is not really a cap but just the per turn gain"*. Lost on *a pool's value means one thing*: every pool reader takes the value as the max, so it needs a second kind of stored stat beside the pool; and it fits the elements only, health and XP having a max that modifiers move as well as a gain. With a real cap (Decision 3) a bank has three numbers, gain, max and stored, one more than a value and a `current` hold. Shown to him and not taken; not dead if the bank ever loses its cap.
### One stat whose modifiers each name the number they move
The owner's own sketch, 2026-12-24: *"these could be modeled as one stat, where value requests would give the value or per turn value depending on how it is queried, or perhaps targeted too -- when authoring a StatModifier say `+1 X` OR `+1 X per turn` separately"*. Lost on *a stat is a target*: a second modifier pipeline inside every stat. The stat core refuses the nearest thing today, a modifier aimed at an accessor token (`StatBoard.ensure_facet`: a decorated token has no write path through the pipeline). Shown to him and not taken.
### The tie by name or by a written stat id, as built
`<id>_per_turn` on `xp`, an id string on the element pools. Lost on *a gain and its bank are one thing*: nothing but a string says the two belong together. It stays only where the rate is a mechanic's own (`core_healing`).
### No cap on a bank
The owner's first words in Decision 3. Lost on *a pool's value means one thing*, by his own next sentence: an uncapped bank is a pool with the clamp switched off, which no mode does, or a stored stat that is no pool. The overflow he recalled on movement is a surplus bin that is overwritten each turn and never banks. Not dead: he named it, and the revisit-when carries it.
### The cap at the ladder's top rung (10), ADR 0103's pass pick
Its ground: every count reaches every rung by waiting and none hoards past it. The owner read a bank as having no true cap, which fired 0103's trigger. The first half of the ground holds at 30; the second is what 30 loosens.
### A swing's reach set per swing, ADR 0104's pass pick
Lost on *one rule for what an attack remembers*. Its ground, a reach spent unnoticed, was told to the owner as the cost of his pick and stands as a cost.
