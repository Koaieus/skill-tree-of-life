# Sandbox live-tab reusable components

Reusable pieces for `SandboxLiveTab` panels (`addons/sandbox_host/`). Tab/host
structure is in [sandbox-framework.md](sandbox-framework.md).

## The base chrome

Every live tab is a one-node inherited scene of `sandbox_live_tab.tscn`:

```
Layout(VBox)
├── Toolbar        (breadcrumb + %ReadoutMenu + reload)
└── Split (HSplitContainer)
    ├── Sidebar    (%Sidebar, VBox, visible = false by default)
    └── PanelHost  (%PanelHost)
```

The split lives in the **base**, not an inherited scene: `%PanelHost` is an
inherited node and an inherited scene cannot reparent it into a new split. A leaf
tab opts into the sidebar by flipping `%Sidebar.visible = true` (an always-legal
inherited-node override) and dropping a component in; collapsed, the tab is
single-column. The panel is baked as a scenic child of `%PanelHost` in each tab's
own `.tscn`, and `_mount_panel()` adopts it (no DI export). Swapping a tab's
panel for a WIP variant is one `instance=ExtResource(...)` edit on that node; there
is no in-tab switcher. Panels bundle their own controls, so the base has no
tab-level controls row.

## Board readouts — the tab's `readout_policy` and `SandboxReadoutMenu`

Which node readouts a sandbox board shows (bars, blips, each tooltip unit) is
that board's `ReadoutPolicy` (docs/domain/node-readouts.md), and **the tab is
its one writer**; panels never see it.

- **Authored default.** `SandboxLiveTab.readout_policy` (`@export`, null = every
  id AUTO) is a `ReadoutPolicy` sub-resource on the tab scene, edited in the
  inspector. It is never written at runtime: at `_ready` the tab copies it into
  a live policy (`get_live_readout_policy()`), so Reload — which rebuilds the tab
  from its `.tscn` — brings the authored modes back. Nothing is persisted.
- **Every board gets it.** The live policy is assigned to every `Graph` under
  `%PanelHost`: those there at `_ready` and any that enter later
  (`SceneTree.node_added`; panels rebuild boards on reset). The assignment fires
  `Graph.readout_policy_changed`, so gates and fans already alive rebind.
- **`SandboxReadoutMenu`** (`components/readout_menu.{gd,tscn}`, `@tool`,
  tab-agnostic), the base toolbar's `%ReadoutMenu`: a "Readouts" button opening
  one row per `ReadoutPolicy.ON_NODE_IDS` + `TooltipFan.READOUT_IDS` with an
  off / auto / on choice, plus the presets "Game" (every id AUTO) and "All on".
  It edits the live policy; everything reacts through the policy's `changed`.
  Hidden until a `Graph` is found under `%PanelHost`.
- **Authored today:** Melee, Spell — the tooltip rows (Roots, NodeStats,
  EffectReadout ON; the rest OFF: an editor tab has no Shift, and owner/core
  stats mean nothing there); Ranged — those plus `health_bar`, `terrain_bars`
  ON; Terrain — both bars ON; Status — `health_bar` ON. Other tabs author none
  and run like the game.

## `DirectoryCardList`

`components/directory_card_list.{gd,tscn}` — a `@tool` `ScrollContainer` with no tab
knowledge. It scans `directory` (`@export_dir`; optionally `recursive`) for
`extensions` (suffix match, default `[".tres"]`) and renders one radio-toggle
`Button` card per entry (a `ButtonGroup`). It emits `selected(path)` and
`selected_resource(res)`; `entries()` lists the current paths and
`select_path(path)` presses one programmatically.

`SandboxLiveTab._wire_sidebar` connects `selected_resource` of any `%Sidebar` child
that has the signal to `load_object`, so a tab needs no wiring code. Consumers:
`addons/sandbox_host/tabs/12_spell_tab.tscn` (`res://attack/spell/defs`) and `addons/sandbox_host/tabs/35_procgen_tab.tscn`
(`res://procgen/presets`). Tested by `test/unit/test_directory_card_list.gd`.

## `SandboxTooltipFanMount` — the real hover tooltip in a tab's world

`addons/sandbox_host/components/tooltip_fan_mount.{gd,tscn}`. A tab whose world
is a graph in a SubViewport instances the mount in its panel scene, calls
`mount(<any node inside the world SubViewport>, graph)` once the world exists
(again after every rebuild — it retires the old fan), and
`attach_motion(<the SubViewportContainer>, <the panel's own hit-test>)`. The
hit-test is `func(local_pos: Vector2) -> SkillNode` (null = empty space), the
same one the tab already uses for clicks. `hover`/`unhover` also call `SkillNode.set_pointer_hover` on the node, so its health bar, terrain bars and ring react as in the game (physics picking stays off).

Three things differ from the HUD's fan:

- **Screen-space layer.** The fan anchors at the node's canvas position, so it
  sits in a `CanvasLayer` inside the world viewport — the nodes' viewport, not
  their camera.
- **Driven, not subscribed.** `TooltipFan.listen_to_events = false`; the mount
  calls `show_for` / `hide_fan`. `Events.skill_node_hovered` is global, and
  every live tab shares the tree: a subscribed fan would pop in every tab.
  Editor-embedded tabs also never get `mouse_entered` (physics picking is off,
  and `SkillNode` only emits hover at runtime), so the motion hit-test is the
  only hover source anyway.
- **Which units show is the board's policy**, written by the tab (above), never
  by the mount. A unit ON shows without Shift (an editor tab has no key intent)
  and keeps the fan on its subject after the pointer leaves.
- **Code can set the subject.** `hover(node)` is public; `is_pointer_over_node()`
  reads only the pointer's own hit-test, never a code-driven hover. The Ranged
  panel uses both: after a volley, with the pointer off the nodes, the target
  becomes the subject, so what landed shows unhovered.

The Status tab does NOT use it: it pins one node's fan open permanently
(`status_bench.gd`) rather than following the pointer.

Tested by `test/unit/test_tooltip_fan_mount.gd`; consumers are the arrow-gallery, spell-playground and melee-sandbox panels.
