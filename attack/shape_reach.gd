class_name ShapeReach
extends RefCounted

## What a shape of some element and points reaches around one node, for an
## aim-time drawing: a cast's shape at each seed ([MagicAttackPlan]), a volley's
## reach at its target ([RangedAttackPlan]). Sized by the pure functions the
## gather reads, so the drawing and the landing cannot drift: Fire's
## [method DiscGoOff.shape_disc_radius] as [member ring], Lightning's
## [method EdgeGoOff.level_for_points] hops on the graph's global mirror as
## [member nodes].
##
## The shape alone: never its sum with a primed centre (the riders that tip one
## land with the hit). And geometry alone: who may be landed on and who is seen
## are the caller's to ask, live.

## The element whose shape this is; null for an empty reach.
var element: Element = null
## A Fire shape's disc, or null.
var ring: RangeVisual.Ring = null
## A Lightning shape's hop ball, the centre excluded; empty for any other.
var nodes: Dictionary[SkillNode, bool] = {}


## The reach of [param points] of [param e] around [param centre]. Empty for no
## points, no centre, or an element whose bands take no shape.
static func of(e: Element, points: int, centre: SkillNode) -> ShapeReach:
	var out := ShapeReach.new()
	var band := HitGather.shape_band(e)
	if band == null or points <= 0 or centre == null:
		return out
	if band.go_off is DiscGoOff:
		var radius := (band.go_off as DiscGoOff).shape_disc_radius(
				e.shape_power(points), 0.0, centre.radius)
		out.ring = RangeVisual.Ring.new(centre.global_position, radius)
	elif band.go_off is EdgeGoOff:
		var graph := centre.get_graph()
		if graph != null and graph.navigator != null:
			for n: SkillNode in graph.navigator.nodes_within(centre, EdgeGoOff.level_for_points(points)):
				if n != null and n != centre:
					out.nodes[n] = true
	return out
