# Stat → surface map

One row per `stats_system/defs/*.tres` id (`ls stats_system/defs/*.tres`).
"Surface" names the scene/script that renders the id — file only, no line
numbers. A `hidden` row's reason is the id's own `.tres` description read as a
proposal, not a decided call.

This is a map, not a test: code mentioning an id doesn't prove it's visible,
and a genuinely hidden stat (a pure formula input) is a valid, intended state.
Register a new stat here when you add its `.tres` (the HUD has no
metadata-driven stat panel — see `.claude/rules/stats-system.md` → Gotchas).
Out of date? grep `get_stat`/`get_local_value`/`bind.*stat` in `ui/` and
cross-check the tables.

## Attributes & senses

| id | surface |
|---|---|
| `strength` | `ui/hud/attributes_panel/attributes_panel.gd` (`ATTR_IDS`) |
| `dexterity` | `ui/hud/attributes_panel/attributes_panel.gd` (`ATTR_IDS`) |
| `intelligence` | `ui/hud/attributes_panel/attributes_panel.gd` (`ATTR_IDS`) |
| `constitution` | `ui/hud/attributes_panel/attributes_panel.gd` (`ATTR_IDS`) |
| `wisdom` | `ui/hud/attributes_panel/attributes_panel.gd` (`ATTR_IDS`) |
| `perception` | `ui/hud/attributes_panel/attributes_panel.gd` (`ATTR_IDS`) |
| `vision_range` | `ui/hud/attributes_panel/attributes_panel.gd` (Senses row) |
| `sensor_range` | `ui/hud/attributes_panel/attributes_panel.gd` (Senses row) |
| `core_health_scaling` | `ui/hud/attribute_rules.gd` (`AttributeRules.describe`), surfaced via `ui/hud/attributes_panel/attributes_panel.gd`'s radar-axis hover tooltip — hovering the CON axis lists `mod_con_to_health` ("+1 Max Health per CON × core scaling", `entity/default_entity_board.tres`), a live `intrinsic_modifiers` entry formula'd off this stat. Indirect: the coefficient itself isn't printed, its effect is |
| `node_health_scaling` | Same radar-axis-hover path as `core_health_scaling`, via `mod_con_to_node_health` |

## Combat readout cards

A plain stat row is scene-authored — a `CombatValueRow`
instanced in the card's `.tscn` with its own `stat_id`, self-binding; the
card's `.gd` no longer names the id for these. Cited file is the `.tscn`
below unless noted otherwise.

| id | surface |
|---|---|
| `armor` | `ui/hud/combat_readout/combat_card_defense.tscn` (`stat_id = &"armor"`) |
| `min_damage_taken` | `ui/hud/combat_readout/combat_card_defense.tscn` (`stat_id = &"min_damage_taken"`) |
| `blade_damage` | `ui/hud/combat_readout/combat_card_melee.tscn` (`stat_id = &"blade_damage"`) |
| `blade_size` | `ui/hud/combat_readout/combat_card_melee.gd` — derived row (blade pips), stays custom code, not scene `stat_id` |
| `ranged_damage` | `ui/hud/combat_readout/combat_card_ranged.tscn` (`stat_id = &"ranged_damage"`) |
| `range` | `ui/hud/combat_readout/combat_card_ranged.tscn` (`stat_id = &"range"`) |
| `crit_chance` | `ui/hud/combat_readout/combat_card_crit.tscn` (`stat_id = &"crit_chance"`) |
| `crit_multiplier` | `ui/hud/combat_readout/combat_card_crit.tscn` (`stat_id = &"crit_multiplier"`) |
| `spell_damage` | `ui/hud/combat_readout/combat_card_magic.tscn` (`stat_id = &"spell_damage"`) — the potency row, the caster's bare stat |

## Turn resources / hero sigil / XP

| id | surface |
|---|---|
| `action_points` | `ui/hud/turn_resources_panel/turn_resources_panel.gd` |
| `deallocation_points` | `ui/hud/turn_resources_panel/turn_resources_panel.gd` |
| `movement_points` | `ui/hud/turn_resources_panel/turn_resources_panel.gd` |
| `*_pool` (`fire_pool`, `ice_pool`, `lightning_pool`) | `ui/hud/turn_resources_panel/turn_resources_panel.gd` (`%ElementPools`, one row per `ElementRoster` element, found through `Element.pool`): the number = the points banked, and under an armed attack's bill (`ReadoutLines.pool_lines`) "banked → left" or "N short" until its launch pays. The "+N" is the `*_element` count; a "+N" that will bank nothing is inert, and so is the badge of an element with no count and no points. The tooltip spells the pool, its cap and its income out. Also the points an element socket offers, `ui/hud/command_tray/bodies/infusion_choices.gd` (`field_entries`) |
| `skill_points` | `ui/hud/turn_resources_panel/turn_resources_panel.gd` |
| `wound_heal_per_turn` | `ui/hud/turn_resources_panel/turn_resources_panel.gd` |
| `health` | `ui/hud/hero_sigil_card/hero_sigil_card.gd`; also the live pool at `skill_node/core_health_bar.gd` |
| `core_healing` | `ui/hud/hero_sigil_card/hero_sigil_card.gd` |
| `level` | `ui/hud/hero_sigil_card/hero_sigil_card.gd` |
| `ring_points` | `ui/hud/hero_sigil_card/hero_sigil_card.gd` (unspent-count badge while `current` > 0); `ui/ring/ring_body.gd` (the inner-ring cell shop's budget) |
| `xp` | `ui/hud/xp_track/xp_track.gd` |
| `xp_per_turn` | `ui/hud/xp_track/xp_track.gd` |
| `sp_gain_on_levelup` | `ui/hud/xp_track/level_up_flourish.gd` (`stamp()`'s "+N SP — LEVEL L" detail line) — indirect: the SP total comes from `Entity.sp_minted_for_level()` (`entity/entity.gd`), which reads this stat plus the every-5th-level milestone bonus |
| `ap_transfer_rate` | `ui/hud/action_cluster/action_cluster.gd` (`_refresh_conversion()`, the "⇒ +N move · +N dealloc" line, scene-ordered directly above `EndTurnButton`) — indirect: shows the computed conversion, not the raw rate A named-rate hover sub-row is spec'd but unbuilt |

## Initiative

| id | surface |
|---|---|
| `initiative` | `ui/initiative_bar.gd` (the per-seat clock bar); also ordering only, via `TurnManager.forecast` (`systems/turn_manager.gd`, reads `initiative.current`), drawn by `ui/hud/turn_forecast/turn_forecast_strip.gd` — never a printed number there |
| `initiative_speed` | Ordering only, via `TurnManager.forecast` (`systems/turn_manager.gd`, reads `initiative_speed.value`), drawn by `ui/hud/turn_forecast/turn_forecast_strip.gd` — no direct numeric row anywhere |

## Node visuals & the tooltip-fan node panel

`ui/tooltip_fan/panels/node_stats_panel.gd` renders node_health, armor,
min_damage_taken unconditionally (`_ALWAYS_SHOWN_STAT_IDS`) plus every other
locally-borrowed or addon-granted stat dynamically, via
`StatBoard.get_dynamic_stat_ids()`, minus `_EXCLUDED_STAT_IDS`
(blade_damage/ranged_damage/range, already covered by the combat cards
above).

| id | surface |
|---|---|
| `stake_level` | `skill_node/visuals/node_visuals_composite.gd` (`_rim_ring.fill_max = stake_level`); the N of the roots' allocation slab, `ui/tooltip_fan/panels/granted_modifiers_root.gd` (a bare `M/N` chip, first row; excluded from `NodeStatsPanel`) |
| `stake_ceiling` | no row (excluded from `NodeStatsPanel`); read at the stake gate (`systems/allocation_system.gd`, effective cap against `SkillNode.stake_ceiling`) |
| `ring_points` | `ui/ring/ring_body.gd` (the pool behind the ring's spend cells) and `ui/hud/hero_sigil_card/hero_sigil_card.gd` (unspent-points badge) |
| `addon_slots` | `ui/tooltip_fan/panels/node_stats_panel.gd`, dynamic — baked on every node board (#332); the row is omitted only when the node carries no addons |
| `deflection` | `ui/tooltip_fan/panels/node_stats_panel.gd`, dynamic — conditional on an addon granting it locally (`bunker_addon.tscn`) |
| `node_health` | `ui/tooltip_fan/panels/node_stats_panel.gd` (always-shown); also the entity combat card's "Node Health" row, `ui/hud/combat_readout/combat_card_defense.tscn` (`stat_id = &"node_health"`); the live per-node pool also draws at `skill_node/health_bar.gd`. On a node board the pool is minted from the node_combat_health def, not requested by node_health's own def (`stats_system/node_stat_board.gd`'s `_mint_stat`) |
| `node_combat_health` | Not requested by its own id anywhere. It is the def `NodeStatBoard._mint_stat` substitutes in for node_health on a node board — surfaced only indirectly, via `skill_node/health_bar.gd` |

## Pending a design decision

| id | status |
|---|---|
| `cast_range_hops` | `ui/hud/combat_readout/combat_card_magic.gd` — the Hop reach row, always the describe tier (`resolve_with([]).describe()`, e.g. "(X+3) × 1.5"). Base 0 by contract — the spell's authored reach folds in as an overlay, so the card never prints a bare number |
| `cast_range_distance` | No surface drawn yet; base 0 by contract like `cast_range_hops` |

## Quiver, volleys, infusion, ammo aspects

| id | surface |
|---|---|
| `arrows` | `ui/hud/command_tray/bodies/ranged_body.gd` (base arrows are the remainder `N − Σ specials`) and `volley_bar.gd` |
| `arrows_per_reload` | node-local (`skill_node/addons/defs/watchtower_addon.tscn`); no row of its own |
| `max_shots_per_leaf` | `skill_node/shots_pips.gd` (per-leaf shot pips) |
| `volleys_per_target` | no row; a plain board scalar, no formula. While ranged is armed the board marks each volleyed target with the volleys taken of it (`TargetReticle`'s bars) and greys a spent one. A spent target disables the ranged tray's launch control, which says why |
| `infusion_slots` | `ui/hud/command_tray/bodies/infusion_sockets.gd` (one socket per slot, plus a ghost socket labelled with the next INT threshold) |
| `*_aspect` (`bleeding`, `blindness`, `catalyst`, `corruption`, `curse`, `greed`, `hex`, `mark`, `poison`, `scout`, `sunder`, `weakness`, `wither`) | caster load in `ui/hud/command_tray/bodies/readout_lines.gd` (the crucible readout's lines) and `infusion_choices.gd` (the aspect wheel entries); also the per-reload stat of a special ammo type |
| `*_element` (`fire_element`, `ice_element`, `lightning_element`; shown "Fire attunement" etc.) | always shown (reads the count; `default_value` on a default entity) in `infusion_choices.gd`, after the aspect wedges (`_element_entries`, `ElementRoster` order): tinted and badged by the `Element.identity`, hub reads "Fire attunement: N"; disabled ("is not infusable"), since a count is no infusion currency. No readout line: `readout_lines.gd` lists what a cast lands and what a swing draws from its pools, never a count. Also the "+N" of the element's row in `ui/hud/turn_resources_panel/turn_resources_panel.gd` and its tooltip: what a turn start pays into the pool, of which the cap lets in only what fits. Also the pips beside every visible core, one a point (`skill_node/readouts/element_gain_pips.gd`), and the same scene on the acting hero's card (`%GainPips` in `ui/hud/hero_sigil_card/hero_sigil_card.gd`). Also a row an element above 0 in the core tooltip (`ui/tooltip_fan/panels/core_panel.gd`), as of the hover. None of these three shows the bank. No reload reads it. `docs/domain/elements.md` |
| `*_stacks_per_hit` (`bleeding`, `blindness`, `catalyst`, `corruption`, `curse`, `greed`, `hex`, `mark`, `poison`, `scout`, `sunder`, `weakness`, `wither`) | `readout_lines.gd`, shown by `crucible_readout.gd` (through `StatusDef.stacks_per_hit`) |
| `*_resistance` (`bleeding`, `blindness`, `catalyst`, `charge`, `cold`, `corruption`, `curse`, `heat`, `poison`) | `ui/tooltip_fan/panels/node_stats_panel.gd` (dynamic, when a node or its owner carries one); also `addons/status_sandbox/` |
| `healing_received` | no row; read at the heal doors (`NodeCombat.heal_damage`, `EntityCombat.heal`) |
| `bounty` | no row; read by `systems/loot_system.gd` as a node's payout overlay |

## Family parents

`aspects`, `attributes`, `damage`, `dot_stacks_per_hit` and `status_resistance` are parent stats (ADR 0029): they fold into their children and have no entity-panel row. When one is minted on a node board (a Ninja aura's `+20% damage`), `node_stats_panel.gd` renders its terms through `StatRegistry.is_parent` — bins, never a value.

## Hidden

None of these has a HUD row; each reads only as a formula input or a tuning lever. `tempo` and a richer `ap_transfer_rate` readout have unbuilt UI specs.

| id | reason |
|---|---|
| `blade_speed_half` | `v_half` in the speed-scaled blade damage curve — a raw curve constant in `attack/melee/sim/blade_damage_instance.gd`, no `StatModifier`. Becomes visible once curve stats can roll as procgen modifiers |
| `blade_speed_multiplier_max` | `M` in the same curve — same reasoning |
| `blade_temperature_speed` | `c` in the blade's sweep factor `clamp(1 + c·t/T, 1−c, 1+c)`: a node's signed terrain t scales the contact speed the curve reads. Default 0.5, read clamped to [0, 0.95] in `attack/melee/sim/blade_damage_instance.gd`; entity-scope only, no procgen pool |
| `node_healing` | Base HP a node regenerates at turn start — node-local, read via `SkillNode.get_local_value`. When surfaced, pair it with `node_healing_ramp` parenthetically (`node_healing (+ramp)`, like `armor + (min_damage_taken)`) |
| `armor_pierce` | A pipeline over the defender's final armor, never a number: its value is inert by contract (ADR 0065). Excluded from `node_stats_panel` (`_EXCLUDED_STAT_IDS`); a future readout renders `get_local_terms(&"armor_pierce").describe("Enemy armor")`, and a modifier formats as "−3 Enemy armor" |
| `node_healing_ramp` | Extra HP `node_healing` gains per consecutive undamaged turn — same read path; display decided with `node_healing` |
| `tempo` | Once-per-turn kill-AP refund budget — a latch consumed by the kill-refund mechanic, distinct from the AP/DP/MP trio it refunds into. Spec'd as a lit/hollow pip trailing the AP gauge; unbuilt |
| `stake_ceiling` | Node-only cap on how far a staking verb may raise `stake_level` — read via `SkillNode.stake_ceiling`; no `ui/` code reads it. Procgen writes past it grant a +1 lift (`skill_node/stake_ceiling_lift_modifier.tres`) |
| `core_kill_xp` | XP bonus paid to the killer on this entity's core death — read once by `LootSystem`, not a standing stat |
| `dealloc_damage` | Flat HP damage per forced-dealloc in a battle cascade — a tuning lever read inside the cascade resolver; its chip surfaces in the cascade toast at the core (`Events.entity_cascade_charged`: summed chip, `+N W` wound suffix) |

## Stats in multiple UI locations

Review these for intentionality when adding a component that re-displays an already-visible stat.

| Stat | Locations | Why |
|---|---|---|
| `action_points` | `turn_resources_panel`, `action_cluster`, `command_tray` | pool overview, action readiness, spending gate |
| `*_pool` | `turn_resources_panel`, the element sockets | what is banked vs what this cast may still forge. Its holder's secret: a bank is never drawn for another entity, an ally included |
| `*_element` | `turn_resources_panel` ("+N"), the disabled wedges of a cast's aspect wheel (`infusion_choices.gd`), the pips on every visible core, the core tooltip, `hero_sigil_card` | the holder's own income vs what anyone who sees the core may read of it: at a glance (pips, up to a cap) and as a number (tooltip) |
| `strength` / `dexterity` | attributes panel (+radar), combat cards (effective), node stats panel (mods) | raw vs effective vs mod breakdown |
| `health` | `hero_sigil_card` (entity gauge), `skill_node/core_health_bar.gd` | entity-level vs node-level |
| `armor` | `combat_card_defense`, node stats panel | effective vs mod breakdown |
| `range` | `combat_card_ranged`, `ranged_body` | the tray shows it while planning a shot |
| `node_combat_health` | node tooltip (hover), node inspector card (selected) | hover vs persistent selection |

**New stat:** add its `StatDef` `.tres` (and its roster entry), then a row in the matching table above, or list it under Hidden with the consuming system. **New UI component:** add a column/row to the tables, and to "multiple locations" if it re-displays a visible stat.
