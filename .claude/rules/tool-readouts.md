---
description: Tool-script readouts — no saved write from live state in the edited scene; the gate owns show/hide
paths:
  - "skill_node/**"
  - "ui/status_overlay/**"
---

# Tool-script readouts write nothing in the edited scene

A tool-script readout (HealthBar, CoreHealthBar, ShotsPips, ElementGainPips, TerrainBars,
StatusOverlay, a sandbox tab's ReadoutMenu) makes no saved write from live
state while it is part of the scene open for editing. It may still draw. The
one spelling of that question is `Node.is_part_of_edited_scene()`; it is false
inside live sandbox tabs, which must keep running. Show/hide belongs to
`ReadoutGate`: hide is alpha 0 and "nothing to show" is the gate's
`set_has_content(false)`, so HealthBar and ShotsPips never hide via `visible`;
any `visible` write left (ShotsPips' one-time live show, StatusOverlay's
content flag) sits behind the edited-scene question.

**Why:** the editor stores whatever a tool script wrote into the `.tscn` on
save: a `visible`, a gate's alpha, a duplicated fill StyleBox, an inline pip
texture. The next save of any host scene then carries runtime state as
authored data. `Engine.is_editor_hint()` cannot be the guard, because it also
strands live tabs (`docs/domain/sandbox-framework.md`).

**How to apply:** guard each write site that touches a stored property
(`modulate`, `visible`, `texture`, `region_*`, `self_modulate`, a theme
override) with the edited-scene question, or route it through the gate, which
already skips. Values SkillNode's preview pushes into a leaf part's exports (the pip
`position`) are deterministic and stay stored by design; the composite's look
rides an unsaved `driven_look` (`docs/domain/skillnode-visuals.md`). To prove a change, re-save the host scenes with the resave probe of
`mise run editor:probe` (`.claude/skills/editor-probe/SKILL.md`), before and
after, then diff `scenes.diff`.
