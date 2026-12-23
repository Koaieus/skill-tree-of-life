class_name MagicAttackPlan
extends AttackPlan

## [b]Pick the spell first, then click a target (#728).[/b] The equipped spell's
## reach is unioned across every owned node that may cast it, so the player
## left-clicks a target directly and the casting source is auto-picked for
## them; right-click clears the pick. There is no source-selection step any
## more — see [member source] for why choosing one was never really a choice,
## and docs/domain/click-grammar.md for the grammar this collapsed.
## The active spell comes from
## [member MagicMemory.selected_spell] when the plan is constructed by the system;
## hand-instantiated plans (tests, AI scoring) can assign [member spell]
## directly. Falls back to the bundled default if nothing is selected so the
## plan is never silently unarmed.

## A pick or an aim's lock cut the aspects from [param before] points to
## [param after] — the notice. Never the player's own reset.
signal loadout_trimmed(before: int, after: int)

const _FALLBACK_SPELL: SpellDef = preload("res://attack/spell/defs/spark.tres")

## The cast-from node. No longer clicked — [method set_target]
## stamps it from [method SpellTargetUnion.source_for] the moment a target is
## picked, and [method validate] still requires it (a cast has to leave from
## somewhere, and the launch command ships its stable id).
##
## Auto-picking is honest rather than lazy: `spell_damage` IS node-local, so
## the union hands back the strongest caster that reaches each target. The
## measured spread (Ninja +40%, Serpent ~flat) sat under the bar the owner set
## for earning a player-facing source affordance, so the choice is made
## silently here; the heatmap that would expose it is filed separately.
var source: SkillNode = null
var spell: SpellDef = null
var target: SkillNode = null
## The aim direction in radians from [member source], meaningful iff the
## spell's targeting is [constant Targeting.TargetingKind.AIM] — an aimed
## spell never sets [member target]. NAN means "not aimed yet". Written by
## [method set_aim].
var aim_angle: float = NAN
## The seeds a DECODED aimed plan's sender claims its aim crossed — stable ids
## in [method AimedTargeting.seeds] order, a checked claim [method validate]
## compares against its own hitscan and never trusts. Meaningful iff
## [member has_claimed_seeds]; a locally-built plan holds none.
var claimed_seeds: Array[int] = []
## True iff the wire form carried a `seeds` key — an empty claim is still a claim.
var has_claimed_seeds: bool = false
## The points this cast spends on aspects — never null; innate-only on a
## fresh plan and after [method set_spell]. Set through [method set_infusion].
var infusion: Infusion = Infusion.new()

## Set by a [method set_target] whose pick trimmed the loadout; see
## [method is_target_muted].
var _target_muted: bool = false

## The viewing seat's fog, for caller-side vision filtering — set by
## [BattleSystem], null on the AI's probe plans (they carry their own recon).
##
## Vision is applied HERE and not inside [SpellTargetUnion] on purpose: under
## [SeatPolicy] couch handover the acting entity is not the viewing seat, so a
## union that baked one viewer's fog in would be wrong for the other caller.
var viewer_vision: VisionSystem = null

## Valid-target set for the current (source, spell) pair, membership-only
## (#385 perf) — a VIEW onto [member _union] rather than its own walk, so there
## is one implementation behind both the pre-source union painting and this
## source-scoped question. It costs one dictionary copy.
##
## [b]Who still asks the source-scoped question, post-#745.[/b] Not the AI any
## more — [method AiController._gather_magic_candidates] reads
## [member SpellTargetUnion.per_source] directly. What remains is the committed
## player pick: once a target is clicked, [member source] is stamped and both
## [method get_node_role] and [method get_range_visual] narrow to that one
## caster's reach, because that is the cast about to happen.
var _cached_valid_targets: Dictionary[SkillNode, bool] = {}
var _target_cache_dirty: bool = true

## The pick-spell-first target union (#728), lazily built.
##
## [b]It gets its OWN dirty flag, deliberately.[/b] [member _target_cache_dirty]
## rides [signal state_changed], which fires on every TARGET mutation — hovering
## from one node to the next. Reusing it here would blow the union away on
## mouse movement, the exact opposite of what it is for. The union depends only
## on (spell, ownership, turn), so [method set_spell] invalidates it and
## [BattleSystem] calls [method invalidate_union] on allocation and turn change.
var _union: SpellTargetUnion = null
var _union_dirty: bool = true

## The candidate the player is currently hovering, distinct from the
## committed [member target] — pushed in by [PlayerInputController]'s
## hover channel (#679). Drives the aim-time propagation preview below
## whenever no target is committed yet; once [member target] is set the
## preview locks onto it instead (see [method _preview_target]).
var _hover_target: SkillNode = null

## #679 aim-time preview — the predicted [method SpellResolver.resolve] walk
## for the current preview target (see [method _preview_target]), rebuilt
## lazily off [signal state_changed] like [member _cached_valid_targets]
## above. Resolved against a THROWAWAY shadow world ([method SpellResolver.resolve],
## never [method resolve_against]) so a hover can never mutate HP or
## ownership on the real board.
##
## Cost per rebuild (not per repaint — only on a preview-target CHANGE):
## one [method SpellResolver.resolve] walk (bounded by the spell's own hop
## count / visit cap, same cost a real cast pays) plus one O(edges) pass
## building [member _edge_lookup]'s adjacency map so each hop's edge is an
## O(1) lookup rather than an O(edges) scan — O(hops) that way instead of
## O(hops × edges), which matters for Trail Blazer's now-unbounded string walk.
var _preview_dirty: bool = true
var _preview_hit_nodes: Dictionary[SkillNode, bool] = {}
var _preview_outcome: AttackOutcome = null
var _preview_edges: Array[Edge] = []
## The cast shape's own reach at each previewed seed ([method _record_shape]):
## a Fire shape's disc as rings, a Lightning shape's hop ball as nodes.
var _preview_shape_rings: Array[RangeVisual.Ring] = []
var _preview_shape_nodes: Dictionary[SkillNode, bool] = {}
## How many times the preview has re-resolved — an aimed drag re-resolves
## only when the crossed set changes. Read-only outside the plan.
var preview_resolves: int = 0
## How many times the aimed preview has asked [method AimedTargeting.seeds]
## — once per (source, angle) change. Read-only outside the plan.
var preview_seed_queries: int = 0
## An aimed preview's key: the (source, crossed set) its resolve was built
## from. A drag moves the angle every motion event, but the seeds are gathered
## only when (source, angle) moves and the resolve reruns only when this key
## changes; anything else that moves the outcome (ownership,
## turn, spell, infusion, reset) drops it via [member _preview_key_valid].
var _preview_key_valid: bool = false
var _preview_key_source: SkillNode = null
var _preview_key_seeds: Array[SkillNode] = []
## The angle [member _preview_key_seeds] was gathered at: an unchanged
## (source, angle) re-reads the kept set instead of gathering again.
var _preview_key_angle: float = NAN


## The wind-up hangs off the source (#1048) — empty until one is armed.
func windup_anchors(_outcome: AttackOutcome) -> Array[SkillNode]:
	var out: Array[SkillNode] = []
	if source != null and is_instance_valid(source):
		out.append(source)
	return out


func _init() -> void:
	mode = BattleSystem.AttackMode.MAGIC
	spell = _FALLBACK_SPELL
	state_changed.connect(_invalidate_target_cache)


## Wire form: the base fields plus source/target ids and the spell's
## [member SpellDef.id]. The `_cached_*` target set is a repaint optimisation
## rebuilt on demand from (source, spell) — never wire state.
func to_dict(graph: Graph) -> Dictionary:
	var d := super(graph)
	d["source"] = graph.get_stable_id(source) if graph != null and source != null else 0
	d["target"] = graph.get_stable_id(target) if graph != null and target != null else 0
	d["spell"] = spell.id if spell != null else &""
	# Only an aimed spell's, and only a set one: NAN never rides the wire.
	if is_aimed() and not is_nan(aim_angle):
		d["aim"] = aim_angle
		# Recomputed here, through the one hitscan the preview and the resolve
		# share, so the claim is what this board crosses at launch time.
		var ids: Array[int] = []
		for n in _aimed_seeds(graph):
			ids.append(graph.get_stable_id(n))
		d["seeds"] = ids
	if infusion.total_points() > 0:
		var pts := {}
		for id in infusion.points:
			pts[String(id)] = infusion.points[id]
		d["infusion"] = pts
	# The shape and the ride ship beside the aspects, each only when set.
	d.merge(infusion.fields_to_dict())
	return d


## [param spell_catalog] resolves the spell id — the composing scene's, never a
## loaded default; null rebuilds a plan with no spell.
static func from_dict(d: Dictionary, graph: Graph,
		spell_catalog: SpellCatalog = null) -> MagicAttackPlan:
	var plan := MagicAttackPlan.new()
	plan._read_base(d, graph)
	# Assigned directly, not through set_spell(): that method clears a target
	# the new spell would reject, and rebuilding a plan must reproduce what the
	# authority sent rather than re-adjudicate it. Order still matters — the
	# spell lands before the target so no re-adjudication can run against a
	# stale one.
	plan.spell = spell_catalog.by_id(StringName(d.get("spell", &""))) \
			if spell_catalog != null else null
	# Read ungated (ADR 0035): the host's only check is affordability at launch
	# — aspect_overrun for the aspects, element_bill against the pools for the
	# shape and the ride.
	plan.infusion = Infusion.for_cast(plan.spell, d.get("infusion", {}) as Dictionary)
	plan.infusion.read_fields(d)
	plan.source = graph.get_by_stable_id(int(d.get("source", 0))) if graph != null else null
	plan.target = graph.get_by_stable_id(int(d.get("target", 0))) if graph != null else null
	plan.aim_angle = float(d.get("aim", NAN))
	plan.has_claimed_seeds = d.has("seeds")
	for id in d.get("seeds", []) as Array:
		plan.claimed_seeds.append(int(id))
	return plan


## Target [param node] in one step: its caster is looked up from the union
## (#728), never picked first. Refused when the union can't reach it — the
## drawn reach already explains why, as a ranged attack with nothing in range
## does. Re-picking the same target from the same caster is a no-op.
func set_target(node: SkillNode) -> bool:
	if attacker == null or node == null:
		return false
	if spell == null or spell.targeting == null:
		return false
	# An aimed spell is dragged from its source, never clicked: a click on the
	# scout line would otherwise commit a target and skip the drag.
	if is_aimed():
		return false
	var u := union()
	if u.source_for(node) == null:
		return false
	# A target too low for the loadout trims it to its best cap, one-shot
	# (ADR 0089 §4); the pick then carries what is left.
	var before := infusion.total_points()
	var trimmed := before > u.best_capacity(node)
	if trimmed:
		infusion = infusion.rebuilt(spell, _trimmed_points(u.best_capacity(node)))
		_preview_key_valid = false
	var picked := u.source_for(node, infusion.total_points())
	if not trimmed and target == node and source == picked:
		return false
	source = picked
	if target != node:
		_target_muted = false
	_target_muted = _target_muted or trimmed
	target = node
	state_changed.emit()
	if trimmed:
		loadout_trimmed.emit(before, infusion.total_points())
	return true


## Aim from [param src] at [param angle] (radians). Refused on a spell that is
## not aimed, or a [param src] outside the union's eligible casters — the plan
## is then left unchanged.
func set_aim(src: SkillNode, angle: float) -> bool:
	if attacker == null or src == null or not is_aimed():
		return false
	if not union().sources.has(src):
		return false
	if source == src and aim_angle == angle:
		return false
	source = src
	aim_angle = angle
	state_changed.emit()
	return true


## True when the spell is aimed in a direction rather than at a node.
func is_aimed() -> bool:
	return spell != null and spell.targeting != null \
			and spell.targeting.get_kind() == Targeting.TargetingKind.AIM


func reset() -> void:
	if source == null and target == null and is_nan(aim_angle):
		return
	source = null
	target = null
	aim_angle = NAN
	_target_muted = false
	_preview_key_valid = false
	state_changed.emit()


func get_node_role(node: SkillNode) -> HighlightRole:
	if node == null:
		return HighlightRole.NONE
	if source != null and node == source:
		return HighlightRole.ORIGIN
	if target != null and node == target:
		return HighlightRole.HOSTILE_TARGET
	# Fog-gated like IN_RANGE below: a predicted hit on a node the viewer
	# cannot see would leak what is there.
	if (_preview_hit_set().has(node) or _preview_shape_nodes.has(node)) and _is_seen(node):
		return HighlightRole.PROPAGATION
	if spell != null and spell.targeting != null and _is_seen(node):
		# Before a source is stamped this paints the UNION — every node any
		# eligible caster can reach. Once one IS stamped the set narrows to
		# that caster's own reach, matching what [method get_range_visual]
		# draws: a committed pick shows the cast about to happen, not every
		# cast that was available a click ago. (Pre-#745 this branch also
		# served [AiController], which probed one owned node at a time; it now
		# enumerates the union itself and never asks a plan for a role.)
		var in_range := _valid_targets().has(node) if source != null \
				else union().can_target(node)
		if in_range:
			return HighlightRole.IN_RANGE
	# LAST, and only while nothing is committed: an owned node can be BOTH an
	# eligible caster and a legal target ([NodeTargeting] documents
	# `healing_beam.tres` as `Any` on purpose), and one node gets one ring — so
	# the target role has to win or a heal loses its click affordance. Once a
	# target IS picked the whole set collapses to the stamped source's gold
	# ORIGIN above, the same narrowing [method get_range_visual] does.
	#
	# Why paint it at all: the union's reach and its targets were both visible
	# after #728, but the CASTERS the reach is measured from were not — so a
	# spell with `min_degree = 2` silently reaches one hop less toward the enemy
	# than an identical-range spell with 1, because the frontier node is a
	# degree-1 leaf of your own territory and cannot cast it. That asymmetry is
	# real and authored; this only makes it legible.
	#
	# No [method _is_seen] gate, unlike the IN_RANGE branch above: an eligible
	# caster is by construction a node [member attacker] OWNS, and an entity
	# cannot be fogged from its own territory. The [SeatPolicy] mismatch
	# [member viewer_vision] warns about does not reach here either — a plan is
	# only ever armed for an entity this machine is playing.
	if source == null and spell != null and union().is_source(node):
		return HighlightRole.CASTER
	return HighlightRole.NONE


## The viewer's fog, applied caller-side (see [member viewer_vision]). No
## vision system bound — the AI's probe plans, tests, the spell playground —
## means no fog, which is the pre-#728 behaviour those callers already had.
##
## Highlights need this explicitly because they are painted by an overlay that
## draws every graph node; click targeting is separately physics-gated by
## [code]input_pickable[/code], so a fogged node cannot be clicked either way.
func _is_seen(node: SkillNode) -> bool:
	return viewer_vision == null or viewer_vision.is_visible(node)


## Push the currently-hovered candidate in from PlayerInputController's hover
## channel. A no-op re-hover (same node, incl. two nulls) skips the
## state_changed emit so mouse jitter over an already-hovered node doesn't
## force a repaint or a preview rebuild.
func set_hover_target(node: SkillNode) -> void:
	if _hover_target == node:
		return
	_hover_target = node
	state_changed.emit()


func validate() -> Array[String]:
	var errors: Array[String] = []
	if spell == null:
		errors.append(&'No Spell selected')
	else:
		errors.append_array(spell.validate(self))
	if source == null:
		errors.append(&'No source selected')
	elif spell != null and attacker != null \
			and not _source_meets_min_degree(spell, source):
		errors.append(&'Source node degree too low for spell')
	if is_aimed():
		if is_nan(aim_angle):
			errors.append(&'No aim selected')
		# A submitted aim is a claim, checked against this board: the caster
		# must be one the union lists, and the seeds its sender saw must be
		# exactly the ones this hitscan crosses — or the cast would land on
		# something the sender never previewed.
		elif source != null and attacker != null:
			if not union().is_source(source):
				errors.append(&'Source is not an eligible caster')
			elif has_claimed_seeds and claimed_seeds != _aimed_seed_ids():
				errors.append(&'Aim does not match its claimed targets')
	elif target == null:
		errors.append(&'No target selected')
	var bill := element_bill()
	for element in bill:
		var line: Dictionary[StringName, int] = {element: bill[element]}
		if not ElementPool.can_pay(attacker, line):
			errors.append(&'Not enough %s points (%d < %d)' \
					% [element, ElementPool.held(attacker, element), bill[element]])
	return errors


func _source_meets_min_degree(spell_def: SpellDef, src: SkillNode) -> bool:
	if attacker.spellbook != null:
		return attacker.spellbook.is_castable(spell_def, src, attacker)
	# No spellbook? Fall back to a direct navigator check — keeps the gate
	# functional for tests / scripted setups that skip the book entirely.
	if attacker.navigator == null:
		return false
	return attacker.navigator.get_degree(src) >= spell_def.min_degree


func get_available_spells() -> Array[SpellDef]:
	return [spell] if spell != null else []


## #728: with no source pre-picked, "reach" is the UNION of every eligible
## caster's reach — a ring per caster for a euclidean spell, the merged BFS
## frontier for a hop spell. Drawing it is what makes an empty target union
## read as ordinary futility ("I can see where I reach, nothing hostile is in
## it") rather than as an unexplained blank, which is why the owner ruled it a
## requirement rather than a nicety and dropped the second denial toast.
##
## Once a target IS committed the visual narrows to the auto-picked caster's
## own reach: that is the cast about to happen, and showing the whole union
## alongside it would be noise. Both paths read [member SpellTargetUnion.per_source]
## — the sets the target union was already built from — so neither re-traverses.
func get_range_visual() -> RangeVisual:
	var visual: RangeVisual = null
	if spell != null and spell.targeting != null:
		var finder: RangeFinder = spell.targeting.range_finder
		if finder != null:
			if source != null and is_aimed():
				visual = (spell.targeting as AimedTargeting).get_visual(attacker, source, aim_angle)
			elif source != null:
				visual = finder.get_visual(attacker, source)
			else:
				visual = finder.get_union_visual(attacker, union())
	# #679: fold the aim-time propagation preview's traversed edges in on top
	# of the spell's own reach visual — same [RangeVisual], PROPAGATION-tagged
	# entries, so [EdgeHighlightOverlay] paints both with no overlay change.
	var preview_edges := _preview_edge_list()
	if not preview_edges.is_empty():
		if visual == null:
			visual = RangeVisual.new()
		for e in preview_edges:
			visual.edges.append(RangeVisual.EdgeEntry.new(e, 0, 0, HighlightRole.PROPAGATION))
	if not _preview_shape_rings.is_empty():
		if visual == null:
			visual = RangeVisual.new()
		visual.rings.append_array(_preview_shape_rings)
	return visual


## Membership view onto the current (source, spell) valid-target set, rebuilt
## on first access after invalidation (#385). See [member _cached_valid_targets].
func _valid_targets() -> Dictionary[SkillNode, bool]:
	if _target_cache_dirty:
		_rebuild_target_cache()
	return _cached_valid_targets


func _invalidate_target_cache() -> void:
	_target_cache_dirty = true
	_preview_dirty = true


## The lazily-built [SpellTargetUnion] for the equipped spell (#728). Never
## null — an unarmed or unownable plan gets an empty union, so callers ask it
## questions rather than null-checking it.
func union() -> SpellTargetUnion:
	if _union_dirty or _union == null:
		_rebuild_union()
	return _union


## Drop the cached union. Called by [BattleSystem] on allocation and turn
## change — the two things that move the eligible-source set without touching
## plan state — and by [method set_spell]. NOT wired to [signal state_changed]:
## see [member _union].
func invalidate_union() -> void:
	_union_dirty = true
	_target_cache_dirty = true
	_preview_dirty = true
	_preview_key_valid = false


func _rebuild_union() -> void:
	_union_dirty = false
	# The attacker's own EntityNavigator mirrors the OWNED subgraph but knows the
	# whole Graph it mirrors — which is what the union needs, and the only handle
	# available before a source is picked (`_graph_of` walks up from a node).
	var graph: Graph = attacker.navigator.graph if attacker != null and attacker.navigator != null else null
	_union = SpellTargetUnion.build(spell, attacker, graph, self)


## A LOOKUP into [member _union], not a second walk (#728). The union already
## holds every eligible caster's legal-target set, keyed by source, and it built
## them the cheap way — candidates from the range finder first, then the
## ownership predicate over only those, never one whole-graph
## [code]_filter_skill_nodes[/code] sweep per source. So the source-scoped view
## costs one dictionary copy and shares the union's cache.
##
## (#385's soundness argument still underwrites the union itself: [AStarSkillTree]
## flat-costs every edge, so `gather`'s hop count and `in_range`'s AStar-path
## length agree exactly.)
func _rebuild_target_cache() -> void:
	_target_cache_dirty = false
	_cached_valid_targets = {}
	if source == null:
		return
	# Through union(), not around it: reading _union_dirty directly meant an
	# allocation with a target already committed left the flag set, so every
	# repaint rebuilt a throwaway single-source union and the eligible-source
	# set never refreshed.
	if union().per_source.has(source):
		_cached_valid_targets = union().targets_from(source)
		return
	# A source that is stamped but absent from the union. Post-#745 the
	# gameplay path that produced one every probe is gone (the AI enumerates
	# the union itself), and what is left is an INELIGIBLE stamped source: the
	# caster dropped below the spell's min_degree between the click and this
	# repaint (a forced dealloc shaving its degree), or a test / scripted setup
	# assigned one directly. Answering for that one source rather than
	# returning empty keeps the narrowed highlight coherent for the frame
	# before the pick is re-adjudicated. Same code, and exactly the cost the
	# pre-#728 single-source gather paid.
	#
	# TODO: remove if the eligibility race turns out to be unreachable. #745
	# took away the one caller that hit this every frame, and no production
	# path now stamps a source the union would not list — what is left is the
	# race above plus tests that assign `source` directly. To settle it, make
	# this branch push_error() and play a run: if it never fires, this branch
	# goes AND [method SpellTargetUnion.build_for] stops needing to be a
	# separate entry point (its only other caller is [method
	# SpellTargetUnion.build], which would absorb it).
	var single: Array[SkillNode] = [source]
	_cached_valid_targets = SpellTargetUnion.build_for(
			spell, attacker, _graph_of(source), single).targets_from(source)


## The node the aim-time preview should resolve against right now: the
## COMMITTED [member target] once one is picked, else the live-hovered
## candidate (#679) -- but only while it's an actual valid target, so
## hovering scenery or an out-of-range node previews nothing.
func _preview_target() -> SkillNode:
	if target != null:
		return target
	if _hover_target == null:
		return null
	# The UNION, not the source-scoped set: while aiming, no source is stamped
	# yet, so the source-scoped set is empty and every hover would preview
	# nothing.
	if not union().can_target(_hover_target):
		return null
	return _hover_target


## Lazily (re)built #679 preview node set -- see [member _preview_dirty].
func _preview_hit_set() -> Dictionary[SkillNode, bool]:
	if _preview_dirty:
		_rebuild_preview()
	return _preview_hit_nodes


## Lazily (re)built #679 preview edge list -- see [member _preview_dirty].
func _preview_edge_list() -> Array[Edge]:
	if _preview_dirty:
		_rebuild_preview()
	return _preview_edges


## Runs [method SpellResolver.resolve] -- the shadow-world, side-effect-free
## entry point (#679's owner decision: no second propagation walk) -- against
## [method _preview_target], then reads its [member AttackOutcome.timeline]
## for the nodes the walk landed on and the edges it stepped across. The seed
## landing ([constant PropagationEvent.Verb.JUMP]) has no predecessor edge --
## it lands on the target by casting, not by stepping -- so only EDGE / SELF_LOOP
## events contribute an edge.
func _rebuild_preview() -> void:
	_preview_dirty = false
	if is_aimed():
		_rebuild_aimed_preview()
		return
	_clear_preview()
	var preview_target := _preview_target()
	if preview_target == null or spell == null or attacker == null:
		return
	# Pre-commit there is no stamped source, so preview against the caster the
	# union WOULD pick — which is the cast the player is about to make. Resolving
	# from some other node would ghost the wrong damage numbers, since
	# `spell_damage` is node-local.
	var caster := source if source != null else union().source_for(preview_target)
	if caster == null:
		return
	var graph := _graph_of(caster)
	if graph == null:
		return
	var outcome := SpellResolver.resolve(spell, preview_target, caster, attacker, graph,
			null, infusion)
	preview_resolves += 1
	_record_preview(outcome, graph)
	_record_shape([preview_target], graph, caster)


func _clear_preview() -> void:
	_preview_hit_nodes.clear()
	_preview_edges.clear()
	_preview_outcome = null
	_preview_shape_rings.clear()
	_preview_shape_nodes.clear()


## The aimed preview: every node the shape crosses from [member source] at
## [member aim_angle] seeds a shadow resolve ([method SpellResolver.resolve_seeds]).
## The seeds are gathered only when (source, angle) moved, and the resolve
## reruns only when the crossed set differs from the last one — see
## [member _preview_key_valid]. The kept outcome's [member AttackOutcome.aim]
## is the angle it was resolved at, not necessarily the live one.
func _rebuild_aimed_preview() -> void:
	if _preview_key_valid and _preview_key_source == source \
			and is_same(_preview_key_angle, aim_angle):
		return
	var seeds: Array[SkillNode] = []
	var graph := _graph_of(source) if source != null else null
	if graph != null and attacker != null and not is_nan(aim_angle):
		seeds = _aimed_seeds(graph)
		preview_seed_queries += 1
	var same_seeds := _preview_key_valid and _preview_key_source == source \
			and _preview_key_seeds == seeds
	_preview_key_angle = aim_angle
	if same_seeds:
		return
	_preview_key_valid = true
	_preview_key_source = source
	_preview_key_seeds = seeds
	_clear_preview()
	if seeds.is_empty():
		return
	var world := CombatWorld.shadow()
	var outcome := SpellResolver.resolve_seeds(spell, seeds, source, attacker, graph,
			world, null, infusion, aim_angle)
	world.free_shadow()
	preview_resolves += 1
	_record_preview(outcome, graph)
	_record_shape(seeds, graph, source)


## Reads [param outcome]'s timeline into the preview's hit set and edge list.
func _record_preview(outcome: AttackOutcome, graph: Graph) -> void:
	_preview_outcome = outcome
	if outcome.timeline.is_empty():
		return
	var lookup := _edge_lookup(graph)
	for event in outcome.timeline:
		if event.target != null:
			_preview_hit_nodes[event.target] = true
		if event.verb == PropagationEvent.Verb.JUMP or event.predecessor == null:
			continue
		var from_map: Dictionary = lookup.get(event.predecessor, {})
		var edge: Edge = from_map.get(event.target)
		if edge != null:
			_preview_edges.append(edge)


## The cast shape's own reach at each of [param seeds] (ADR 0084 §1), off the
## pure functions the gather reads, since the shadow walk's timeline carries no
## shape landing: a Fire shape's disc ([method DiscGoOff.shape_disc_radius] of
## the shape alone, the seed's radius) as a ring, a Lightning shape's
## [method EdgeGoOff.level_for_points] hops ([method GraphMirror.nodes_within]
## on the global mirror, the seed and [param caster] excluded, so a hovered
## preview's would-be caster keeps its role) as PROPAGATION nodes. Never the
## add-up with a primed seed (the riders that tip it land with the hit) nor a
## node's own go-off; an element whose band takes no shape draws nothing.
func _record_shape(seeds: Array[SkillNode], graph: Graph, caster: SkillNode) -> void:
	var e := ElementRoster.shared().by_id(infusion.shape_of(spell))
	var band := HitGather._shape_band(e)
	var points := infusion.shape_points
	if band == null or points <= 0:
		return
	for s in seeds:
		if s == null:
			continue
		if band.go_off is DiscGoOff:
			var reach := (band.go_off as DiscGoOff).shape_disc_radius(e.shape_power(points), 0.0, s.radius)
			_preview_shape_rings.append(RangeVisual.Ring.new(s.global_position, reach))
		elif band.go_off is EdgeGoOff and graph.navigator != null:
			for n: SkillNode in graph.navigator.nodes_within(s, EdgeGoOff.level_for_points(points)):
				if n != null and n != s and n != caster:
					_preview_shape_nodes[n] = true


## One O(edges) pass building predecessor->target->Edge lookup, so
## [method _rebuild_preview] resolves each hop's edge in O(1) instead of
## rescanning [method Graph.get_edges] per hop -- O(edges + hops) total
## rather than O(edges * hops), which is what keeps Trail Blazer's now-
## unbounded string walk cheap at the [code]first_level[/code] (800-node) scale.
func _edge_lookup(graph: Graph) -> Dictionary[SkillNode, Dictionary]:
	var lookup: Dictionary[SkillNode, Dictionary] = {}
	for e in graph.get_edges():
		if e == null or e.from == null or e.to == null:
			continue
		_index_edge_pair(lookup, e.from, e.to, e)
		if e.from != e.to:
			_index_edge_pair(lookup, e.to, e.from, e)
	return lookup


func _index_edge_pair(lookup: Dictionary[SkillNode, Dictionary], a: SkillNode, b: SkillNode, e: Edge) -> void:
	if not lookup.has(a):
		lookup[a] = {}
	(lookup[a] as Dictionary)[b] = e


## The nodes the aim crosses from [member source] on [param graph] — the ONE
## hitscan behind the preview, the resolve, the wire claim and its check.
func _aimed_seeds(graph: Graph) -> Array[SkillNode]:
	return (spell.targeting as AimedTargeting).seeds(attacker, source, aim_angle, graph)


## [method _aimed_seeds] on the source's own board, as stable ids.
func _aimed_seed_ids() -> Array[int]:
	var ids: Array[int] = []
	var graph := _graph_of(source)
	if graph == null:
		return ids
	for n in _aimed_seeds(graph):
		ids.append(graph.get_stable_id(n))
	return ids


## SkillNodes live under Graph/SkillNodes; walk parents to find it.
func _graph_of(node: SkillNode) -> Graph:
	var n: Node = node
	while n != null and not (n is Graph):
		n = n.get_parent()
	return n as Graph


func resolve_against(world: CombatWorld) -> AttackOutcome:
	if spell == null or source == null:
		return AttackOutcome.new()
	if is_nan(aim_angle) if is_aimed() else target == null:
		return AttackOutcome.new()
	var graph := _graph_of(source)
	if graph == null:
		return AttackOutcome.new()
	# Before this, the live cast path resolved with rng == null and
	# PropagationContext randomize()d its crit stream — a real cast was not
	# reproducible even on one machine.
	#
	# Magic is the only mode that arms an RNG TODAY, which is a gap in the
	# other two rather than a property of magic: melee and ranged are meant
	# to roll `crit_chance` the same way and currently do not roll at all
	# (crit is implemented solely in SpellResolver). Magic's own deviation is
	# only the EXTRA guaranteed-crit path — SpellDef.crit_conditions, e.g.
	# Leafblower critting on a degree-1 leaf — layered on top of the same
	# universal stat roll.
	#
	# When crits reach melee and ranged they must draw from `seeded_rng()`
	# like this, NOT from the global RNG, or they reintroduce the exact hole
	# this line closes. See AttackPlan.resolve_seed.
	var outcome: AttackOutcome
	if is_aimed():
		var seeds := _aimed_seeds(graph)
		outcome = SpellResolver.resolve_seeds(
			spell, seeds, source, attacker, graph, world, seeded_rng(), infusion, aim_angle)
	else:
		outcome = SpellResolver.resolve_against(
			spell, target, source, attacker, graph, world, seeded_rng(), infusion)
	outcome.resolve_seed = resolve_seed
	return outcome


## Spend [param points] of concept [param aspect_id] on this cast (0 clears
## it). Not gated — what the caster can afford is [method aspect_overrun]'s.
func set_infusion(aspect_id: StringName, points: int) -> void:
	var current := infusion.points.duplicate()
	if points > 0:
		current[aspect_id] = points
	else:
		current.erase(aspect_id)
	if current == infusion.points:
		return
	infusion = infusion.rebuilt(spell, current)
	_preview_key_valid = false
	state_changed.emit()


## Forge [param points] of element [param id] as this cast's shape (0 clears
## it). Not gated — what the pools can pay is [method element_bill]'s.
func set_shape(id: StringName, points: int) -> void:
	var next := infusion.rebuilt(spell, infusion.points)
	next.set_shape(id, points)
	_set_fields(next)


## Forge [param points] of element [param id] as this cast's ride (0 clears
## it). Not gated — the pools' price is [method element_bill]'s, the spell's
## rate [method aspect_overrun]'s.
func set_ride(id: StringName, points: int) -> void:
	var next := infusion.rebuilt(spell, infusion.points)
	next.set_ride(id, points)
	_set_fields(next)


## Swap in [param next] when its shape or ride differs; emits once on change.
func _set_fields(next: Infusion) -> void:
	if next.fields_to_dict() == infusion.fields_to_dict():
		return
	infusion = next
	_preview_key_valid = false
	state_changed.emit()


## Put [param aspect_id] in infusion socket [param index]; an empty id clears
## it. The socket order is the insertion order of `infusion.points` and holds
## no gap: a cleared socket's right neighbours slide left, and an index past the
## filled sockets appends. An aspect already in another socket moves here and
## the aspect it displaces drops out; a new aspect past `infusion_slots` is a
## no-op. Every socket's depth is then re-walked ([method socket_points]) against
## [method capacity], so this never overruns; a committed non-aimed target then
## re-stamps [member source] from the casters that carry the new total. Emits
## [signal state_changed] once, and only on change.
func set_socket(index: int, aspect_id: StringName) -> void:
	var points := socket_points(socket_order_with(index, aspect_id))
	if points == infusion.points and points.keys() == infusion.points.keys():
		return
	infusion = infusion.rebuilt(spell, points)
	# A non-aimed pick re-picks its caster among those carrying the new total
	# (ADR 0089 §5); the walk is capped at the target's best, so one exists.
	if target != null and not is_aimed():
		var carrier := union().source_for(target, infusion.total_points())
		if carrier != null:
			source = carrier
	_preview_key_valid = false
	state_changed.emit()


## The socket order [method set_socket] would write for ([param index],
## [param aspect_id]) — the current order when that write is a no-op (a refused
## or unheld aspect never displaces a filled socket). Pure.
func socket_order_with(index: int, aspect_id: StringName) -> Array[StringName]:
	var order: Array[StringName] = []
	order.assign(infusion.points.keys())
	if aspect_id.is_empty():
		if index >= 0 and index < order.size():
			order.remove_at(index)
		return order
	if Infusion.rate_of(spell, aspect_id) <= 0.0 \
			or AspectCurrency.cap_of(attacker, AspectCurrency.stat_of(aspect_id)) <= 0:
		return order
	var old := order.find(aspect_id)
	if index >= 0 and index < order.size():
		order[index] = aspect_id
		if old >= 0 and old != index:
			order.remove_at(old)
	elif old >= 0:
		order.remove_at(old)
		order.append(aspect_id)
	elif order.size() < AspectCurrency.cap_of(attacker, &"infusion_slots"):
		order.append(aspect_id)
	return order


## Each socket's depth for socket order [param order], walked front to back:
## `min(held, capacity left)` from [method capacity], nothing on an aspect the
## spell refuses (rate 0).
## Unspendable aspects drop out, which keeps [method aspect_overrun] at 0. Pure.
func socket_points(order: Array[StringName]) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	if spell == null:
		return out
	var left := capacity()
	for id in order:
		if Infusion.rate_of(spell, id) <= 0.0:
			continue
		var pts := mini(AspectCurrency.cap_of(attacker, AspectCurrency.stat_of(id)), left)
		if pts > 0:
			out[id] = pts
			left -= pts
	return out


## How far the infusion runs past what the caster may spend on one cast (the
## host's launch check, ADR 0035): points above each `<concept>_aspect`, aspects
## above `infusion_slots`, the aspects' total above the stamped caster's
## capacity ([member SpellTargetUnion.source_capacity]; [method capacity] with
## no source stamped), and every point on a
## concept the spell refuses (rate 0). The shape and the ride sit outside the
## cap (ADR 0094 §6) and are no count's to cap: their price is
## [method element_bill], paid by the pools. What stays here is every ride
## point on an element the spell refuses.
## There is no shared points pool: an aspect's depth is what the caster holds.
func aspect_overrun() -> int:
	var over := 0
	for id in infusion.points:
		var pts: int = infusion.points[id]
		if Infusion.rate_of(spell, id) <= 0.0:
			over += pts
			continue
		over += maxi(0, pts - AspectCurrency.cap_of(attacker, AspectCurrency.stat_of(id)))
	over += maxi(0, infusion.slots_used() - AspectCurrency.cap_of(attacker, &"infusion_slots"))
	if spell != null and not is_inf(spell.infusion_capacity):
		var cap: int = union().source_capacity.get(source, 0) if source != null else capacity()
		over += maxi(0, infusion.total_points() - cap)
	if infusion.ride_points > 0 and Infusion.rate_of(spell, infusion.ride_element) <= 0.0:
		over += infusion.ride_points
	return over


## The cast's forged shape and ride points per element
## ([method ElementFields.bill]). A built-in ride and a built-in Ice shape are
## not in it: [method Infusion.load_of] and [method Infusion.shape_load] load
## them without a point being forged.
func element_bill() -> Dictionary[StringName, int]:
	return infusion.fields.bill()


## The aspect points a socket write may fill to — the cap in force (ADR 0089):
## an aimed spell with its aim set, its locked caster's capacity; a non-aimed
## spell with a target committed, the best capacity among the casters reaching
## it (the top of the range); otherwise the best among every eligible caster,
## the base cap when there is none. [constant SpellDef.UNCAPPED] on an
## uncapped spell. Gates the aspects alone, never the shape or the ride.
func capacity() -> int:
	if spell == null:
		return 0
	var u := union()
	if is_aimed() and source != null and not is_nan(aim_angle):
		return u.source_capacity.get(source, 0)
	if not is_aimed() and target != null and u.can_target(target):
		return u.best_capacity(target)
	if u.source_capacity.is_empty():
		return base_capacity()
	return u.source_capacity.values().max()


## The cap at 0 overqualification: [method SpellDef.capacity_at] at the
## spell's own `min_degree`.
func base_capacity() -> int:
	return spell.capacity_at(spell.min_degree) if spell != null else 0


## Cut the aspects' points to [param cap], one-shot: the last aspect entry loses
## a point and is popped at zero, until the total fits — so the last-socketed
## give way first (socket order, ADR 0094 §6). The shape and the ride are never
## cut. The only code that trims a loadout. True iff it changed; emits
## [signal state_changed] then, never [signal loadout_trimmed].
func trim_to(cap: int) -> bool:
	var next := _trimmed_points(cap)
	if next == infusion.points:
		return false
	infusion = infusion.rebuilt(spell, next)
	_preview_key_valid = false
	state_changed.emit()
	return true


## The player's way back: [method trim_to] the base cap. The next socket write
## walks against [method capacity] again.
func reset_to_base_capacity() -> bool:
	return trim_to(base_capacity())


## Trim to the locked caster's capacity, with the notice — what an aim's lock
## does ([method MagicMode.lock_aim]), never a drag. True iff it cut.
func trim_to_source() -> bool:
	if source == null:
		return false
	var before := infusion.total_points()
	if not trim_to(union().source_capacity.get(source, 0)):
		return false
	loadout_trimmed.emit(before, infusion.total_points())
	return true


## True while the committed target is one whose pick trimmed the loadout;
## cleared by a target change and [method reset].
func is_target_muted() -> bool:
	return _target_muted


## The committed target wears the muted look while its pick trimmed the loadout.
func is_node_muted(node: SkillNode) -> bool:
	return _target_muted and node == target


## The "+N" overclock pip on [param node]: its best caster's capacity above
## the base cap, 0 for none (a non-target, or only base-degree casters reach it).
func get_node_pip(node: SkillNode) -> int:
	var best := union().best_capacity(node)
	if best <= 0 or best >= SpellDef.UNCAPPED:
		return 0
	return maxi(0, best - base_capacity())


## Red pip: the loadout is above the best capacity reaching [param node] — a
## pick there would trim it. The target stays pickable.
func is_node_pip_red(node: SkillNode) -> bool:
	return get_node_pip(node) > 0 \
			and infusion.total_points() > union().best_capacity(node)


## [member infusion]'s aspects cut to [param cap] in [method trim_to]'s order.
func _trimmed_points(cap: int) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	out.assign(infusion.points)
	var over := infusion.total_points() - maxi(0, cap)
	while over > 0 and not out.is_empty():
		var last: StringName = out.keys().back()
		var cut := mini(over, out[last])
		out[last] -= cut
		over -= cut
		if out[last] <= 0:
			out.erase(last)
	return out


## The aim-time preview's resolved outcome (null with nothing to preview) —
## the same [method SpellResolver.resolve] walk the cast makes, infusion and all.
func preview_outcome() -> AttackOutcome:
	if _preview_dirty:
		_rebuild_preview()
	return _preview_outcome


## Swap the equipped spell mid-plan. Post-#728 the pick is re-adjudicated
## against the NEW spell's union rather than against the old spell's source:
## a target the new spell can still reach keeps its place and gets re-stamped
## with whichever caster is best for it now (which is rarely the same node),
## and a target it can't reach clears both fields. Anything else would leave a
## source the new spell may not even be castable from.
func set_spell(new_spell: SpellDef) -> void:
	if spell == new_spell:
		return
	spell = new_spell
	infusion = Infusion.innate(new_spell)
	_target_muted = false
	invalidate_union()
	# An aim is only meaningful for an aimed spell from a caster it still
	# allows; a committed target never survives into an aimed spell.
	if not is_nan(aim_angle) and (not is_aimed() or not union().sources.has(source)):
		source = null
		aim_angle = NAN
	if target != null and is_aimed():
		source = null
		target = null
	if target != null:
		var picked := union().source_for(target)
		if picked == null:
			source = null
			target = null
		else:
			source = picked
	state_changed.emit()
