@tool
class_name EdgeGoOff
extends GoOff

## The edge [GoOff] (Lightning's Shocked): a node that goes off arcs to every
## node within L hops over the whole graph, the centre excluded, allocated or
## not (ADR 0084 §7), L read off the node's post-land Charge on the ladder
## `count > L^exp × T` ([method level_of]). The node voids
## [member GoOff.void_floor] and pays 1 per reached node within its own level;
## on the default every reached node takes +1 Charge
## ([member GoOffResult.effect]), combined reach included (ADR 0098);
## a node at hop depth d ≥ 2 names the depth − 1 nodes it hangs behind
## ([member GoOffResult.Reach.ring]). No own damage. The gather owns the rest
## (chains, the once-per-node set, the generations, the centre landing).

enum SpentChargeGoesTo { REACHED_NODE, VOID }

## The ladder's exponent: level L at count > L^exp × T (the owner's L²).
## Tentative knob. Editor feedback: the sandbox host's blast tab.
@export_range(1, 4) var ladder_exponent := 2
## A ceiling on the level read from the node's own count (a level a caller
## adds is the caller's). Tentative knob; the cap k × T already bounds it.
@export_range(1, 6) var max_level := 3
## Whether the effect lands: +1 Charge on every node the arc reaches (the
## owner's default: a discharge is charged, ADR 0097 §3, ADR 0098) or none.
## The cost is voided either way.
@export_enum("Reached node", "Void") var spent_charge_goes_to: int = SpentChargeGoesTo.REACHED_NODE


## The arc's level off [param read]: the highest L ≤ [member max_level] with
## Charge > L^[member ladder_exponent] × T; 0 when Charge ≤ T (inert). A
## T of 0 reads every stack as past it, capped by [member max_level].
func level_of(read: TerrainRead) -> int:
	if read == null or read.charge <= read.threshold:
		return 0
	var level := 1
	while level < max_level and read.charge > _power(level + 1) * read.threshold:
		level += 1
	return level


## The level a cast's Lightning shape of [param points] buys (ADR 0084 §1):
## level N costs 1 + 2 + … + N, so the largest N with N(N + 1)/2 ≤ points
## (1 / 3 / 6 / 10 points → 1 / 2 / 3 / 4). Pure; no knob (the owner's rule).
static func level_for_points(points: int) -> int:
	var level := 0
	while (level + 1) * (level + 2) <= 2 * points:
		level += 1
	return level


## The points [param level] of a cast's Lightning shape costs, N(N + 1)/2
## (1 / 2 / 3 / 4 → 1 / 3 / 6 / 10): the fewest points
## [method level_for_points] reads back as that level. 0 at level 0 and below.
static func points_for_level(level: int) -> int:
	@warning_ignore("integer_division")
	return level * (level + 1) / 2 if level > 0 else 0


## [param base] ^ [member ladder_exponent], in integers.
func _power(base: int) -> int:
	var out := 1
	for _i in ladder_exponent:
		out *= base
	return out


func fire(node: SkillNode, read: TerrainRead) -> GoOffResult:
	return fire_level_in(null, node, read, [])


func fire_with(world: CombatWorld, node: SkillNode, read: TerrainRead, sources: Array[GoOffSource]) -> GoOffResult:
	return fire_level_in(world, node, read, sources)


## One incoming party's level: a copy's [method level_of] its read, a shape's
## [method level_for_points] its points; 0 for none.
func level_from(source: GoOffSource) -> int:
	if source == null:
		return 0
	if source.read != null:
		return level_of(source.read)
	return level_for_points(source.points) if source.is_shape() else 0


## The arc at the read's own level M plus N, the levels of every incoming
## party of [param sources] added up ([method level_from], ADR 0084 §3, §4;
## ADR 0098): one go-off reaching every node within M + N hops of
## [param node] (never [code]read.node[/code]: a blade copy's read names
## none). Each primed party pays its solo cost: the node
## [member GoOff.void_floor] nodeless plus 1 per node within M hops; the first
## copy with a payer its floor plus 1 per node within its own level's hops
## ([member GoOffResult.incoming_cost]); a shape pays nothing. While a party is
## primed every reached node takes +1 Charge on the default, combined reach
## included; shapes on an unprimed node only reach. [param read] null is
## an unprimed node. The reach is the global mirror's one BFS
## ([method GraphMirror.nodes_within]). [member GoOffResult.power] names
## M + N, the hops its [BlastMark] draws.
func fire_level_in(_world: CombatWorld, node: SkillNode, read: TerrainRead, sources: Array[GoOffSource]) -> GoOffResult:
	var out := GoOffResult.new()
	out.share = share
	var own := level_of(read)
	var incoming := 0
	var copy_primed := false
	var payer_level := 0
	for s in sources:
		var theirs := level_from(s)
		if theirs <= 0:
			continue
		incoming += theirs
		if s.read == null:
			continue
		copy_primed = true
		if payer_level == 0 and s.pays():
			payer_level = theirs
	var level := own + incoming
	if node == null or level <= 0:
		return out
	var graph := node.get_graph()
	if graph == null or graph.navigator == null:
		return out
	var copy_pays := payer_level > 0
	var lands := (own > 0 or copy_primed) and spent_charge_goes_to == SpentChargeGoesTo.REACHED_NODE
	out.power = level
	var mirror: GraphMirror = graph.navigator
	var depth := mirror.nodes_within(node, level)
	var by_depth: Array = []
	for n: SkillNode in depth:
		if n != null and n != node:
			by_depth.append(n)
	# Ties break on stable_id, the same on host and peer (an instance id is
	# not): the reach order is the copies' landing order.
	by_depth.sort_custom(func(a: SkillNode, b: SkillNode) -> bool:
		return depth[a] < depth[b] if depth[a] != depth[b] else a.stable_id < b.stable_id)
	for n: SkillNode in by_depth:
		var d: int = depth[n]
		var reach := GoOffResult.Reach.new(n, d)
		if d >= 2:
			for nb in mirror.neighbours_of(n):
				if depth.get(nb, -1) == d - 1:
					reach.ring.append(nb)
		out.reached.append(reach)
		if d <= own:
			out.cost[n] = 1
		if copy_pays and d <= payer_level:
			out.incoming_at[n] = 1
		if lands:
			out.effect[n] = 1
	if own > 0:
		out.nodeless_cost = floor_for(not out.reached.is_empty())
	if copy_pays:
		out.incoming_cost = floor_for(not out.reached.is_empty()) + out.incoming_at.size()
	return out
