class_name MeleeAttackPlan
extends AttackPlan

## A melee attack as an induced sub-subgraph of the attacker's owned territory:
## one PIVOT (left-click, when unset) plus up to `blade_size` MEMBERS
## (left-click toggle, once the pivot is set) that must form a connected
## subgraph through the pivot. Left-clicking a node further out mass-selects
## the shortest owned-territory path leading to it too (one atomic toggle,
## rejected outright if it overruns the budget). Deselecting any member
## cascades the other way — anyone newly disconnected from the pivot drops
## too — keeping the blade well-formed at every step. Right-click pops the
## pivot (and every member with it) back to "no pivot yet" — see
## docs/domain/click-grammar.md.

const _BLADE_SIZE_ID: StringName = &"blade_size"

## Swing duration the sim is built around. Real-time playback (live or
## ghost) honours the same value so preview matches commit.
const SWING_DURATION: float = 1.2

## The pivot — right-clicked, owned-by-attacker. Always in the blade mirror.
var source: SkillNode = null

## The selected member nodes (excludes pivot). Each is owned-by-attacker and
## reachable from the pivot through this list + the pivot via graph edges.
var blade_nodes: Array[SkillNode] = []

## AI-ONLY, TRANSIENT. Members [method build_blade_state] should weld
## as if they carried a real [ClampAddon], with NO board mutation — a proposal
## the rollout is scoring, not a real attached addon. Read by
## [method build_blade_state] right after the real addon-dispatch loop, so
## both the coarse-tier probe (which calls `build_blade_state` directly) and
## the finalist tier (`resolve()` -> ... -> `build_blade_state` internally)
## see the same phantom braces — a parameter on `build_blade_state` alone
## would reach only the former. Deliberately absent from [method to_dict]:
## a launched swing carries real addons via [method AIController._execute_candidate]'s
## [method toggle_temp_upgrade] calls, never a phantom set crossing the wire.
var ai_phantom_clamp_nodes: Array[SkillNode] = []

## The per-vertex fill [method build_blade_state] uses; [MeleePreview] hands
## the same one to [method SkillBlade.build_from_skill_nodes].
var vertex_fill := BladeVertexFill.new()

## Arc / sweep target — kept as Vector2 for now per the original sketch;
## targeting integration comes when previews land.
var blade_target: Vector2

## Swing direction. false = CCW (positive sweep, the default); true = CW
## (negative sweep). The toggle persists across plan resets via the attacker's
## [member MeleeMemory.next_swing_cw] on [ArmedStack]. See docs/adr/legacy-mvp-decisions.md §D-1.
var swing_cw: bool = false: set = _set_swing_cw

# Plan-driven mirror of `{source} ∪ blade_nodes`. Used to answer
# "what islands off the pivot if I drop this member" via
# nodes_islanded_by_removing(). No graph signal subscriptions —
# this plan calls mirror_add / mirror_remove directly.
var _blade_mirror: GraphMirror = null

## The swing's **reach**, in the shape field; the ride stays unset, because a
## swing's stacks are its addons. The swing pays for it, once, whatever it
## contacts ([method element_bill]). Written through [method set_reach] and
## [method clear_reach]. It clears wherever the pivot clears, so one set before
## the first pivot survives arming it. Not remembered by [MeleeMemory].
var elements: ElementFields = ElementFields.new()

## Timed gate fuses: gate -> t, a fraction of the hot window
## ([method hot_window_duration]) in 0..1. Plan INPUT, resolved with the swing
## on the shadow world — never live input during the replay
## (docs/domain/attack-timeline.md "The invariant"). Empty = unarmed. Only
## [method fusable_gates] are admitted; an entry the selection has since
## outgrown is dropped at resolve time, never an error.
var _gate_fuses: Dictionary[Gate, float] = {}


## A copy of the armed fuses, gate -> t.
func gate_fuses() -> Dictionary[Gate, float]:
	return _gate_fuses.duplicate()


## [param gate]'s fuse t, or -1.0 when it has none.
func gate_fuse(gate: Gate) -> float:
	return _gate_fuses.get(gate, -1.0)


## Arm [param gate] at [param t] (clamped to 0..1). A negative [param t]
## clears it. Refuses (false) a gate [method fusable_gates] does not list.
func set_gate_fuse(gate: Gate, t: float) -> bool:
	if t < 0.0:
		clear_gate_fuse(gate)
		return true
	if gate == null or not fusable_gates().has(gate):
		return false
	var clamped := clampf(t, 0.0, 1.0)
	if _gate_fuses.get(gate, -1.0) == clamped:
		return true
	_gate_fuses[gate] = clamped
	_notify_selection_changed()
	return true


func clear_gate_fuse(gate: Gate) -> void:
	if _gate_fuses.erase(gate):
		_notify_selection_changed()


func clear_gate_fuses() -> void:
	if _gate_fuses.is_empty():
		return
	_gate_fuses.clear()
	_notify_selection_changed()


## Arm every [method fusable_gates] entry at one [param t] — the "linked"
## default. One invalidation, not one per gate.
func set_all_gate_fuses(t: float) -> void:
	var clamped := clampf(t, 0.0, 1.0)
	var changed := false
	for gate in fusable_gates():
		if _gate_fuses.get(gate, -1.0) != clamped:
			_gate_fuses[gate] = clamped
			changed = true
	if changed:
		_notify_selection_changed()


## The gates a fuse may name: open, toggleable by [member attacker], and a
## pair of the blade's own induced edges. Sorted by the pair's stable ids so
## the order is a function of the board, never of child order.
func fusable_gates() -> Array[Gate]:
	var out: Array[Gate] = []
	if attacker == null or attacker.navigator == null or attacker.navigator.graph == null:
		return out
	var graph := attacker.navigator.graph
	for pair in get_induced_edges():
		var gate := graph.gate_between(pair[0], pair[1])
		if gate != null and gate.is_open() and gate.can_toggle(attacker) and not out.has(gate):
			out.append(gate)
	return out


## Seconds of the swing a fuse t is a fraction of.
func hot_window_duration() -> float:
	return SWING_DURATION


## The wind-up hangs off the source — empty until one is armed.
func windup_anchors(_outcome: AttackOutcome) -> Array[SkillNode]:
	var out: Array[SkillNode] = []
	if source != null and is_instance_valid(source):
		out.append(source)
	return out


func _init() -> void:
	mode = BattleSystem.AttackMode.MELEE
	vertex_fill.overlays_for = overlays_for


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	if _blade_mirror != null:
		_blade_mirror.free()
		_blade_mirror = null
	# A sliced prediction holds a CombatWorld shadow open across frames,
	# and that shadow holds the reference cycles `EntityCombat.free_shadow`
	# documents — so dying mid-slice has to release it here.
	#
	# INLINED, not a call to `_cancel_pending_prediction`: by PREDELETE this
	# object can no longer dispatch a method on itself ("call ... on a null
	# instance"), which is also why the mirror teardown above is inline.
	_pending_prediction = null
	if _pending_world != null:
		_pending_world.free_shadow()
		_pending_world = null
	# Same trap, same fix, for a mirror's committed-swing replay resolve
	# — it also holds a shadow open across frames. INLINED for the same
	# PREDELETE reason as above; not a call to `advance_replay_resolve`.
	_replay_run = null
	if _replay_world != null:
		_replay_world.free_shadow()
		_replay_world = null


# ── Wire ───────────────────────────────────────────────────────────────────

## Wire form: the base fields plus pivot id, blade member ids, sweep target and
## direction — exactly the inputs [BladeSim] needs to reform a bit-identical
## blade on any peer (`blade_sim.gd:28-31` is a pure fixed-dt XPBD loop with no
## frame delta and no RNG, so re-simulating to DRAW is deterministic and
## mutates nothing).
##
## The `last_*` fields are resolution residue, not plan input, and stay off the
## wire deliberately: a peer that re-runs [method resolve] for its animation
## rebuilds them itself, and a peer that does not has no use for them.
##
## Temp upgrades ARE plan input, like the blade and the swing (ADR 0035): they
## cross as `[stable id, kind]` pairs (the kind is the addon's scene path,
## [method SkillNodeAddon.get_kind]) under `temps`, only when there
## are any, so an un-upgraded plan's dict is unchanged. Until launch the
## `is_temporary` addons they name exist only on the planning seat.
##
## The reach crosses as [ElementFields]' `"shape"`, only when set.
func to_dict(graph: Graph) -> Dictionary:
	var d := super(graph)
	d["source"] = graph.get_stable_id(source) if graph != null and source != null else 0
	var ids: Array[int] = []
	if graph != null:
		for n in blade_nodes:
			if n != null:
				ids.append(graph.get_stable_id(n))
	d["blade"] = ids
	d["blade_target"] = blade_target
	d["swing_cw"] = swing_cw
	# Only when armed, so an unfused plan's dict is unchanged.
	if not _gate_fuses.is_empty() and graph != null:
		var fuses: Array = []
		for gate in _gate_fuses:
			if is_instance_valid(gate):
				fuses.append([graph.get_stable_id(gate.from), graph.get_stable_id(gate.to),
						_gate_fuses[gate]])
		d["fuses"] = fuses
	if graph != null:
		var temps: Array = []
		for n in blade_nodes:
			if n == null:
				continue
			for a in n.get_addons():
				if a.is_temporary:
					temps.append([graph.get_stable_id(n), a.get_kind()])
		if not temps.is_empty():
			d["temps"] = temps
	d.merge(elements.to_dict())
	return d


## Rebuilds through the same pivot/member primitives a click would drive
## ([method _set_pivot] / the mirror add in [method _try_select_blade]), so the
## rebuilt plan's `_blade_mirror` is populated and
## [method get_induced_edges] answers correctly — a plan whose members were
## appended straight to [member blade_nodes] would draw a blade with no edges.
## The BUDGET gate is deliberately not re-run: the authority already decided
## this blade is legal, and re-adjudicating it on a peer is exactly what host
## authority exists to avoid.
##
## Temp upgrades resolve through [param catalog] — the composing scene's, never
## a loaded default — and attach UNGATED: the host judges their cost once, at
## launch ([method budget_overrun], [method aspect_overrun],
## [method element_bill]). An identical `is_temporary` addon already on
## the node (the originating seat's own preview) is adopted, never stacked. A
## rebuilt plan owns the addons it names: [method reset] frees them.
##
## The reach is read as sent, its points up to
## [constant ElementFields.MAX_READ_POINTS], ungated as the temps are:
## [method validate] is what refuses one on an element that gives a swing none.
## A `"ride"` is not read — a swing has no such field.
static func from_dict(d: Dictionary, graph: Graph,
		catalog: TempUpgradeCatalog = null) -> MeleeAttackPlan:
	var plan := MeleeAttackPlan.new()
	plan._read_base(d, graph)
	plan.swing_cw = bool(d.get("swing_cw", false))
	plan.blade_target = d.get("blade_target", Vector2.ZERO)
	if graph == null:
		return plan
	var pivot := graph.get_by_stable_id(int(d.get("source", 0)))
	if pivot == null:
		return plan
	plan._set_pivot(pivot)
	for id in d.get("blade", [] as Array):
		var member := graph.get_by_stable_id(int(id))
		if member == null:
			continue
		plan._blade_mirror.mirror_add(member)
		plan.blade_nodes.append(member)
	# Straight into the dict, not through [method set_gate_fuse]: the
	# authority already judged these legal, and a peer never re-adjudicates.
	for entry in d.get("fuses", [] as Array):
		var gate := graph.gate_between(graph.get_by_stable_id(int(entry[0])),
				graph.get_by_stable_id(int(entry[1])))
		if gate != null:
			plan._gate_fuses[gate] = float(entry[2])
	# After the pivot, whose arming may clear a reach; before the temps, whose
	# missing catalog returns early.
	plan.elements.read({"shape": d.get("shape", {})})
	var temps: Array = d.get("temps", [])
	if not temps.is_empty() and catalog == null:
		push_warning("MeleeAttackPlan.from_dict: no catalog, %d temp upgrade(s) dropped"
				% temps.size())
		return plan
	for entry in temps:
		var node := graph.get_by_stable_id(int(entry[0]))
		var scene := catalog.by_kind(String(entry[1]))
		if node == null or scene == null or not plan.blade_nodes.has(node):
			continue
		if plan._existing_temp_upgrade(node, scene) == null:
			plan._attach_temp_addon(node, scene)
	return plan


# ── Input ──────────────────────────────────────────────────────────────────

## Arm [param node] as the pivot, dropping any previous pivot and its blade.
## Refused (false, no signal) unless the attacker owns [param node]; re-arming
## the current pivot is a no-op.
func set_pivot(node: SkillNode) -> bool:
	if attacker == null or node == null or node.owned_by != attacker:
		return false
	if node == source:
		return false
	_set_pivot(node)
	_notify_selection_changed()
	return true


## Clear the pivot and every member built on it. False when already empty.
func clear_pivot() -> bool:
	if source == null and blade_nodes.is_empty():
		return false
	reset()
	return true


## Deselect [param node] if it is a member (islanded members go with it),
## otherwise select it plus the shortest owned path joining it to the blade
## set, atomically under the budget. Refused without an armed pivot, on the
## pivot itself, on a node the attacker doesn't own, or on a path that doesn't
## fit.
func toggle_member(node: SkillNode) -> bool:
	if node == null or node == source or not _can_be_blade(node):
		return false
	if blade_nodes.has(node):
		_deselect_blade(node)
	elif not _try_select_path(node):
		return false
	_notify_selection_changed()
	return true


# ── Reach ──────────────────────────────────────────────────────────────────

## Whether [param element] can be this swing's reach
## ([method HitGather.takes_shape]).
func can_reach_with(element: StringName) -> bool:
	return HitGather.takes_shape(element)


## Set the swing's reach to [param points] of [param element], on the cast's
## shape ladder. [method RangedAttackPlan.set_reach]'s contract, in its order:
## an id [method can_reach_with] refuses changes nothing, whatever the points;
## 0 points then clear the reach; anything else writes it. Returns whether the
## plan changed, emitting [signal state_changed] once when it did. Needs no
## pivot and is not gated by the pools — their say is [method validate]'s and
## the launch's.
func set_reach(element: StringName, points: int) -> bool:
	if not _write_reach(elements, element, points):
		return false
	_notify_selection_changed()
	return true


## Drop the swing's reach. Returns whether there was one, emitting
## [signal state_changed] once when there was.
func clear_reach() -> bool:
	if not _drop_reach(elements):
		return false
	_notify_selection_changed()
	return true


# ── Reform ──────────────────────────────────────────────────────────

## Whether `members` — in THIS order — would rebuild a legal blade on `pivot`
## for `attacker`. A pure simulation of the gates a click sequence passes:
## [method _can_be_blade]'s ownership rule plus [method _try_select_blade]'s
## budget and strict adjacency. Touches neither the world nor any plan.
##
## [b]Purity is the design, not an optimisation.[/b] The tempting alternative —
## run [method try_reform] on a scratch plan and roll it back — cannot be used,
## because the rollback goes through [method _clear_pivot], which frees
## `is_temporary` addons off the REAL SkillNodes it names. A feasibility
## question must never be able to destroy a live plan's temp upgrades.
##
## [b]Deliberately not a topology hash[/b] of the owned subgraph, which is what
## was once sketched. Such a hash has to tolerate an allocation
## SUPERSET — the common case, since staking grows territory without
## invalidating an old blade — and a superset-tolerant hash is ill-defined.
## Replaying the gates answers exactly the question asked, is exact rather than
## a lossy proxy, and costs O(members) over `Graph`'s cached adjacency index.
static func can_reform_selection(attacker: Entity, pivot: SkillNode,
		members: Array[SkillNode]) -> bool:
	if attacker == null or attacker.navigator == null:
		return false
	if pivot == null or not is_instance_valid(pivot):
		return false
	# The attacker's own view of the board, same as _is_neighbor_of_blade_set
	# takes — never a caller-supplied Graph.
	var graph := attacker.navigator.graph
	if graph == null:
		return false
	# Pivot ownership, then validate()'s own floor: a pivot with no members is
	# not a launchable blade, so reforming into one would be no win.
	if pivot.owned_by != attacker or members.is_empty():
		return false
	# Mirrors _budget_remaining() for a FRESH selection: temp-upgrade spend is
	# zero there, because reform always builds on a cleared plan.
	if members.size() > int(pivot.get_local_value(_BLADE_SIZE_ID)):
		return false
	# Grown in the stored order, exactly as the replay grows it — so a member
	# reachable only through one listed AFTER it is refused here too, keeping
	# predicate and replay in lockstep. See try_reform on why no reordering.
	var accepted: Dictionary[SkillNode, bool] = {pivot: true}
	for m in members:
		if m == null or not is_instance_valid(m):
			return false
		if m == pivot or accepted.has(m):
			return false
		if m.owned_by != attacker:
			return false
		var adjacent := false
		for other in graph.get_neighbours(m):
			if accepted.has(other):
				adjacent = true
				break
		if not adjacent:
			return false
		accepted[m] = true
	return true


## Rebuild this plan's selection as `pivot` + `members`, replaying the stored
## order through the STRICT single-member primitive. All-or-nothing: refused
## outright, plan untouched, when [method can_reform_selection] says no.
##
## [b]Never [method _try_select_path].[/b] That is the click path's mass-select,
## and on a member that has drifted out of adjacency it silently pulls in a
## shortest path to reach it — reporting success while producing a DIFFERENT,
## larger blade. The requirement is the opposite: grey out rather than half-reform.
## The size check below is what keeps that true if this ever gets rewired.
##
## The stored order is authoring order, which was chain-valid when captured, so
## an unchanged (or merely grown) territory always replays. Accepted
## limitation: a blade still constructible in some OTHER order is refused. No
## reordering search — an honest refusal beats a surprising blade.
##
## A half-built selection is replaced, and its temp-upgrade addons are freed
## with it (that is [method _clear_pivot]'s contract, not a new rule here).
func try_reform(pivot: SkillNode, members: Array[SkillNode]) -> bool:
	if not can_reform_selection(attacker, pivot, members):
		return false
	_clear_pivot()
	_set_pivot(pivot)
	for m in members:
		if _try_select_blade(m):
			continue
		# can_reform_selection just cleared this, so a refusal here means the
		# two have drifted apart. Refuse rather than keep a partial blade.
		push_warning("MeleeAttackPlan.try_reform: gate drift on %s, refused" % m)
		_clear_pivot()
		return false
	if blade_nodes.size() != members.size():
		push_warning("MeleeAttackPlan.try_reform: rebuilt blade differs, refused")
		_clear_pivot()
		return false
	_notify_selection_changed()
	return true


# ── Validation + visualization ─────────────────────────────────────────────

func validate() -> Array[String]:
	var errors: Array[String] = []
	if not source:
		errors.append(&'No source node selected')
	if blade_nodes.is_empty():
		errors.append(&'No blade nodes selected')
	# A reach only on an element that takes a shape, and a bill — the reach's
	# points and the addons' — the pools can pay.
	if elements.shape_points > 0 and not can_reach_with(elements.shape_element):
		errors.append(&'%s gives a swing no reach' % elements.shape_element)
	errors.append_array(_unpaid_lines())
	return errors


func get_node_role(node: SkillNode) -> HighlightRole:
	if node == null:
		return HighlightRole.NONE
	if source != null and node == source:
		return HighlightRole.ORIGIN
	if blade_nodes.has(node):
		return HighlightRole.MEMBER
	# What the cached prediction says will bite back. A pure dictionary
	# read — never a rebuild; see [member _prediction].
	if _predicted_defenders.has(node):
		return HighlightRole.PREDICTED_THREAT
	if _reach_marks(node):
		return HighlightRole.PROPAGATION
	if source != null \
			and attacker != null \
			and node.owned_by == attacker \
			and _budget_remaining() > 0 \
			and _is_neighbor_of_blade_set(node):
		return HighlightRole.IN_RANGE
	return HighlightRole.NONE


## A Fire reach's disc around each seen node the predicted swing lands a contact
## on, carrying Fire's identity. Null without one, and past
## [member reach_preview_max_rings].
func get_range_visual() -> RangeVisual:
	var visual := RangeVisual.new()
	for contacted in _predicted_reaches:
		var ring := _predicted_reaches[contacted].ring
		if ring != null and is_instance_valid(contacted) and _is_seen(contacted):
			visual.rings.append(ring)
	if visual.is_empty() or visual.rings.size() > reach_preview_max_rings:
		return null
	return visual


## Whether the reach marks [param node]: a hostile, seen node some seen
## contact's shape takes in. A contacted node is never marked.
func _reach_marks(node: SkillNode) -> bool:
	if _predicted_reaches.is_empty() or _predicted_reaches.has(node) \
			or node.ownership_bit(attacker) != SkillNode.Ownership.HOSTILE \
			or not _is_seen(node):
		return false
	for contacted in _predicted_reaches:
		if _predicted_reaches[contacted].nodes.has(node) \
				and is_instance_valid(contacted) and _is_seen(contacted):
			return true
	return false


## Visible through [member viewer_vision]; no vision system means no fog.
func _is_seen(node: SkillNode) -> bool:
	return viewer_vision == null or viewer_vision.is_visible(node)


## The pivot points at the blade's centroid (the hilt lies across it); every
## other node, and a pivot with no blade yet, faces nowhere.
func get_node_facing(node: SkillNode) -> Vector2:
	if node == null or node != source or blade_nodes.is_empty():
		return Vector2.ZERO
	var centroid := Vector2.ZERO
	for b in blade_nodes:
		centroid += b.global_position
	centroid /= float(blade_nodes.size())
	return (centroid - source.global_position).normalized()


## Pivot 0, members 1..n in [member blade_nodes] order (the ripple's
## sequence), anything else -1.
func get_node_order(node: SkillNode) -> int:
	if node == null:
		return -1
	if node == source:
		return 0
	var i := blade_nodes.find(node)
	return i + 1 if i >= 0 else -1


## Current cap on `blade_nodes.size()` — reads `blade_size` node-locally off
## the pivot (wielder baseline merged with node-local addons, e.g. a
## "greatsword pivot" granting local blade_size). Defaults to 1 when there's
## no pivot yet (e.g. a stat-less test entity).
func max_blades() -> int:
	if source == null:
		return 1
	return int(source.get_local_value(_BLADE_SIZE_ID))


## The most one swing may spend of currency [param id]: `blade_size` is
## [method max_blades], an element's count stat is what that element's pool
## holds (the count itself caps nothing), and a `<concept>_aspect` is the
## attacker's live stat, floored. Placing consumes none of them; only an
## element is paid, at launch ([method element_bill]).
func currency_cap(id: StringName) -> int:
	if id == _BLADE_SIZE_ID:
		return max_blades()
	return held_toward(attacker, id)


## What [param entity] holds toward temp cost [param id]: an element cost's
## banked points ([method ElementPool.held], what the swing pays from), any
## other cost's live count. Not for `blade_size`, which is read off a pivot
## ([method max_blades]).
static func held_toward(entity: Entity, id: StringName) -> int:
	var element := _element_of(id)
	if element != null:
		return ElementPool.held(entity, element.id())
	return AspectCurrency.cap_of(entity, id)


## The element whose pool pays currency [param id], or null for `blade_size`
## and every `<concept>_aspect`.
static func _element_of(id: StringName) -> Element:
	return ElementRoster.shared().for_stat(id)


## The reach's points plus the carried temps' element costs, summed per element
## id; the swing pays it once, whatever it contacts. Read off the plan's own
## content, never off what the pools hold: the plan outlives its own payment.
func element_bill() -> Dictionary[StringName, int]:
	var bill := elements.bill()
	for priced in temp_prices():
		var costs: Dictionary = priced[1]
		for id: StringName in costs:
			var element := _element_of(id)
			if element != null and costs[id] > 0:
				bill[element.id()] = bill.get(element.id(), 0) + int(costs[id])
	return bill


## What the swing bills per element beside its reach: [method element_bill] less
## [member elements]' shape. A new reach is paid from what this leaves.
func element_bill_beside_reach() -> Dictionary[StringName, int]:
	var bill := element_bill()
	if elements.shape_points > 0:
		bill[elements.shape_element] -= elements.shape_points
	return bill


## What the swing spends of currency [param id]: 1 `blade_size` per member plus
## every carried temp's cost vector entry for [param id], plus the reach's
## points when [param id] is its element's count stat.
func currency_spent(id: StringName) -> int:
	var total := blade_nodes.size() if id == _BLADE_SIZE_ID else 0
	var element := _element_of(id)
	if element != null:
		total += elements.spent_on(element.id())
	return total + _temp_spent(id)


func currency_remaining(id: StringName) -> int:
	return currency_cap(id) - currency_spent(id)


## The carried temps' summed cost of currency [param id], each priced as the
## next of its kind ([method temp_prices]).
func _temp_spent(id: StringName) -> int:
	var total := 0
	for priced in temp_prices():
		total += (priced[1] as Dictionary).get(id, 0)
	return total


## Every carried temp as `[addon, cost vector]`, the i-th of a kind (scan order)
## priced at `get_temp_costs(i)`. The count is derived, never stored, and a
## kind's sum is order-free — removing one re-prices the rest. Every reader of
## a carried temp's cost (the tray's pips included) goes through this.
func temp_prices() -> Array:
	var seen: Dictionary = {}
	var out: Array = []
	for node in _temp_upgrade_carriers():
		for a in node.get_addons():
			if not a.is_temporary:
				continue
			var kind := a.get_kind()
			var already: int = seen.get(kind, 0)
			seen[kind] = already + 1
			out.append([a, a.get_temp_costs(already)])
	return out


## How many temps of `scene`'s kind the swing carries.
func temp_count_of(scene: PackedScene) -> int:
	var n := 0
	for node in _temp_upgrade_carriers():
		for a in node.get_addons():
			if a.is_temporary and a.get_kind() == scene.resource_path:
				n += 1
	return n


## Budget left for blade-member selection AND temp upgrades — one shared
## pool, so both callers (get_node_role / _try_select_blade / temp-upgrade
## gating) read the same number instead of each recomputing it.
func _budget_remaining() -> int:
	return currency_remaining(_BLADE_SIZE_ID)


## The `blade_size` the carried temps spend (pivot + selected members) —
## members excluded. Reads real addon state, no tracked total to drift.
func temp_upgrade_cost_total() -> int:
	return _temp_spent(_BLADE_SIZE_ID)


## The `blade_size` spent by carried temps of `scene`'s kind specifically — the
## per-kind breakdown of [method temp_upgrade_cost_total].
func temp_upgrade_cost_for(scene: PackedScene) -> int:
	var total := 0
	for priced in temp_prices():
		if (priced[0] as SkillNodeAddon).get_kind() == scene.resource_path:
			total += (priced[1] as Dictionary).get(_BLADE_SIZE_ID, 0)
	return total


## What one more temp of `scene`'s kind would cost this swing, every currency.
func next_temp_costs(scene: PackedScene) -> Dictionary[StringName, int]:
	return SkillNodeAddon.temp_costs_of(scene, temp_count_of(scene))


## Can the swing pay `scene`'s whole cost vector out of what is left in each
## currency? `scene`'s scene must also be [member SkillNodeAddon.temp_placeable].
func _affords(scene: PackedScene) -> bool:
	if not SkillNodeAddon.temp_placeable_of(scene):
		return false
	return _short_currencies(scene).is_empty()


## Is some `<concept>_aspect` of `scene`'s cost vector short?
func _short_of_aspect(scene: PackedScene) -> bool:
	return _short_currencies(scene).any(func(id: StringName) -> bool:
		return id != _BLADE_SIZE_ID and _element_of(id) == null)


## Is some element pool of `scene`'s cost vector short?
func _short_of_pool(scene: PackedScene) -> bool:
	return _short_currencies(scene).any(func(id: StringName) -> bool:
		return _element_of(id) != null)


## Every currency one more temp of `scene`'s kind would overspend.
func _short_currencies(scene: PackedScene) -> Array[StringName]:
	var out: Array[StringName] = []
	var costs := next_temp_costs(scene)
	for id in costs:
		if currency_remaining(id) < costs[id]:
			out.append(id)
	return out


## The swing's temp upgrades as one overlay on [param node]'s read of
## [param stat_id]: the local modifiers of the temps ON [param node], plus the
## entity-wide modifiers of every temp anywhere on the blade. Each enters as a
## copy scaled to its carrier's allocation level — the permanent addon's law —
## and is placed by [method ModifierBins.add] against [param node]'s board.
## Empty for a node off the blade or with nothing to fold. Built per call: a
## blade is a handful of vertices, and a cache would be a second copy of plan
## state to invalidate. A modifier on an ancestor of [param stat_id] folds too.
func overlays_for(node: SkillNode, stat_id: StringName) -> Array[ModifierBins]:
	var out: Array[ModifierBins] = []
	var carriers := _temp_upgrade_carriers()
	if node == null or not carriers.has(node):
		return out
	var bins := ModifierBins.new()
	bins.board = node.node_board
	var any := false
	for carrier in carriers:
		var level := carrier.state.last_allocation_level
		for a in carrier.get_addons():
			if not a.is_temporary:
				continue
			var mods: Array[StatModifier] = a.get_entity_modifiers().duplicate()
			if carrier == node:
				mods.append_array(a.get_local_modifiers())
			for m in mods:
				if m == null:
					continue
				for leaf in m.flatten():
					if not _targets(leaf.stat_id, stat_id):
						continue
					var scaled := _temp_scaler.scaled_copy(leaf, 1, level)
					if scaled != null:
						bins.add(scaled, node.node_board)
						any = true
	if any:
		out.append(bins)
	return out


## The scaling law [method overlays_for] borrows — stateless, one per plan.
var _temp_scaler := LocalScaleMutator.new()


## This swing's number for [param node]'s [param stat_id]: the node's local
## read with the swing's temp overlays ([method overlays_for]) and a Frozen
## node's concentrate ([method BladeVertexFill.frozen_overlay]) folded in.
## [code]null[/code] for a node not in the plan (neither pivot nor member) —
## "no swing view", so a reader falls back to the bare node.
func swing_value(node: SkillNode, stat_id: StringName) -> Variant:
	if node == null or not _temp_upgrade_carriers().has(node):
		return null
	var overlays := overlays_for(node, stat_id)
	# A Frozen member's concentrate, off the read its vertex copies at build.
	overlays.append_array(BladeVertexFill.frozen_overlay(
			TerrainRead.of(node.get_combat(), node), node, stat_id))
	return node.get_local_value_with(stat_id, overlays)


static func _targets(mod_stat: StringName, read_stat: StringName) -> bool:
	return mod_stat == read_stat or StatRegistry.ancestors_of(read_stat).has(mod_stat)


## The pivot plus the selected members — every node a temp upgrade may sit on.
func _temp_upgrade_carriers() -> Array[SkillNode]:
	var nodes: Array[SkillNode] = []
	if source != null:
		nodes.append(source)
	nodes.append_array(blade_nodes)
	return nodes


## Every carried temp upgrade as `{node, scene}`, in carrier order (pivot,
## then [member blade_nodes], then each node's addon order) — blade order, not
## placement time. Derived from the carriers, never stored; it changes exactly
## when [signal AttackPlan.state_changed] fires.
func placed_temp_upgrades() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for node in _temp_upgrade_carriers():
		for a in node.get_addons():
			if a.is_temporary:
				out.append({&"node": node, &"scene": load(a.get_kind()) as PackedScene})
	return out


## True if `node` (a selected member — the pivot is never a valid target, it
## drives the swing and has no meaningful collision area) can receive
## `scene`: an open addon slot, no unique-collision, and the combined
## member + upgrade spend stays within max_blades(). Membership in the
## catalog is not the plan's question; [member SkillNodeAddon.temp_placeable] is.
func can_apply_temp_upgrade(node: SkillNode, scene: PackedScene) -> bool:
	if scene == null or node == null or node == source or not blade_nodes.has(node):
		return false
	if not node.can_attach_addon(scene.resource_path):
		return false
	return _affords(scene)


## Whether ANY currently-eligible node could accept `upgrade` right now —
## cheap plan-level affordability check for UI button enablement, independent
## of which specific node gets clicked.
func has_temp_upgrade_budget(scene: PackedScene) -> bool:
	return scene != null and source != null and _affords(scene)


## Spend budget and attach a real `scene` addon to `node`. Returns false
## (no-op) if can_apply_temp_upgrade() rejects it.
func apply_temp_upgrade(node: SkillNode, scene: PackedScene) -> bool:
	if not can_apply_temp_upgrade(node, scene):
		return false
	_attach_temp_addon(node, scene)
	_notify_selection_changed()
	return true


## The attach itself, ungated — [method apply_temp_upgrade] gates it for the
## planning seat, [method from_dict] trusts the wire and leaves cost to launch.
func _attach_temp_addon(node: SkillNode, scene: PackedScene) -> void:
	var addon := scene.instantiate() as SkillNodeAddon
	addon.is_temporary = true
	node.add_child(addon)


## How far the plan's spend runs past [method max_blades]: one blade-size unit
## per member plus every temp upgrade's cost. The host's launch-time
## affordability sum (ADR 0035) — a new cost type joins this sum.
func budget_overrun() -> int:
	return maxi(0, -_budget_remaining())


## How far the carried temps run past their `<concept>_aspect` caps, summed
## over aspects — the host's launch-time aspect check (ADR 0035). An element
## cost is [method element_bill]'s to judge, never counted here.
func aspect_overrun() -> int:
	var ids: Array[StringName] = []
	for node in _temp_upgrade_carriers():
		for a in node.get_addons():
			if not a.is_temporary:
				continue
			for id in a.get_temp_costs():
				if id != _BLADE_SIZE_ID and _element_of(id) == null and not ids.has(id):
					ids.append(id)
	var total := 0
	for id in ids:
		total += maxi(0, -currency_remaining(id))
	return total


## Refund `node`'s temp upgrades of [param scene]'s kind — every kind when
## null — freeing the attached addons.
func remove_temp_upgrade(node: SkillNode, scene: PackedScene = null) -> void:
	if _free_temp_addons(node, scene):
		_notify_selection_changed()


## `node`'s currently-attached temp addon of `scene`'s kind, or null.
func _existing_temp_upgrade(node: SkillNode, scene: PackedScene) -> SkillNodeAddon:
	if node == null or scene == null:
		return null
	for a in node.get_addons():
		if a.is_temporary and a.get_kind() == scene.resource_path:
			return a
	return null


## Why [param node] refuses [param scene] — the `node_action_denied` reason the
## seat announces when [method can_toggle_temp_upgrade] says no.
func temp_upgrade_denial_reason(node: SkillNode, scene: PackedScene) -> String:
	if not node.can_attach_addon(scene.resource_path):
		return "temp_upgrade_denied_slot_full"
	if _short_of_aspect(scene):
		return "temp_upgrade_denied_aspect"
	if _short_of_pool(scene):
		return "temp_upgrade_denied_pool"
	return "temp_upgrade_denied_budget"


## Would [method toggle_temp_upgrade] change anything? Composed from the two
## halves that method already branches on, never a third copy of either — a
## refund is always legal, so the only question a fresh apply has to answer is
## `can_apply_temp_upgrade`.
func can_toggle_temp_upgrade(node: SkillNode, scene: PackedScene) -> bool:
	if node == null or scene == null:
		return false
	if _existing_temp_upgrade(node, scene) != null:
		return true
	return can_apply_temp_upgrade(node, scene)


## The [param offered] kinds a pick on [param node] would change right now, in
## [param offered]'s order (the caller's canonical order, so a fan built from it
## never reshuffles): every kind [method can_apply_temp_upgrade] admits, plus
## every kind [param node] already carries, whose pick refunds it. Composed from
## [method can_toggle_temp_upgrade], never a copy of its rules. A carried kind
## missing from [param offered] is not added.
func placeable_temp_kinds(node: SkillNode, offered: Array[PackedScene]) -> Array[PackedScene]:
	var out: Array[PackedScene] = []
	for scene in offered:
		if can_toggle_temp_upgrade(node, scene):
			out.append(scene)
	return out


## Click-to-toggle entry point for the UI: if `node` already carries
## this exact temp upgrade, refund it (same shape as a blade-member toggle);
## otherwise try to apply a new one. Returns true if anything changed.
func toggle_temp_upgrade(node: SkillNode, scene: PackedScene) -> bool:
	if _existing_temp_upgrade(node, scene) != null:
		remove_temp_upgrade(node, scene)
		return true
	return apply_temp_upgrade(node, scene)


## Frees every is_temporary addon on `node` of [param scene]'s kind, or of
## every kind when null. The one place temp-upgrade removal is written — every
## mutation site below calls this instead of duplicating the free loop.
## Returns true if anything was freed.
func _free_temp_addons(node: SkillNode, scene: PackedScene = null) -> bool:
	var freed := false
	for a in node.get_addons():
		if a.is_temporary and (scene == null or a.get_kind() == scene.resource_path):
			node.remove_child(a)
			a.queue_free()
			freed = true
	return freed


# ── State mutations (all assume legitimacy already gated) ──────────────────

func _set_pivot(node: SkillNode) -> void:
	_clear_pivot()
	source = node
	_ensure_mirror()
	_blade_mirror.mirror_add(node)


func _clear_pivot() -> void:
	_ensure_mirror()
	var had_selection := source != null or not blade_nodes.is_empty()
	# Mutate all plan state first, free addons last: remove_child fires
	# _detach_addon synchronously (modifier removal touches stat-board
	# signals), so a handler reacting to that mid-call must never see a
	# half-updated plan.
	var to_free: Array[SkillNode] = blade_nodes.duplicate()
	for b in blade_nodes:
		_blade_mirror.mirror_remove(b)
	blade_nodes.clear()
	if source != null:
		to_free.append(source)
		_blade_mirror.mirror_remove(source)
	source = null
	# Arming the first pivot clears none, so a reach set ahead of it stays.
	if had_selection:
		elements.set_shape(&"", 0)
	for n in to_free:
		_free_temp_addons(n)


func _try_select_blade(node: SkillNode) -> bool:
	if _budget_remaining() <= 0:
		return false
	if not _is_neighbor_of_blade_set(node):
		return false
	_ensure_mirror()
	_blade_mirror.mirror_add(node)
	blade_nodes.append(node)
	return true


## Mass-select: `node` doesn't have to be adjacent to the current blade set —
## if it's further out, select the shortest owned-territory path leading to
## it too, as one atomic toggle. Gated by the same budget as a single member;
## a path that doesn't fit is rejected outright (no partial selection).
func _try_select_path(node: SkillNode) -> bool:
	if _is_neighbor_of_blade_set(node):
		return _try_select_blade(node)
	if attacker == null or attacker.navigator == null:
		return false
	var blade_set: Array[SkillNode] = [source]
	blade_set.append_array(blade_nodes)
	# node -> ... -> nearest blade-set member, inclusive of both ends.
	var path := attacker.navigator.shortest_path_to_any(node, blade_set)
	if path.is_empty():
		return false
	# The last element is already selected; everyone else is the excursion.
	var to_add := path.slice(0, path.size() - 1)
	if to_add.size() > _budget_remaining():
		return false
	# Add from the blade-set end outward so every step lands adjacent to an
	# already-selected node, same legality _try_select_blade enforces.
	to_add.reverse()
	for n in to_add:
		_try_select_blade(n)
	return true


func reset() -> void:
	if source == null and blade_nodes.is_empty() and elements.shape_points <= 0:
		return
	_clear_pivot()
	elements.set_shape(&"", 0)
	_notify_selection_changed()


func _deselect_blade(node: SkillNode) -> void:
	_ensure_mirror()
	# Snapshot the cascade BEFORE we touch the mirror — the islanded set
	# is everything reachable from the about-to-be-dropped node but no
	# longer from the pivot. Removing `node` from the mirror first would
	# leave its component dangling and the query would over-report.
	var islanded := _blade_mirror.nodes_islanded_by_removing(node, source)
	_blade_mirror.mirror_remove(node)
	blade_nodes.erase(node)
	for n in islanded:
		_blade_mirror.mirror_remove(n)
		blade_nodes.erase(n)
	_free_temp_addons(node)
	for n in islanded:
		_free_temp_addons(n)


# ── Internals ──────────────────────────────────────────────────────────────

func _ensure_mirror() -> void:
	if _blade_mirror != null:
		return
	_blade_mirror = GraphMirror.new()
	if attacker != null and attacker.navigator != null:
		_blade_mirror.graph = attacker.navigator.graph


func _can_be_blade(node: SkillNode) -> bool:
	if attacker == null or node == null:
		return false
	if node.owned_by != attacker:
		return false
	if source == null or node == source:
		return false
	return true


## Scan artifacts from the most recent [method resolve] call — the exact
## trajectory / hit events that produced [member last_events]'s owning
## [AttackOutcome]. [MeleePreview] replays THESE (never a fresh rescan) so the
## live swing's animation can't drift from the damage BattleSystem already
## applied synchronously off [method resolve]'s outcome: a rescan taken
## after the depletion cascade would rebuild [method collect_target_excludes]
## against the post-cascade world and re-derive damage from a fresh blade
## state, drifting from what [OutcomeApplier] actually landed — a bug about
## replaying a finished mutation, not a reason to freeze the LANDING gate
## itself. This moves that gate to consumption time deliberately; see
## [BladePopResolver.LiveGate] and docs/domain/attack-timeline.md.
var last_trajectory: BladeTrajectory = null
var last_events: Array[BladeHitEvent] = []
## What the swing's pop gate settled — [member last_live_gate]'s own `result`,
## under the name its readers ([MeleePreview], which draws the dead vertices)
## have always used. Complete by the time [method resolve_against] returns,
## because that method lands the outcome before it returns; there is no longer a
## separate pre-swing estimate for this to disagree with.
var last_pops: BladePopResolver.Result = null
## The gate driving the swing — [method BladeDamageInstance.land_on] calls
## [method BladePopResolver.LiveGate.admit] on this exact instance, once per
## hit, in true land order, as [OutcomeApplier] applies [member last_hits]. Its
## `result` accumulates what ACTUALLY happened: the applier's accepted set,
## never a rescan. Null until [method resolve_against] runs, and complete once
## it has.
##
## [b]It is complete on return, but the pop CUE still does not come from
## here.[/b] This gate runs against the shadow world the authority
## computes on, so nothing it does may announce itself (the requirement that
## the cue ride the mutation clock is what that would break). The pop is
## recorded onto the hit and emitted by [method OutcomeApplier.land_one] on the
## live replay — see [member HitInstance.popped_vertex]. Do not reintroduce an
## announcement here or in [MeleePreview]'s animation replay; racing two timers
## at the same `t` is the disease, not the fix.
var last_live_gate: BladePopResolver.LiveGate = null
## The [DamageInstance]s (concretely [BladeDamageInstance]) [method resolve]
## built from [member last_events] — one per VERTEX event, in order, whether or
## not it will actually land (that decision is [member last_live_gate]'s, made
## at [method BladeDamageInstance.land_on] time).
##
## [b]An EDGE event has no entry here[/b], so this is a subsequence of
## [member last_events] rather than a parallel array. ADR 0005: nodes deal
## damage, edges give rigidity. An edge contact is real — it is what stops a
## bunker entering the blade's interior — but it carries no damage, and minting
## a zero-amount [DamageInstance] for it would still buy a crit roll, a
## schedule entry, a landing beat and a line in the [AttackRecord]. That is a
## change to the COUNTING RULE with no gameplay content behind it, which is the
## thing `docs/design/combat_system.md` says to leave alone. Edge contacts live
## on in [member last_events] for the visual playback and for the bunker
## break. The reveal can show [member HitInstance.effective_amount] (set by
## [method SkillNode.take_damage] when the real applier landed it) instead of
## re-deriving damage from a freshly rebuilt blade state, which drifts from
## what actually landed. Every [HitInstance] kind the swing produced — a
## damage per vertex contact, and a rider [StatusInstance] behind a
## toxic vertex's; readers that want damage filter with `is DamageInstance`
## ([method AttackOutcome.damage_hits]'s shape).
var last_hits: Array[HitInstance] = []


## The prediction [MeleePreview] draws and [method get_node_role] marks off:
## this exact selection, resolved once against a shadow world, cached until the
## selection changes. Null when nothing has asked for one yet, when the
## plan is invalid, or from the moment the selection moves until the next
## [method refresh_prediction].
##
## [b]Nothing here rebuilds it lazily on read.[/b] A melee resolve is a ~70
## sample physics scan plus a shadow snapshot — an order of magnitude past
## [MagicAttackPlan]'s graph walk, which CAN afford to rebuild inside
## [method get_node_role]. Doing that here would fire a full resolve per overlay
## repaint, and worse: a committed swing's forced-dealloc cascade emits
## [signal HighlightProvider.state_changed] per step, so a repaint-driven
## rebuild would resolve the half-dead plan once per cascade step, mid-swing.
## The refresh is therefore PUSHED, by the one surface that wants it —
## [method MeleePreview._refresh], which already gates on `_live_swing` and
## `is_valid()`. A machine with no preview mounted pays nothing.
var _prediction: SwingResult = null
## How many times [method refresh_prediction] has actually run a resolve, for
## the whole life of this plan. The acceptance-5 counter: N preview
## cycles on an unchanged selection must leave this at 1.
var prediction_runs: int = 0
## The slice run in flight, or null. Non-null exactly between the first
## [method advance_prediction] of a selection and the one that completes it or
## the [method _invalidate_prediction] that cancels it.
var _pending_prediction: SwingResolve = null
## The shadow world [member _pending_prediction] is resolving against, held
## open across frames and freed on completion or cancellation. Never the live
## world — a prediction mutates nothing real.
var _pending_world: CombatWorld = null
## Defenders the cached prediction says will pop a vertex or shatter an edge,
## as a set — read by [method get_node_role] with no work of its own.
var _predicted_defenders: Dictionary[SkillNode, bool] = {}
## The reach's shape around each distinct node a contact of the cached
## prediction lands on, the reach alone. Filled with the prediction and dropped
## with it; ownership and fog are asked live per read.
var _predicted_reaches: Dictionary[SkillNode, ShapeReach] = {}

## A MIRROR's committed-swing draw-only resim, in flight, or null. Not
## the aim-time [member _pending_prediction] — that one runs before a commit
## and is cancellable; this one runs AFTER a commit, for a swing that is
## already decided ([AttackRecord] already applied elsewhere per ADR 0002), so
## it always runs to completion rather than being invalidated mid-flight.
var _replay_run: SwingResolve = null
## The shadow world [member _replay_run] resolves against, held open across
## frames and freed on completion — never the live world, same contract as
## [member _pending_world].
var _replay_world: CombatWorld = null


## The viewing seat's fog, set by whoever mints the plan for a seat; null means
## no fog. The reach's drawing reads it live per repaint and never writes it.
var viewer_vision: VisionSystem = null
## The most Fire rings [method get_range_visual] draws, one per seen contacted
## node: past this many it draws none and the node marks stand alone, so a long
## blade cannot carpet the board in circles. Tentative, easy to change.
var reach_preview_max_rings: int = 8

## The cached prediction for the current selection, or null if there is none.
## A pure read — see [member _prediction] for why this never rebuilds.
func prediction() -> SwingResult:
	return _prediction


## Resolve the current selection against a throwaway shadow and cache it.
##
## Idempotent per selection: a second call with the cache still warm is a no-op,
## which is what keeps [member prediction_runs] at 1 across a preview loop that
## rebuilds its ghost forever. [method _invalidate_prediction] is what makes the
## next call do work again.
##
## The shadow is freed on every path — it holds the reference cycles
## [method EntityCombat.free_shadow] documents. What survives it is safe to
## keep: a [BladePopResolver.Pop] names its defender by [SkillNode] (identity,
## not state), and the trajectory is plain geometry.
##
## [b]The seed is deliberately NOT stamped.[/b] A preview runs on the unstamped
## (0) crit stream; the committed swing stamps a fresh one. Pops and shatters do
## not read damage — a pop is a one-shot vertex or Frozen ground, a shatter is strain — so
## the two agree in every ordinary case. They can part only where a crit-driven
## kill cascades and changes a later defender's board mid-swing. That is one
## more entry on the list of accepted mispredicts, not a reason to show the
## player a roll that has not happened yet.
##
## An invalid plan has no prediction: a no-op.
func refresh_prediction() -> void:
	if not is_valid():
		_cancel_pending_prediction()
		return
	# ONE implementation, driven to the end: an unbounded budget makes
	# [method advance_prediction] bake the whole remaining swing in one call,
	# which is exactly what this method used to do inline.
	while not advance_prediction(0):
		pass


## Resolve at most [param max_steps] more trajectory samples of the current
## selection's prediction, and report whether a COMPLETE one is now cached.
## A budget of 0 or less means "the whole remaining swing", which is
## [method refresh_prediction].
##
## [b]This is the aim-time path.[/b] A melee resolve is a ~72 sample
## physics scan and it used to run whole, synchronously, on every node click
## while aiming — a multi-frame stall on the one input the player is watching
## for an answer to. It is draw-only and nothing replays it, so it carries none
## of the determinism obligations the authoritative resolve does and can simply
## be stepped: [MeleePreview] pumps a frame's worth per frame and draws the
## partial arc it has, which is the picture the player wants ("roughly where
## does this go") sooner than a finished one would arrive.
##
## Threading it was the rejected alternative — [WorkerThreadPool] is the
## answer for the AUTHORITATIVE resolve, which has the wind-up to hide
## behind. Here there is no wind-up, and a partial picture beats a whole one
## that arrives later.
##
## The in-flight run holds the shadow world open across frames; every input to
## the resolve routes through [method _invalidate_prediction], which cancels it
## and frees that shadow, so a superseded slice can never finish or overwrite a
## fresher prediction.
func advance_prediction(max_steps: int) -> bool:
	if _prediction != null:
		return true
	if not is_valid():
		_cancel_pending_prediction()
		return false
	if _pending_prediction == null:
		_pending_world = CombatWorld.shadow()
		_pending_prediction = _new_run(swing_context(_pending_world))
		# Counted per RUN, not per slice: one logical prediction per selection is
		# what this number has always meant.
		prediction_runs += 1
	if not _pending_prediction.advance(max_steps):
		return false
	_prediction = _pending_prediction.result
	_cancel_pending_prediction()
	for pop in _prediction.pops.pops:
		if pop.defender != null:
			_predicted_defenders[pop.defender] = true
	_cache_predicted_reaches()
	return true


## Read off the hits, by the gather's own gate: the reach is what each contact
## carried, and a refused contact spreads nothing. Go-off copies and riders are
## no [BladeDamageInstance].
func _cache_predicted_reaches() -> void:
	for hit in _prediction.hits:
		var contact := hit as BladeDamageInstance
		if contact == null or contact.cast_shape == null or contact.cast_shape_points <= 0 \
				or not contact.landed() or _predicted_reaches.has(contact.target):
			continue
		_predicted_reaches[contact.target] = ShapeReach.of(
				contact.cast_shape, contact.cast_shape_points, contact.target)


## The prediction to DRAW: the completed one when there is one, otherwise the
## partial an in-flight slice run has produced so far. Its trajectory, events
## and hits are the live arrays the run is still appending to — read them, never
## hold them past an invalidation.
##
## [method prediction] stays the strict accessor (complete or nothing); this is
## the one surface that wants a half-drawn arc.
func prediction_partial() -> SwingResult:
	if _prediction != null:
		return _prediction
	return _pending_prediction.result if _pending_prediction != null else null


## True while a sliced resolve is part-way through. For a caller deciding
## whether to keep pumping.
func is_predicting() -> bool:
	return _pending_prediction != null


## The trajectory-time length the in-flight slice run will finish at, or the
## completed prediction's own duration once there is one. The aim-time twin of
## [method replay_duration], for the same reason: [MeleePreview]'s loop
## sizes its playback tween off this so the ghost mounted on the click frame
## keeps arcing as the slices land behind the playhead, rather than ending at
## the first slice's [method BladeTrajectory.duration] and starting over.
func prediction_duration() -> float:
	if _pending_prediction != null:
		return _pending_prediction.total_duration()
	return _prediction.trajectory.duration() \
			if _prediction != null and _prediction.trajectory != null else 0.0


## Drop the cached prediction, and CANCEL any slice run in flight. Called from
## every site that emits [signal HighlightProvider.state_changed] — the
## selection, the swing direction, the reach and the temp-upgrade set are all inputs to the
## resolve.
func _invalidate_prediction() -> void:
	_prediction = null
	_predicted_defenders.clear()
	_predicted_reaches.clear()
	_cancel_pending_prediction()


## The world under this swing was replaced (a resync landed): the selection
## stands, what it was predicted against does not.
func world_moved() -> void:
	_notify_selection_changed()


## Release the in-flight run and its shadow world. The run is simply dropped:
## it holds no handle on anything real (its landings went into the shadow), so
## letting it go IS the cancellation — nothing left alive can write a stale
## result over a fresher one.
func _cancel_pending_prediction() -> void:
	_pending_prediction = null
	if _pending_world != null:
		_pending_world.free_shadow()
		_pending_world = null


## Drop the prediction and tell the surfaces. Every site in this plan that used
## to emit [signal HighlightProvider.state_changed] goes through here instead:
## the selection, the swing direction, the reach and the temp-upgrade set are all inputs to
## the resolve, so "the state changed" and "the prediction is stale" are the same
## event and must never be able to drift apart.
func _notify_selection_changed() -> void:
	_invalidate_prediction()
	state_changed.emit()


## Start a MIRROR's committed-swing draw-only resim, stepped across
## frames rather than baked whole before [method MeleePreview.launch] can even
## begin. Per ADR 0002 every hit, pop and damage number this swing will show
## already comes off the confirmed [AttackRecord], replayed on the real world
## by [method BattleSystem.apply_launch_command] — this run exists only to
## draw a plausible arc, so [param substeps] / [param enable_length_scaling]
## are a pure graphics knob with zero correctness consequence.
##
## Idempotent: a second call while one is already in flight is a no-op, so a
## caller need not track whether it already started one.
##
## Publishes [member last_trajectory] / [member last_events] / [member
## last_pops] / [member last_live_gate] to the run's LIVE arrays immediately,
## the same "published now, not at the end" shape [SwingResolve] already uses
## for the aim-time preview — a reader that looks at them before the run
## finishes sees the partial picture and nothing stale.
func begin_replay_resolve(substeps: int, enable_length_scaling: bool) -> void:
	if _replay_run != null:
		return
	_replay_world = CombatWorld.shadow()
	_replay_run = _new_run(
			swing_context(_replay_world, substeps, enable_length_scaling))
	last_trajectory = _replay_run.result.trajectory
	last_events = _replay_run.result.events
	last_hits = _replay_run.result.hits
	last_pops = _replay_run.result.pops
	last_live_gate = _replay_run.result.live_gate


## Step the in-flight replay resolve by at most [param max_steps] samples.
## True once it is fully resolved — including when nothing was in flight, so a
## caller can call this unconditionally every frame. Frees the shadow world on
## the completing call, same as [method _cancel_pending_prediction].
func advance_replay_resolve(max_steps: int) -> bool:
	if _replay_run == null:
		return true
	if not _replay_run.advance(max_steps):
		return false
	_replay_run = null
	if _replay_world != null:
		_replay_world.free_shadow()
		_replay_world = null
	return true


## True while a mirror's committed-swing resim is still stepping. For
## [MeleePreview]'s frame pump to know whether there is work to do.
func is_replaying() -> bool:
	return _replay_run != null


## The trajectory-time length the in-flight replay resolve will finish at, or
## the already-finished trajectory's own duration once there is no run left.
## For [method MeleePreview.launch] to size its playback tween correctly
## whether or not the resim driving it is done — see [method
## SwingResolve.total_duration] for why [method BladeTrajectory.duration]
## cannot answer this mid-flight.
func replay_duration() -> float:
	if _replay_run != null:
		return _replay_run.total_duration()
	return last_trajectory.duration() if last_trajectory != null else 0.0


func resolve_against(world: CombatWorld) -> AttackOutcome:
	var swing := _resolve_swing(world)
	# Publishing is all that separates the committed resolve from the preview
	# one. An invalid plan leaves the previous swing's artifacts in place
	# rather than nulling them — behaviour this refactor preserves, because
	# `_resolve_swing` returns early with a null trajectory and the guard below
	# is what used to be the early `return outcome`.
	if swing.trajectory != null:
		last_trajectory = swing.trajectory
		last_events = swing.events
		last_hits = swing.hits
	if swing.live_gate != null:
		last_live_gate = swing.live_gate
		last_pops = swing.pops
	return swing.outcome


## Everything a [SwingResolve] run of THIS selection consumes, as one value
## the plan is one builder of a [SwingContext], never the thing the
## resolver holds. An invalid plan yields a context with a null `state`, which
## the resolver treats as "done before the first step": the guard order
## ([method is_valid] before [method build_blade_state]) is the one the
## resolver used to run inline.
##
## [param substeps] / [param enable_length_scaling] are the draw-only
## fidelity knobs — only [method begin_replay_resolve] ever lowers them.
func swing_context(world: CombatWorld,
		substeps: int = BladeSim.DEFAULT_SUBSTEPS,
		enable_length_scaling: bool = true) -> SwingContext:
	var ctx := SwingContext.new()
	ctx.world = world
	ctx.resolve_seed = resolve_seed
	ctx.substeps = substeps
	ctx.enable_length_scaling = enable_length_scaling
	ctx.swing_duration = SWING_DURATION
	if not is_valid():
		return ctx
	ctx.state = build_blade_state()
	if ctx.state == null:
		return ctx
	ctx.drivers = build_drivers(ctx.state)
	ctx.space_state = source.get_world_2d().direct_space_state
	ctx.excludes = collect_target_excludes()
	ctx.graph = attacker.navigator.graph \
			if attacker != null and attacker.navigator != null else null
	ctx.attacker = attacker
	ctx.origin = source
	ctx.hit_source = self
	ctx.overlays_for = overlays_for
	if elements.shape_points > 0:
		ctx.reach = ElementRoster.shared().by_id(elements.shape_element)
		ctx.reach_points = elements.shape_points
	return ctx


## The one implementation of "swing this blade and land what it hits". See
## [SwingResult] for why the artifacts come back in a bundle instead of being
## written onto this plan.
func _resolve_swing(world: CombatWorld) -> SwingResult:
	var run := _new_run(swing_context(world))
	# Unbounded: one optimistic bake per severance, exactly the loop this method
	# is the loop [SwingResolve] now holds. The slice budget is
	# the ONLY thing the preview varies — see that class for why there is not a
	# second chunked path.
	while not run.advance(0):
		pass
	return run.result


## The one place a [SwingResolve] of THIS plan is minted — the prediction, the
## committed resolve and the peer's draw-only replay all arm the same fuses.
## A fuse whose gate is no longer [method fusable_gates] (closed, frozen, or
## outside the blade since it was armed) is dropped here, silently:
## acceptance 4, a no-op rather than an error.
func _new_run(ctx: SwingContext) -> SwingResolve:
	var run := SwingResolve.new(ctx)
	if _gate_fuses.is_empty() or ctx.state == null:
		return run
	var selection: Array[SkillNode] = [source]
	selection.append_array(blade_nodes)
	for gate in fusable_gates():
		if _gate_fuses.has(gate):
			run.arm_fuse(gate, _gate_fuses[gate], _blade_edge_of(ctx.state, selection, gate))
	return run


## [param gate]'s pair as an index into [param state]'s own edge list (either
## orientation), or -1. Scanned rather than assumed from induced order —
## addons append constraints after [method BladeState.build].
static func _blade_edge_of(state: BladeState, selection: Array[SkillNode], gate: Gate) -> int:
	var a := selection.find(gate.from)
	var b := selection.find(gate.to)
	if a < 0 or b < 0:
		return -1
	for i in state.edges.size():
		var e := state.edges[i]
		if (e.x == a and e.y == b) or (e.x == b and e.y == a):
			return i
	return -1


## Build a fresh BladeState from the current selection: the shared
## [method BladeState.from_nodes] (which `MeleePreview`'s [SkillBlade] also
## builds through) plus this plan's own tail — phantom clamp braces and the
## defender field.
##
## [param zones] is the defender set to hang a [BladeObstacleField] off.
## Null means "find them yourself" — one [method BladeDefenderZones.query] at
## this blade's own whip bound, which is what a single swing wants. A caller
## evaluating MANY blades at one pivot passes a prebuilt, shared set instead
## ([AiBladeRollout]: 192 proposals, 6 queries), and an EMPTY set means "no
## field at all", which is how that caller gets a bare state to measure the
## shared bound from.
func build_blade_state(zones: BladeDefenderZones = null) -> BladeState:
	if source == null:
		return null
	var selection: Array[SkillNode] = [source]
	selection.append_array(blade_nodes)
	# The per-vertex stat reads + addon dispatch happen inside — the same
	# construction the visual blade uses, so preview / AI scoring / resolve
	# agree on every vertex.
	var blade_state := BladeState.from_nodes(selection, source, get_induced_edges(), vertex_fill)
	# Phantom clamps the AI rollout is SCORING, not real attached
	# addons — same static ClampAddon uses for a real one
	# (ClampAddon.apply_to_blade delegates to this exact function), applied
	# after real addons so a phantom never shadows a real weld's constraint.
	for node in ai_phantom_clamp_nodes:
		var idx := selection.find(node)
		if idx >= 0:
			ClampAddon.append_weld_braces(blade_state, idx)
	# The merged defender field (walls + plates, one query)
	# — attached here so every consumer of this state (the resolve, the AI
	# rollout) meets the same defenders. Null for the ordinary swing.
	attach_defender_field(blade_state, zones if zones != null else build_defender_zones(blade_state))
	return blade_state


## Hang a [BladeObstacleField] on [param blade_state] for [param zones], or
## leave it null when there is no defender in reach — the ordinary swing, and
## the case that keeps the native solver backend reachable
## ([method BladeSim.simulate_range] gates on it).
static func attach_defender_field(blade_state: BladeState, zones: BladeDefenderZones) -> void:
	blade_state.obstacles = BladeObstacleField.new(zones) \
			if zones != null and not zones.is_empty() else null


## [SkillNode, SkillNode] pairs over the live graph, restricted to the
## current selection — i.e. the induced subgraph of pivot + members.
##
## Walks [method Graph.get_neighbours] (cached adjacency, O(degree))
## over the selection instead of scanning every [Edge] in the level
## (O(total graph)) — the selection is at most `blade_size + 1` nodes, so this
## is O(selection x degree) instead of O(edges).
##
## [b]Order changed on purpose, and is now explicit rather than incidental.[/b]
## The old scan emitted pairs in edge-CHILD order (whatever [method
## Graph.get_edges] happened to return); this emits them sorted by the LOWER
## endpoint's [member SkillNode.stable_id], ties broken by [method
## Graph.get_neighbours]'s own per-node order. Every consumer (`BladeState`'s
## constraint list, `AttackPlan`'s wire payload) treats this as a set of
## pairs, never a fixed sequence, so a stable-but-different order is a
## behavioural no-op — see `.claude/rules/degree.md`'s neighbouring guidance
## and the note on iteration order.
##
## Self-loops are preserved at their true multiplicity: [method
## Graph.get_neighbours] lists a self-looped node as its own neighbour TWICE
## per loop edge (`graph.gd`'s adjacency build), so a node's self-loop count
## is that occurrence count halved.
func get_induced_edges() -> Array:
	var out: Array = []
	if attacker == null or attacker.navigator == null:
		return out
	var graph := attacker.navigator.graph
	if graph == null:
		return out
	var selection := selection_set()
	var ordered: Array = selection.keys()
	ordered.sort_custom(func(a: SkillNode, b: SkillNode) -> bool: return a.stable_id < b.stable_id)
	for sn in ordered:
		var self_loop_hits := 0
		for neighbour in graph.get_neighbours(sn):
			if neighbour == sn:
				self_loop_hits += 1
				continue
			if not selection.has(neighbour):
				continue
			# Only take the pair from its lower-stable_id side, so an A-B edge
			# (or a repeated A-B multi-edge) surfaces exactly once per
			# underlying [Edge] rather than once from each endpoint's list.
			if neighbour.stable_id > sn.stable_id:
				out.append([sn, neighbour])
		@warning_ignore("integer_division")
		for _i in self_loop_hits / 2:
			out.append([sn, sn])
	return out


## Public so callers can run their own [method BladeSim.simulate] pass over
## the same drivers this plan's own [method resolve] uses (the
## AI's coarse-fidelity rollout re-simulates candidate blades before scanning
## only the survivors at full fidelity).
func build_drivers(blade_state: BladeState) -> Array[BladeDriver]:
	return BladeArcDriver.pivot_drivers(blade_state, swing_cw, SWING_DURATION)


## Ask the physics engine which defenders this swing can meet.
##
## [b]One query replaces two O(map) walks.[/b] The former `build_swing_clock` and
## `build_obstacle_field` each walked all ~800 [SkillNode]s and resolved
## a stat on every one — 1744 us and 1701 us on `first_level`, measured with
## ZERO defenders present, i.e. entirely the cost of asking. The
## predicate is a collision layer bit, so the broadphase answers it: mask =
## the `deflection` bit, and the result is O(defenders in range).
##
## [b]Read off the LIVE graph, at the same pre-attack moment on every
## machine.[/b] A mirror peer re-runs `resolve()` on a throwaway shadow purely
## to DRAW ([BattleSystem]'s apply path) before the record lands, and
## [CombatWorld.shadow] has no physics space of its own — so this queries the
## live [World2D], exactly as [BladeHitScan] already does from
## [method _resolve_swing].
##
## [b]Queried once; FILTERED live.[/b] The set is never re-queried mid-swing —
## one `intersect_shape` per swing is the whole point of the single-query field, and a defender
## cannot join a swing it was out of reach of at t=0. But it no longer survives
## its own destruction either: the field retires a zone whose node the swing itself
## disowned, at the re-bake boundary the severance already creates
## ([method BladeObstacleField.retire_disowned_defenders]). So "unallocated
## nodes do not defend" holds at every sample, not only the first.
##
## The blade side is excluded by RID via [method collect_target_excludes] — the
## same list [BladeHitScan] gets, so "a node I or an ally own never defends
## against my own swing" is answered once instead of by a second membership
## predicate.
func build_defender_zones(blade_state: BladeState) -> BladeDefenderZones:
	if blade_state == null:
		return BladeDefenderZones.new()
	return query_defender_zones(
			blade_state.positions[blade_state.pivot_index], whip_bound(blade_state))


## [method build_defender_zones] with the disc given explicitly — the seam a
## caller with MANY blades at one pivot builds its shared set through
## ([AiBladeRollout] takes the widest whip bound over that pivot's proposals and
## issues ONE query for all of them; the result is immutable, so sharing it is
## safe even though those proposals are then simulated concurrently).
func query_defender_zones(center: Vector2, radius: float) -> BladeDefenderZones:
	if source == null or attacker == null or attacker.navigator == null:
		return BladeDefenderZones.new()
	var world := source.get_world_2d()
	if world == null:
		return BladeDefenderZones.new()
	return BladeDefenderZones.query(
			world.direct_space_state, center, radius,
			collect_target_excludes(), attacker.navigator.graph)


## The radius the defender query asks about: how far from the pivot any part of
## this blade could plausibly get during the swing.
##
## [b]Not the rest reach.[/b] The deleted `_blade_reach` bounded the swing by
## the farthest particle's CURRENT distance from the pivot, which is 65% short
## — swinging a floppy blade straightens it. A 5-node W blade whose rest reach
## is 432 px was measured whipping out to 714.6 px, and every fortified or
## bunkered node in that annulus silently failed to drag or deflect while
## [BladeHitScan], which senses off the live pose, damaged them normally.
##
## [b]The chain-length bound.[/b] BFS from the pivot over the blade's own
## induced subgraph — at most `blade_size + 1` vertices — summing rest edge
## lengths, which is what the chain measures once pulled straight. For that W
## blade it gives 721.1 px against the measured 714.6, i.e. within 1%. Then
## [constant BladeDefenderZones.STRETCH_MARGIN] for XPBD's soft distance
## constraints, plus the widest blade disc and an edge half-thickness so a
## defender the blade merely grazes is still returned.
##
## Deliberately generous, and never to be re-tightened: with the predicate on
## the collision mask, a wider radius costs the solver a few float compares per
## substep and costs the QUERY nothing, while a narrower one silently drops
## defenders. A severed fragment can coast outside even this — the "coasting
## blade parts can go anywhere" — and is covered iff the radius happens to
## cover it; that is an accepted, one-directional degradation, not a bound
## anyone relies on.
static func whip_bound(blade_state: BladeState) -> float:
	var n := blade_state.positions.size()
	if n == 0:
		return 0.0
	var adjacency: Array[PackedInt32Array] = []
	adjacency.resize(n)
	for i in n:
		adjacency[i] = PackedInt32Array()
	for e_idx in blade_state.edges.size():
		if blade_state.removed_edges.has(e_idx):
			continue
		var e := blade_state.edges[e_idx]
		if e.x == e.y:
			continue
		adjacency[e.x].append(e.y)
		adjacency[e.y].append(e.x)
	var dist := PackedFloat32Array()
	dist.resize(n)
	dist.fill(-1.0)
	var pivot := blade_state.pivot_index
	dist[pivot] = 0.0
	var queue: Array[int] = [pivot]
	var head := 0
	var farthest := 0.0
	while head < queue.size():
		var v: int = queue[head]
		head += 1
		for w in adjacency[v]:
			if dist[w] >= 0.0:
				continue
			dist[w] = dist[v] + blade_state.positions[v].distance_to(blade_state.positions[w])
			farthest = maxf(farthest, dist[w])
			queue.append(w)
	var widest := 0.0
	for r in blade_state.radii:
		widest = maxf(widest, r)
	return farthest * BladeDefenderZones.STRETCH_MARGIN + widest + BladeHitScan.EDGE_RADIUS


func _set_swing_cw(value: bool) -> void:
	if swing_cw == value:
		return
	swing_cw = value
	_notify_selection_changed()


## RIDs fed to BladeHitScan as the physics-query exclude list: the blade
## selection plus the attacker's own and every ALLIED entity's mirrored nodes,
## sorted by `stable_id`. Unallocated nodes are NOT excluded (the live gate runs
## at land time). The one answer to "is that node on my side"; the defender
## query reuses it. See docs/domain/melee-blade-internals.md "collect_target_excludes".
func collect_target_excludes() -> Array[RID]:
	var out: Array[RID] = []
	if attacker == null or attacker.navigator == null:
		return out
	var seen: Dictionary = {}
	var nodes: Array[SkillNode] = []
	for sn in selection_set():
		if sn != null and not seen.has(sn):
			seen[sn] = true
			nodes.append(sn)
	for sn in attacker.navigator.get_mirrored_nodes():
		if not seen.has(sn):
			seen[sn] = true
			nodes.append(sn)
	var tree := attacker.get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group(Entity.GROUP):
			var ally := node as Entity
			if ally == null or ally == attacker or ally.navigator == null:
				continue
			if attacker.attitude_to(ally) != Entity.Attitude.ALLIED:
				continue
			for sn in ally.navigator.get_mirrored_nodes():
				if not seen.has(sn):
					seen[sn] = true
					nodes.append(sn)
	nodes.sort_custom(func(a: SkillNode, b: SkillNode) -> bool: return a.stable_id < b.stable_id)
	for sn in nodes:
		out.append(sn.get_rid())
	return out


## Pivot + members as a set — the blade's own nodes, and nothing else.
func selection_set() -> Dictionary:
	var out: Dictionary = {}
	if source != null:
		out[source] = true
	for b in blade_nodes:
		out[b] = true
	return out


func _is_neighbor_of_blade_set(node: SkillNode) -> bool:
	# Adjacency to pivot OR any current blade member, via the live graph's
	# cached adjacency (O(degree)). The mirror can't answer this for
	# candidates (they're not yet in it); use the graph directly.
	if attacker == null or attacker.navigator == null:
		return false
	var graph := attacker.navigator.graph
	if graph == null:
		return false
	for other in graph.get_neighbours(node):
		if other == source or blade_nodes.has(other):
			return true
	return false
