# Status effects

A status is a stacked, ticking row on a node (or on the entity, once the row falls
through a cracked core) — damage-over-time, debuffs, vision penalties. It is **not**
an `Effect`: there is no grant ledger and no hook dispatch. Hooks, auras and modifier
plumbing are [effect-system.md](effect-system.md); the defensive axes the families
bypass are [defense-axes.md](defense-axes.md).

## The status slice

- **Definition.** `StatusDef` (`effects/status/status_def.gd`) is a `.tres`-authored
  resource: id, tags, `power_max`, a `decay` slot, `reapply` policy, `on_dealloc`,
  display identity. Subclasses override `_on_applied` / `_on_tick` / `_on_removed`
  and `cap_on` (a per-host bound on gains, 0 = none; a snapshot restore calls
  `_on_applied` and skips it) and stay stateless.
- **Rows.** A `NodeStatus{power, key, camp_id, applier_id}` per `(def.id, key)`,
  held on the `StatusHost` slice `NodeCombat` composes beside `_board` —
  "on NodeCombat, like node HP" (owner). See
  [Status rows](#status-rows-group_by-keys-them-visible_if-gates-the-count-1343).
- **Application.** `ApplyStatusEffect : OnHitEffect` pushes a
  `StatusInstance : HitInstance`, landed via `NodeCombat.apply_status` / `land_on`
  on whichever `CombatWorld` the applier hands in — the same shadow/live split as
  every other hit.
- **Ticking.** An owned-set sweep in `Entity.resolve_turn_end`, its own step of
  `TurnManager.end_turn` after the cursor is nulled and before `finish_turn`
  (ADR 0040): the entity-host tick first, then the owned nodes over a snapshot of
  the owned set (skipping a node stripped mid-sweep), then one
  `StatusSpread.on_tick` sweep per def carried by an owned node whose `spread` slot
  is set (`FlatDiffusion` seeps 1 stack past a crowding threshold,
  `FractionDiffusion` a floored share of the gap, `SandpileSpread` topples every
  host at `T = masked degree + burn + keep` to its abelian fixed point and returns
  a `ToppleResult` of per-node net transfers plus each host's topple count and `T`
  from `stabilize`; its `on_tick` returns nothing, because the settle driver
  below owns every topple and the turn end's flush already ran it;
  senders are the owned set,
  landed through `SpreadApplier` on the live world; a null slot pays nothing).
  - It runs every played-out turn, the first included; never on `abandon_turn` (a
    death, the status sandbox's `disarm`) nor an adopted resync cursor.
  - A tick's damage suppresses the owner's next turn-start regen; a tick that kills
    the actor hits `abandon_turn` as a no-op and `end_turn` still hands on.
  - Peers reproduce it, since `EndTurnCommand` runs `end_turn` everywhere.
  - A **turnless host** (an in-scope entity with no `initiative` pool: a
    blocker, a dormant core) has no turn: it runs the same `resolve_turn_end` on
    the **world turn** (`TurnManager.run_world_turn`, one every N played turn
    ends, N = the living carriers; ADR 0055; N is read through the rate rule
    `TurnManager.world_clock`, per carrier by default, #1795), in tree order,
    then the unowned `LINGER` rows tick once, then every live node's
    `decay_per_world_turn` rows (`CombatWorld.tick_world_turn_decay`), then the terrain pass
    (`CombatWorld.flow_temperature`, #1795), and the beat flushes. No upkeep, no regen.
- **Deallocation.** `CLEAR` rows release and spill
  (`NodeCombat.release_statuses(true)`, which hands back only the released rows);
  `LINGER` rows stay on the node, are never spilled, and while it is unowned tick
  once per world turn (`CombatWorld.tick_lingering`, ADR 0055).
- **World-turn decay.** A def that sets `StatusDef.decay_per_world_turn`
  (Catalyst's) never ticks at its holder's turn end: `StatusHost` skips its node
  rows in `tick_statuses`, and `CombatWorld.tick_world_turn_decay` ticks them once
  per world turn, over the live nodes kept in `CombatWorld._world_turn_decay`.
  An entity-hosted row of such a def still ticks at the turn end. A death strip
  (`force_deallocate`, either branch of `EntityCombat.apply_cascade`) releases
  every row, `LINGER` included.
- **Spill.** One strip atom, `EntityCombat.strip_node(n, cause)`, is the only
  feeder: it notes the released rows on the world's removal collector before it
  clears ownership. `deallocate` strips with cause DEALLOC (`CLEAR` rows only);
  `force_deallocate` and both `apply_cascade` branches with cause DEATH (every
  row). Every strip spills — nothing strips quietly — and the flush is the
  enclosing beat's job, never the strip's. Live removals still pending when the
  actor hands off its turn are a bug: `TurnManager.end_turn` `push_error`s on
  `CombatWorld.has_pending_removals()`. A sandbox reset is a death of each
  entity (`deallocate_all_owned`) plus its own `flush_removals()`.
  `CombatWorld.flush_removals()` runs each def's `spread.on_removed` once per beat
  over the beat's whole removed union, so a node stripped in that beat never
  receives. A beat fed a rebuilt record (a live replay) lands the recorded
  transfers and computes nothing — spill is received, not reproduced. A beat is one
  `deallocate` / `deallocate_set`; one `schedule_index` group in
  `OutcomeApplier.apply`; one wave in `SpellResolver.resolve_against`; one turn-end
  tick step (flushed before its diffusion sweep); a gate-flip command flushes as its
  own beat; an entity death never flushes, it belongs to the beat that killed it.
  `StatusSpread.copy_out(field, node, share)` is a removal-free quote of the death
  spill for `share` of the row; `FluxEffect` lands its `to` side as status hits, the
  source is never debited.
  Curse and Bleeding are authored with `SpillSpread` (both triggers, 1.0, Mine);
  `SandpileSpread` spills
  nothing (a removed pile vanishes).
- **Sandpile settle** (corruption: `SandpileSpread`, burn 1, keep 0, Mine|Ally).
  `CombatWorld.settle_topples()` runs at the tail of every `flush_removals()`, so a
  pile pops inside whatever beat pushed it to `T` — a landing, a spell wave, a
  dealloc command, a gate toggle, the turn end. It drains a **worklist** of piles
  that may have become unstable (`CombatWorld._piles`, one per world — a shadow's
  dies in `free_shadow()`); it never walks owned nodes, so a beat with no sandpile
  movement visits nothing (`settle_visits` / `settle_rounds` count it, test-facing).
  Enqueued by: a row whose `StatusSpread.settles()` **rises** (`StatusHost._settle` →
  host contract `_on_pile_rose` → `note_pile`; landings, spread credits, `restore_row`);
  and a **degree event** on a holder that carries such a row (`note_pile_if_held`):
  a removal's neighbours (`note_removed`), a gate flip's endpoints
  (`AllocationSystem._note_gate_piles`), a core move's departed and arrival nodes
  and the entity's core pile (`move_core` flushes, so a pile the move made critical
  pops inside the command; an entry a replay beat leaves waits for the next
  computing beat). A degree event on a core node reaches its core pile too. Allocate is not an enqueue point: corruption
  is `CLEAR`, and a neighbour gaining an owner only raises `T`. A round takes the
  whole list; per sandpile row `(def.id, key)` one `SandpileSpread.stabilize` —
  itself a drain seeded with the popped live holders (`_settles`), resolving
  neighbours lazily through `_SettleField` — reaches the fixed point at the current
  degrees however deep the cascade; land the transfers through `SpreadApplier`
  (receivers re-enqueue via the hook and are found stable next round), then
  `StatusDef._on_burst` per toppled host (a normal hit: a depletion notes a removal).
  The flush loops spill → settle until a round topples nothing, so a burst kill's
  stacks vanish and the new degrees settle in the same beat; `burn ≥ 1` bounds it,
  and 32 rounds (`settle_round_cap`) / `max_topples` are `push_error` bug alarms
  only. **Two piles stand at a core** (#1568): the core node's rows topple like any
  node's; the entity's own rows (fallen through a cracked core) are a second holder,
  the `EntityCombat`, whose `T` is the core node's masked degree minus itself
  (a self-loop neither counts nor receives) + burn + keep, ownership read from the
  entity. It sends 1 down each of those edges, its burst lands on the entity pool
  (`DotTick.mint`), and no node lists it as a neighbour: it fills only by hits.
  Holders are the `StatusHost` duck type (untyped) across `StackField`,
  `SandpileSpread`, `StackTransfer`, `ToppleResult`, `SettleOp`. **Sync**: inside an attack the beat's first fresh
  landing records the settle on `HitInstance.settle` (`CombatWorld.SettleOp`s, in
  order, a later round's burst-kill spill included; wire columns `t_*` in
  `AttackRecord`, a core-pile holder riding as its core node + a `t_core` flag), and a non-empty `settle` marks a rebuilt hit recorded — the replay
  lands the ops and computes nothing. Every other beat (turn end, dealloc command)
  is reproduced. Known gap: a replayed burst kill takes `BattleSystem`'s derive
  branch for its cascade, like a turn-end DoT kill.
- **Sync.** `network/graph_snapshot.gd` carries `(status id, power)` rows in resync,
  and `WorldFingerprint` folds them.
- **Roster.** `effects/status/*.gd`: poison, corruption, curse, wither, bleeding,
  blindness, sunder, weakness, greed, mark, scout. `BlindnessStatus` (MULTIPLY on
  vision/sensor range), `SunderStatus` (MULTIPLY on armor) and `PoisonStatus`
  (unmitigated `DamageInstance.Type.TRUE` damage on `_on_tick`, flat or %-of-max-hp
  per `basis` — `HitInstance.AmountBasis`, resolved in `DamageInstance.land_on`; can
  kill through the ordinary `notify_depleted` cascade) are the reference shapes.
- **Not built.** General `EffectInstance`-hosted-on-a-node dispatch (an effect with
  its own `_on_*` hooks reacting to a node's lifecycle); the status slice is the
  purpose-built shape for that need.

## The DoT model

The status slice carries
five damage-over-time families, each named by the defensive axis it bypasses (the axes:
[defense-axes.md](defense-axes.md)). Each def authors its own decay
(`StatusDef.decay`, a `StatusDecay` strategy or `null`). The *why* — per-def
decay, uncapped stacks, no clamp, rows that differ in character rather than in
numbers — is
[ADR 0048](../adr/0048-status-decay-is-authored-per-def-rows-differ-in-character-not-numbers.md);
the row is an integer count
([ADR 0032](../adr/0032-status-stacks-are-integers-a-def-derives-any-fractional-effect-from-the-count.md));
the hosts (node, or the entity once the row falls through a cracked core) are
[ADR 0024](../adr/0024-status-effects-have-two-hosts-and-fall-through-a-cracked-core.md).
What could still come (contagion, the other families' arrows and spells)
is `docs/design/damage_over_time.md`.
A cure (`Cure`, `CureEffect`) reads and clears a spot's two holders: on a core
node the core's rows count toward the walk (`StatusFilter`) and the need, and
the dose clears them first, in cure-table order, then the node's
(`Cure.plan`'s `core_cleared`, `CureInstance.on_core`); the heal lands on the node.
What the clears buy or cost splits in two (owner, 2026-10-20, #1591): a
stack's **worth** is the status's fact (`StatusDef.cleanse_worth(host, stacks)`
— corruption one topple's burst at that threshold, curse
`cleanse_worth_per_stack` each, everything else 0), and what a spell does with
it is its `CureEffect.terms`, a list of `CleanseTerm`s settled on the
`CureInstance` after it is appended: `HealPerStackTerm` heals Σcleared ×
`per_stack` (Purification, Remedy), `PayWorthTerm` appends one TRUE
`CleansePriceInstance` of Σ worth × `scale` on the node, after the clears and
never drawing its own crit. An empty list is a free cleanse.
The load-capped sibling is `CleanseEffect` (`attack/spell/on_hit/`; Absolution): no dose and no drain, its per-status `caps` are the `CleanseUse` loads folded through `stacks_per_hit_at`, and its `crit_when` (`HoldsStatusesCondition`) multiplies the caps by the caster's crit. `terms` live on both `CureEffect` and `CleanseEffect`; `PayWorthTerm` appends a `CleansePriceInstance` (`attack/outcome/`).

| Family | Denomination | Answers | Weak against |
|---|---|---|---|
| **Poison** | flat HP per stack per tick, unmitigated | armor, a sub-zero `min_damage_taken` | bulk |
| **Corruption** | `T` × % of max HP per topple, unmitigated; nothing ticks | bulk (the CON stacker) | rarity and cure only |
| **Curse** | raises `min_damage_taken` by its stacks, for the hits of later beats (ADR 0092) | armor: every hit lands again | deals nothing alone |
| **Wither** | multiplies `healing_received` down, below zero | the heal aura and regen | nodes nobody heals |
| **Hex** | an ADD_BONUS of −`resist_per_stack` × stacks on `status_resistance`, the parent of every `<aspect>_resistance`; below 0 the node is vulnerable (`HexStatus`) | resistance and immunity: one stack opens a 100%-resistant node | deals nothing alone; no resistance of its own |
| **Bleeding** | ⌈stacks × `bleed_rate`⌉ flat HP per tick, unmitigated; the row ×`exert_growth` when its host exerts (`BleedingStatus`) | the kiting core and the node that keeps attacking | a host that rests: `RampDecay` closes the wound faster each still turn |

There is **no per-tick clamp**: every family is lethal in sufficient amount.

**Stacks.** A row is one whole count, `NodeStatus.power: int` (ADR 0032);
a fraction is rounded where it is minted — the landing fold, a decay, a spill —
never on the row. Each tick `_on_tick` spends the
pre-decay stacks, then the row decays by its def's shape (the table below); a
`FractionDecay` row floors each step and clears below 1. Stacks are uncapped.

**Landing.** `landed = fold(<family>_stacks_per_hit(attacker), base_add = per_hit)`
— `StatusDef.stacks_per_hit`: the per-hit amount authored on the applier (ammo
type, on-hit effect, blade vertex) is the `base_add` of the attacker's stacks
stat, whose INCREASE/MORE scale the total ([ADR 0029](../adr/0029-related-stats-compose-through-parents-folded-at-read-and-every-stat-takes-every-bin.md)
— no separate potency stat). Computed once at land on the landing world and rounded
half-up to a whole count (`StatusDef.round_half_up`: 1 × +49% lands 1, 1 × +50%
lands 2). Hit size never scales stacks. Poison, corruption, curse and wither's
stacks stats share one parent umbrella, `dot_stacks_per_hit`, which lands more
stacks and never scales damage; bleeding, blindness, greed, mark (`mark_stacks_per_hit`), hex (`hex_stacks_per_hit`)
and weakness each carry a parentless `<id>_stacks_per_hit` and sit outside it.
Sunder and scout author no `StatusDef.stacks_stat_id()` (a flat landing count).
A rider's crit is its hit's crit: [hit-resolution.md](hit-resolution.md) § "CritRoll: the one crit implementation".
A `StatusInstance.raw` landing (Lodestone's haul, [spell-propagation.md](spell-propagation.md)) skips this
fold, `stack_terms`, crit and `stack_scale`; only the block gate still applies (Greed reacts to its payload as to any).

**Resistance** (`poison_resistance`, …, default 0, a fraction) is read on the
**host** and filters the accumulated row at effect time, never the incoming hit
([ADR 0031](../adr/0031-status-resistance-filters-the-accumulated-row-at-effect-time-on-the-host.md)):
each apply and each tick counts `row − cancelled`, with
`cancelled = ⌈row × res − ½⌉` capped at `row` — round half-down
(1·1% → 1, 1·50% → 1, 1·60% → 0, 10·25% → 8, 20·1% → 20). **Negative
resistance is vulnerability**: there is no floor, so below 0% `cancelled` goes
negative and more stacks act than the row holds, the half still falling the
attacker's way (4·−50% → 6, 1·−50% → 2, 10·−100% → 20; [ADR 0069](../adr/0069-negative-status-resistance-is-vulnerability-the-filter-has-no-floor-at-zero.md)); a vulnerable node's
DoTs tick harder too. Hex is the status that drives a resistance below 0. The row itself decays from its unresisted size. At
**≥ 100%** stacks do not land (the authority resolves the hit to 0 and the record carries it); a standing row deals 0 and
still decays. `StatusDef.next_tick_damage` is the first term of the health-bar
projection, which walks the raw row down tick by tick, resisted then floored.

**The regen gate.** A DoT tick is damage and closes the node's regen gate
(`node-hp.md`). The one exception is wither: a heal inverted by
`healing_received < 0` is damage that leaves the gate open, so a withered node
left alone ramps its regen up and heals itself toward death, and the core aura
unheals its own neighbourhood — `NodeCombat._withered_heal`. It lasts only
while Wither holds `healing_received` below zero: as the stacks decay the
multiplier climbs back through zero, nulling healing, then restoring it.

**Decay shapes.** Falloff and duration are per def, never stats (#1060) — the
`StatusDef.decay` slot, one shared stateless `StatusDecay` per def:

| Status | Shape (`effects/status/*.tres`) |
|---|---|
| Poison, Curse, Sunder, Marked, Scouted, Hexed, Catalyst | `FlatDecay`, `per_tick` 1 (Catalyst's `.tres` leaves the default, 1.0, and ticks it once per world turn, not at the turn end) |
| Wither, Weakened | `FractionDecay`, `fraction` 0.25 removed |
| Blindness | `FractionDecay`, `fraction` 0.7 removed, ACCUMULATE (`effects/status/blindness.gd`) |
| Bleeding | `RampDecay` — `start` 1, `step` 1 while resting; the ramp position is `NodeStatus.decay_step`, reset by exertion |
| Corruption, Greed | `null` — never decays |

Authoring gotcha: the `.tres` knob `FractionDecay.fraction` is the fraction
**removed**, so a row retaining *f* is authored as 1 − *f* (wither 0.25 keeps
0.75); blindness's 0.7 is the fraction removed (#1090). The shape law is
`test/unit/effects/test_status_decay_shapes.gd`.

## Status rows: `group_by` keys them, `visible_if` gates the count (#1343)

A status row's identity is `(def.id, key)`. The key comes from the def's
`group_by` — a GDScript `Expression` over the **applier**, parsed once and
cached (the `ExpressionFilter` precedent). `visible_if` is a second, boolean
expression a reader asks through `StatusDef.count_visible(row, viewer_camp_id,
viewer_id)`; nothing reads it with a viewer yet.

| Expression | Inputs | Empty means |
|---|---|---|
| `group_by` | `camp_id` (applier's `faction.id`, `&""` none), `applier_id` (`entity_id`, `0` none) | `true`: one shared row — every shipped def |
| `visible_if` | the row's `camp_id` / `applier_id` (its latest applier), `viewer_camp_id`, `viewer_id` | every viewer reads the count |

- A key is a bool, int or StringName, never an Object, so a row replays alike
  on every peer. `false` (independent rows) is **refused** with `push_error`
  and the apply is a no-op — it needs a deterministic application id first.
- `apply_status(def, power, camp_id, applier_id)` files the landing; the row
  records the latest applier. `adjust_power` / `get_status_power` take the
  key (default `true`); `remove_status(id)` drops every row of the def,
  `remove_row(id, key)` one. A spread credit that creates a row carries no
  applier (moving is not landing).
- Spread and spill run per row: a `StackField` reads one `(def, key)`, its
  rule stamps that key on each `StackTransfer`, `SpreadApplier` lands it there.
  A recorded spill does not carry its key on the wire yet (the `AttackRecord`
  spill columns): a replay lands under `true`, identical for every shared def.
- A save stores each row as `[def_idx, power, key, camp_id, applier_id, decay_step]`
  (`SaveFile.FORMAT_VERSION` 2) and restores the key verbatim (`restore_row`),
  never recomputed through the def.
- An `Expression` parses an unknown identifier fine, so `StatusDef.parse_error`
  also dry-runs it on neutral inputs; the setters warn with it and
  `test_status_grouping.gd` sweeps every authored `.tres`.

## StatusInstance.land_on: which slice, which host

`StatusInstance.land_on(node, world)` (`attack/outcome/status_instance.gd`):

- `node` is a `NodeCombat`: a shadow slice mid-resolve, or the live slice on a
  real landing or a peer's replay (`HitInstance.target` stays the real
  identity, `node` is the state this landing mutates). `StatusHost.apply_status`
  is already a no-op on a null def, a non-positive power and an unallocated
  host under a `CLEAR` policy, so land_on does not re-gate any of that.
- **Order and the depleted skip.** A status is an aspect rider
  (`HitInstance.is_aspect_rider`): it lands after its own hit and after every
  other hit of its beat (`OutcomeApplier.drain`, ADR 0092), so a curse or
  sunder lifts only later beats. If its beat's hits stripped its node (the
  node is in a landed hit's `deallocations`: depleted, or cut off by that
  cascade; never a cracked core), the drain gates it and it duds like a gated
  rider (`gated`, power 0, no row), shipped as `FLAG_GATED`. A neutral or bare
  node at 0 HP is not depleted and takes its row. An element's own status
  (Heat, Cold, Charge) is no aspect rider: never held, never dudded.
- **Stage one** (#1798). A gather head's own Heat, Cold or Charge rider lands
  before any payload of its beat. `HitGather` calls this `land_on` (its gate,
  fold, crit and scale) on the rider's slice and marks it `staged`
  (`FLAG_STAGED`). `OutcomeApplier.land_one` then skips the landing but keeps
  the crit draw's slot in the stream. A gather copy's terrain never comes
  here: the gather adds ceil(r × s) of the head's landed stacks through
  `TerrainSettle`. A replay feeds the beat's recorded `terrain_ops` and skips
  the staged rider, so it lands once.
- **Fall-through.** The status lands on the entity iff `node` is its owner's
  core and that core is cracked (`hp.current == 0`) at this moment; damage
  landed earlier in the same `outcome.hits` is visible, so an arrow that cracks
  the core sends its own poison through (a cracked core is not depleted for
  the skip above). Decided once on the authority into
  `host_kind`; a rebuilt hit lands on the shipped host without re-reading node
  HP. A row already on the core node does not stay there once the core cracks:
  the crack transition in `NodeCombat.take_damage` moves every node row onto
  the entity (ADR 0066).
- **Scaling** is `StatusDef.stacks_per_hit_at(read slice, power)`: one fold of
  the stacks stat through `HitInstance.read_node`'s slice in `world` (entity
  bins, that node's local bins, the authored power as `base_add`), so a shadow
  resolve reads the shadow and a node-local modifier scales only that node's
  hits. No read node (a hand-built hit) falls back to
  `StatusDef.stacks_per_hit(attacker board, power)`; a null attacker, blank id
  or unknown stat leaves the authored power.
- **Resistance is not folded here** (ADR 0031). The one thing decided at land
  is the 100% gate: the receiving host (the landing slice, or the entity on
  fall-through) `blocks_status` it and the hit resolves to 0, which
  `apply_status`'s non-positive gate makes a no-op. Resolved once: a rebuilt
  hit arrives with `power_resolved` and lands the recorded number as-is.
- **`stack_terms`** each add `>= 0` stacks to the fold, read against `world`
  (the read node's slice and the receiving `node`), before crit, so crit, scale
  and Greed multiply the whole sum. Skipped with no read node and on an entity
  host.
- **Crit** is the hit's crit: copied from the paired lead by `CritRoll.decide`
  (a rider never draws), or, on a spell, from the landing's head, which
  `HitGather._open_head` hands to every unpaired sibling and rider before
  stage one lands anything. A spell's head-rider Heat therefore lands its
  stacks with the crit already in. An arrow's or a blade's head is still
  undecided at stage one, so its terrain rider lands at × 1 (interim, #1809,
  #1810). A status-only spell landing's bare status is its own head and
  draws. The folded stacks land times `abs(crit_multiplier)`, a non-crit
  times 1. A rebuilt hit arrives resolved, so a peer never multiplies
  twice.
- **Greed** (defender-side) is a reaction to a landed hit, not a landing
  term. `OutcomeApplier.drain` releases a beat's held aspect riders as
  payloads, one per landing entry `(hit_key, target, blast_mark)` (a go-off
  copy is its own entry). Each rider lands alone, in queue order, as above;
  then the landing host's rows as they stood when the payload opened are asked
  `StatusDef._on_payload_taken(host, power, landed)` (`landed`: `{def: int}`,
  the summed landed stacks). `GreedStatus` answers with slices: holding G whole
  stacks before the hit, each `debuff` def t the payload landed sₜ > 0 of
  (Greed included) gets min(G, sₜ) more, and the row spends min(G, max sₜ),
  integer-only. Greed landing on Greed therefore nets exactly what it lands,
  and fifteen one-stack hits buy the same bonus as one fifteen-stack hit.
  The deltas apply after the last rider, as raw resolved stacks, so a
  row-reading rider reads the row without the bonus, a blocked or dudded
  rider adds nothing, and a Greed rider never primes its siblings (a row the
  payload created is never asked). Only the landing host is asked: entity
  Greed reacts only on a fall-through. The deltas ride the payload's first
  rider (`StatusInstance.payload_deltas`, `AttackRecord` `pd_*`); a rebuilt
  payload applies them and never asks the hook. Heat, Cold and Charge are
  not aspect riders, so they never form a payload (`test_greed_landing.gd`).
