# Authoring an aspect cell — what each column of the matrix actually touches

The design table is `docs/design/aspect_matrix.md`; this is the *what is*:
for each column, the files a cell lands on, the fields that carry its
identity, the registry that makes it exist, and the test that notices when
it is missing. A **full row** is simply every cell for one concept; a
**column pass** is one cell for every concept. The same list either way.

**Every cell ends on the Aspect.** A concept's row is
`aspects/defs/<concept>.tres` (an `Aspect`, listed on
`aspects/aspect_roster.tres`): a cell that lands a facet sets it there —
`stat`, `status`, `ammo`, `addon_scene`, or an entry in `spells`. The facet
carries the concept's `Identity`, never the Aspect.
Guard: `test/unit/aspects/test_aspect_roster.gd`.

## Stat (prerequisite for every other cell)

- `stats_system/defs/<concept>_aspect.tres`, a child of the `aspects`
  parent (ADR 0029) with `identity` + `role = COUNT`, on
  `stats_system/stat_def_roster.tres` — no board field: every entity board
  mints it at init, read as `board.facet(&"<concept>", StatDef.Role.COUNT)`
  (ADR 0054). The `manage-stats` skill is the checklist.
- An aspect's is a **count**, read three ways: arrows minted per reload
  (flat off the entity board, `Entity.reload_yield`), the per-swing cap on that
  concept's temp addons (`test_temp_upgrade_budget.gd`), and whatever
  infusion settles on (#1250). Potency stays `<family>_stacks_per_hit`.
- Findable in play only once an attribute pool places it (#1249).
- An element's count is the same COUNT facet off the aspect axis:
  `stats_system/defs/<element>_element.tres` (`fire_element`, shown "Fire
  attunement"), no family parent, the `stat` of
  `elements/defs/<element>.tres`, rolled in its school's pack (Fire STR, Ice
  DEX, Lightning INT). None of the three reads above is its: it is the turn
  start's income into the element's pool. See `docs/domain/elements.md`.

## Arrow (ranged column)

One `AmmoType` resource, `attack/ammo/types/<concept>.tres`, plus one line
on `attack/ammo/ammo_type_roster.tres` (hard `ExtResource` edges; a folder
scan does not survive export), plus one look scene. No code:
`Entity.reload_yield`, the ranged tray's ammo cards and
`AIController._compose_volley` iterate the roster (the AI loads the specials
that are no scout in roster order, then plain arrows, then scouts on the shots
still free). The column's design —
markers, the flare, every arrow's look — is `docs/design/aspect_matrix.md`
§ Arrow faces; this section is the shelf a new arrow shops from.

| facet | field | note |
|---|---|---|
| stats | `order` | volley position: lower fires and lands first, the base arrow sits at 100, scout last (120). A **marker** flies early (curse 40, mark 30, greed 5) |
| | `damage_scale` | raw-damage multiplier before mitigation; markers 0.3, plain stacks 0.5 unless the row says otherwise (sunder 0.75), blindness and scout 0 |
| | `max_stock` | the type's own bank cap, outside the shared quiver capacity (ADR 0041); 999 unless tuned (curse and corruption 6, scout 12). `Entity.reload` and `AIController._reload_has_room` pass it to `Quiver.add` / `room_for`; the arrow gallery deliberately stocks past it |
| | `per_reload_stat_id()` | derived: the concept's COUNT facet (base arrow authors `base_per_reload_stat_id`) |
| effect | `on_hit_effects` | `OnHitEffect` riders run in order on every landing arrow ([On-hit shelf](#on-hit-shelf)) — usually one `ApplyStatusEffect` of the concept's `effects/status/<concept>.tres`, its `power` the stacks per landing arrow before potency × (1 − resistance). A scout type is one `ApplyStatusEffect(scouted.tres)` rider with `damage_scale` 0 (`AmmoType.is_scout()`) |
| looks | `visual_scene` | the type's own inherited scene of `ui/vfx/projectile/visual/status_arrow.tscn` under `ui/vfx/projectile/visual/arrows/<concept>_arrow.tscn`, picked per shot by `ArrowVolleyCoordinator` (#1351, #1352). A look is parts, not code ([Look shelf](#look-shelf)). `test_ammo_type_roster.gd` requires a statused type to fly its own scene |

**No arrow is an element's.** The roster holds the base arrow, the scout and
the aspect arrows (the Catalyst goo is one), and a reload mints nothing off an
element's count. An element is a setting of the whole volley, its
stacks, paid once from its pool at the launch whatever the arrows
(ADR 0105; `docs/domain/elements.md`), so it needs no cell here but its look
and its part.

**A volley's stacks add one part to an arrow's own look.** While a volley
carries an element's stacks (`RangedAttackPlan.effective_elements()`), an arrow
whose type has a `visual_scene` keeps it, in its own status tint, and
`ArrowVolleyCoordinator` adds one instance of `Element.arrow_part` to it. An
arrow with no look of its own (the base arrow) flies `Element.arrow_look`
instead, tinted by the element's `terrain` status. The part is a kit part with
`element_part` set: it is painted in the `terrain` tint whatever the status
tint, and it grows with the volley's points (`density_per_point`) until
`full_at_points`. The full look holds an instance of the same part scene, so
author the part once (`ui/vfx/projectile/visual/arrows/<element>_part.tscn`)
and name both on the element def (`elements/defs/<element>.tres`). A scout shot
carries no stacks. The arrow gallery's Stacks picker and its `stack_points`
show each one at any load.

Guards: `test/unit/attack/test_ammo_type_roster.gd` (roster vs disk, ids,
distinct mint stats, order invariants, own status, own scene per statused type,
no element's arrow), `test/unit/command/test_reload_command.gd` (the mint, none
off an element's count), `test/unit/vfx/test_arrow_parts.gd` (the parts),
`test_status_arrow_visual.gd` (the lifecycle).

### On-hit shelf

`RangedDamageFormula.ride` builds one `HitLanding` per arrow, anchored at its
slot in the outcome (paired to it, so a gated arrow duds every rider), runs
each effect, then places the span: every rider just after the arrow, in authored
order (ADR 0067 §2). An arrow and its riders are one beat, so its statuses land
after its damage and lift the next arrow, never this one (ADR 0092). The arrow takes the landing's `hit_key`, and the
coordinator finds its riders by that key (`riders_of`). What an arrow may carry:

| effect | what it gives an arrow | example |
|---|---|---|
| `ApplyStatusEffect` | `def` + `power` stacks on the landed node, folded through the read node's `<family>_stacks_per_hit` | every statused arrow |
| `SplashEffect` | runs its `inners` (via `OnHitEffect.run_all`) on the target unless `hits_centre` is off, then again on every other node its `range_finder` gathers around the target (over the global `Navigator`, unscaled) whose ownership bit matches the mask — `NodeTargeting`'s mask + finder pair, the caller sets the radius on the finder. The mask is `ownership_filter`, or at **0 the landing's own `target_mask`** (hostile for an arrow or blade, the spell's targeting filter for a spell): a splash hits what its hit may hit. Each copy keeps the hit key, pairing and mask, and every hit a copy emits re-checks the same mask at land (`land_mask`, ADR 0049); the gather goes through the landing's `gather_cache` — one per volley, keyed (target, finder, reach), pre-mask — so a volley's splashes on one node sweep the board once | blindness's flare: `HopRangeFinder(max_hops = 1)` + Hostile |
| `OnHitEffect.status_def()` | the seam a wrapper answers through, so `AmmoType.first_status_def()` (tint, card swatch, scout check) never type-switches; a new wrapper overrides it | `SplashEffect` |

**Not on the shelf:** `DamageEffect`, `HealEffect`, `ScaleDamageEffect` and
`AddStackTermDamageEffect` extend `SpellOnHitEffect`, which the `on_hit_effects` setter refuses at load
(`attack/ammo/ammo_type.gd`). An arrow's damage is the arrow itself
(`damage_scale`); no damage-dealing rider exists.

**A blast is not on the shelf.** The only blast is a band's go-off
(Burning's disc on `elements/defs/fire.tres`), which `HitGather` fires when a
hit reaches a primed node, so nothing authors it on an arrow. Catalyst's goo
arrow (`attack/ammo/types/catalyst.tres`, `order` 2) is a plain arrow whose one
rider is an `ApplyStatusEffect` of Catalyst: it plants like a poison arrow, and
on a primed node it sets it off like any hit (`docs/domain/catalyst.md`).

**Markers need no plumbing.** A volley lands in `order`, and every landing
reads the target's live slice, so a status an early arrow landed is already
there when the arrows behind it hit: curse lifts their damage floor, mark their
crit chance. Crit rolls *at landing* (one draw per hit, in landing order, off
`AttackOutcome.crit_stream` — local, never on the wire, null on a rebuilt
`AttackRecord`, which lands its recorded crits); `docs/domain/attack-timeline.md`.
Guards: `test_marker_arrows.gd`, `test_crit_at_landing.gd`, `test_splash_effect.gd`, `test_splash_reach.gd`, `test_splash_gather_cache.gd` — all on `test/support/volley_board_fixture.gd`.

### Look shelf

`StatusArrow` (`status_arrow.gd`) finds every `ArrowPart` child and drives
it through one lifecycle; it never names a part. The base scene already
carries `Trail` (`ArrowShedEmitter`), `Tip` (`ArrowTip`) and `Burst`
(`ArrowImpactEmitter`): a look overrides their exports on the inherited
instance, or instances more parts from `ui/vfx/projectile/visual/arrow_parts/`.

The lifecycle, the same for every part (`arrow_part.gd`):
`ride(points)` — the volley's points, to an `element_part` only;
`paint(tint, dud, absorbed)` — the shot's SDR status colour (an
`element_part`'s is the element's), or the verdict;
`launch()` — leaves the string; `stop()` — struck or spent;
`arrive(ctx)` — only a landing that *counted* (not a dud, not absorbed),
with the `ArrowImpactContext` the coordinator built; `drain_seconds()` —
how long the part outlives its stop. Shared exports: `element_part` (above),
`show_on_dud`, `show_on_absorbed`, `fades_with_shaft` — off on `ArrowPart` and the impact
parts, but `ArrowTip` defaults to `show_on_dud` + `fades_with_shaft` and
`ArrowShedEmitter` to both `show_on_*` (the plain trail keeps flying for the
defender's absorb). A part reads only its arguments and
its exports — never the arrow or a `SkillNode`.

| part | knobs a look sets | used by |
|---|---|---|
| `ArrowTip` | `shape` POINTED / BLUNT / CLUB, `length`, `width`, `tier`, `fade_to_shaft` (colour runs out toward the shaft), `pulse_hz` + `pulse_depth` (a beating head) | every look; blunt: sunder, blindness; club: corruption, weakness; pulse: corruption, greed, mark; fade: poison, wither |
| `ArrowShedEmitter` | (emitter knobs) + `density` (share of `amount` emitted; keeps a 20-arrow volley readable), `density_per_point` and `full_at_points` (growth with the volley's points, on an `element_part`), `world_space` | the base trail; a second one: poison's froth; an element's part |
| `ArrowImpactEmitter` | (emitter knobs) + `spread` TIP / RIM / RIDERS (every non-dud rider's target), `rim_spots`, `per_spot`, `delay` (hold the burst while a mark lingers) | the base burst; rim: wither; riders: blindness's cloud; delay: corruption |
| `ArrowImpactSprite` | `texture`, or with none a `shape` RING / EYE (`lid_ratio`, `pupil_ratio`; the scale curve is the lid opening — a blink); `anchor` TIP / NODE; `lifetime`, `size`, `ring_width`, `scale_curve`, `alpha_curve`, `tier` | corruption's pustule, curse's contracting ring, greed's gilding, weakness's thud, mark's eye |

Emitter knobs (`ArrowEmitterPart`, both particle parts): `process_material`,
`texture`, `amount`, `lifetime` (also the drain), `tier`.

`ArrowImpactContext` carries `position` (target centre), `radius` (its grown
radius) and `rider_positions` (non-dud riders' targets, in hit order) — all a
part may know about the landing. A part that needs more (a reveal radius, an
edge list) is a new context field filled by
`ArrowVolleyCoordinator.impact_context_for`, never a part reading the board.

Gotchas:

- **Colour is never authored.** `status_tint` is stamped per shot from
  `AmmoType.first_status_def().tint`, `element_tint` from the stacks'
  `terrain`; each part lifts it to its `tier`
  (`Emissive`), and an inert-looking part is `tier = 0`. The part scene's own
  `process_material` is the one material every instance shares, so a volley
  stays batched — a look that needs a different motion gives its instance a
  new `ParticleProcessMaterial` sub-resource, never a per-node uniform.
- Writing `amount` restarts an emitter's buffer; the part writes it only on
  a change.
- A restyled trail usually sets `show_on_dud = false` / `show_on_absorbed =
  false` explicitly (sunder, bleeding, corruption, wither, poison's
  froth) — a per-look choice, not a default.
- **Widen a part, don't script a look.** Every look so far is a pure `.tscn`;
  when one needed a behaviour the kit lacked, the part grew an export
  (`ArrowImpactEmitter.delay`, `ArrowImpactSprite.shape`). A new part class
  only for genuine behaviour two looks share.
- `StatusArrow.finished` waits on a timer, not `GPUParticles2D.finished`,
  because a headless run never processes particles.

| arrow | parts it touches |
|---|---|
| sunder | blunt wide tip; spark trail; fragment burst |
| bleeding | sparse drip trail |
| blindness | inert blunt tip; grit trail; smoke cloud burst spread over riders |
| corruption | beating club tip; swelling blip trail; delayed pop burst; pustule sprite |
| curse | inert tip and trail; contracting ring at the node |
| catalyst | slender crystal shard tip; spark trail (second shed emitter) |
| greed | pulsing tip; tumbling coin trail; gilt ring |
| mark | pulsing tip; eye sigil blinking open at the node |
| poison | fading neon tip; froth (second shed emitter) |
| scout | the base look, its own scene so its flare can come |
| weakness | short wide club tip; thud ring |
| wither | fading tip; ash-flake trail; rim crumble burst |

## Addon (map and temp are one scene)

One `SkillNodeAddon` scene, `skill_node/addons/defs/<name>_addon.tscn`.
The scene *is* the addon (`docs/domain/scene-composition.md`); a subclass
only when a hook needs code. Lead-by example: `spike_ring_addon.tscn`.

| facet | where | note |
|---|---|---|
| modifiers | `entity_modifiers`, `local_modifiers` | authored arrays; a subclass may synthesise stake-scaled ones via `get_local_modifiers()` / `get_entity_modifiers()`. On a blade, entity modifiers apply for the swing except currency (`aspects` family, `blade_size`) |
| per-turn effect | `effects` — an `Effect` with a hook (`_on_turn_start`, …) | granted to the holder on allocation with the carrier as `source_node`, revoked when the node is cut — no subclass. Example: `abyssal_conduit_addon.tscn`'s `SelfCorruptEffect` |
| addon-owned hooks | `on_turn_start()` (the owner's turn start, every owned node, host and mirror), `on_detached()` (after the carrier's ledger erase; runtime, non-temp) | for behaviour the addon itself describes on its carrier rather than an entity-wide `Effect`. Example: `catalyst_barrel_addon.gd` refills its carrier's charges to its barrel count and spends one on removal |
| blade effect | `on_hit_effects`; `apply_to_blade(state, idx)` for code | optional — node-local stats are often enough (SpikeRing needs none). Any addon's authored `on_hit_effects` (usually one `ApplyStatusEffect`; a `SpellOnHitEffect` is refused) ride every contact its carrier's vertex lands — no subclass; the base `apply_to_blade` appends them to that vertex's rider list, so two addons on one carrier both apply. An override must call `super` |
| looks | a `Visual` child on the `AddonVisual` base (#1212) and/or `get_emblem()`; `icon`, `tint`, `description` for the tooltip | an addon with no visual child is invisible outside its tooltip |
| budget | `temp_placeable`, `temp_cost_blade_size` (≥ 1), `temp_cost_aspects` (`{&"<concept>_aspect": n}` or `{&"<element>_element": n}`, each > 0) | `blade_size` and an aspect cost are per-swing budgets capped by the attacker's live stat (`test_temp_upgrade_budget.gd`). An element cost is keyed by the element's count (`fire_element`) and drawn from its pool: what the pool holds less the swing's reach caps it (`MeleeAttackPlan.currency_cap`, `currency_spent`), and the launch pays it, whatever the blade touches (`test/unit/attack/melee/test_element_addon_bill.gd`). Set `temp_placeable = true` explicitly: the script default `false` is not a design call — every addon is placeable unless its cell records a dated exclusion (`aspect_matrix.md` § The addon recipe, item 6) |
| role | `SkillNodeAddon.role`: offence / debuff / defence / utility, the job it does on a forged blade; never left `UNSET` (guarded by `test_temp_upgrade_catalog.gd`) | `docs/domain/temp-addon-shop.md` § Canonical order and roles |
| procgen | an entry in each content pool's `AddonPolicy` (`procgen/modules/*/content.tres`), `weight`, `unique` | optional, lower priority |
| customization | anything the contract lacks | a new hook, extra hitscans, perf work — named in the cell so it becomes its own unit |

Guards: `test_addons_are_scenes.gd`, `test_addon_kind.gd`,
`test_addon_defs_folder.gd`, `test_addon_on_hit.gd`, `test_melee_temp_upgrade.gd`.

## Spells (magic column)

One `SpellDef` per spell, `attack/spell/defs/<id>.tres`, plus a `const` and
an `ALL` entry in `attack/spell/spell_catalog.gd`
(`test_spell_catalog.gd` fails on a def missing from the catalog).
A spell is many facets, each its own design call:

| facet | fields |
|---|---|
| identity | `id`, `name`, `tagline`, `description`, `icon` |
| cast gate | `min_degree`, `carve_shape` |
| reach | `targeting` (a `Targeting` with a range finder), `propagation` (`PropagationConfig` + filter; its `reach` swaps graph neighbours for another candidate set) |
| payload | `power`, `on_hit_effects` (`DamageEffect`, `HealEffect` …; the one on-hit vocabulary for every mode, see `docs/domain/effect-system.md` and ADR 0044) |
| status | `intakes` (`AspectIntake{identity, innate, affinity_gain, affinity_cost, use}`) + `ingest_gain` / `ingest_cost` (§ Infusion, ADR 0060) |
| crit | `crit_conditions` (`LandingCondition`s) |
| presentation | `vfx_coordinator_scene`, `windup_vfx_scene`, `tempo` (`.claude/rules/spell-vfx.md`) |

An intake row's `PlantUse.stack_terms` (`StackTerm`s, e.g. `DefenderStatShare`) ride its
rider and land as extra stacks; share the SAME SubResource with an
`AddStackTermDamageEffect` authored before `DamageEffect` and the spell also hits
harder by that amount — one formula, two readers (Rend, `rend.tres`).

The design work is what else the spell does, so it is not "damage plus status" again.

## Infusion (magic column — ADR 0047, ADR 0060, #1250)

Five words, one meaning each (owner, 2026-10-13, #1593):

| term | means | where |
|---|---|---|
| **innate** | the spell's authored starting amount of a concept | `AspectIntake.innate` |
| **affinity** | the per-concept exchange rate, `gain:cost` ints; 0 refuses ("venom has 2:1 poison affinity") | `AspectIntake.affinity_gain` / `affinity_cost`; 1:1 when unlisted |
| **ingest rate** | the spell-wide exchange rate, multiplied with every affinity | `SpellDef.ingest_gain` / `ingest_cost` |
| **infusion** | what the caster adds this cast | `Infusion.points` |
| **load** | the final amount: `innate + floor(infusion × ingest × affinity)`, exact int arithmetic | `Infusion.load_of` |

Beside the aspect slots a cast carries two **element fields** (ADR 0085 §1; `docs/design/elements/casting.md` § Shape and ride): the **shape** (`Infusion.shape_element` / `shape_points`) and the **ride** (`ride_element` / `ride_points`), each one element (`&"fire"`, `&"ice"`, `&"lightning"`) or none (`&""` or 0 points). Neither takes an aspect slot (`slots_used()` is unchanged) nor counts in `total_points()` — the cap holds the aspects alone (ADR 0094 §6). Both are paid from that element's pool at launch: `MagicAttackPlan.element_bill()` is the forged points per element, a shape and a ride of one element summed (`docs/domain/elements.md` § The counts).

A spell's status is the **load** of its intake rows, not an authored rider:

- `attack/spell/aspect_intake.gd`: `AspectIntake{identity, innate, affinity_gain, affinity_cost, plants, use}` — points at the concept's `Identity` (a concept with no status can be listed); `status()` is `plants` when the row names one (#1660 B2; no shipped row sets it yet), else the concept's `StatusDef` by id — an element's terrain when the row names an element (`ElementRoster.by_id`), else `StatusRoster.by_concept` (#1800). Its `get_description` gives the tooltip's line, as its use's `describe`. `use` is a `LoadUse` resource (`attack/spell/load_use/`, ADR 0070): `PlantUse` (lands the status rider; owns `stack_terms` and `power_from`) or `CleanseUse` (the load is the cap of one shared `CleanseEffect` per cast, found in the bag's riders by `template`); null plants, through the one shared `AspectIntake.default_use()` (`resolved_use()`). A spread or reach may still read the cast's load from `PropagationContext.load` (the cast's `load_of`).
- `attack/spell/spell_def.gd`: `intakes: Array[AspectIntake]` and the ingest pair `ingest_gain` / `ingest_cost` (default 1:1; ingest 0 refuses every infusion).
- `attack/spell/spell_def.gd`: `infusion_capacity`, the **base cap** — the aspects' points one cast takes at 0 overqualification (default 10; `INF` = uncapped, `SpellDef.UNCAPPED` in int reads) — and `infusion_capacity_per_degree` (default 5): a caster node above `min_degree` carries more, `capacity_at(degree)` = ⌊base⌋ + per-degree × (degree − `min_degree`), the one formula (ADR 0085 §3). `SpellBook.capacity_of` reads it per caster node (0 for a node that cannot cast); `SpellTargetUnion` keeps `source_capacity`, `best_capacity(target)` and `source_for(target, points)` (the strongest caster that carries `points`). The cap a loadout fills against is `MagicAttackPlan.capacity()`, the **cap in force**: an aimed spell with its aim set, its caster's; a non-aimed spell with a target, the best caster reaching it; else the best eligible caster's (ADR 0089).
- `attack/spell/infusion.gd`: `Infusion.innate(spell)` / `for_cast(spell, points)`, `points` (concept id → points), `ratio_of` (affinity × ingest as a `gain:cost` `Vector2i`), `gained` (⌊points × gain / cost⌋), `load_of` = innate + `gained`, `riders` (reads `bag`: one walk over `load_of`, each concept with load above 0 spending it through `use_of(spell, id).spend(...)` into a `LoadBag`); `rate_of` is that ratio as a float, for display and the refusal test only. Riders are one `ApplyStatusEffect` per `PlantUse` concept with a status (a `PlantUse.power_from` is copied onto its rider: the rider lands that named `CarriedScalar`'s value instead of the load wherever the payload carries one — Fault Line's crack, #1721); every concept finds its status through `AspectIntake.concept_status` (an element's terrain by `ElementRoster.by_id`, else `StatusRoster.by_concept` in `effects/status_roster.gd`). `AspectRoster` ranks above `attack`, so it can't serve that lookup. A new `effects/status/*.tres` joins `effects/status_roster.tres` (`test_status_roster.gd` pins it).
- `attack/spell/infusion.gd`, the element fields: an **element ride row** is an intake row whose identity is an `Element`'s (`Infusion.is_ride_row`, the one predicate); a def carries at most one element across them (`test_spell_defs.gd`), read by `innate_ride_of(spell)`. `ride_of(spell)` = the forged ride, else the innate one, else `&""` — the one answer to "which terrain element do this cast's hits plant". `shape_of(spell)` = the forged shape, else `&""` (no spell authors a shape default yet; #1813 adds the Ice one). `load_of` adds the ride's `gained(ride_points)` at the ride row's affinity (1:1 unlisted): on the innate ride's element it **adds** to those rows; on another it **replaces** them — the innate element's ride rows are skipped for this cast, the def untouched — so a hit carries 0 or 1 element. The shape is **inert** here: stored, billed, remembered and wired, never in `load_of`, `bag` or the walk (what a shape does is #1812's and #1813's). `rebuilt(spell, points)` is the one rebuild that keeps both fields; `fields_to_dict` / `read_fields` the one form for the wire and the memory. `lightning_bolt` rides Charge innately (a `lightning` row, `innate = 1`, `plants = charge.tres`); `firecracker` rides Heat (`fire`, `innate = 6`).
- `attack/aspect_currency.gd`: `AspectCurrency.cap_of(attacker, stat_id)`, the one floored board read behind melee's `currency_cap` and magic's caps; `stat_of(concept)` = the concept's COUNT facet id (`StatRegistry.facet_def`).
- `attack/plan/magic_attack_plan.gd`: `infusion` (never null; innate after `set_spell`, which clears the fields too), `set_infusion(id, points)`, `set_shape(id, points)` / `set_ride(id, points)` (0 clears; ungated, as `set_infusion` is), `aspect_overrun()` (per-aspect stat + `infusion_slots` + the aspects' total over the stamped source's capacity — `capacity()` with none stamped — + refused points, plus every ride point on an element the spell refuses; what the element pools can pay is not in it), `element_bill()` (the price of the two fields, refused by `ElementPool.can_pay` in `BattleSystem._can_afford` and paid in `_commit`), the `"infusion"` wire key (only when points are spent) and the `"shape"` / `"ride"` keys (`{id, points}`, each only when set; `from_dict` ungated, ADR 0035), and the preview and launch resolves both carry it. Overqualified casting (ADR 0089): `set_socket` walks against `capacity()` and, on a non-aimed plan with a target, re-picks `source = source_for(target, total)`; an aimed plan's source never moves. `set_target` on a target whose best cap is below the loadout trims it to that cap, marks the target muted (`is_target_muted()`) and emits `loadout_trimmed(before, after)`; an aim's lock (`MagicMode.lock_aim` → `trim_to_source()`) does the same. `trim_to(cap)` is the one trim — the last aspect entry loses a point and is popped at zero, never the shape or the ride — and `reset_to_base_capacity()` is the player's way back to `base_capacity()`. `get_node_pip` / `is_node_pip_red` answer the "+N" overclock pip (`HighlightProvider`'s seam).
- `stats_system/defs/infusion_slots.tres`: derived on `entity/default_entity_board.tres` from INT, a threshold ladder at 10 / 100 / 1000 (development tuning, owner 2026-10-14; 100 / 1000 / 10000 later) — breadth. There is **no shared points pool** (#1574, owner 2026-10-12; the √INT `infusion_points` stat of #1462 is deleted): depth is the aspect held. Nothing is consumed (ADR 0047), so a socketed aspect carries the most it can — `min(<concept>_aspect, what the cap in force leaves)` — and `ArmedStack.clamp_infusion` (memory restore, against `plan.capacity()`) and `AiInfusionPicker.pick` (against the cap the controller passes: the base cap below FIGHTER, the candidate's source's from FIGHTER up) fill each kept aspect to that, front to back in socket order, so the last-socketed give way first. The remembered shape and ride (`MagicMemory.last_fields`) are the player's wish, written only by an edit in the forge (`ArmedStack.remember_fields`). They come back through `ArmedStack.clamp_fields`: each keeps its remembered points and is only cut — the shape to what its element's pool holds (Lightning to a whole level), then the ride to what the shape leaves (one element: the ride gives way first); `restore_infusion` drops a ride on a refused element. The AI forges no shape or ride.
- Starter counts: `fire_element`, `ice_element`, `lightning_element` and `catalyst_aspect` default to 1 (`StatDef.default_value`); `scenes/dev_sandbox.gd`'s `starter_count_bonus` (default 2) adds to each on the sandbox Player as a core modifier.
- `attack/spell/spell_resolver.gd`: `resolve_against(…, infusion = null)` runs the riders after `on_hit_effects` at every landing, then places that landing's span (`HitLanding.place`): its damage-shaped riders are listed after the spell's own hits at that hop, in authored order (ADR 0067 §2), and its statuses, bare, ahead of the spell's own block; every status lands after the whole wave's damage (one wave is one beat, ADR 0092), the intake's before the spell's own (Gloomflux: add, then double).

A status cell's spell lists one `AspectIntake` for the concept's
`Identity`. It never authors an `ApplyStatusEffect` in `on_hit_effects`.
`test_aspect_roster.gd` pins this. `test_infusion.gd` pins the cast-time
arithmetic and the overrun.
