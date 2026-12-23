class_name RangedAttackPlan
extends AttackPlan

## Single-target ranged attack: the player left-clicks an enemy-occupied
## node to mark it as the target (left-click a different hostile node to
## retarget directly — there's no separate origin step to pop first).
## Firing positions are derived (every leaf of the attacker's owned
## territory). Each leaf reads its own `range` stat (node-local via
## [member SkillNode.node_board], so per-node modifiers can extend reach);
## leaves whose range reaches the target light up as ORIGIN. Right-click
## pops the target — see docs/domain/click-grammar.md.

var target: SkillNode = null
## Composition: an ordered list of `{type: StringName, count: int}`, one
## entry per type, in FIRING order — the first entry's arrows fly (and land)
## first. N is the sum, each count ≤ its quiver bin. EMPTY means the bare
## default, resolved live by [method effective_ammo]: N = [method max_n], all
## base arrows. The tray writes an explicit list in the player's card order
## ([member VolleyPreference.order]); the wire always carries the explicit one
## ([method to_dict]), so a mirror never re-derives a default.
var ammo: Array[Dictionary] = []
## The volley's two element settings: its shape is the volley's REACH (an
## element and points on the cast's shape ladder), its ride the volley's
## STACKS (a point puts 1 stack on every arrow). They may name different
## elements. The volley pays for them, once, whatever its arrow count
## ([method element_bill]). Written through [method set_reach] /
## [method set_stacks] and their clears; a scout shot holds them without
## carrying them, so read [method effective_elements], never this field.
var elements: ElementFields = ElementFields.new()

const _ROSTER_PATH := "res://attack/ammo/ammo_type_roster.tres"


## The roster, loaded on first use rather than preloaded: [AmmoType] reaches
## this script back through its [OnHitEffect] riders (→ [SpellDef] → the plan
## family), and a preload at compile time would load the roster mid-cycle.
static func _roster() -> AmmoTypeRoster:
	return load(_ROSTER_PATH) as AmmoTypeRoster

const ERR_NO_AMMO := &'No arrows in the quiver'
const ERR_NO_SHOTS := &'No firing leaf in range has shots left'
const ERR_TARGET_VOLLEY_LIMIT := &'This target has taken its volleys this turn'
const ERR_SCOUT_ONLY := &'Only scout arrows can fire into fog'

## The viewer's fog, set by [method BattleSystem.mint_plan] from the controller's
## `vision_system` export (null for an AI plan or a fog-less test: every
## target is then a plain hostile). Read, never written — the pickability
## lever is BattleSystem's to pull on VisionSystem, not this plan's.
var viewer_vision: VisionSystem = null

## [method _reach]'s last answer and the inputs it was built from: the overlay
## asks for a role per node per repaint, and one walk serves them all.
var _reach_cache: ShapeReach = null
var _reach_key: Array = []


## The quiver this plan draws from, or null on a board without one.
func _quiver() -> Quiver:
	if attacker == null or attacker.stat_board == null:
		return null
	return attacker.stat_board.arrows as Quiver


## Σ [method SkillNode.shots_left] over the reaching leaves — the per-turn
## shot budget this volley can spend (#956).
func _shots_available() -> int:
	var sum := 0
	for leaf in get_reaching_firing_positions():
		sum += leaf.shots_left()
	return sum


## Owner (2026-09-18): `max N = min(arrows.current, Σ shots_left over leaves
## in range)`. Their `arrows.current` was every arrow held; since specials
## left the shared cap (ADR 0041) that is [method Quiver.total_stock].
func max_n() -> int:
	var quiver := _quiver()
	var stock: int = quiver.total_stock() if quiver != null else 0
	return mini(stock, _shots_available())


## The composition actually fired: [member ammo] when set, else the bare
## default — N = max, every arrow the base type (capped by its bin, so a
## quiver holding only specials yields an empty default and validate's
## no-ammo state rather than a volley of the wrong type).
func effective_ammo() -> Array[Dictionary]:
	if not ammo.is_empty():
		return ammo
	var out: Array[Dictionary] = []
	var quiver := _quiver()
	if quiver == null:
		return out
	var base_n := mini(max_n(), quiver.stock_of(AmmoTypeRoster.BASE_ID))
	if base_n > 0:
		out.append({"type": AmmoTypeRoster.BASE_ID, "count": base_n})
	return out


## The effective volley's type ids, in firing order.
func types() -> Array[StringName]:
	var out: Array[StringName] = []
	for entry in effective_ammo():
		out.append(StringName(entry.type))
	return out


## Arrows of type [param id] in the effective volley (summed, should a
## malformed list repeat a type — validate refuses that).
func count_of(id: StringName) -> int:
	var c := 0
	for entry in effective_ammo():
		if StringName(entry.type) == id:
			c += int(entry.count)
	return c


## Arrows in this volley — the sum over [method effective_ammo].
func total() -> int:
	var t := 0
	for entry in effective_ammo():
		t += int(entry.count)
	return t


## N, the volley size; the same number as [method total].
func n() -> int:
	return total()


## The volley's ammo, one [AmmoType] per shot, in [member ammo]'s order — the
## order the schedule assigns them along: five sunder shots configured first
## land first, whatever wave inside the burst they launch at; whose arrows are
## configured first is the player's card order. Unknown ids are skipped
## (validate refuses them anyway).
func _ammo_sequence() -> Array[AmmoType]:
	var seq: Array[AmmoType] = []
	var roster := _roster()
	for entry in effective_ammo():
		var t := roster.by_id(StringName(entry.type))
		if t == null:
			continue
		for _i in int(entry.count):
			seq.append(t)
	return seq


## One entry of the authored firing schedule (see [method get_firing_schedule]).
## `target` is carried explicitly alongside `firing_node` — redundant today
## since ranged is single-target, but it makes the list a self-describing
## wire payload rather than one that needs a side-channel target, per the
## issue's "Explicit firing list" section. `distance` is carried for the same
## reason, and because the ramp is metric now: [method resolve] maps it to a
## launch time directly, so recomputing it there (after the sort already
## computed it twice per comparison) would be a third derivation of the same
## number.
class FiringShot:
	var firing_node: SkillNode
	var target: SkillNode
	var distance: float
	var wave: int = 0
	var ammo_type: AmmoType = null

	func _init(p_firing_node: SkillNode, p_target: SkillNode) -> void:
		firing_node = p_firing_node
		target = p_target
		distance = p_firing_node.global_position.distance_to(p_target.global_position)


func _init() -> void:
	mode = BattleSystem.AttackMode.RANGED


## Wire form: the base fields plus the single target id, the volley's ordered
## `"ammo"` list and, when set, its reach and stacks under the cast's `"shape"`
## and `"ride"` keys. Firing positions are DERIVED (every reaching leaf of the
## attacker's territory), so they are not wire state — a peer rebuilding this
## plan re-derives the same schedule from the same world.
func to_dict(graph: Graph) -> Dictionary:
	var d := super(graph)
	d["target"] = graph.get_stable_id(target) if graph != null and target != null else 0
	# The EFFECTIVE list, never the raw field: a bare-default authority
	# holds an empty list and its mirror must fire the same explicit volley.
	var list: Array = []
	for entry in effective_ammo():
		list.append({"type": String(entry.type), "count": int(entry.count)})
	d["ammo"] = list
	# The EFFECTIVE settings too: a plan rebuilt from this has no fog and is
	# never a scout shot, so a held setting on the wire would be billed there.
	d.merge(effective_elements().to_dict())
	return d


static func from_dict(d: Dictionary, graph: Graph) -> RangedAttackPlan:
	var plan := RangedAttackPlan.new()
	plan._read_base(d, graph)
	plan.target = graph.get_by_stable_id(int(d.get("target", 0))) if graph != null else null
	# Read back verbatim, duplicates included: validate is what refuses them.
	for entry in d.get("ammo", []):
		plan.ammo.append({"type": StringName(entry.get("type", "")), "count": int(entry.get("count", 0))})
	# Verbatim as well: validate is what refuses a reach that takes no shape.
	plan.elements.read(d)
	return plan


## Aim the volley at [param node]. Refused unless it is a valid target (a
## visible hostile, or a sensed-only node for a scout shot); re-aiming at the
## current target is a no-op.
func set_target(node: SkillNode) -> bool:
	if not _is_valid_target(node):
		return false
	if target == node:
		return false
	target = node
	state_changed.emit()
	return true


func reset() -> void:
	if target == null:
		return
	target = null
	state_changed.emit()


## Whether [param element] can be this volley's reach: an id the roster knows
## whose element has a band that takes a shape. Ice has none.
func can_reach_with(element: StringName) -> bool:
	return HitGather._shape_band(ElementRoster.shared().by_id(element)) != null


## Set the volley's reach to [param points] of [param element], on the cast's
## shape ladder. In this order: an id [method can_reach_with] refuses (unknown,
## empty, or an element that takes no shape) changes nothing, whatever the
## points; 0 points then clear the reach; anything else writes it. Returns
## whether the plan changed, emitting [signal state_changed] once when it did.
## Not gated by the pools — their say is [method validate]'s and the launch's.
func set_reach(element: StringName, points: int) -> bool:
	if not can_reach_with(element):
		return false
	if points <= 0:
		return clear_reach()
	if elements.shape_element == element and elements.shape_points == points:
		return false
	elements.set_shape(element, points)
	state_changed.emit()
	return true


## Drop the volley's reach. Returns whether there was one, emitting
## [signal state_changed] once when there was.
func clear_reach() -> bool:
	if elements.shape_points <= 0:
		return false
	elements.set_shape(&"", 0)
	state_changed.emit()
	return true


## Set the volley's stacks to [param points] of [param element]: one stack
## element a volley, so another element replaces the one set. In
## [method set_reach]'s order: an id that names no element changes nothing,
## whatever the points; 0 points then clear the stacks; anything else writes
## them. Returns whether the plan changed, emitting [signal state_changed] once
## when it did. Not gated by the pools.
func set_stacks(element: StringName, points: int) -> bool:
	if not ElementFields.is_element(element):
		return false
	if points <= 0:
		return clear_stacks()
	if elements.ride_element == element and elements.ride_points == points:
		return false
	elements.set_ride(element, points)
	state_changed.emit()
	return true


## Drop the volley's stacks. Returns whether there were any, emitting
## [signal state_changed] once when there were.
func clear_stacks() -> bool:
	if elements.ride_points <= 0:
		return false
	elements.set_ride(&"", 0)
	state_changed.emit()
	return true


## The reach and stacks the volley carries: none on a scout shot, [member
## elements] otherwise — the live fields, so read them here and write only
## through the verbs. What the bill, the wire and every reader of a volley's
## elements go through, never the raw field. Mirrors [method effective_ammo].
func effective_elements() -> ElementFields:
	return ElementFields.new() if is_scout_shot() else elements


## The wind-up hangs off the leaves that actually FIRE — the arrows park there:
## the distinct origins of [param outcome]'s non-status hits, in hit order.
## With fewer shots than reaching leaves that is a strict subset of the rim
## (the schedule is nearest-first). Read off the outcome, never off the
## schedule or shots-left: the commit has already spent the shots by the time
## the director asks. A null [param outcome] (an aim-time read) falls back to
## every reaching leaf.
func windup_anchors(outcome: AttackOutcome) -> Array[SkillNode]:
	if outcome == null:
		return get_reaching_firing_positions()
	var out: Array[SkillNode] = []
	for hit in outcome.hits:
		if hit.origin == null or hit is StatusInstance or out.has(hit.origin):
			continue
		out.append(hit.origin)
	return out


func get_firing_positions() -> Array[SkillNode]:
	if attacker == null or attacker.navigator == null:
		return []
	return attacker.navigator.get_leaf_nodes()


## Subset of [method get_firing_positions] whose per-leaf [code]range[/code]
## stat reaches the current target. Empty if no target. Append order comes
## from [method get_firing_positions] (graph mirror insertion order, i.e.
## allocation order) — callers that care about firing/arrival ORDER must use
## [method get_firing_schedule] instead; this stays around for highlighting
## and validation, which are order-agnostic.
func get_reaching_firing_positions() -> Array[SkillNode]:
	var result: Array[SkillNode] = []
	if target == null:
		return result
	for leaf in get_firing_positions():
		if leaf.global_position.distance_to(target.global_position) <= _leaf_range(leaf):
			result.append(leaf)
	return result


## The authored, ordered firing list — the ordering authority for
## [method resolve] (docs/domain/attack-timeline.md "The ranged volley
## ramp"), and (via [member FiringShot.distance]) its timing authority too.
##
## WAVE-MAJOR (#957, owner 2026-09-18): each wave, every reaching leaf with a
## shot left fires one arrow, nearest-first — ranked by euclidean distance to
## target, ties broken by [member SkillNode.stable_id] (wire-legal, minted by
## Graph — never allocation/mirror-insertion order: allocation order must
## never influence combat outcome). Waves repeat until N (3 leaves at 5/5,
## 5/5, 4/5 → waves of 3, 3, 3, 3, 2). Ammo types are assigned along that
## order in [member ammo]'s list order — the first entry's arrows ride the
## first shots of wave 0.
## Empty if no target or N is 0.
func get_firing_schedule() -> Array[FiringShot]:
	var result: Array[FiringShot] = []
	if target == null:
		return result
	var ranked := get_reaching_firing_positions()
	ranked.sort_custom(_ranks_before)
	var ammo := _ammo_sequence()
	var remaining := ammo.size()
	var fired: Dictionary[SkillNode, int] = {}
	var wave := 0
	while remaining > 0:
		var fired_this_wave := 0
		for leaf in ranked:
			if remaining <= 0:
				break
			if fired.get(leaf, 0) >= leaf.shots_left():
				continue
			var shot := FiringShot.new(leaf, target)
			shot.wave = wave
			shot.ammo_type = ammo[ammo.size() - remaining]
			result.append(shot)
			fired[leaf] = fired.get(leaf, 0) + 1
			fired_this_wave += 1
			remaining -= 1
		if fired_this_wave == 0:
			# Budget exhausted below N (validate refuses this; the guard keeps
			# a stale plan from spinning).
			break
		wave += 1
	return result


func _ranks_before(a: SkillNode, b: SkillNode) -> bool:
	var da := a.global_position.distance_to(target.global_position)
	var db := b.global_position.distance_to(target.global_position)
	# Exact comparison, not is_equal_approx — an approximate tie test is not
	# transitive and breaks the strict weak ordering sort_custom requires.
	# It also buys nothing: two leaves genuinely equidistant from the target
	# produce bit-identical distances here, so they still fall through to the
	# stable_id tiebreak.
	if da != db:
		return da < db
	return a.stable_id < b.stable_id


## The firing squad: every firing position reads [code]CASTER[/code] from the
## moment ranged mode is armed — spent ones too (a spent leaf still counts as
## a reload contributor; its marker mutes on [method get_node_range_fill]
## 0). [code]ORIGIN[/code] means "will fire": in range of the target with a
## shot left, so a spent leaf never reads it.
## A hostile node reads [code]PROPAGATION[/code] when a Lightning reach takes it
## in ([method _reach]), else [code]IN_RANGE[/code]; one the viewer cannot see
## reads neither, sensed or not, since a role would tell whose it is.
func get_node_role(node: SkillNode) -> HighlightRole:
	if node == null or attacker == null:
		return HighlightRole.NONE
	if target != null and node == target:
		return HighlightRole.HOSTILE_TARGET
	if node.owned_by == attacker:
		if get_firing_positions().has(node):
			return HighlightRole.ORIGIN if _fires(node) else HighlightRole.CASTER
		return HighlightRole.NONE
	if node.ownership_bit(attacker) == SkillNode.Ownership.HOSTILE and _is_seen(node):
		return HighlightRole.PROPAGATION if _reach().nodes.has(node) else HighlightRole.IN_RANGE
	return HighlightRole.NONE


## A Fire reach's disc on the committed target, as one ring; null otherwise.
func get_range_visual() -> RangeVisual:
	var ring := _reach().ring
	if ring == null:
		return null
	var visual := RangeVisual.new()
	visual.rings.append(ring)
	return visual


## What the volley's reach takes in around the committed [member target], the
## reach alone; empty with no target, no reach, or on a scout shot (which
## carries none). Geometry only: ownership and fog are read live per node.
func _reach() -> ShapeReach:
	var carried := effective_elements()
	var key: Array = []
	if target != null and carried.shape_points > 0:
		# By instance id: a freed target would compare equal to none.
		key = [target.get_instance_id(), target.global_position, target.radius,
				carried.shape_element, carried.shape_points]
	if _reach_cache == null or key != _reach_key:
		_reach_key = key
		_reach_cache = ShapeReach.new() if key.is_empty() else ShapeReach.of(
				ElementRoster.shared().by_id(carried.shape_element), carried.shape_points, target)
	return _reach_cache


## At the target when [param node] is an [code]ORIGIN[/code]; otherwise
## outward, from a firing leaf's one owned neighbour to the leaf. ZERO for a
## non-leaf or a lone node with no neighbour.
func get_node_facing(node: SkillNode) -> Vector2:
	if node == null or attacker == null or attacker.navigator == null:
		return Vector2.ZERO
	if not get_firing_positions().has(node):
		return Vector2.ZERO
	if _fires(node):
		return (target.global_position - node.global_position).normalized()
	var neighbours := attacker.navigator.neighbours_of(node)
	if neighbours.size() != 1:
		return Vector2.ZERO
	return (node.global_position - neighbours[0].global_position).normalized()


func _fires(leaf: SkillNode) -> bool:
	if target == null or leaf.shots_left() <= 0:
		return false
	return leaf.global_position.distance_to(target.global_position) <= _leaf_range(leaf)


func get_node_range(node: SkillNode) -> float:
	if attacker == null or attacker.navigator == null:
		return 0.0
	if get_firing_positions().has(node):
		return _leaf_range(node)
	return 0.0


## Shots left / max shots: the reach circle dashes down as the leaf fires and
## vanishes when it is spent. [method get_node_range] stays the honest reach.
func get_node_range_fill(node: SkillNode) -> float:
	if node == null:
		return 1.0
	var max_shots := int(node.get_local_value(&"max_shots_per_leaf"))
	if max_shots <= 0:
		return 0.0
	return clampf(float(node.shots_left()) / float(max_shots), 0.0, 1.0)


func _leaf_range(node: SkillNode) -> float:
	var v: Variant = node.get_local_value(&"range")
	return float(v) if v != null else 0.0


func validate() -> Array[String]:
	var errors: Array[String] = []
	if target == null:
		errors.append(&'No target')
		return errors
	var scout_shot := is_scout_shot()
	if not scout_shot and target.ownership_bit(attacker) != SkillNode.Ownership.HOSTILE:
		errors.append(&'Target node is not owned by an enemy')
	if get_reaching_firing_positions().is_empty():
		errors.append(&'No firing position can reach target')
		return errors
	# The third state (#957): a volley needs shots left on a reaching leaf,
	# arrows to fire, and a volley left at this target this turn.
	if _shots_available() <= 0:
		errors.append(ERR_NO_SHOTS)
	var quiver := _quiver()
	if quiver == null or quiver.total_stock() <= 0:
		errors.append(ERR_NO_AMMO)
	if not scout_shot and attacker.stat_board != null and attacker.stat_board.volleys_per_target != null \
			and attacker.volleys_at(target) >= int(attacker.stat_board.volleys_per_target.value):
		errors.append(ERR_TARGET_VOLLEY_LIMIT)
	if not errors.is_empty():
		return errors
	var sum := 0
	var seen: Dictionary[StringName, bool] = {}
	for entry in effective_ammo():
		var id := StringName(entry.type)
		var count := int(entry.count)
		if seen.has(id):
			errors.append(&'Duplicate ammo type: %s' % id)
		seen[id] = true
		if _roster().by_id(id) == null:
			errors.append(&'Unknown ammo type: %s' % id)
		elif count > quiver.stock_of(id):
			errors.append(&'Not enough %s arrows (%d < %d)' % [id, quiver.stock_of(id), count])
		sum += count
		# Into fog only scouts fly: one error for the mix, never one per bin.
		if scout_shot and not _is_scout_type(id) and not errors.has(ERR_SCOUT_ONLY):
			errors.append(ERR_SCOUT_ONLY)
	if sum <= 0:
		errors.append(&'Volley is empty')
	elif sum > _shots_available():
		errors.append(&'Volley exceeds the shots left on reaching leaves (%d > %d)' % [sum, _shots_available()])
	# The volley's elements, as carried (none on a scout shot): a reach only on
	# an element that takes a shape, and a bill the pools can pay.
	var carried := effective_elements()
	if carried.shape_points > 0 and not can_reach_with(carried.shape_element):
		errors.append(&'%s gives a volley no reach' % carried.shape_element)
	var bill := carried.bill()
	for element in bill:
		var line: Dictionary[StringName, int] = {element: bill[element]}
		if not ElementPool.can_pay(attacker, line):
			errors.append(&'Not enough %s points (%d < %d)' \
					% [element, ElementPool.held(attacker, element), bill[element]])
	return errors


## A visible hostile, or any sensed-only node (the scout shot's target —
## ownership stays hidden, so it is never read here). Composition is not
## checked: an all-arrow click on a sensed node sticks and reads as
## [constant ERR_SCOUT_ONLY] from [method validate], not as a refused click.
func _is_valid_target(node: SkillNode) -> bool:
	if node == null or attacker == null:
		return false
	if _is_sensed_only(node):
		return true
	return node.ownership_bit(attacker) == SkillNode.Ownership.HOSTILE and _is_seen(node)


## Visible through [member viewer_vision]; no vision system means no fog.
func _is_seen(node: SkillNode) -> bool:
	return viewer_vision == null or viewer_vision.is_visible(node)


## Sensed but not visible through [member viewer_vision] — the scout shot.
func _is_sensed_only(node: SkillNode) -> bool:
	return viewer_vision != null and viewer_vision.is_sensed(node) \
			and not viewer_vision.is_visible(node)


## True while the target is a sensed-only node: the volley must be all
## scouts and costs [method ap_cost] 1 (owner, 2026-09-21: fog is pushed for
## free at visible nodes and at an AP cost at sensed ones).
func is_scout_shot() -> bool:
	return target != null and _is_sensed_only(target)


static func _is_scout_type(id: StringName) -> bool:
	var t := _roster().by_id(id)
	return t != null and t.is_scout()


## Owner (2026-09-18): "Firing costs 0 AP" — the volley economy is arrows
## and per-leaf shots, both consumed by BattleSystem._commit. The one
## exception is the scout shot into fog: 1 AP, rides the record.
func ap_cost() -> int:
	return 1 if is_scout_shot() else 0


## The volley's reach and stacks points per element, one line an element
## ([method ElementFields.bill] of [method effective_elements]): the volley's
## price, the same for 1 arrow and for 30, and `{}` on a scout shot.
func element_bill() -> Dictionary[StringName, int]:
	return effective_elements().bill()


func resolve_against(world: CombatWorld) -> AttackOutcome:
	# One DamageInstance per scheduled shot, in authored firing order. Each hit's
	# STRUCTURAL KEY is its leaf's metric position in the volley's distance span:
	# key = (wave + frac) / waves, frac = (d - d_min) / (d_max - d_min). Only
	# structure is recorded; seconds come from OutcomeSchedule.compile (RAMP).
	# See docs/domain/attack-timeline.md "The ranged volley ramp".
	var outcome := AttackOutcome.new()
	outcome.cadence = ScheduleEntry.Cadence.RAMP
	outcome.resolve_seed = resolve_seed
	outcome.ap_cost = ap_cost()
	if not is_valid():
		return outcome
	var schedule := get_firing_schedule()
	var shot_count := schedule.size()
	var d_min: float = INF
	var d_max: float = -INF
	var waves := 0
	for shot in schedule:
		d_min = minf(d_min, shot.distance)
		d_max = maxf(d_max, shot.distance)
		waves = maxi(waves, shot.wave + 1)
	var span: float = (d_max - d_min) if shot_count > 0 else 0.0
	# The origin set: every leaf that fires this volley exerts once, on the
	# first beat, however many arrows it looses (reloading never exerts).
	var firers: Array[SkillNode] = []
	for shot in schedule:
		if shot.firing_node != null and not firers.has(shot.firing_node):
			firers.append(shot.firing_node)
			outcome.hits.append(ExertInstance.at(shot.firing_node, attacker, self))
	# One gather cache per volley: every splash arrow on one node sweeps the
	# board once ([member HitLanding.gather_cache]). Dies with this compile.
	var gather_cache: Dictionary = {}
	var pierce_cache: Dictionary = {}
	# The volley's reach, as carried (none on a scout shot): stamped on every
	# arrow's own hit in the fields a cast's shape uses, so the gather spreads
	# each arrow over the shape around the target, riders included, at the
	# volley's share. Never shipped: a replay lands the recorded copies.
	var carried := effective_elements()
	var reach: Element = null
	if carried.shape_points > 0:
		reach = ElementRoster.shared().by_id(carried.shape_element)
	var reach_share := HitGather.tunables.volley_shape_share if HitGather.tunables != null else 1.0
	# The volley's stacks: one rider, run on every arrow's landing.
	var stacks := RangedDamageFormula.stacks_rider(
			ElementRoster.shared().by_id(carried.ride_element), carried.ride_points)
	for rank_i in shot_count:
		var shot: FiringShot = schedule[rank_i]
		# Exact `<= 0.0`, not is_equal_approx: this guards a DIVISION, and a
		# degenerate span is exactly the n == 1 / all-equidistant case, where
		# every shot legitimately launches on the same beat. Dividing anyway
		# would stamp NaN into the structural key — which flows through the
		# compiler into every second, and through the applier's BeatClock as
		# garbage, with no error.
		var frac: float = 0.0 if span <= 0.0 else (shot.distance - d_min) / span
		var key: float = (float(shot.wave) + frac) / float(maxi(waves, 1))
		var hit := RangedDamageFormula.compute(attacker, shot.firing_node, shot.target, shot.ammo_type, pierce_cache)
		hit.source = self
		hit.structural_key = key
		if reach != null:
			hit.cast_shape = reach
			hit.cast_shape_points = carried.shape_points
			hit.cast_shape_share = reach_share
		outcome.hits.append(hit)
		# The arrow's riders, its type's and then the volley's stacks, are
		# further hits for the same landing: same key, placed just after it, all
		# on the arrow's beat (the schedule's original-index tiebreak), never
		# past the next arrow.
		RangedDamageFormula.ride(hit, outcome.hits, gather_cache, stacks)
	# Seconds, once, before anything consumes an order: the landing below
	# draws the seeded crit stream in landing order, which is the schedule's.
	outcome.schedule = OutcomeSchedule.compile(outcome)
	# Every arrow rolls its own crit as it lands (owner call: "a hit can
	# crit"), off the stamped seed, never `randf()` — so a mark a rider landed
	# earlier in this volley reaches the arrows behind it. A 40-leaf empire
	# therefore rolls 40 times against one node, as intended.
	outcome.crit_stream = CritRoll.stream_for(resolve_seed)
	# Ranged selects on pure geometry, so nothing above read `world`: every
	# live read it makes — the crit draw and the arrow's gate, both asked as
	# its beat opens (a dud arrow sets nothing off) — is inside the landing,
	# which is what this pass runs. Un-awaited on purpose: the default clock is
	# [method BeatClock.instant_clock], which never parks, so `apply` runs to
	# completion synchronously and `resolve_against` stays a plain function.
	# (Awaiting would make every `resolve()` caller a coroutine.)
	OutcomeApplier.apply(outcome, world)
	# Resolved: the outcome is an artifact now, and re-applying it must land
	# the crits it holds rather than draw a second time.
	outcome.crit_stream = null
	return outcome
