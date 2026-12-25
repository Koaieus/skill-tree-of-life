@tool
class_name VisionSystem
extends Node

## Computes per-frame visibility + sensor reach over the graph from one or more
## viewer entities. Pure data: no rendering. Gates input (toggles
## [member SkillNode.input_pickable]) and feeds FogOverlay via [method
## get_vision_sources]; the geometry rule lives in [VisionCircles], shared with
## [AiRecon]. Removing the node disables the system; empty [member viewers]
## follows [member empty_mode]. See docs/domain/vision-system.md.

enum EmptyMode {
	OFF,            ## All nodes considered visible. The "off switch".
	DARKNESS,       ## Nothing visible. Pure fog.
	ALL_ENTITIES,   ## Use every Entity in group("entities") as a viewer.
}

## Logical visibility change — fires on _recompute (allocation, stat
## change, empty-mode toggle). Drives input_pickable + render-mode hide.
signal visibility_changed

## Per-frame render tick — fires while any circle is animating toward its
## target radius. FogOverlay re-uploads uniforms on each tick.
signal vision_render_tick

@export var graph: Graph
@export var allocation_system: AllocationSystem
## The off switch (#1006, ADR 0026). Off, the system is the "no fog"
## null object: every node reads visible AND sensed, the fog overlay is not
## drawn, and no circles are offered to the renderers — what a self-driven
## showcase or a `_setup_level` test asks for when it wants every node in
## view regardless of owned-subgraph vision. Distinct from
## [constant EmptyMode.OFF], which only says what an EMPTY viewer list means.
@export var enabled: bool = true:
	set(value):
		if enabled == value:
			return
		enabled = value
		if is_inside_tree():
			_request_recompute()
@export var viewers: Array[Entity] = []:
	set(value):
		viewers = value
		if is_inside_tree():
			_rebind_viewers()
			_request_recompute()
@export var empty_mode: EmptyMode = EmptyMode.OFF:
	set(value):
		empty_mode = value
		if is_inside_tree():
			_rebind_viewers()
			_request_recompute()
## Lerp rate for circle radius animation. Higher = snappier. ~8 gives a
## ~90ms 90%-complete fade; 0 disables animation (instant snap).
@export_range(0.0, 30.0, 0.1) var ease_rate: float = 8.0
## The def whose rows draw scout discs: a node holding a row of it
## keyed by a viewer's camp lends that camp a disc of
## [method ScoutStatus.radius_for] at the row's power. Lifetime is the row's —
## it decays on the host's owner's turn end like any node status. Exported so
## a test or a level can swap the def.
@export var scouted_def: ScoutStatus = preload("res://effects/status/scouted.tres")
## Whether a sensed-only node is open to input (hover, click, spell target).
## Raised while the Scout armed level ([ScoutMode], its one writer) has a scout
## arrow to fire; off, `input_pickable` tracks visibility alone.
@export var pick_sensed: bool = false:
	set(value):
		if pick_sensed == value:
			return
		pick_sensed = value
		if is_inside_tree():
			_request_recompute()

# Sub-pixel cleanup threshold. Retreating circles snap to 0 once they get
# within this radius. Not exposed because the snap-to-target at < 0.5
# already makes this effectively invisible to gameplay tuning.
const _RETIRE_RADIUS := 1.0

# Per-viewer Stat connections (entity-side vision/sensor) and per-node
# Node-board stat subscriptions (node-side vision overrides via addons). Rebuilt
# eagerly on every recompute — cheap, no leak from stale owners.
const _LOCAL_STAT_IDS: Array[StringName] = [&"vision_range", &"sensor_range"]

var _bound_entity_stats: Array[Stat] = []
var _bound_local_stats: Array[Stat] = []
## The owned nodes' boards watched for a LATE mint of `vision_range` /
## `sensor_range` (#873): a node-local stat is sparse — it exists only once a
## local modifier lands on it — so a rebind can't subscribe to one that is
## not there yet. `StatBoard.stat_created` is the documented hook for exactly
## that; without it a Blindness landing between two allocation events would
## never re-evaluate the fog.
var _bound_local_boards: Array[StatBoard] = []

var _visible: Dictionary = {}   # SkillNode → true (logical)
var _sensed: Dictionary = {}    # SkillNode → true (logical)
## The nodes that drew a scout disc at the last recompute — so a row that
## just decayed away still triggers the recompute that retires its disc.
var _scout_nodes: Dictionary[SkillNode, bool] = {}
## The nodes that drew a BURNING disc at the last recompute — so a Heat write
## that takes a node out of Burning still triggers the recompute that retires
## its light.
var _lit_nodes: Dictionary[SkillNode, bool] = {}
# Per-source animation state. SkillNode → { radius: float, target: float }.
# `radius` is the rendered radius (lerped); `target` is the logical
# vision_range. Entries with target=0 retreat to 0 then get dropped.
var _circles: Dictionary = {}


func _ready() -> void:
	# Signal wiring is runtime-only — allocation/graph mutate only at play
	# time. In editor we still recompute on _ready so the fog repaints
	# whenever the scene is reloaded; setters drive subsequent updates.
	if not Engine.is_editor_hint():
		if allocation_system != null:
			allocation_system.allocated.connect(_on_allocation_changed.unbind(3))
			allocation_system.deallocated.connect(_on_allocation_changed.unbind(2))
			allocation_system.force_deallocated.connect(_on_allocation_changed.unbind(2))
		if graph != null:
			graph.node_added.connect(_on_allocation_changed.unbind(1))
			graph.node_removed.connect(_on_allocation_changed.unbind(1))
			graph.node_added.connect(_watch_statuses)
			for n in graph.get_skill_nodes():
				_watch_statuses(n)
	_rebind_viewers()
	_recompute.call_deferred()


func is_visible(node: SkillNode) -> bool:
	return not enabled or _visible.has(node)


func is_sensed(node: SkillNode) -> bool:
	return not enabled or _sensed.has(node)


## For renderers. Each entry: { pos: Vector2 (world), radius: float,
## motion: float (0..1) }. `radius` is the rendered (animated) radius,
## not the logical target — stale entries from deallocated sources stay
## until their fade completes. `motion` is non-zero while the circle is
## still moving toward target, used by the shader for frontier glow.
func get_vision_sources() -> Array:
	var out: Array = []
	if not enabled:
		return out
	for k in _circles:
		if not is_instance_valid(k):
			continue
		var e: Dictionary = _circles[k]
		if e.radius <= 0.0:
			continue
		out.append({
			"pos": (k as SkillNode).global_position,
			"radius": e.radius,
			"motion": e.get("motion", 0.0),
		})
	return out


## Whether the FogOverlay should be drawn at all. False when the system
## is in its inert "all visible" state — saves a fullscreen fragment pass
## and avoids the shader's "zero circles → fully dark" default kicking in
## as a confusing artifact.
func should_render_fog() -> bool:
	if not enabled:
		return false
	if not viewers.is_empty():
		return true
	return empty_mode != EmptyMode.OFF


## Entities currently treated as viewers given the explicit list and the
## empty-mode policy. Empty list + ALL_ENTITIES → group sweep.
func _effective_viewers() -> Array[Entity]:
	if viewers != null and not viewers.is_empty():
		var out: Array[Entity] = []
		for v in viewers:
			if v != null:
				out.append(v)
		return out
	if is_inside_tree() and empty_mode == EmptyMode.ALL_ENTITIES:
		var out: Array[Entity] = []
		for n in get_tree().get_nodes_in_group(&"entities"):
			if n is Entity:
				out.append(n)
		return out
	return []


func _on_allocation_changed() -> void:
	_rebind_viewers()
	_request_recompute()


## Coalesces multiple `value_changed` cascades into one frame's recompute.
## Allocating a single node fires ~3 modifier-add → stat value_changed →
## (here) recompute requests. Without debouncing, each click triggered N
## synchronous recomputes, each O(graph × owned_count). With debouncing,
## the whole burst lands as one recompute on the next idle.
var _recompute_deferred := DeferredOnce.new(_recompute)


func _request_recompute() -> void:
	_recompute_deferred.request()


func _rebind_viewers() -> void:
	for s in _bound_entity_stats:
		if is_instance_valid(s) and s.value_changed.is_connected(_request_recompute):
			s.value_changed.disconnect(_request_recompute)
	_bound_entity_stats.clear()
	for v in _effective_viewers():
		if v.stat_board == null:
			continue
		_bind_entity_stat(v.stat_board.get_stat(&"vision_range"))
		_bind_entity_stat(v.stat_board.get_stat(&"sensor_range"))


func _bind_entity_stat(s: Stat) -> void:
	if s == null:
		return
	if not s.value_changed.is_connected(_request_recompute):
		s.value_changed.connect(_request_recompute)
	_bound_entity_stats.append(s)


func _rebind_local_stats(owner_nodes: Array) -> void:
	for ls in _bound_local_stats:
		if is_instance_valid(ls) and ls.value_changed.is_connected(_request_recompute):
			ls.value_changed.disconnect(_request_recompute)
	_bound_local_stats.clear()
	for b in _bound_local_boards:
		if is_instance_valid(b) and b.stat_created.is_connected(_on_local_stat_created):
			b.stat_created.disconnect(_on_local_stat_created)
	_bound_local_boards.clear()
	for n in owner_nodes:
		var sn := n as SkillNode
		if sn.node_board == null:
			continue
		if not sn.node_board.stat_created.is_connected(_on_local_stat_created):
			sn.node_board.stat_created.connect(_on_local_stat_created)
			_bound_local_boards.append(sn.node_board)
		for stat_id in _LOCAL_STAT_IDS:
			var ls := sn.node_board.get_stat(stat_id)
			if ls != null:
				_bind_local_stat(ls)


func _bind_local_stat(ls: Stat) -> void:
	if not ls.value_changed.is_connected(_request_recompute):
		ls.value_changed.connect(_request_recompute)
	_bound_local_stats.append(ls)


## A watched owned node just minted a local stat — if it is one of ours, bind
## it and re-evaluate: the mint itself is the first value change.
func _on_local_stat_created(id: StringName, stat: Stat) -> void:
	if id not in _LOCAL_STAT_IDS:
		return
	_bind_local_stat(stat)
	_request_recompute()


## Scout rows live on the nodes, so their changes arrive per node: each node's
## own [signal SkillNode.statuses_changed] (fired on apply, tick and removal,
## live and on a peer's replay alike) rather than a new bus fact. The handler
## filters, so a poison tick elsewhere never recomputes the fog.
func _watch_statuses(node: SkillNode) -> void:
	if node == null:
		return
	var cb := _on_node_statuses_changed.bind(node)
	if not node.statuses_changed.is_connected(cb):
		node.statuses_changed.connect(cb)
	var tcb := _on_node_terrain_changed.bind(node)
	if not node.terrain_changed.is_connected(tcb):
		node.terrain_changed.connect(tcb)


func _on_node_statuses_changed(node: SkillNode) -> void:
	var camps := _camps_of(_effective_viewers())
	if _scout_nodes.has(node) or _scout_power(node, camps) > 0 \
			or node.scouted_by_other != _is_scouted_by_other(node, camps):
		_request_recompute()


## A Burning light moves with the excess, not only on a band crossing, so the
## watch is [signal SkillNode.terrain_changed] (live only: a shadow write never
## fires it). Filtered: only a node lit now or at the last recompute asks.
func _on_node_terrain_changed(node: SkillNode) -> void:
	if _lit_nodes.has(node) or _burning_radius(node, TerrainSettle.element_on(Terrain.Axis.HEAT)) > 0.0:
		_request_recompute()


## [param node]'s Burning light radius: [method DiscGoOff.disc_radius] (Fire's
## disc, `bands[0].go_off`) of its excess (Heat − T, the overflow included)
## off its own radius, when its [param fire] band has
## [member ElementBand.light]; 0 otherwise. Called, never a copy of the formula.
static func _burning_radius(node: SkillNode, fire: Element) -> float:
	if fire == null or fire.bands.is_empty() or node == null:
		return 0.0
	var c := node.get_combat()
	if c == null or c.terrain_t() <= 0:
		return 0.0
	var band := c.terrain_band(fire)
	if band == null or not band.light:
		return 0.0
	var disc := fire.bands[0].go_off as DiscGoOff
	if disc == null:
		return 0.0
	return disc.disc_radius(Terrain.excess(c.terrain_count(fire), c.terrain_threshold()), node.radius)


## Whether [param e] sits in the local viewer's camp — the one question a
## view-only layer ([LanternLayer]) asks. Null is never in it.
func is_viewer_camp(e: Entity) -> bool:
	if e == null:
		return false
	return _camps_of(_effective_viewers()).has(e.faction.id if e.faction != null else &"")


## The camps ([member Faction.id], `&""` none) of [param viewers] — the keys
## their scout rows are grouped under.
static func _camps_of(viewers: Array[Entity]) -> Array[StringName]:
	var out: Array[StringName] = []
	for v in viewers:
		var camp: StringName = v.faction.id if v != null and v.faction != null else &""
		if not out.has(camp):
			out.append(camp)
	return out


## The strongest [member scouted_def] row on [param node] keyed by any of
## [param camps], 0 when none.
func _scout_power(node: SkillNode, camps: Array[StringName]) -> int:
	if scouted_def == null or node == null or camps.is_empty():
		return 0
	var best := 0
	for row in node.get_combat().get_statuses():
		if row.def == scouted_def and row.key in camps:
			best = maxi(best, row.power)
	return best


## Whether [param node] belongs to the local viewer's camp and hosts a
## [member scouted_def] row of a camp outside [param camps] (the viewers' own,
## [method _camps_of]) — the scouted side's mark,
## [member SkillNode.scouted_by_other]. Presence only: no camp, no count. The
## rows are asked first: they are rare, and [method is_viewer_camp] gathers
## the viewers.
func _is_scouted_by_other(node: SkillNode, camps: Array[StringName]) -> bool:
	if not enabled or scouted_def == null or node == null or node.owned_by == null:
		return false
	for row in node.get_combat().get_statuses():
		if row.def == scouted_def and row.key not in camps:
			return is_viewer_camp(node.owned_by)
	return false


## Every disc of sight [param viewers] hold, gathered fresh: no cached or
## eased state is read. This is the one gathering path — [method _recompute]
## builds both its visibility index and its fog targets from it.
##
## Order is load-bearing for nothing but determinism: OWNED first, viewer by
## viewer in [param viewers] order, each in graph order; then SCOUT, one per
## node carrying a mark any of [param viewers] holds (the max across them);
## then BURNING, one per node whose Fire band lights, the same for every viewer.
func sources_for(viewers: Array[Entity]) -> Array[VisionSource]:
	var out: Array[VisionSource] = []
	if graph == null or viewers.is_empty():
		return out
	var owned_per_viewer: Dictionary = {}
	var camps := _camps_of(viewers)
	var scouted: Array[VisionSource] = []
	var lit: Array[VisionSource] = []
	var fire := TerrainSettle.element_on(Terrain.Axis.HEAT)
	for n in graph.get_skill_nodes():
		var power := _scout_power(n, camps)
		if power > 0:
			var r := scouted_def.radius_for(n, power)
			if r > 0.0:
				scouted.append(VisionSource.new(n, r, VisionSource.Kind.SCOUT))
		var light := _burning_radius(n, fire)
		if light > 0.0:
			lit.append(VisionSource.new(n, light, VisionSource.Kind.BURNING))
		var node_owner: Entity = n.owned_by
		if node_owner != null and node_owner in viewers:
			if not owned_per_viewer.has(node_owner):
				owned_per_viewer[node_owner] = []
			owned_per_viewer[node_owner].append(n)
	for viewer in viewers:
		for own_node: SkillNode in owned_per_viewer.get(viewer, []):
			out.append(VisionSource.new(own_node,
					float(own_node.get_local_value(&"vision_range")), VisionSource.Kind.OWNED))
	out.append_array(scouted)
	out.append_array(lit)
	return out


func _recompute() -> void:
	if graph == null:
		return
	_visible.clear()
	_sensed.clear()

	var nodes := graph.get_skill_nodes()
	# Disabled: `is_visible` / `is_sensed` answer true off the flag, so the
	# sets stay empty; only the circles and the edge frontier need clearing.
	# Built fresh per recompute and never mutated in place: every node stores
	# this same array as `status_viewers`, whose setter re-tints on a change.
	var effective := _effective_viewers() if enabled else ([] as Array[Entity])

	# Mark all existing circles as retreating; the active loop below
	# overwrites targets for sources that are still owned. Sources that
	# silently dropped (deallocation, viewer removed) stay in _circles
	# with target=0 so they animate out instead of popping.
	for k in _circles:
		_circles[k].target = 0.0
	_scout_nodes.clear()
	_lit_nodes.clear()

	if effective.is_empty():
		match empty_mode:
			EmptyMode.OFF:
				for n in nodes:
					_visible[n] = true
			EmptyMode.DARKNESS, EmptyMode.ALL_ENTITIES:
				pass
	else:
		# Logical visibility uses TARGET radii, not animated. Targeting and
		# input gating snap on allocation; only the render fades.
		# Every source keys its `_circles` entry by its node, so a scouted
		# mark eases in the fog exactly like an owned one. An owned source
		# sets the target; a scout source max()es against it, so a mark on a
		# node the group already owns never shrinks the owned circle.
		# The spatial index, not a scan: this is ~2000 nodes x ~200 circles at
		# the scale this project targets, and it measured as 70% of the whole
		# recompute (13.3ms of 19.4ms) while it was a per-point linear scan.
		# See [VisionCircles] for why its cell lookup is exact.
		var all_owned: Array = []  # the OWNED sources' nodes: sensor seeds + stat binds
		var circles := VisionCircles.new()
		for src in sources_for(effective):
			var r := src.radius
			if src.kind == VisionSource.Kind.OWNED:
				all_owned.append(src.node)
				if not _circles.has(src.node):
					_circles[src.node] = {"radius": 0.0, "target": r}
				else:
					_circles[src.node].target = r
			else:
				if src.kind == VisionSource.Kind.BURNING:
					_lit_nodes[src.node] = true
				else:
					_scout_nodes[src.node] = true
				if not _circles.has(src.node):
					_circles[src.node] = {"radius": 0.0, "target": r}
				else:
					_circles[src.node].target = maxf(float(_circles[src.node].target), r)
			circles.add(src.center, r)
		for n in nodes:
			if circles.has_point(n.global_position):
				_visible[n] = true

		# Sensed: max-budget priority traversal seeded by every owned node
		# with its own local sensor_range. Higher-budget probes pop first,
		# so a +3 sensor tower paints its 3-hop radius before its weaker
		# neighbours' weaker seeds are even considered — those then bail
		# at the `best_remaining >= budget` check without expanding. Only
		# owned nodes seed (unallocated nodes are inert today; see
		# docs/domain/vision-system.md for future booster/blocker hooks).
		# Cost is O(E + N log N) worst case; in practice the dominance
		# check collapses most of the work.
		# Budgets are small non-negative ints and every hop spends exactly 1,
		# so "highest budget first" is a bucket sort, not a heap: bucket[b]
		# holds the nodes reached with b hops left. Walking b from max down
		# to 1 pops in the same dominance order the old linear-scan max did,
		# in O(V + E) instead of O(frontier²).
		var best_remaining: Dictionary = {}  # SkillNode → int
		var owned_set: Dictionary = {}  # SkillNode → true
		var buckets: Array = []  # budget → Array[SkillNode]
		for own_node in all_owned:
			owned_set[own_node] = true
			var budget := int((own_node as SkillNode).get_local_value(&"sensor_range"))
			if budget <= 0:
				continue
			while buckets.size() <= budget:
				buckets.append([])
			buckets[budget].append(own_node)
		for b in range(buckets.size() - 1, -1, -1):
			for n: SkillNode in buckets[b]:
				# A node already reached with budget ≥ b can't be improved by
				# this weaker probe — skip without expanding it.
				if best_remaining.get(n, -1) >= b:
					continue
				best_remaining[n] = b
				if not _visible.has(n) and not owned_set.has(n):
					_sensed[n] = true
				if b <= 0:
					continue
				for nb in graph.get_neighbours(n):
					if best_remaining.get(nb, -1) >= b - 1:
						continue
					buckets[b - 1].append(nb)

		_rebind_local_stats(all_owned)

	# Single lever for input gating. Non-visible nodes can't be hovered,
	# clicked, or hit by spell targeting — tooltip suppression falls out
	# of mouse_entered never firing.
	# `pick_sensed` widens the lever to sensed-only nodes (what an armed Scout
	# action may aim at). `scouted` is this machine's own camp's marks only; a
	# node of this camp that another camp scouts gets `scouted_by_other`
	# instead, which says that it is watched, never by whom, how strongly or
	# how far.
	var camps := _camps_of(effective)
	for n in nodes:
		n.input_pickable = _visible.has(n) or (pick_sensed and _sensed.has(n))
		n.sensed = _sensed.has(n)
		n.revealed = _visible.has(n)
		n.scouted = enabled and _scout_nodes.has(n)
		n.scouted_by_other = _is_scouted_by_other(n, camps)
		n.status_viewers = effective

	# Edges follow the same logic as nodes but with stricter reveal: an
	# edge is sensed iff BOTH endpoints are reached AND at least one is
	# sensed-only. Both-visible edges render normally (lit/unlit by
	# ownership); edges with one unreached endpoint stay hidden behind
	# fog. That keeps topology breadcrumbs from leaking the existence of
	# nodes the viewer hasn't touched yet.
	for e in graph.get_edges():
		if e.from == null or e.to == null:
			e.sensed = false
			continue
		# Ordered so a fully-fogged edge — the common case on a large map —
		# costs two dictionary lookups instead of four.
		var from_vis: bool = _visible.has(e.from)
		if not from_vis and not _sensed.has(e.from):
			e.sensed = false
			continue
		var to_vis: bool = _visible.has(e.to)
		if not to_vis and not _sensed.has(e.to):
			e.sensed = false
			continue
		e.sensed = not (from_vis and to_vis)

	# Set process state so the animation loop only runs when something
	# is actually moving. Cheap to toggle, saves a per-frame walk while idle.
	set_process(_has_pending_motion())

	visibility_changed.emit()


func _process(delta: float) -> void:
	if _circles.is_empty():
		set_process(false)
		return
	# Frame-rate-independent ease-out. ease_rate=0 → t=0 → no motion;
	# we still drop dead entries that already hit 0 in earlier frames.
	var t: float = 1.0 - exp(-ease_rate * delta) if ease_rate > 0.0 else 1.0
	var to_drop: Array = []
	var any_motion := false
	for k in _circles:
		var e: Dictionary = _circles[k]
		var r: float = e.radius
		var tgt: float = e.target
		if not is_equal_approx(r, tgt):
			r = lerp(r, tgt, t)
			# Snap to target when close enough so retreating circles
			# actually reach 0 (and exit) instead of asymptoting.
			if abs(r - tgt) < 0.5:
				r = tgt
			e.radius = r
			any_motion = true
		# Motion strength: how far this circle still is from its target,
		# normalized against a reference scale. Drives the frontier glow
		# in the shader. Decays naturally as r → tgt.
		var ref: float = max(tgt, _RETIRE_RADIUS * 2.0)
		e.motion = clamp(abs(r - tgt) / ref, 0.0, 1.0)
		if tgt == 0.0 and r <= _RETIRE_RADIUS:
			to_drop.append(k)
		if not is_instance_valid(k):
			to_drop.append(k)
	for k in to_drop:
		_circles.erase(k)
	if any_motion or not to_drop.is_empty():
		vision_render_tick.emit()
	if not _has_pending_motion():
		set_process(false)


func _has_pending_motion() -> bool:
	for k in _circles:
		var e: Dictionary = _circles[k]
		if not is_equal_approx(e.radius, e.target):
			return true
	return false
