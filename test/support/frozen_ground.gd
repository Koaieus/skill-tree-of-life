class_name FrozenGround
extends RefCounted

## Test fixture: makes a node Frozen on the live world — Ice's Frozen band, its
## Cold at its terrain threshold T plus an excess — so a blade vertex contact
## on it lands and then pops the vertex (`BladePopResolver.LiveGate.snap`).
## The same arrangement `test/unit/attack/test_blade_frozen.gd` builds inline.


## Sets [param node]'s Cold to its T + [param excess] (Frozen when excess ≥ 1).
## The default excess outlasts a plain contact's terrain riders. A vertex at
## least as heavy as the node shatters the ice on touch, and the node pops
## nothing after it — the pivot included, which is never popped itself.
static func freeze(node: SkillNode, excess := 3) -> void:
	var c := CombatWorld.live().combat_for(node)
	var fire := ElementRoster.shared().by_id(&"fire")
	c.add_terrain(fire, -(c.terrain_threshold() + excess) - c.terrain_t())
	assert(BladePopResolver.LiveGate.is_frozen(c, node), "FrozenGround: %s did not freeze" % node.name)


## Brings [param node]'s terrain back to neutral, so a contact on it pops nothing.
static func thaw(node: SkillNode) -> void:
	var c := CombatWorld.live().combat_for(node)
	c.add_terrain(ElementRoster.shared().by_id(&"fire"), -c.terrain_t())
	assert(not BladePopResolver.LiveGate.is_frozen(c, node), "FrozenGround: %s did not thaw" % node.name)
