# Node readouts

The bars, blips and labels a `SkillNode` carries (health bar, status blips,
terrain bars, …) share one say over when they show: the board's
**`ReadoutPolicy`** and one **`ReadoutGate`** per readout layer. Decisions:
hub #1868; shapes: #1869.

## The policy — one per board

`skill_node/readouts/readout_policy.gd`, a `@tool` Resource.

- **Vocabulary.** `ReadoutPolicy.Mode { OFF, AUTO, ON }` per readout id.
  `AUTO` is the readout's own contextual rule (the table below); `ON` forces
  it, `OFF` hides it. An id the policy has never heard of reads `AUTO`.
- **Ids.** `const` StringNames on the class, all listed in `ON_NODE_IDS`. A
  new readout declares its id there and adds its row below.
- **`set_mode(id, mode)`** emits `changed` only when the mode moved.
- **Home.** `Graph` holds it: `@export var readout_policy` is the authored one
  and may be null; `Graph.get_readout_policy()` returns it, or one lazily
  created all-`AUTO` fallback (the same object on every call, kept in a
  private var — never written into the export, because `Graph` is `@tool` and
  a saved scene would bake it in). Assigning the export emits
  `Graph.readout_policy_changed`. Nothing else stores a policy.
- **Setting a board's policy.** Author a `ReadoutPolicy` on the level's
  `Graph` in the inspector, or assign `graph.readout_policy = p` at runtime;
  live gates rebind. Tweaking one mode is
  `graph.get_readout_policy().set_mode(id, mode)`.
- Not saved, not synced: presentation, not world state. No player-facing
  setting; the game ships all-`AUTO`.

## The gate — one rule for all

`skill_node/readouts/readout_gate.gd`, a `RefCounted` the layer builds and
holds: `ReadoutGate.new(layer, id, skill_node, clock, fade_in, fade_out, hover_counts)`.

```
shown = look revealed AND (mode == ON OR (mode == AUTO AND ((hover_counts AND hovered) OR wants)))
```

- **Fog rule.** No readout shows on a node whose look is not revealed —
  `SkillNode.is_look_revealed()` (`revealed or lantern_lit`), the same read
  `_apply_sensed_state` uses. Fog beats `ON`.
- **`wants`** is the layer's contextual reason, pushed with `set_wants(bool)`.
  The layer never decides its visibility itself.
- **Hovered** comes from the node's `hover_changed` payload (seeded from
  `is_mouse_hovered()`); `hover_counts` says whether hover shows this readout.
- **Listens to** the policy's `changed`, the node's `hover_changed`,
  `sensed_changed` and `tree_entered`, and the graph's
  `readout_policy_changed` (dropping the old policy, binding the new). A node
  in no graph reads all-`AUTO`; one that enters a graph later rebinds.
- **Output.** Fades the layer's `modulate.a` through the layer's `TweenClock`
  (`fade_in` / `fade_out`; defaults `DEFAULT_FADE_IN` 0.12 s and
  `DEFAULT_FADE_OUT` 0.45 s, tentative — a layer passes its own `@export`s)
  and emits `shown_changed(shown)` once per real flip. Construction snaps the
  alpha and emits nothing; read `is_shown()` for the starting state. A layer
  outside the tree snaps instead of tweening.

## The readouts

| id | layer | auto rule (`wants`) | hover counts |
|---|---|---|---|
| `health_bar` | `skill_node/health_bar.gd`, authored once in `skill_node/health_bar.tscn` (every host instances it) | damaged (`hp < max`); no pool (unallocated) → hidden in every mode | yes |
| `status_blips` | the `StatusOverlay` inside the health bar (own gate, fades the overlay alone) | always — it rides the bar, so `OFF` alone takes it off a shown bar | — |
| `hp_numbers` | `current / max` drawn by `%HpNumbers` (`skill_node/hp_numbers.gd`), a child authored in `health_bar.tscn`; shows only while the bar does (`ON` with `health_bar` `OFF` shows nothing); integers round up, current never above max | `health_bar` forced `ON`, or a damaged bar with `HealthBar.numbers_when_damaged` | yes |
| `terrain_bars` | `skill_node/terrain_bars.gd` (fades 0.15 / 0.4 s) | shortly after any terrain change (`terrain_changed`, `flash_hold_s` past the last) | yes |
| `catalyst` | `StatusOverlay`, `layer = CATALYST` (`Visuals/CatalystLayer`) | crystals present or a conversion pulse running | no |
| `core_health_bar` | `skill_node/core_health_bar.gd` | this node is its owner's core and a pool is bound | no |
| `shot_pips` | `skill_node/shots_pips.gd` | a ranged plan is armed and this node is one of its leaves; `ON` shows the unlit row of `max_shots_per_leaf` | no |
| `element_gain` | `ElementGainPips` (`skill_node/readouts/element_gain_pips.gd` / `.tscn`), instanced by `SkillNode` the first time a node is a core; beside the core, one line an element, one pip a point gained a turn, a small "+" past `max_pips_per_element` (with `number_past_max`, as on the hero card, one pip and the number instead) | this node is its owner's core and a board is bound; no gain above 0 → hidden in every mode. Never the bank: it is its holder's secret (`docs/design/info_gating.md`), an ally's too | no |

The pips scene has a second host: with no node attached (the hero card) it
builds no gate and draws while a board is bound, laid out by its container.
`SkillNode` loads the scene on first use, never by `preload`: the elements'
references lead back to `graph/edge.tscn`, and the cycle breaks that scene.

Every layer above shows through its own `ReadoutGate`. A bench that
forces a readout sets it `ON` on its graph's policy (the terrain tab's pin
toggle, the status bench); there is no per-node pin.

### The tooltip's members

The fan reads the same policy, one id per member, under its own rule rather
than a `ReadoutGate` (docs/domain/tooltip-fan.md § "Two-tier gate"). The ids
live on `TooltipFan.READOUT_IDS`, not in `ON_NODE_IDS`.

| id | member | auto rule | `ON` |
|---|---|---|---|
| `tooltip.Roots` | modifier + allocation slabs | on hover | on hover, sticks after unhover |
| `tooltip.<Unit>` (`IdChip`, `NodeStats`, `Addons`, `Owner`, `Core`, `ProcgenDebug`, `EffectReadout`) | that `fan.tscn` unit | hover + Shift, with content | on hover without Shift, with content; sticks |
