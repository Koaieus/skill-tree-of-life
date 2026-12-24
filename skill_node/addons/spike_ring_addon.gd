@tool
class_name SpikeRingAddon
extends SkillNodeAddon

## [b]The real addon is the scene[/b], [code]spike_ring_addon.tscn[/code]: the
## authored [code]local_modifiers[/code], icon and its [SpikeRingVisual] child
## live there. This script only adds the tooltip.
##
## Offensive sharpness: contributes to the carrier's node-local `blade_damage`
## stat via the base class's authored `local_modifiers` array (see the
## addon's .tscn). Both blade-build paths read per-vertex damage via
## SkillNode.get_local_value(&"blade_damage"), which merges this node-local
## modifier with the owner's board — so a swept spiked node deals
## base + spike, and preview matches commit. The same `blade_damage` sizes the
## burst drawn when a vertex pops on this node ([method SkillNode.get_spike_power]);
## the ring itself pops nothing. See
## docs/design/skill_node_addons.md.


# ─── Tooltip ───────────────────────────────────────────────────────────────

func get_tooltip_title() -> String:
	return "Spikes"

