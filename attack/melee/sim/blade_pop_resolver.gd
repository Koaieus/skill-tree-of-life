class_name BladePopResolver
extends RefCounted

## Blade vertex "pop" resolution. Given the raw BladeHitEvents from a swing
## scan, decides which of the ATTACKER's own blade vertices are killed — each
## pop kills the one vertex: a one-shot vertex's first landed contact, or a
## landed touch on a node still Frozen after its riders ([method LiveGate.snap])
## — and records the
## vertices that kill orphaned from the handle as a coasting severance, never
## as dead. The result is a RECORD, not a solver. [LiveGate] is
## the single implementation of these predicates; the AI/preview estimate runs
## it against a shadow [CombatWorld]. See docs/domain/melee-blade-internals.md
## "Spike pop".

## Per-pop record. `t` is the contact time; `defender` is the node whose
## contact popped `particle_idx`; `position` is where to play the pop VFX.
class Pop extends RefCounted:
	var particle_idx: int
	## The severed EDGE's index into [member BladeState.edges] when this record
	## is an edge break, else -1. Exactly one of `particle_idx` / `edge_idx` is
	## set, mirroring [BladeHitEvent]'s own convention.
	##
	## [method LiveGate._sever_edge] mints one when a rigid blade breaks against
	## a bunker ([SwingResolve]); it reaches the replay as a cue the same way a
	## vertex pop does.
	var edge_idx: int = -1
	var t: float
	var defender: SkillNode
	var position: Vector2

	func _init(
			particle_idx_: int,
			t_: float,
			defender_: SkillNode,
			edge_idx_: int = -1) -> void:
		particle_idx = particle_idx_
		edge_idx = edge_idx_
		t = t_
		defender = defender_
		position = defender_.global_position if defender_ != null else Vector2.ZERO


## One SEVERANCE EVENT: the set of vertices that stopped being reachable from
## the pivot at [member t], recorded the moment it happened.
##
## [b]These vertices are COASTING, not dead.[/b] Nothing is pulling on them any
## more, so plain Verlet keeps carrying them through the rest of the same
## trajectory — armed, still landing speed-scaled hits, still poppable. They are
## deliberately NOT in [member Result.dead_at]; the only thing this record
## drives is [method MeleeAttackPlan.resolve_against] writing
## [member BladeState.damping] for exactly this set before it re-bakes the tail.
##
## [b]Trigger-agnostic on purpose.[/b] A severance is described by "which
## vertices left the handle, and when" and by nothing about WHY — a spike pop
## today, the bunker break tomorrow. Whatever severs feeds
## [method LiveGate._disintegrate_unreachable], and there is one continuation.
##
## `vertices` are indices into [BladeState] — index-stable for the whole swing,
## never compacted — and are ascending, so a consumer's iteration is
## deterministic without re-sorting.
class Severance extends RefCounted:
	var t: float
	var vertices: PackedInt32Array

	func _init(t_: float, vertices_: PackedInt32Array) -> void:
		t = t_
		vertices = vertices_


## `dead_at`: particle_idx -> time a spike DESTROYED it. A hit by that vertex
## at `ev.t >= dead_at[idx]` must be dropped. This holds destroyed
## vertices only — a vertex that merely lost its path to the handle coasts on
## and is recorded in `severances` instead, so `dead_at.size()` and
## [method vertex_pop_count] now agree by construction rather than by filter.
## `pops`: the killing contacts only (drive VFX / hit tracking), in time order.
class Result extends RefCounted:
	var dead_at: Dictionary = {}
	## edge_idx -> time it was severed. The edge counterpart of `dead_at`; the
	## vertices it orphaned land in `dead_at` as usual. Written only by
	## [method LiveGate._sever_edge], i.e. by the bunker break once it exists.
	var severed_at: Dictionary = {}
	var pops: Array[Pop] = []
	## Severance events in the order they happened. Each entry is one
	## call to [method LiveGate._disintegrate_unreachable] that actually
	## orphaned something. The vertices are deliberately NOT in `dead_at`: they
	## are coasting, not destroyed, and they go on hitting things in the same
	## trajectory. Each vertex appears in at most one entry.
	var severances: Array[Severance] = []

	func is_dead(particle_idx: int, t: float) -> bool:
		return dead_at.has(particle_idx) and t >= dead_at[particle_idx]

	## How many of the attacker's own VERTICES a defender actually destroyed
	## ([member AttackOutcome.popped_nodes]'s one source).
	##
	## [b]Kept as a `pops` walk, not switched to `dead_at.size()`.[/b] An
	## orphan never enters `dead_at` at all, so the two agree — but they agree
	## for a reason that lives in `_disintegrate_unreachable`, and the EDGE
	## exclusion below is this method's own.
	##
	## Edge [Pop]s (the bunker seam, no caller today) are excluded by the
	## `particle_idx >= 0` test: a broken edge destroys structure, not matter.
	func vertex_pop_count() -> int:
		var n := 0
		for pop in pops:
			if pop.particle_idx >= 0:
				n += 1
		return n


## The pop/disconnect gate for one swing: the kill/disconnect predicates
## fed one [BladeHitEvent] at a time, in true land order, by
## [method BladeDamageInstance.land_on] as [OutcomeApplier] walks the swing's
## hits — so an earlier-in-time hit's cascade is visible to a later event's
## `is_allocated()` / ownership read. See docs/domain/attack-timeline.md.
##
## [b]Which world it reads is an argument, not a mode.[/b] Handed
## [method CombatWorld.live] it gates a live swing; handed a
## [method CombatWorld.shadow] it gates the authority's compute pass or an AI
## rollout against detached slices, running the identical predicates. There is
## no preview flag anywhere below — see [method admit].
class LiveGate extends RefCounted:
	## Accepted pops so far, in the same shape [method resolve] returns —
	## [MeleePreview] replays this post-application (the "Watch": the
	## preview replays the applier's ACCEPTED set, never a fresh rescan).
	var result := Result.new()
	var _state: BladeState
	var _attacker: Entity
	## The [Pop] the LAST [method admit] made, or null if it made none. Cleared
	## on entry to every [method admit], so it answers "did THIS contact pop?" —
	## an admitted contact may carry a pop (a one-shot vertex), a refused one
	## never does. [BladeDamageInstance] reads it to
	## stamp [member HitInstance.popped_vertex]; see that member for why the cue
	## is recorded rather than emitted from here.
	var _last_pop: Pop = null
	## BladeHitEvent -> true for every contact [method admit] met on a Frozen
	## node: what [method snap] requires before it pops.
	var _on_ice: Dictionary = {}
	## particle_idx -> true for every vertex currently in `result.dead_at`
	## (killed OR disintegrated). Maintained incrementally by [method _kill]
	## rather than rebuilt from `result.dead_at` every call — it only
	## ever grows within a swing.
	var _removed: Dictionary = {}
	## particle_idx -> true for every vertex already reported in
	## `result.severances`. Separate from `_removed` precisely because a coasting
	## vertex is still THERE — it is not removed from the sim, it is only no
	## longer pulled — so it must not enter the BFS's removed set. This dict only
	## stops the same vertex being reported twice.
	var _orphaned: Dictionary = {}
	## vertex index -> Array[int] of neighbour indices, over `_state.edges`.
	## Built lazily on first use and cached for the rest of this swing:
	## one O(E) build instead of one O(E) rescan per dequeued BFS vertex.
	var _adjacency: Dictionary = {}
	var _adjacency_built: bool = false

	func _init(state: BladeState, attacker: Entity) -> void:
		_state = state
		_attacker = attacker

	## The [Pop] this gate's most recent [method admit] produced, or null.
	func last_pop() -> Pop:
		return _last_pop

	## The swing's [BladeState] this gate reads: what a contact's
	## [method BladeDamageInstance.go_off_source] names its vertex by.
	func state() -> BladeState:
		return _state

	## True if `ev`'s damage should actually land right now. Call exactly
	## once per event, in true time order — mutates `result` when a contact
	## turns out to be a live pop.
	##
	## A vertex contact on a live allocated node is always admitted; a refusal
	## is only a dead target or a dead vertex, and carries no pop.
	##
	## [param world] selects which world the allocation / Frozen
	## reads come from. Required, not defaulted, for the same reason
	## [method OutcomeApplier.apply]'s is — a nullable world hides an implicit
	## live branch inside a gate whose whole job is to read one specific world.
	func admit(ev: BladeHitEvent, world: CombatWorld) -> bool:
		var w := world
		_last_pop = null
		if ev.is_edge_hit():
			return _admit_edge(ev, w)
		if result.is_dead(ev.particle_idx, ev.t):
			return false  # already popped or disintegrated by an earlier LIVE kill
		var real_node := ev.target as SkillNode
		var node: NodeCombat = w.combat_for(real_node) if real_node != null else null
		# Ice is side-less: a node Frozen as the beat opens takes the touch
		# whoever holds it, unallocated ground included; whether the vertex
		# pops waits for the contact's riders ([method snap]).
		var on_ice := node != null and is_frozen(node, real_node)
		if on_ice:
			_on_ice[ev] = true
		if node == null or not node.is_allocated():
			return on_ice  # else dead target, no dud — indistinguishable from a miss
		# The pivot / handle is exempt from popping — popping the wielder's own
		# grip is out of scope. There is exactly one state per swing
		# and exactly one pivot in it, so this is unconditional: a coasting
		# vertex has no handle of its own to be exempt by, and pops like any
		# other (its root is not exempt, because there is no second root).
		if ev.particle_idx == _state.pivot_index:
			return true
		# A one-shot vertex: its first admitted contact lands, then the vertex
		# dies at that contact's `t`, so every later contact is refused above.
		# The admitted contact carries the pop ([method last_pop]).
		var idx := ev.particle_idx
		if idx < _state.vertex_one_shot.size() and _state.vertex_one_shot[idx] != 0:
			_kill(idx, ev.t, real_node)
		return true

	## Whether [param slice] ([param node]'s) reads an Ice band answered by a
	## [FrozenAdmits] — Frozen or Deep freeze.
	static func is_frozen(slice: NodeCombat, node: SkillNode) -> bool:
		var ice := ElementRoster.shared().by_id(&"ice")
		if ice == null or slice == null:
			return false
		var band := TerrainRead.of(slice, node).band(ice)
		return band != null and band.admits is FrozenAdmits

	## Pop the vertex of [param ev], an ADMITTED contact on a node Frozen as its
	## beat opened ([method admit] noted it), at its `t` because that node
	## [param defender] is still Frozen after the contact's terrain riders: the post-rider read ([method FrozenAdmits.read_in])
	## asks, since this gate decides as the beat opens, before any rider lands.
	## The pivot keeps its exemption; an edge contact or a
	## vertex already dead (a one-shot vertex [method admit] killed) pops
	## nothing. Returns the [Pop], or null.
	func snap(ev: BladeHitEvent, defender: SkillNode) -> Pop:
		if _state == null or ev == null or ev.is_edge_hit() or ev.particle_idx < 0:
			return null
		if not _on_ice.has(ev):
			return null  # not Frozen as the beat opened: a contact that freezes it pops nothing
		if ev.particle_idx == _state.pivot_index or result.is_dead(ev.particle_idx, ev.t):
			return null
		_kill(ev.particle_idx, ev.t, defender)
		return _last_pop

	## The edge branch of [method admit]. Under [b]ADR 0005[/b] an edge carries
	## no stats and a contact never severs it ([b]bunkers break edges[/b], via
	## [method _sever_edge]), so this branch reads liveness and nothing else.
	##
	## Liveness still applies — "neither endpoint has died and the edge itself is
	## intact", since an edge hanging off a popped vertex is no longer swinging —
	## and a de-allocated target is still a "no dud for melee".
	func _admit_edge(ev: BladeHitEvent, w: CombatWorld) -> bool:
		if _state == null or ev.edge_idx < 0 or ev.edge_idx >= _state.edges.size():
			return false
		if _state.is_edge_removed(ev.edge_idx):
			return false
		var e := _state.edges[ev.edge_idx]
		if result.is_dead(e.x, ev.t) or result.is_dead(e.y, ev.t):
			return false
		var real_node := ev.target as SkillNode
		var node: NodeCombat = w.combat_for(real_node) if real_node != null else null
		if node == null or not node.is_allocated():
			return false
		return true


	## Sever [param edge_idx] and disintegrate whatever it was the only path to.
	## The vertex-kill twin of [method _kill]: same record, same reachability
	## sweep, same "recorded, never announced from here" rule — only the
	## thing that died differs. [method BladeState.remove_edge] drops the
	## distance constraint too.
	##
	## [b]This is the bunker-break seam:[/b] [SwingResolve] calls it when a rigid
	## blade breaks against a bunker. A contact never severs an edge (ADR 0005 —
	## a bunker destroys structure).
	##
	## [b]It deliberately does NOT invalidate the adjacency cache.[/b] Severance
	## is recorded in [member BladeState.removed_edges] rather than spliced out
	## of `edges`, so every edge index stays stable and the cached map stays
	## correct — [method _reachable_from_pivot] skips the severed edge by index
	## as it walks. Rebuilding here would put an O(E) pass back on every
	## severance and undo the cached adjacency (no per-severance rescan).
	## [method invalidate_adjacency] remains for a caller that mutates
	## `_state.edges` itself.
	func _sever_edge(edge_idx: int, t: float, defender: SkillNode) -> void:
		_state.remove_edge(edge_idx)
		result.severed_at[edge_idx] = minf(result.severed_at.get(edge_idx, INF), t)
		var pop := Pop.new(-1, t, defender, edge_idx)
		result.pops.append(pop)
		_last_pop = pop
		_disintegrate_unreachable(t)

	func _kill(particle_idx: int, t: float, defender: SkillNode) -> void:
		result.dead_at[particle_idx] = t
		var pop := Pop.new(particle_idx, t, defender)
		result.pops.append(pop)
		# A pop is a MODEL event, announced on the mutation clock —
		# the same clock the damage, the health bar and the shatter are on. It
		# is not announced from HERE, though: the
		# authority runs this gate against a SHADOW world, where an emit would
		# have no audience, and then replays its own record on the live world
		# like any peer. So the pop is RECORDED — [BladeDamageInstance] reads
		# `_last_pop` onto the hit, [AttackRecord] carries it, and
		# [method OutcomeApplier.land_one] emits it as that hit lands.
		#
		# That also gives a peer the cue, which it never used to get: the
		# animation-replay emitter this replaced could only ever fire on the
		# machine that swung.
		_last_pop = pop
		_removed[particle_idx] = true
		_disintegrate_unreachable(t)

	## Record every vertex no longer reachable from the pivot as one coasting
	## [Severance] at [param t] — orphaned, not dead: none enters `dead_at`.
	## Shared by [method _kill] and [method _sever_edge]: losing a vertex and
	## losing an edge orphan a fragment by exactly the same criterion, and the
	## BFS reads both `_removed` and [member BladeState.removed_edges].
	func _disintegrate_unreachable(t: float) -> void:
		# The BFS root is always the pinned handle, and it cannot die (the
		# exemption in `admit`): there is one state, one pivot, one trajectory.
		var root := _state.pivot_index
		var reachable := BladePopResolver._reachable_from_pivot(
				_state, _removed, _ensure_adjacency(), null, root)
		# Ascending by construction (the loop counts up), which is the order
		# Severance promises its consumer.
		var orphaned := PackedInt32Array()
		for v in _state.positions.size():
			if v == root or _removed.has(v) or _orphaned.has(v):
				continue
			if not reachable.has(v):
				_orphaned[v] = true
				orphaned.append(v)
		if not orphaned.is_empty():
			# RECORDED here, simulated elsewhere. This gate stays a pure
			# predicate over one swing — it does not own a solver, a physics
			# query or a second AttackOutcome, and it must not, because it is
			# also the AI-rollout and preview path. The RESOLVE loop reads this
			# and does the state mutation.
			result.severances.append(Severance.new(t, orphaned))

	## Lazily builds, then caches, this swing's adjacency map — one
	## O(E) build total instead of one per [method _kill]/[method admit].
	func _ensure_adjacency() -> Dictionary:
		if not _adjacency_built:
			_adjacency = BladePopResolver._build_adjacency(_state)
			_adjacency_built = true
		return _adjacency

	## Explicit invalidation seam: nothing in this file
	## mutates `_state.edges` mid-swing today, but a bunker edge break
	## will remove edges from it mid-swing. Whatever does that MUST call this
	## before the next [method admit]/[method _kill], or the cached adjacency
	## goes stale and the BFS walks edges that no longer exist. Discards the
	## cache; the next [method _kill] rebuilds it from the mutated
	## `_state.edges` on demand.
	func invalidate_adjacency() -> void:
		_adjacency = {}
		_adjacency_built = false


## `state.edges` as an undirected adjacency map: vertex index -> Array[Vector2i]
## of (neighbour index, EDGE index), in the same order those neighbours would be
## discovered by a linear rescan of `state.edges` for that vertex (preserves [method _reachable_from_pivot]'s traversal order exactly, so
## caching this instead of rescanning is behaviour-preserving, not just
## complexity-preserving).
##
## The edge index rides along so the BFS can skip a SEVERED edge
## without a second lookup — pairing it into the same Vector2i keeps the walk
## O(V + E) and adds no per-vertex rescan of `state.edges`, which is exactly
## what must not be done. Removed edges are NOT pruned at build time:
## the map is built once per swing and edges are severed during it, so the skip
## has to happen at traversal, and [method LiveGate.invalidate_adjacency] stays
## available for a caller that mutates `state.edges` itself.
static func _build_adjacency(state: BladeState) -> Dictionary:
	var adjacency: Dictionary = {}
	for e_idx in state.edges.size():
		var e := state.edges[e_idx]
		if not adjacency.has(e.x):
			adjacency[e.x] = [] as Array[Vector2i]
		if not adjacency.has(e.y):
			adjacency[e.y] = [] as Array[Vector2i]
		(adjacency[e.x] as Array[Vector2i]).append(Vector2i(e.y, e_idx))
		(adjacency[e.y] as Array[Vector2i]).append(Vector2i(e.x, e_idx))
	return adjacency


## BFS from the pivot over an adjacency map, skipping any vertex in `removed`
## and any EDGE in `removed_edges` (a bunker that snaps an edge
## orphans whatever hung off it just as surely as a popped vertex does).
## Returns a set (Dictionary) of reachable particle indices.
##
## `adjacency` defaults to null (untyped so a caller can omit it, as the
## characterization test does): when omitted, this builds a fresh map from
## `state.edges` — still O(V + E) for THIS call, just not amortized across a
## whole swing. [method LiveGate._kill] passes its cached map instead, so a
## swing's repeated pops share the one O(E) build (see
## [method LiveGate._ensure_adjacency]).
##
## `removed_edges` defaults to the state's own [member BladeState.removed_edges]
## when omitted (`null`), which is where severance is recorded — an explicit
## `{}` therefore means "walk every edge", not "ask the state".
## `root` defaults to -1, meaning [member BladeState.pivot_index] — the handle,
## for every driven blade. A free fragment whose root vertex has itself
## died passes an explicit surviving one instead; see
## [method LiveGate._disintegrate_unreachable].
static func _reachable_from_pivot(
		state: BladeState,
		removed: Dictionary,
		adjacency: Variant = null,
		removed_edges: Variant = null,
		root: int = -1) -> Dictionary:
	var adj: Dictionary = adjacency if adjacency != null else _build_adjacency(state)
	var cut: Dictionary = removed_edges if removed_edges != null else state.removed_edges
	var reach: Dictionary = {}
	var pivot := root if root >= 0 else state.pivot_index
	reach[pivot] = true
	var queue: Array[int] = [pivot]
	while not queue.is_empty():
		var cur: int = queue.pop_back()
		var neighbours: Array = adj.get(cur, [])
		for link in neighbours:
			var other: int = (link as Vector2i).x
			if cut.has((link as Vector2i).y):
				continue
			if removed.has(other) or reach.has(other):
				continue
			reach[other] = true
			queue.append(other)
	return reach
