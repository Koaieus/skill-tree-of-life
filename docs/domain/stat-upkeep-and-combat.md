# Stat upkeep and combat flow

What moves a pool's `current` across a turn and a hit — turn-start upkeep, forced-dealloc damage, DoT stacks and resistance, and the heal doors. The cap side (what moves `.value`, the cap-change policy, the pool classes) is `docs/domain/stats-system.md` § "Pool stats"; the status-effect model behind the DoT stats is `docs/domain/status-effects.md`; per-node HP is `docs/domain/node-hp.md`; damage mitigation is `docs/domain/hit-resolution.md`.

## Turn-start upkeep

`Entity.begin_turn` runs, in order: pool replenishment (one declarative sweep), wound healing (bespoke), node HP refill, the class hook.

"Per turn" is four verbs, set by `PoolStatDef.per_turn_mode` (default `NONE`):

| `PerTurnMode` | Operation | Pools |
|---|---|---|
| `REFILL` | `restore_to_full()` | `action_points`, `deallocation_points`, `movement_points`, `tempo` |
| `ADD` | `current += <rate stat>.value` (clamped) | `xp` (+`xp_per_turn`); `fire_pool`, `ice_pool`, `lightning_pool` (+ the element count, `<element>_element`) |
| `HOST_ADD` | the pool does nothing; `Entity._apply_turn_upkeep` reads `PoolStat.host_upkeep_amount` and calls `EntityCombat.heal(amount, rate_id)` | `health` (+`core_healing`) |
| `CUSTOM` | `PoolStat._custom_turn_upkeep(board)` | `skill_points` (heals `wound_heal_per_turn` wounds) |

`StatBoard.apply_per_turn_upkeep()` enumerates every `PoolStat` (`get_pool_stats()`: the typed fields, then the minted pools in ascending id order, so host and peer sweep alike) and calls `pool.run_turn_upkeep(self)`. **A new pool opts into upkeep by setting `per_turn_mode` on its def, not by editing `begin_turn`.** ADD and HOST_ADD resolve their rate through `PoolStatDef.resolved_per_turn_stat_id()` and `push_warning` when it resolves nothing or the board lacks the stat. `initiative` is `NONE` (TurnManager ticks it).

**The first turn runs no upkeep, with one opt-in.** On an entity's first turn (`turns_taken == 1`) `begin_turn` skips everything above: it opens in the state it spawned in. A pool whose def sets `PoolStatDef.fills_on_first_turn` is the exception: `StatBoard.apply_first_turn_upkeep()` runs that pool's upkeep, and nothing else, on turn one. The three element pools set it, because a minted pool starts at `current` 0 and would otherwise open empty; the count is read at that moment, after intrinsics, the core class and the level's setup grants. `mark_turn_adopted()` runs neither sweep: the snapshot an adopted turn arrives with already holds the result.

**A pool finds its gain through its concept, never through how two ids are spelt** (ADR 0108). `PoolStatDef.resolved_per_turn_stat_id()` is the one resolver, shared by ADD and HOST_ADD, and answers in order:

1. `per_turn_stat_id`, when the def writes one. `health` writes `core_healing`: that rate is named for the mechanic (D-25 and the #268 balance invariant use that name) and is no facet of health. Write an id only for that reason.
2. Else the id of `StatRegistry.facet_def(identity.id, per_turn_role)`: the facet, of the pool's own concept, whose role the def names. An element pool names `COUNT` (`fire_pool` gains `fire_element`); `xp` names `GAIN` (`xp_per_turn`, the one `GAIN` facet, which stays a typed `EntityStatBoard` field).
3. Else nothing: the pool gains nothing and warns at turn start. `test/unit/stats/test_concept_facets.gd` walks every registered ADD and HOST_ADD pool def and fails on one that resolves no registered stat.

A `CoreClass.on_turn_started` hook is not the place for pool upkeep.

**Every heal enters through one door per host:** `NodeCombat.heal_damage` for `node_health`, `EntityCombat.heal` for `health`; each multiplies by `healing_received` once, `raw := true` is the only bypass, and `test/unit/test_heal_door_drift.gd` scans the tree for a `replenish`/`set_current`/`.current +=` on either pool outside the two door bodies. That is why `health` is `HOST_ADD` rather than `ADD`: an entity-hosted Wither inverts the core's own trickle exactly as it inverts node heals.

**The hook split: behaviour lives where its data lives.** `on_pool_filled` is on the **def** (cap-shape varies by def archetype); `_custom_turn_upkeep` is on the **stat** (it touches the stat's own extra state). Wound healing transfers SP from `wounded` back to `current` — a bin move, so `skill_points` is `CUSTOM`; a stray `REFILL`/`ADD` there would corrupt the `wounded`/`staked` bins (`test_per_turn_upkeep` guards it). `wound_heal_per_turn` defaults to 1.

**Fractional rates accumulate.** `SkillPointStat.wound_heal_progress` (0..1, runtime-only) banks `wound_heal_per_turn` each upkeep; once it crosses 1.0 and `wounded > 0` it heals 1 SP and drains by 1.0, so a 0.5 rate heals one SP per two turns. While `wounded == 0` it holds at a capped 1.0, so the next turn after a wound heals immediately. `wound_heal_progress_changed(progress)` feeds `turn_resources_panel.gd`'s sliver.

**`health`'s upkeep (`core_healing`)** is an integer heal, placeholder `3`/turn (lv1 board starting value), **ungated and unramped**: a gate only exists to make a ramp meaningful, and a ramping out-of-combat heal rewards the camping the forced-dealloc cascade is engineered to punish. Node regen does ramp and is gated — don't unify them. `test_core_healing.gd` pins the no-gate/no-ramp contracts. Invariant (#268): `core_healing >= dealloc_damage × nodes_lost_per_turn` makes camping viable again; the board's `core_healing` and `dealloc_damage` both start at `3`, break-even against a 1-node chip.

**Turn end:** `Entity.finish_turn` transfers each unused action point into next turn's `deallocation_points`/`movement_points` surplus: `boost = roundi(unused_ap × ap_transfer_rate)` (ScalarStat, default 2; a Pacifist raises it, a Berserker drops it to 0). It runs at turn end because unused AP is only known then; `set_surplus` overwrites, so a turn that spends all AP self-clears the prior boost. `Entity.DEFAULT_AP_TRANSFER_RATE` is the fallback for sparse/test boards.

Then, for each owned node `SkillNode.refill()`, and `core_class.on_turn_started(self)` (default no-op).

## Damage mitigation, DoT and healing

Mitigation — the formula, armor pierce, the node-local reads, the negative floor that heals, the core overflow — is [hit-resolution.md](hit-resolution.md) § Mitigation. What follows is what a hit or a turn does to a pool around it.

**Forced-dealloc damage.** When a node's combat HP hits 0, `BattleSystem._on_node_depleted` runs the cascade; each cascaded node costs the defender, bypassing `Mitigation`: `skill_points.wound(1)` (SP moves `used` → `wounded`, reserved until `wound_heal_per_turn` ticks it back; hardcoded 1) and `health.deplete(dealloc_damage.value)` (default 1; a fragile-core class raises it, Glass Cannon = 3). A 5-node cascade at `dealloc_damage = 2` deals 5 wounds + 10 HP, ignoring armor.

**DoT stacks and resistance.** Each status folds through one attacker-side stacks stat and one defender-side resistance. Stacks (FLOAT, entity-scope, default 0): `poison_`/`corruption_`/`curse_`/`wither_stacks_per_hit` (parent `dot_stacks_per_hit`) plus parentless `blindness_`, `bleeding_`, `mark_`, `hex_` and `sunder_stacks_per_hit`; `bleeding_resistance` (parent `status_resistance`); identity stats `bleeding_aspect` / `mark_aspect` / `hex_aspect` (parent `aspects`). A `StatusDef` derives its stat from the concept's STACKS_PER_HIT facet via `stacks_stat_id()`; `StatusDef.stacks_per_hit(board, authored)` is the one fold — the authored per-hit power is a `base_add` overlay in one `get_value_with` read, rounded half-up once to a whole count (ADR 0032: 1 × +49% lands 1, 1 × +50% lands 2); a null board, blank id or unknown stat answers the authored power, rounded the same way. `StatusInstance.land_on` lands that once (`power_resolved`) and `AttackRecord.rebuild` marks the hit resolved so a peer replays the landed number flat.

Resistances (FLOAT fraction, default 0.0: `poison_`, `corruption_`, `curse_`, `blindness_resistance`; Wither has none) are read on the host via `get_local_value` like armor. They are a **live filter at effect time** (ADR 0031): `StatusHost.effective_power` hands every apply/tick `row − ⌈row × res − ½⌉` (half-down, capped at `row`; below 0 it is vulnerability (ADR 0069)) while the row decays raw; `>= 1.0` blocks landing and a standing row deals 0 but decays. `DotTick.tick_damage` floors each projected tick through `HitPoints.land`. Procgen: each family lives in one attribute pack (poison DEX, corruption STR, curse CON, wither INT, blindness PER); resistance (wither excepted) rolls on blessed nodes only, ADD_BASE unit 0.05, T2–T4; the stacks INCREASE row (unit 7 → +7/+21/+49%) on blighted nodes only; `dot_stacks_per_hit` ADD_BASE on blighted WIS. See `docs/domain/status-effects.md` § "The DoT model".

**`healing_received`** (FLOAT, default 1.0) is read node-locally once at the top of `NodeCombat.heal_damage` (turn regen, the core aura, healing spells) and entity-locally once at the top of `EntityCombat.heal` (the `core_healing` HOST_ADD upkeep). `raw := true` is the only bypass. Product `<= 0` heals and cures nothing; `< 0` lands as TRUE damage flagged `DamageInstance.from_withered_heal`, the one damage path that does not set `_damaged_since_upkeep`, so the regen ramp keeps climbing and the node heals itself to death. `WitherStatus` plants an unclamped UNSCALED MULTIPLY of `1 − 0.1·stacks` on it.
