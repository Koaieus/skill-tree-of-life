# Elements — the second axis, as the code has it

design record: `docs/design/elements.md` and `docs/design/elements/`. This
is the *what is*. Every later #1716 unit appends its part here.

An **element** sits beside the aspects, never above them: an aspect is one
status, an element is one count and a **family** of member statuses with fixed
roles. Elements are not parents of aspects, and no aspect's status is a member
(ADR 0072 §1; `test_aspect_roster.gd` guards both).

## The counts

| element | count stat | pool | shown as | school (pool roll) | terrain stack | primed band | overflow band |
|---|---|---|---|---|---|---|---|
| Fire | `fire_element` | `fire_pool` | "Fire attunement" | STR (`procgen/pools/strength.tres`) | Heat | Burning | (no identity) |
| Ice | `ice_element` | `ice_pool` | "Ice attunement" | DEX (`dexterity.tres`) | Cold | Frozen | Deep freeze |
| Lightning | `lightning_element` | `lightning_pool` | "Lightning attunement" | INT (`intelligence.tres`) | Charge | Shocked | (no identity) |

- Each count is `stats_system/defs/<element>_element.tres`: the element
  identity, `role = COUNT` (`StatDef.Role.COUNT`, the ordinal the old `ASPECT`
  had), no family parent, `default_value` 1 (the interim starter). Every
  non-sparse entity board mints it through `mint_facets`; read it as
  `board.facet(&"fire", StatDef.Role.COUNT)`.
- The pool roll copies an aspect's supply entry: `passes [budget, supply]`,
  regular and blight subtypes. `test_pool_scoping.gd` (`_SUPPLY_HOME`) and
  `test_roll_pass.gd` (supply = the COUNT-role stats) pin it.
- The infusion wheel reads every `ElementRoster` count as a shown, never
  pickable wedge (`InfusionChoices._element_entries`).
- **A count is an income, its pool is the stock** (ADR 0103). Each pool is
  `stats_system/defs/<element>_pool.tres`: a `StandardPoolStatDef` with the
  element identity and `role = POOL`, named by `Element.pool` and minted
  beside the count. At every turn start the pool gains the count
  (`per_turn_mode = ADD`, `per_turn_role = COUNT`), the entity's first
  turn included (`fills_on_first_turn`), so a fresh entity opens holding one
  turn's income. Unspent points are held over. The pool is clamped to its own
  cap (the def's `default_value`, 30) and never to the count: 1
  held with count 3 is 4 after the next turn start.
- `ElementPool` (`elements/element_pool.gd`, static) is the one reader and
  writer of a pool: `held(entity, element)`, `can_pay(entity, bill)` and
  `pay(entity, bill)`, a bill being element id to points. `fill(entity)` fills
  every element pool to its cap, for a harness that runs no turn start.
- **A cast pays the pools at launch.** `ElementFields`
  (`attack/element_fields.gd`) holds a plan's forged shape and ride, their wire
  form (`"shape"` and `"ride"`, each `{id, points}`) and `bill()`: the forged
  points per element, a shape and a ride of one element summed, no zero lines.
  `Infusion` holds one (`Infusion.fields`) and `MagicAttackPlan.element_bill()`
  returns its bill; a volley and a swing return theirs (below), and the
  base `AttackPlan.element_bill()` is `{}`.
  What a spell is built with is never billed: a built-in ride and a built-in
  Ice shape are loaded by `Infusion.load_of` and `shape_load` without a point
  being forged, and only points forged on top of them enter the bill.
- **Who refuses, who pays.** Each plan's `validate()` refuses a bill the pools
  cannot pay; behind it `BattleSystem._can_afford` refuses a launch whose
  bill `ElementPool.can_pay` turns down, reading the attacker's real pools;
  `BattleSystem._commit` calls `ElementPool.pay` beside the AP spend. `_commit`
  runs on every machine from the plan that machine holds (the authority's own,
  or the one a replay rebuilt from the command), so host and mirror pay alike
  and the bill is no part of the attack record. The launch callout names what
  was paid (`AnnouncementLayer.bill_text`). Arming, editing and cancelling
  a plan spend nothing. No count caps a cast's forged points any more:
  `MagicAttackPlan.aspect_overrun()` keeps only its term for a ride on an
  element the spell refuses.
- **The forge offers the pool.** An element socket's pickable points are what
  the pool holds less what the plan's other field spends on that element
  (`InfusionChoices.field_entries`), and its text reads `points/held`
  (`InfusionSocket.show_field`).
- **The forge's step.** A pick forges 1 point; a scroll on the socket steps the
  element in it, up or down. A shape that goes off along edges (Lightning)
  steps level by level, 1, 3, 6, 10 (`EdgeGoOff.points_for_level`, the only
  ladder), and a level the offer cannot pay is not taken. A Fire or Ice shape
  and every ride step by one. The last step down empties the socket, and no
  pool refuses a step down. The rule lives in one place:
  `InfusionChoices.stepped_after` answers what a socket would hold after a step
  and `step_element` writes exactly that, as `held_after` (`step_of` is its
  points) and `pick_element` do for a pick. A pick of the element already in the
  socket changes nothing.
- **The pick is shown before the click.** Three readers, so none can disagree
  with the pick:
  - the wedge's hub line (`InfusionChoices._hub_line`): "Fire 0 → 1 · 6 left"
    for a pick that would be taken. The wedge of the element in the socket shows
    no before and after: "Lightning 3 · 7 left", "4 more for level 4" for a
    level past the offer but within the pool's cap, "Fire 7 · all 7 in" at the
    top. The adds / replaces mark is the wedge's `mark` alone;
  - the cast's readout: `ReadoutLines.preview_field` builds the lines the pick
    would leave on a copy of the infusion (the standing lines for the element
    in the socket), and `CrucibleReadout.preview_wedge`
    shows and focuses them while a wedge of an element socket is hovered. A
    volley's and a swing's trays have no such line and get the hub line only;
  - the filled socket's tooltip (`InfusionSocket.field_tooltip`): "Shape:
    Lightning, 6 points (level 3), 10 banked. …", the level only for a shape
    that climbs. A swing's says "Reach" and a volley's "Stacks", as their
    trays caption them (`InfusionChoices.Field.title`).
- **The wish and the trim.** `MagicMemory.last_fields` holds, per spell, the
  shape and ride the player forged. Only an edit in the forge writes it, one
  field at a time (`ArmedStack.remember_fields`); a trim, a launch and a disarm
  leave it alone. Each arming takes what the pools can pay of it
  (`ArmedStack.clamp_fields`, over a bare `ElementFields`): the shape first,
  then the ride from what is left, so the ride gives way first. A shape that
  goes off along edges (Lightning) is cut to the highest level the pool pays in
  full (`EdgeGoOff.points_for_level`), so a wish of 6 with 5 held arms 3; Fire
  and Ice are cut point by point. The full load comes back as the pool
  recovers. No armed plan survives its player's turn end, so a turn start
  re-trims nothing.
- **A trimmed wish is shown.** The forge reads the wish through
  `ArmedStack.wish_of` and hands it to its element sockets
  (`InfusionSocket.show_field`'s second argument; `trim_of` is the one judge).
  A socket carrying less reads "3 of 6 · 4 banked", with a dim run to the wish
  (`wish_alpha`) and the missing points in its tooltip
  (`ArmedStack.short_of`: the shape is paid first, so a ride on its element
  waits for it). A field given up whole shows its badge dimmed, and a
  right-click forgets it (`ArmedStack.forget_field`). The tray's `%PoolNotice`
  names every field a pool is still short of. Nothing re-fits a standing cast
  when a pool gains; the socket then says to arm again.
- A ranged volley bills its stacks, once at the launch
  (`RangedAttackPlan.element_bill()`); a volley with no element bills
  `{}`, and so does the Scout action, which is a plan of its own.
  A volley has no reach of its own (ADR 0105), so its
  bill never holds a shape's points.
- **The volley's socket.** The element sockets are not the cast's alone: the
  ranged tray holds one instance of the same socket scene and one wheel
  (`ranged_body.tscn`: `%StacksSocket`, `%ElementWheel`), driven by the same
  `InfusionSockets.Chooser` through `InfusionChoices.field_of`, which answers
  a volley a field for the ride socket and none for the shape socket. The
  offer, the step and the refusal above are the picker's: the stacks offer
  all three elements, step a point a scroll, and read their points over what the
  pool holds. The volley's wish is `VolleyPreference.fields`, the ride alone,
  one a seat and not one a spell, kept by the cast's rule
  (`ArmedStack.write_wish`: only the field an edit moved) and trimmed by the
  cast's trim (`ArmedStack.clamp_fields`). The tray writes the trimmed stacks
  to the armed plan on every refresh, target or not, and holds them while a
  volley flies.
- A melee swing bills its reach's points and the element cost of every
  temporary addon it carries, summed per element, once at the launch whatever
  it touches (`MeleeAttackPlan.element_bill()`). What the pool holds less the
  reach is what caps the addons (`MeleeAttackPlan.currency_cap`,
  `currency_spent`).
- A harness with no turn loop funds the pools itself: the spell playground
  fills them on reset and before each cast
  (`playground_panel.gd`, `_fund_element_pools`, through `ElementPool.fill`),
  then puts the wish back on the armed plan (`ArmedStack.restore_fields`).

## `Element` (`elements/element.gd`)

One `elements/defs/<element>.tres` per element. The fields it shares with
`Aspect` keep `Aspect`'s names.

| field | holds |
|---|---|
| `identity` | the element's `Identity` (`Kind.ELEMENT`); `id()` reads it |
| `stat` | the COUNT facet above |
| `terrain` | the one terrain stack (`StatusDef`) |
| `movers` | the sided movers; empty in v1 (Frostbite joins Ice with #1444) |
| `school` | the attribute `Identity` whose pool rolls the count |
| `arrow_look` | the arrow scene (`ui/vfx/projectile/visual/arrows/<element>_arrow.tscn`) an arrow with no look of its own (the base arrow) flies in while its volley carries this element's stacks, tinted by `terrain`; read by `ArrowVolleyCoordinator` |
| `arrow_part` | the one part (`ui/vfx/projectile/visual/arrows/<element>_part.tscn`) added to an arrow that keeps its type's own look under this element's stacks, tinted by `terrain`; it grows with the load's points up to its `full_at_points`. `arrow_look` holds an instance of the same scene |
| `addon_scene`, `spells` | empty until #1804 and the spell cells |
| `decay_per_world_turn` | terrain decay per world turn below the first band; 1 on all three (owner, 2026-11-11). Read by #1795 |
| `bands` | `Array[ElementBand]`, ascending |

## `ElementBand` (`elements/element_band.gd`)

A band is a threshold, an identity and its answers. Nothing computes or
stores a band here: #1794's band function reads `bands` against
(count, T, k), and returns the highest band a count passes.

| field | holds |
|---|---|
| `threshold_multiple` | the threshold as a multiple of T (≥ 1) |
| `at_cap` | true: the threshold is the node's cap k × T and `threshold_multiple` is ignored; only the last band |
| `identity` | the band's display atom; null falls back to the band below |
| `go_off` | a `GoOff` (`elements/go_off.gd`, the abstract base); Fire's Burning and overflow bands hold a `DiscGoOff` (#1800, #1803), Lightning's Shocked and overflow bands one shared `EdgeGoOff` (#1806), every other band null. #1798 owns the contract, #1799 / #1800 / #1806 the subclasses |
| `admits` | an `Admits` (`elements/admits.gd`, empty abstract base); set on both Ice bands (one `FrozenAdmits`, § Ice on the node: Frozen), null elsewhere |
| `travel` | `Travel { NONE, ENDS, CONDUCTS, SPREADS }` |
| `decay_per_world_turn` | the band's own decay rate (a knob) |
| `light` | the band is a light source: every viewer sees a disc of `DiscGoOff.disc_radius(excess, R)` (§ Burning burns and lights) |
| `burn_per_excess` | world-turn TRUE damage per stack of excess on an allocated node (default 0, so only Fire's bands burn) |

The authored bands (tentative numbers are knobs on the `.tres`):

| element | band | threshold | identity | travel | decay | light |
|---|---|---|---|---|---|---|
| Fire | primed | ×1 | `burning` | SPREADS | 1 (tentative) | yes |
| Fire | overflow | at cap | — | SPREADS (lead call, tentative) | 2 (tentative) | yes (lead call, tentative) |
| Ice | primed | ×1 | `frozen` | ENDS | 1 (tentative) | no |
| Ice | overflow | at cap | `deep_freeze` | ENDS (tentative) | 2 (tentative) | no |
| Lightning | primed | ×1 | `shocked` | CONDUCTS | 1 (tentative) | no |
| Lightning | overflow | at cap | — | CONDUCTS (lead call, tentative) | 2 (tentative) | no |

An overflow band keeps its primed band's travel verb; only its decay differs
(`test_element_roster.gd` pins the verbs, and pins overflow decay ≥ primed,
never the literal). **Volatile** (Burning, Shocked) is a word, not a field.

## `ElementRoster` (`elements/element_roster.gd` + `.tres`)

The `AspectRoster` pattern: hard `ExtResource` edges, read through
`ElementRoster.shared()`, never a directory scan.

- `by_id(&"fire")`, `for_stat(&"fire_element")`.
- `for_status(def)`: the element whose `terrain` or `movers` holds `def`, or
  null. This is the one way to ask "is this status a member, and of what".
  Catalyst is nobody's member, so it answers null.

Guard: `test/unit/elements/test_element_roster.gd` (roster vs disk, lookups,
facet identities, band order, Fire's one `DiscGoOff` and null admits, verbs,
light, decay).

## The terrain statuses: Heat, Cold, Charge

`effects/status/{heat,cold,charge}.tres`: the plain `StatusDef` script, each on
its own identity, no tags, `power_max = 0` (uncapped here; the cap is the
node's k × T, #1794). They stay on `effects/status_roster.tres`, but a landing
never makes a row: `NodeCombat.apply_status` diverts them into the node's
terrain ints (§ Terrain, below).

Each member keys its own facets: `heat_resistance`, `cold_resistance`,
`charge_resistance` (`role = RESISTANCE`, parent `status_resistance`, the
`poison_resistance` shape), on `stat_def_roster.tres` and minted on every
board. No `*_stacks_per_hit` facet: a member lands its authored power as-is.

## Terrain: two ints of node state (#1794)

Terrain is side-less node state. A band is derived at every read and never
stored. Guards: `test/unit/combat/test_terrain_state.gd` (landing, index,
fingerprint) and `test_terrain_bands.gd` (the band sweep, the signal).

- **The facts.** `NodeState.terrain_t` is signed, Heat minus Cold.
  `NodeState.charge` is Lightning's and never goes below 0. That is all of
  it. `clone()` copies both, so a shadow sees live terrain on first touch.
  Both are saved, replicated and fingerprinted.
- **The arithmetic.** `Terrain` (`combat/terrain/terrain.gd`) is static,
  pure and integer only:
  - `threshold(d)` is T = `t_per_degree × d`. It always reads graph
    degree (`degree.md`).
  - `cap(d, k)` is `k × T`.
  - `count_of(state, element)`: Fire = max(t, 0), Ice = max(−t, 0),
    Lightning = charge. The axis is keyed by element id in `axis_of`,
    since `Element` has no polarity field.
  - `band_of(element, count, T, cap)` returns the highest band whose
    threshold the count passes. That threshold is `threshold_multiple × T`,
    or the cap when `at_cap`. A count ≤ T gives null.
  - `excess` is past T and `overflow` is past the cap.
- **The knobs** (tentative):
  - `TerrainRules.t_per_degree` lives in `combat/terrain/terrain_rules.tres`,
    default 2, shared with #1795, #1796 and #1798.
  - `terrain_cap_k` is a node-board scalar: base 2 on
    `default_node_board.tres` plus an ADD_BASE intrinsic reading
    `stake_scaling.tres` (the stake cap, not the fill). Bare ground
    (stake 1) holds k = 3. `NodeCombat.terrain_cap()` mints an unowned
    node's board before it reads k.
- **The one writer** is `NodeCombat.add_terrain(element, delta)`.
  - A shadow (`host == null`) writes its clone's int and returns.
  - A live slice reads the band of every element the write can move (Fire
    and Ice share t), writes and reindexes. Then, for each element whose
    band changed, it calls `host.notify_terrain_band_changed`, which emits
    `SkillNode.terrain_band_changed(element, from, to)`.
  - Drops are emitted before rises, so a sign flip of t reads as Fire's
    band leaving and then Ice's arriving.
- **The landing divert.** `NodeCombat.apply_status` asks
  `ElementRoster.for_status(def)`.
  - An element's `terrain` def becomes
    `add_terrain(element, round_half_up(power))` and never reaches
    `StatusHost`: no row, no camp, no applier, no `_may_host`. Unallocated
    nodes take it.
  - `*_resistance` does not filter it (open, #1798).
  - Movers and every other def land as rows, unchanged.
- **The live index.** `CombatWorld` keeps an insertion-ordered set of live
  slices with t ≠ 0 or charge > 0, the `_lingering` shape: `note_terrain`,
  `forget_terrain`, `reindex_terrain`, `holds_terrain` and `terrain_nodes`.
  - `add_terrain` keeps it in step, and `GraphSnapshot` decode rebuilds it
    per node.
  - A shadow world refuses it.
  - #1795's world-turn pass gathers from it (§ Flow).
- **Replication.**
  - `GraphSnapshot`: `_R_TERRAIN_T` = 20 and `_R_CHARGE` = 21.
    A shorter row decodes as 0.
  - `SaveFile` refuses anything older than `MIN_FORMAT_VERSION`
    (`network/save_file.gd`).
  - `WorldFingerprint._terrain_rows` folds `[stable_id, t, charge]`. All-zero
    nodes are skipped, so a world without terrain folds as before.
- **Display.** `TerrainBars` (`skill_node/terrain_bars.tscn`) on every
  `SkillNode`'s `Visuals`.

## Flow: the world-turn settle (#1795)

Every commit here and in the gather is booked for the graph-wide counts: see
[terrain-ledger.md](terrain-ledger.md).

Terrain changes between beats on the world turn only. Guards:
`test/unit/combat/test_terrain_settle.gd` (the commit),
`test_temperature_flow.gd` (the pass) and
`test/unit/systems/test_world_turn.gd` (the clock and the call).

- **The clock.** `TurnManager.world_clock` is an exported rate rule,
  `WorldClock.{PER_CARRIER, CEIL_SQRT}`, default `PER_CARRIER`: a world turn
  every N played turn ends, N = the living carriers (ADR 0055, unchanged).
  `CEIL_SQRT` closes one every ⌈√N⌉, found by an integer loop in the pure
  `world_turn_period(n, clock)`. `_note_played_turn_end` compares progress
  `>=` the period. Turnless hosts and lingering rows ride whichever rule is
  set. `terrain_steps_per_world_turn` (default 1, tentative) is the number of
  diffusion steps a world turn runs.
- **The call.** `run_world_turn` runs `CombatWorld.flow_temperature(steps)`
  after `tick_lingering` and before `flush_removals`: the steps, then one
  decay sweep. A shadow world refuses it.
- **Diffusion** (`diffuse_temperature`, one step from one snapshot). It
  gathers the indexed nodes with t ≠ 0, and their graph neighbours as
  receivers, into a dense order on packed arrays (t, graph degree, each edge
  once). It never walks the graph. Per edge it moves
  `⌊gap / (1 + max(deg_u, deg_v))⌋` from hot to cold, so Σt is conserved, a
  gap at or below the larger degree moves nothing and a self-loop moves
  nothing. The per-node sums commit as one batch. `FractionDiffusion` (rows,
  float share) is not reused: temperature is node state, not a row.
- **Decay** (`decay_terrain`, once after the steps). Every indexed node's t
  moves toward 0 and its Charge down by `TerrainSettle.decay_rate`: the
  current band's `decay_per_world_turn`, or the element's own when the count
  is ≤ T (null band). Heat and Cold read Fire / Ice by t's sign, Charge reads
  Lightning. Every rate is read before any write, so an overflowing node
  loses the overflow's whole rate even where that ends it below the cap.
  Charge never flows.
- **The commit.** `TerrainSettle` (`combat/terrain/terrain_settle.gd`) is
  static and pure.
  - A `TerrainSettle.Batch` holds per-node `Sums`: `net_t` (signed, nets
    through 0), `toward_zero_t` (≥ 0, never crosses 0) and `charge` (signed,
    the result clamped at 0).
  - `commit(batch)` applies the net, then toward zero. It runs the settle
    seat (`seat()`, an `Array[TerrainSettle.SettleReader]`: one
    `PrimeConversion` per `CatalystStatus` the status roster authors): each reader once per node,
    with the pre- and post-batch ints and the node's sums to add to. Then it
    writes once per int through `add_terrain` (Fire for t, Lightning for
    Charge), so a band crossing is announced once per node per commit, and
    returns the nodes whose ints moved. `commit_with(batch, readers)` takes
    explicit readers.
  - Callers: the world turn, once per step and once for decay. `HitGather`'s
    beat commits a land batch and a spend batch per generation.
- **Determinism.** Integer only, roll-free, no transcendental. The index's
  order never reaches the ints, and a world decoded from a `GraphSnapshot`
  ends its next world turn on the same ints as its source.

## `Identity.Kind.ELEMENT`

Appended last (ordinal 5), so stored kinds do not shift; presentation only.
Ten identities use it: `fire`, `ice`, `lightning`, `heat`, `cold`, `charge`,
`burning`, `frozen`, `shocked`, `deep_freeze`. Their hues clear the roster's
same-kind OKLab separation and the gold exclusion (`test_identity_roster.gd`).
The badge frame is a triangle (`ui/identity_badge/badge_frames.tres`, key 5).
`concept_card.gd` stays ASPECT-only; the identity sandbox lists the kind
through `Kind.values()`.

## Intake rows name their status

`AspectIntake.plants` (`attack/spell/aspect_intake.gd`): when set, `status()`
returns it; null falls back to the concept's only status through
`AspectIntake.concept_status` (an element's terrain, else
`StatusRoster.by_concept`). No shipped row sets it yet; #1800 rekeys
`Infusion.load_of` / `use_of` so a row named by element resolves its status
(below).

## Burning's disc (#1800)

Fire's Burning band authors a `DiscGoOff` (`elements/disc_go_off.gd`) on
`elements/defs/fire.tres`, the only blast; no aspect hosts a disc. The class
has one power source and one radius law; `fire.tres` sets only `damage_per_power`:

- **Power.** Heat's excess over T (`Power.HEAT_EXCESS`, `Terrain.excess` on the
  node's read), read after the hit's Heat rider has landed, the overflow past
  the cap included. Power ≤ 0 is no go-off.
- **Radius.** `DiscGoOff.disc_radius(power, node_radius)` =
  `radius_a × (√power + radius_b) ×` the origin node's radius.
  `radius_a` (default 2) and `radius_b` (default 1) are tentative knobs
  (#1800).
- **Spend.** The one go-off pay rule (ADR 0097 §2-§5): `GoOff.void_floor`
  (1) voided as `nodeless_cost`, plus 1 Heat per other node reached
  (`GoOffResult.cost`), through the gather's `TerrainSettle` batch. On
  `spent_heat_goes_to` = Reached node (default) each reached node takes +1
  Heat (`GoOffResult.effect`; except a node whose own band of that element went off in this hit: the two stack rules below); on Void none does. The bill stops at 0 and
  the +1s land regardless (cost and effect are separate). A disc that reaches
  no other node makes no entry, no centre copy and no mark, yet still voids
  its floor while `GoOff.floor_when_unreached` holds (default on).
- **Own damage.** `damage_per_power × power` on each copy and on the centre
  landing; 2 on Fire's instance (tentative knob, #1800).
- **Reach.** Shape alone (`within`, `EuclideanRangeFinder`), the centre
  excluded; the hit's own `target_mask` decides which reached nodes take a
  copy. Its `BlastMark` names the band's identity (`Burning`).

One read of a node fires every band's `go_off` (`HitGather._generation`,
`attack/outcome/hit_gather.gd`). Each go-off adds its own centre entry when
`lands_on_own_node` (the base default, true on Fire's disc).
`HitGatherTunables.dedupe_dual_reach` (`attack/outcome/hit_gather_tunables.gd`,
default false) folds a node's two copies of one head, in one generation, into
one landing at the summed shares.

**The ride row's rekeying.** An intake row named by an element resolves its
status by that element (`AspectIntake.concept_status` asks
`ElementRoster.by_id` first), so `Infusion.load_of` / `use_of` and its riders
carry it. A Heat row resolves to Heat, and a `PlantUse`'s `ApplyStatusEffect`
lands as terrain: Heat goes into the node's terrain and no status row is
planted (§ Terrain's landing divert).

**The look.** A disc's `BlastMark` names its go-off, and `BlastVFX.look_for`
(`ui/vfx/blast_vfx.gd`) finds the element whose band identity that is, so
`apply_look` gives the `BlastVisual` (`ui/vfx/blast_visual.gd`) that element's
colour and a filled disc. `BlastVFX` keeps one live visual per centre node,
go-off and attacker (`coalesce`, tentative): a repeat, such as the next arrow
of a volley landing on a node that is still primed, calls the visual's
`repulse`, which starts the fade over, flashes, and lets the ring grow on from
where it is; it lays no more rider layers. An edge go-off's `ArcLayer` does the same, without the flash.

Fire's overflow band authors its go-off: `elements/defs/fire.tres`'s `band_overflow` carries the `burning_disc` `go_off`.

## Fire's add-up (#1828)

A Fire shape and a Burning node go off as ONE disc (ADR 0084 §3, §4), on the
same `DiscGoOff` as Burning's disc (`elements/disc_go_off.gd`):

- **Radius.** `DiscGoOff.party_disc_radius(powers, node_radius)` =
  `radius_a × (the sum of √power + radius_b) ×` the origin node's radius, one
  root per party of the go-off; each root's term is floored at 0. It is the
  one formula: `shape_disc_radius(shape_power, excess, R)` is its two-root
  case, and `disc_radius(power, R)` is `shape_disc_radius(0, power, R)`. A
  head that carries a copy and a shape (below) makes it three roots on a
  Burning node: `√shape power + √copy excess + √node excess` (ADR 0104,
  tentative).
- **The fire.** `DiscGoOff.fire_shaped_in(world, node, read, sources)`, reached
  through `GoOff.fire_with` (`fire_in` is the unshaped disc). `sources` is the
  list of the head's incoming parties that contribute in Fire, each a
  `GoOffSource`, and the disc reads each one's power off it (`power_from`): a
  blade copy's excess (`power_at` on its read, #1829), a shape's points ×
  `shape_power_per_point` (#1812). A null `read` is an unprimed node.
- **Cost and effect are separate (ADR 0098).** It reaches every node inside
  the combined radius. Each **primed** party pays its own **solo cost**:
  `void_floor` plus 1 per reached node inside its own `radius_at` disc
  around the hit node. That is the node's `cost` + `nodeless_cost` and a
  copy's `incoming_cost`, sized by the copy's own power whatever else is
  listed; a shape pays nothing. The floor is added, never a
  max. While any party is primed, **every** reached node takes +1 Heat as
  `effect` on the Reached-node default, the combined reach included
  (except a node whose own band of that element went off in this hit: the two stack rules below). The
  cost never funds the effect. `power` and `own_damage`
  (`damage_per_power × excess`) read the node's excess only; `reach` is the
  combined radius.
- **Nothing primed** (a shape on a node that is not Burning): it reaches over
  `shape_disc_radius(shape_power, 0, R)` and carries payload only: no cost,
  no effect, no power, no own damage. With no power on any side it is no
  go-off.
- A primed party whose disc reaches nobody voids its floor only
  (`floor_when_unreached`), a copy included; a shape alone reaching nobody is
  nothing.
- **What stays with the callers.** `HitGather._go_off` routes the answer: the
  node's cost off its store, the incoming cost off the copy's payer, the
  effect onto the reached nodes, and a centre copy only when the node is
  primed (ADR 0086 §4, §5).

## The Burning vertex and the Heat addon (#1829)

- **The Heat addon** (`skill_node/addons/defs/heat_addon.tscn`, look
  `skill_node/addons/visuals/heat_visual.gd`): Fire's element addon, rider only,
  one `ApplyStatusEffect` of `heat` at `power = 1` (tentative knob), costing 1
  point from `fire_pool` at launch. Its vertex lands that Heat on every contact the gate admits.
- **The Burning vertex.** A vertex whose terrain copy sits in a band that goes off
  by a `DiscGoOff` (Fire's Burning: copy > T at fill) is an incoming party at
  the node it touches (ADR 0098), its power copy − T, centred on and sized by
  the contact node. `HitGather._go_off` fires the one disc with the node's
  read, the copy, and a Fire shape stamped on the same head when there is one
  (Fire's add-up, above):
  - **Contact node Burning**: one disc, one mark, the centre copy; the node
    and the copy each pay their own solo cost.
  - **Contact node not Burning** (Frozen included: a muted node reads as
    unprimed): the copy's disc alone, with a mark but no centre copy, no node
    spend, no own damage; the mark's `power` is 0. The copy pays its solo
    cost and every reached node takes +1 Heat (except a node whose own band of that element went off in this hit: the two stack rules below).
  - The copy pays through its payer (`BladeState.spend_copy`, clamped at 0);
    the source node is never touched: a swing never writes to its source,
    so it takes no cost and no +1 Heat even when the disc reaches it. A later contact goes off only while
    the copy stays > T, at its current power. A Burning copy on a Shocked
    node is two go-offs, each its own cost and effect.
- **The look on the blade.** What belongs to one vertex shows on that vertex,
  what belongs to the swing shows on the edges. A primed copy tints its vertex
  (`SkillBlade.burning_vertex_hue` and its Frozen and Charged siblings). The
  swing's reach tints every edge with the reach element's `Identity.tint`, at
  `SkillBlade.reach_edge_tier`; its points are shown in the tray only. Both are
  `modulate`, over the wielder's own tint, chosen at the build and held through
  the aim ghost, the wind-up and the swing.
- Guards: `test/unit/attack/melee/test_burning_vertex.gd`,
  `test/unit/attack/melee/test_heat_addon.gd`,
  `test/unit/attack/melee/test_swing_reach_blade_look.gd`.

## Lightning: Shocked arcs (#1806)

- **The arc** (`elements/edge_go_off.gd`, `EdgeGoOff`). Lightning's Shocked and
  overflow bands hold the same instance (`lightning.tres`; the overflow band
  sharing it is a lead call, tentative). A node in either band that is read
  after a hit's riders land goes off, so a rider tipping Charge from T to T + 1
  sets it off at once. The arc reaches every node within L hops of the centre,
  allocated or not, centre excluded. The reach is one BFS,
  `GraphMirror.nodes_within`, sorted by depth then instance id. Each reach
  carries its hop depth. At depth ≥ 2 its `ring` names the depth − 1 neighbours
  it hangs behind (the gather's hop seat: [spell-propagation.md](spell-propagation.md)
  § Resolver flow). Its share is `.share`, its own damage 0, and the answer
  ignores the hit's load.
- **The ladder** (`level_of`). L is the highest level ≤ `max_level` with
  Charge > L^`ladder_exponent` × T, and 0 (inert) at Charge ≤ T. It reads the
  whole count, never count − k × T, so a node past the cap arcs on the same
  ladder. With a T of 0, any Charge ≥ 1 reads straight to `max_level` (0 at
  Charge 0).
- **Cost and effect (ADR 0098).** A node with M > 0 voids `GoOff.void_floor`
  (1) as `nodeless_cost`, and each node reached within M hops costs 1 more,
  itemised in `GoOffResult.cost`. A degree-D node at N arcing its neighbours
  ends at N − D − 1 (ADR 0097). While any party is primed, every reached node
  takes +1 Charge as `effect` on the default `spent_charge_goes_to`
  (Reached node), the combined reach included (except a node whose own band of that element went off in this hit: the two stack rules below); on Void nothing lands.
- **`fire_level_in(world, node, read, sources)`** (through `GoOff.fire_with`) is
  the one go-off at M + N hops from `node` (never `read.node`), N the levels
  of the head's listed incoming parties added up (`level_from` each
  `GoOffSource`: a copy's `level_of` its read, a shape's `level_for_points`).
  A Shocked copy at 1 with a 1-point shape on a Shocked node at 1 is one arc
  at 3 hops (ADR 0104, tentative). A copy with a payer pays its own solo cost,
  the floor plus 1 per node within its own level's hops, as `incoming_cost`
  (per node in `incoming_at`, so a deeper node's commits at `_release`); a
  shape pays nothing. M = 0 with only a shape is a shape alone: it reaches, no
  cost, no effect. `max_level` caps only each party's own read; their sum can
  exceed it.
- **The Shocked vertex.** A vertex whose Charge copy sits in an `EdgeGoOff`
  band is an incoming party at the node it touches, at the copy's level.
  `HitGather._go_off` fires one arc at M + N with one mark:
  - **Contact node Shocked**: the centre copy lands; the node pays its solo
    cost off its store, the copy its own off its payer.
  - **Contact node not Shocked** (or muted by Frozen): the copy's arc alone,
    no centre copy, no node spend; the copy pays its floor and its ring.
  - The copy's level is re-read from its current count on each contact, so it
    drains across a swing and stops once ≤ T. No per-swing cap, no backlash:
    the source node takes neither cost nor +1 Charge, even when the arc
    reaches it (ADR 0098).
- **The Charge addon** (`skill_node/addons/defs/charge_addon.tscn`, look
  `skill_node/addons/visuals/charge_visual.gd`). This is Lightning's element
  addon, rider only: one `ApplyStatusEffect` of `charge` at `power = 1`
  (tentative knob), costing 1 point from `lightning_pool` at launch.
- **Tentative knobs**: `ladder_exponent` 2, `max_level` 3,
  `spent_charge_goes_to` Reached node, and the base's `void_floor` 1 and
  `floor_when_unreached` on (shared with Fire's disc).
- **Guards**: `test/unit/elements/test_shocked_go_off.gd`,
  `test/unit/spell/test_shocked_walk_spends_hops.gd`,
  `test/unit/attack/melee/test_shocked_vertex.gd`,
  `test/unit/attack/melee/test_charge_addon.gd`.

## Burning burns and lights (#1805)

Both are reads of a node's Fire band; nothing stores Burning. Fire's two
bands each author `burn_per_excess = 1.0` (the owner's "1 per stack", read as
per stack above T; tentative knob), and both have `light`. The overflow band
burning and lighting like Burning is a lead call (tentative): it uses the
whole excess, Heat − T, never Heat − k × T. Guards:
`test/unit/elements/test_burning_burn.gd` and
`test/unit/systems/test_vision_sources.gd`.

- **The burn.** `CombatWorld.burn_terrain()` walks the live terrain index
  (`terrain_nodes()`). Every allocated node whose Fire band sets
  `burn_per_excess` takes `burn_per_excess × excess` through `DotTick.mint`.
  That is TRUE damage with no record, so the floater and a kill come from
  the same door a poison tick uses. The burn ignores camps and lands nothing
  on an unallocated node. Amounts come from one snapshot; a node that an
  earlier burn in the pass left unheld takes nothing. `TurnManager.run_world_turn`
  calls it after `tick_lingering` and before `tick_world_turn_decay` /
  `flow_temperature`, so it reads the pre-diffusion t. It is not in
  `TerrainSettle`, which stays pure (a grep pin). `EndTurnCommand` replays it
  on every peer, and its removals go out in the turn's one `flush_removals`.
  A holder's death, a dealloc or a retake never touch t, so the next holder
  burns.
- **The light.** `VisionSource.Kind.BURNING`: `VisionSystem.sources_for`
  gives one disc per node whose Fire band has `light`, for every viewer.
  The radius is `DiscGoOff.disc_radius(excess, the node's own radius)`,
  called through Fire's `bands[0].go_off` and never copied. Detail and the
  refresh trigger are in `docs/domain/vision-system.md` § Burning nodes.

## Ice on the node: Frozen (#1807)

Ice's answers are one `FrozenAdmits` (`elements/frozen_admits.gd`), authored
once in `elements/defs/ice.tres` and set as `admits` on **both** Ice bands
(Frozen and Deep freeze; tentative lead reading: `band_of` hands a node past
the cap only the overflow band, so the one resource keeps both answering
alike). Ice owns no gather code and no terrain write: `HitGather` asks both
seams and settles the answer (hit-resolution.md § The beat).

- **A breaker, each arrival alone** (`FrozenAdmits.breaks`): the head's crit
  (decided at the beat's open, so a blade contact's and an arrow's too), or —
  on a node with a holder — the arrival's damage as the floater shows it
  (`mitigated`: `HitPoints.whole`, then `Mitigation.compute` with the node's
  `armor` / `min_damage_taken` and the head's pierce; TRUE unmitigated) at or
  above `break_fraction_max_hp` × the holder's max HP. The holder is
  `world.combat_for(node).owner()`; no holder, no flat breaker. A merged dual
  reach (`dedupe_dual_reach` on) is one arrival at its summed amount.
- **The admit** (`admit_in`, before the generation's riders): a copy that does
  not break is absorbed (no entry: no damage, no aspect rider; a copy plants no
  element stacks either way, the two stack rules below). A head and a centre
  copy always land.
- **The read** (`read_in`, after the riders, once per node per generation;
  asked only while the node is still Frozen or Deep freeze, so a thaw is no
  breaker): `breakers` = every arrival that breaks (centre copies skipped); none
  → `paths_end`. On a break: `extra_landings = break_channels`,
  `spend = round(excess × shatter_spend_fraction)` of the node's own excess
  (count − T, overflow included: deep freeze), and
  `burst = (excess + added_excess(...)) × shatter_fraction_per_stack × holder max
  HP`, 0 with no holder. `added_excess` is the breaking arrivals' summed
  Ice-shape cut × `shatter_excess_per_hop_cut` (§ Ice on a cast, below); it
  never reaches the spend.
- **Knobs** (all `@export` on the resource, tentative): `break_fraction_max_hp`
  0.10, `break_channels` 2, `shatter_fraction_per_stack` 0.01,
  `shatter_spend_fraction` 1.0, and `vertex_bonus_per_excess` 0.10 (the Frozen
  blade vertex's multiplier, read at fill, not by either answer).
- **The Cold addon** (`skill_node/addons/defs/cold_addon.tscn`, look
  `skill_node/addons/visuals/cold_visual.gd`): Ice's element addon, rider only,
  one `ApplyStatusEffect` of `cold` at `power = 1`, costing 1
  point from `ice_pool` at launch.
- **A blade on Frozen.** The gate (`BladePopResolver.LiveGate.admit`) decides
  as the beat opens, before any rider lands, so it never refuses a contact for
  ice: every contact on Frozen lands. The touch is a third breaker in `breaks`,
  the direct contact only (never its copies): `BladeDamageInstance.touch_weight`
  — `weight_of(source radius)` × every `BunkerAddon.blade_mass` on its source,
  `weight_of(r) = (r / MASS_REF_RADIUS)²` — at least the node's
  `weight_of(SkillNode.radius)` (a tie breaks). The pop needs the node Frozen
  as the beat opens (`admit` notes it) and still Frozen after the contact's
  riders: `read_in` is asked only then, so every blade contact it is handed
  that `admit` noted pops its vertex there (`_snap_blades` → `snap_on_ice` →
  `LiveGate.snap`, `_kill` at the contact's `t`, no drain), breaker or not. A
  contact whose own Heat thawed the node is never read, and one whose own Cold
  froze it was not noted: either vertex lives on. The contact that pops its
  vertex (one-shot or ice) carries the pop, set where the gate decides it;
  `HitGather._clone` resets `popped_vertex`, so the break's extra landings and
  go-off copies carry none. The pivot is exempt. Terrain is side-less:
  unallocated Frozen ground (the scan sees it) takes the contact too, where
  any other unallocated node is refused (no dud); own and allied nodes never
  reach the gate (`collect_target_excludes`).
- **The Frozen vertex** (`BladeVertexFill`): a vertex whose copy reads an Ice
  band answered by a `FrozenAdmits` is flagged `vertex_one_shot` (the gate lands
  its first contact, then pops it, whatever the riders), and its `blade_damage`
  read folds one MULTIPLY bin of `1 + vertex_bonus_per_excess × copied excess`.
  The source node is only read. `BladeVertexFill.frozen_overlay(read, node,
  stat)` is the one builder: the fill hands it the vertex's copy, and
  `MeleeAttackPlan.swing_value` hands it the source node's live read (the
  copy is that read), so the readout shows the concentrate.
- **Looks.** A Frozen node wears a frost crust on its rim
  (`skill_node/visuals/frost_crust.tscn`, fed by
  `NodeVisualsComposite.set_terrain_glow`'s heat/cold slot): a shape, not a
  modulate term, so it composes with the band glow; it grows at Deep freeze.
  A Frozen blade vertex reads pale (`SkillBlade.frozen_vertex_hue`,
  `is_frozen_vertex`; Burning first, then Frozen, then Shocked). A popped
  vertex shatters through the blade's `ShardField` off the swing's
  `pop_result` (the gate's `_kill`), and `Events.blade_vertex_popped` plays
  `AllocationVFX`'s pop burst at the node. Not built, no replay cue: the
  shatter's shards (the burst lands on the holder through `DotTick.mint`, and
  an unallocated node has none) and the absorbed-copy / ended-walk cue
  (`HitInstance.path_ends` never ships).
- Guards: `test/unit/attack/test_frozen_admits.gd`,
  `test/unit/attack/test_ice_shatter.gd`, `test/unit/attack/test_blade_frozen.gd`,
  `test/unit/attack/test_hit_gather_clone.gd`,
  `test/unit/ui/test_combat_readout_swing_value.gd`.

## Pair rules: Frozen mutes, the break releases (#1808)

What needs two elements at once (`docs/design/elements/frozen.md` § Pair rules),
as built. One branch of code, the rest pins on what Fire, Lightning and Ice built.

- **The mute** is `HitGather._read_node`'s return, read by the go-off loop of
  `_generation`. The node's second `Admits` read (once per node per generation,
  after the generation's heads' terrain riders landed) yields one verdict, keyed on the
  `AdmitsAnswer`, never on Ice by name: no answer → every hit there goes off as
  before; an answer that ends paths and has no breaker → **no hit goes off
  there** (the node's other bands' go-offs are dropped: nothing spent, nothing
  reached, no centre landing; Charge landed meanwhile, a rider's or an arc's
  transfer, stays on the node — "trapped"); a break → only the hits owning a
  breaking arrival go off, **once each, each with its own payload** (ADR 0093
  §3, tentative pending playtest), a hit the ice absorbed sets nothing off. The
  shatter's spend and the released go-offs' spends commit in the same batch.
- Riders first: a Heat rider that thaws the node lifts the mute for its own
  generation (no shatter: a thaw is no breaker), a Cold rider that freezes a
  Shocked node mutes it. The released arc reads its level after the breaker's
  riders, so a breaker carrying Charge feeds the arc it releases.
- A Shocked blade vertex's arc on a muted node runs alone (`HitGather._go_off`
  reads the muted node as unprimed): the node's own arc stays trapped, the
  vertex arcs with no centre copy and no node spend.
- **Landing counts** (b = `FrozenAdmits.break_channels`, 2): a Frozen + Shocked
  node hit under the threshold takes 1; broken, 1 + b + 1 (the released arc's
  centre) plus the burst, each neighbour 1; two breakers in one beat: one
  burst and one shatter spend, 2 + 2b + 2, each neighbour 2, the arcs' spends
  summed and clamped at 0. A Burning + Shocked node takes 3, a node both reach
  2 (two marks; one landing at share × 2 with `dedupe_dual_reach` on), the
  hit's element riders on its own node alone. A copy onto a Frozen node is
  absorbed under the threshold (none of the hit's Heat, Cold or Charge lands
  with it, the go-off still pays for it and its own effect still lands); a
  breaking copy lands and takes b, two breaking copies of one hit take 2 + 2b
  with one burst.
- Catalyst under a Frozen node converts with the terrain a hit's own landing
  plants there. A copy plants none, absorbed or not, so it converts nothing.
- **The look**: `TerrainBars.is_trapped(node, element)` — the element's band
  goes off and another band the node sits in answers `Admits` — read from the
  bands alone. A trapped bar's fill leans toward the holding band's tint
  (`trapped_frost`, tentative; the editor preview draws a trapped sample), its
  Charge blips dim by as much, its frame takes the tint, and `label_for` ends in `TRAPPED_SUFFIX`, so the tooltip's terrain row
  reads it too.
- Guards: `test/unit/attack/test_element_pairs.gd`.

## Cast shapes: Fire and Lightning (#1812)

A spell's forged shape (`Infusion.shape_of(spell)`, `shape_points`; ADR 0084)
reshapes the cast's seed at once and plants nothing. Ice's shape is the
concentrate (#1813), not this section's.

- **The feed.** `SpellResolver` stamps the cast's shape on each wave-0 head
  (`HitInstance.cast_shape`, `cast_shape_points`), so every seed of a
  multi-seed cast is shaped; later waves and every gather copy carry none
  (`_clone` clears it). A blade contact has no walk; it carries its swing's
  reach, below.
- **A volley has no reach** (ADR 0105, superseding ADR 0104 for the volley).
  `RangedAttackPlan` has no reach verb, reads no `"shape"` off the wire (one a
  peer sends is dropped, never billed) and `resolve_against` stamps neither
  field on an arrow's head. An arrow lands on its target, with its riders. Its
  only copies are the ones a node's own go-off makes: an arrow that lands on a
  primed node sets it off, and the copies of that go-off carry the arrow's
  damage and its aspect riders at the go-off's share (a poison arrow's copies
  carry its poison) and none of its stacks.
  The arrow's `HOSTILE` landing mask decides who takes a copy, so no node of
  the attacker or an ally does. An arrow vetoed after the kill takes no part.
- **A volley's stacks.** `resolve_against` mints one rider from the stacks
  (`RangedDamageFormula.stacks_rider`: an `ApplyStatusEffect` of the element's
  `terrain` at power = `RangedAttackPlan.stacks_per_arrow()`: the points ×
  `HitGatherTunables.volley_stacks_per_point`, rounded down; 1.0, tentative)
  and `ride` runs it on every arrow's landing, after the ammo type's own
  riders. At 1.0 a point is a stack an arrow; at 0.5 two points plant one and
  one point plants none. The bill is the points whatever the knob says. The
  stacks land on the arrow's own node and on no node a go-off copies the arrow
  onto. No ammo type
  carries a terrain rider, so this is a volley's only one. A poison arrow with
  Heat riding plants both. The row
  is paired to its arrow and shares its `hit_key`, so a vetoed arrow plants
  nothing, and the launch still pays the whole bill. Enough arrows prime the
  target and set it off.
- **A swing's reach.** `MeleeAttackPlan.swing_context` hands the plan's reach
  to `SwingContext` (`reach`, `reach_points`) and `SwingResolve._land_batch`
  stamps it on every vertex contact, in the same two fields. Each contact
  spreads its own hit, and shapes that overlap each land: with X and Y
  neighbours, one vertex on X and two on Y at Lightning 1 land three times on
  each. A vertex touches a node at most once a swing. An edge contact makes no
  hit and a refused contact spreads nothing. Copies land on hostile nodes
  only. An element addon's stacks land on its own vertex's contact node and on
  no node that contact spreads to; its aspect riders ride the copies. The
  reach is written on no vertex, source node or board.
- **The swing's share.** `_land_batch` also stamps
  `HitInstance.cast_shape_share` from `HitGatherTunables.swing_shape_share`
  (`hit_gather_tunables.tres`; 1.0, tentative) with the reach. `_go_off`
  multiplies it into the share of every go-off the head's shape took part in,
  alone or summed with the node's own band of that element, so all that
  go-off's copies, the centre copy and the deeper reaches it parks included,
  land at the go-off's share × the swing's: damage × both, aspect riders
  rounded up (a copy carries none of the head's element stacks). Untouched:
  the contact's own landing, the
  go-off's own damage, a go-off of another element at the same node, a go-off
  a copy sets off at another node, and every head that carries no swing's
  reach (a cast's and an arrow's keep 1.0). Never shipped: the copies ride the
  record as hits.
- **The two stack rules** (ADR 0105; `HitGather._generation`,
  `_land_effects`, `_release`): one pair for a volley, a swing and a cast. A
  hit's status rows are of two kinds. An **elemental** rider is a row whose
  def is its element's own `Element.terrain` (Heat, Cold, Charge: a volley's
  stacks, an element addon's, a spell's ride), the rows `_land_riders` lands
  in stage one. An **aspect** rider is every other status row of the hit
  (Poison, a curse: `HitInstance.is_aspect_rider()`).
  - *Contact only.* A hit's elemental riders land on its own landing, the
    head's node, and nowhere else. A copy, whether a primed node's go-off, a
    cast's shape or a swing's reach made it, lands its share of the damage,
    the go-off's own damage and the aspect riders at `ceil(power × share)`,
    and none of the elemental ones. It still joins its node's landing and is
    read, so a primed node it reaches goes off. A spell that lands on several
    nodes of its own plants on each: those are heads, not copies. What a
    reached node gains of an element is the go-off's own effect
    (`GoOffResult.effect`, 1 a node), which exists only when a party of the
    go-off is primed: a shape or a reach on ground that is not primed lays no
    element at all on the nodes it covers.
  - *No stack back.* Each hit keeps, per element, the nodes whose own band of
    it fired for the hit and spent at the read (`_Hit.went_off`). No go-off of
    that hit adds its effect to such a node: not in its first ring (the adds
    are held until every node of the generation has fired, so two nodes going
    off in one generation hand each other nothing, whichever is read first)
    and not in a deeper one (`_release`). The firing node's cost for that node
    is spent all the same, and a paying source still pays. The set is per
    element (a node that went off through Fire still takes an arc's Charge)
    and per hit (the next arrow starts clean). A go-off that a shape or a
    blade fires at a node that is not primed puts no node in it.
- **The route** (`HitGather`, at the head's own node, after the riders): the
  gather lists the head's incoming parties, each when present: the copy its
  `go_off_source()` answers (a blade contact's), then the shape,
  `GoOffSource.shape(element, points)` (no read, no payer). Each element's
  go-off takes every listed party that contributes in it (ADR 0104,
  tentative): a shape adds to a primed copy of its own element into one
  go-off, fires beside a primed copy of another element as a second go-off,
  and beside a copy that is not primed goes off as if the head copied nothing.
  At most one listed party pays, the copy. `HitGather.shape_band` is the element's
  first band holding a `DiscGoOff` or an `EdgeGoOff`, and an element with none is no
  shape. `_go_off` is the one path (ADR 0098): if the node's band of that
  element goes off, the shape widens it into one combined go-off with one
  centre copy, the node pays its solo cost, and every reached node takes the
  effect. Otherwise the same call runs with an unprimed node: no own damage
  and no centre copy (ADR 0086 §4), and no cost and no effect unless a primed
  copy of that element is listed, which pays its own solo bill and lands the
  effect. A Frozen node's mute
  reads the node as unprimed, so there the shape runs alone. Its mark names
  the band's identity (Fire → Burning, Lightning → Shocked; tentative), so
  `BlastVFX.look_for` plays it in the element's look at the shaped size (a
  shape-alone disc has power 0, which only the stroke width reads).
- **Lightning**: `EdgeGoOff.level_for_points(points)`, the largest N with
  N(N + 1)/2 ≤ points (1 / 3 / 6 / 10 → 1 / 2 / 3 / 4), into
  `fire_level_in(…, sources)`: reach M + N hops, spend for M alone (0 when not
  Shocked); the shape pays nothing. No knob.
- **Fire**: `Element.shape_power(points)` = points × `shape_power_per_point`
  (`Element`'s default 5.0, unset on `fire.tres`; tentative, a ballpark) into
  `DiscGoOff.fire_shaped_in(…, sources)`, which reaches by `shape_disc_radius(shape,
  excess, R)` = A × (√shape + √excess + B) × R, R the seed node's radius;
  `disc_radius(e, R)` is the same function at shape 0. On a Burning node it
  spends its floor plus the solo disc's nodes; its own damage reads the excess only.
- **The readout**: `ReadoutLines.shape_reach` phrases the shape line from the
  same functions: Lightning's level and the points to the next, Fire's radius
  in node radii (`shape_disc_radius` of the shape alone at R = 1). One
  function, one branch per element.
- **The aim-time drawing**: `ShapeReach.of(element, points, centre)` is the one
  helper a cast's shape (each seed, `MagicAttackPlan._record_shape`) and a
  swing's reach (each predicted contact) are drawn through, the
  shape alone. `ShapeReach.nodes` is what the shape takes in, the centre
  excluded: Lightning's hop ball, and for Fire the answer of `DiscGoOff.within`,
  the query the disc's go-off runs at the strike. The plans turn those into
  `HighlightRole.PROPAGATION` (a swing: hostile and seen; a cast: seen; a
  volley never answers it and draws no ring). A swing has one shape per
  distinct node its completed prediction lands a contact on, cached with the prediction (`MeleeAttackPlan._predicted_reaches`)
  and never resolved for the drawing. A contacted node keeps its own role, a
  contact in fog draws nothing, and past `reach_preview_max_rings` (8, tentative)
  seen contacts the rings drop and the marks stay. A cast's ring is drawn only
  around a seed the viewer sees. Despite the name, the drawing does not end at
  the launch: `HighlightController` shows
  `BattleSystem.in_flight_plan` ahead of the seat's armed plan, any seat's, so the
  overlays keep drawing what that plan answers until its release. A plan with no
  `viewer_vision` (an AI's, or any rebuilt off the wire, which on a client includes the seat's own
  launch) gates nothing on fog.
  `ShapeReach.ring` is Fire's disc, a `RangeVisual.Ring` carrying the element's
  `identity`; `ShapeReach.element` is the element. `EdgeHighlightOverlay` draws
  a ring with an identity in that identity's tint over a faint wash of it, at
  three tentative knobs (`shape_ring_width` 3.0 px, `shape_ring_tier`
  `Emissive.Tier.LABEL`, `shape_ring_fill_alpha` 0.06), and a ring with none as
  the provider's range circle. Guards:
  `test/unit/attack/test_swing_reach_preview.gd`,
  `test/unit/attack/test_magic_attack_plan_shape_preview.gd`.
- Not built: a spell-authored shape default (parked).
- Guards: `test/unit/elements/test_cast_shape_reach.gd`,
  `test/unit/ui/test_readout_lines.gd`; a volley's stacks, and that it has no
  reach, `test/unit/attack/test_volley_stacks.gd`; a swing's reach and
  share, `test/unit/attack/melee/test_swing_reach_lands.gd`.

## Ice on a cast: the concentrate (#1813)

An Ice **shape** cuts the cast's own walk and pays up every landing left (ADR
0084 §8; `docs/design/elements/casting.md` § Ice on a cast). It plants nothing.

- **The row.** An Ice `AspectIntake` whose `use` is a `ConcentrateUse` is a
  *concentrate row* (`Infusion.is_concentrate_row`); every other row is a
  plant row. `intake_of` / `ratio_of` / `gained` / `rate_of` / `use_of` take an
  `Infusion.RowKind` (PLANT by default, which skips concentrate rows), so a
  refusing shape row never refuses a Cold ride. No authored row: the shared
  `ConcentrateUse.shared_default()` at 1:1.
- **The load and the bag.** `Infusion.shape_load` (the row's innate + shape
  points at its affinity) spends through the use into `LoadBag.hop_cut` and
  `bonus_per_hop` (knob on the use, 0.5). `LoadBag.hops_removed(max_hops)` and
  `multiplier(max_hops)` are the one pure pair the resolver and the readout
  both read.
- **The resolver** (`SpellResolver`, before wave 0): `hops_remaining` loses the
  cut, the seed damage and every aspect rider (ceil) take ×m; Heat, Cold and
  Charge riders land at cast value. The def is never written.
- **Refusal.** Every def with `max_hops` 0 or `inf` authors an Ice
  concentrate row of gain 0 (`test_spell_defs.gd`). The shape socket greys
  Ice on such a spell (`InfusionChoices.field_entries`, concentrate-kind
  `rate_of` ≤ 0; the ride socket reads the plant kind and still offers it);
  the shape line reads the refusal and its reason.
- **The shatter.** The wave-0 seed head carries `HitInstance.hops_removed`;
  `HitGather.stage_one` copies it onto that head's own `Arrival` only (copies,
  extra landings and later heads read 0). `FrozenAdmits.read_in` hands its
  breaking arrivals to `added_excess`, which returns their summed cut ×
  `shatter_excess_per_hop_cut` (1.0, tentative): the burst reads (excess +
  that) × `shatter_fraction_per_stack` × max HP, the spend the node's own
  excess. The ×m is already in the stamped amount, so the damage breaker
  needs nothing; the break's `break_channels` landings carry ×m like any
  payload landing.
- **The readout.** `ReadoutLines.shape_reach`'s `&"ice"` branch fills
  `shape_hops_from`, `shape_hops_to`, `shape_multiplier` ("6 hops → 3, seed
  ×2.5") or `shape_refused`; an Ice shape line's detail is the concentrate
  row's `describe`. The spell-picker tile's rate note skips concentrate rows.
- Guards: `test/unit/spell/test_concentrate_use.gd`,
  `test/unit/ui/test_readout_lines.gd`, `test/unit/spell/test_spell_defs.gd`,
  `test/unit/spell/test_infusion_choices.gd`.
