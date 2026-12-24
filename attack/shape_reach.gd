class_name ShapeReach
extends RefCounted

## What a shape of some element and points reaches around one node, for a
## drawing at the aim or in flight: a cast's shape at each seed ([MagicAttackPlan]), a volley's
## reach at its target ([RangedAttackPlan]), a swing's at each node its
## prediction lands a contact on ([MeleeAttackPlan]). Sized by the pure functions the
## gather reads, so the drawing and the landing cannot drift: Fire's
## [method DiscGoOff.shape_disc_radius] as [member ring] and what
## [method DiscGoOff.within] finds inside it as [member nodes], Lightning's
## [method EdgeGoOff.level_for_points] hops on the graph's global mirror as
## [member nodes]. [member element] says whose shape it is, for a drawer's tint.
##
## The shape alone: never its sum with a primed centre (the riders that tip one
## land with the hit). And geometry alone: who may be landed on and who is seen
## are the caller's to ask, live.

## The element whose shape this is; null for an empty reach.
var element: Element = null
## A Fire shape's disc, carrying the element's identity; null for any other.
var ring: RangeVisual.Ring = null
## What the shape takes in, the centre excluded: the nodes a Fire shape's disc
## touches, a Lightning shape's hop ball.
var nodes: Dictionary[SkillNode, bool] = {}


## The reach of [param points] of [param e] around [param centre]. Empty for no
## points, no centre, or an element whose bands take no shape.
static func of(e: Element, points: int, centre: SkillNode) -> ShapeReach:
	var out := ShapeReach.new()
	var band := HitGather.shape_band(e)
	if band == null or points <= 0 or centre == null:
		return out
	out.element = e
	if band.go_off is DiscGoOff:
		var disc := band.go_off as DiscGoOff
		var radius := disc.shape_disc_radius(e.shape_power(points), 0.0, centre.radius)
		out.ring = RangeVisual.Ring.new(centre.global_position, radius, e.identity)
		for n in disc.within(centre, radius):
			out.nodes[n] = true
	elif band.go_off is EdgeGoOff:
		var graph := centre.get_graph()
		if graph != null and graph.navigator != null:
			for n: SkillNode in graph.navigator.nodes_within(centre, EdgeGoOff.level_for_points(points)):
				if n != null and n != centre:
					out.nodes[n] = true
	return out
