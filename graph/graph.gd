@tool
class_name Graph
extends Node2D

## The battlefield. Holds SkillNodes (under `skill_nodes_container`) and Edges
## (under `edges_container`), plus a Navigator that mirrors structural state
## as an AStar view. Scenes built from this class are intended to be loaded
## as levels — procgen builds the contents, then the result is instanced
## under the game's level layer.
##
## Decoupling: Graph emits structural signals; Navigator, AllocationSystem,
## renderers, and AIs listen. Graph itself never reaches into the AStar or
## the entity stat boards.

signal node_added(skill_node: SkillNode)
signal node_removed(skill_node: SkillNode)
signal edge_added(edge: Edge)
signal edge_removed(edge: Edge)
signal readout_policy_changed

## Where dynamically-spawned [Entity] instances live (procgen, scripted setup).
## Parallel to the other containers — Graph owns the slot, GameRoot owns the
## spawning API. Hand-authored entities (dev_sandbox) may live elsewhere; the
## `%Player` unique-name lookup ignores parent.

@onready var navigator: Navigator = $Navigator
@onready var entities_container: Node = $Entities
@onready var skill_nodes_container: Node2D = $Nodes
@onready var edges_container: Node2D = $Edges
## Where [Gate]s live — a sibling of `edges_container`. A gate is a pair, not an
## edge: its open/closed state is whether a real Edge joins its endpoints.
@onready var gates_container: Node2D = get_node_or_null(^"Gates")

## Shared multimesh every regular (non-self-loop) Edge draws through (#413) —
## one draw call, one z_index, no per-edge CanvasItem. Public (not `_edge_mesh`)
## so tests can assert against the real GPU-facing buffer directly instead of
## only Edge's own mirrored `render_*` fields — see
## test/unit/test_edge_mesh_render.gd.
@onready var edge_mesh: MultiMeshInstance2D = $EdgeMesh

# Edge → its instance index in `edge_mesh.multimesh`. Built fully in code
# (never authored in the .tscn): the multimesh buffer is per-instance RUNTIME
# state, not something a `.tscn`/`@export` should carry — see
# .claude/rules/gdscript-pitfalls.md. `_edge_slot_owner` is the reverse map,
# needed because removal is swap-with-last: the edge that gets moved into the
# freed slot must have its own `_edge_slot` entry corrected.
var _edge_slot: Dictionary[Edge, int] = {}
var _edge_slot_owner: Array[Edge] = []

## Allocated size of `edge_mesh.multimesh`'s GPU buffer — grown by doubling,
## never shrunk. See `_grow_edge_mesh_capacity`'s docstring for why this is
## kept separate from the live edge count.
var _edge_mesh_capacity: int = 0
## Whether `edge_mesh.material` is this graph's own copy ([method set_edge_zoom_override]).
var _edge_material_is_own := false

# Topology index. Rebuilt lazily whenever either container gains or loses a
# child, so it stays correct for procgen, remove_skill_node, and any direct
# add_child. Not used in the editor: an inspector edit to `Edge.from` /
# `Edge.to` mutates topology without touching the child lists, and no editor
# path is hot enough to care.
var _nodes: Array[SkillNode] = []
var _edges: Array[Edge] = []
var _adjacency: Dictionary[SkillNode, Array] = {}
var _topology_dirty: bool = true

## Cell edge of the board's spatial index ([method spatial_candidates]), in
## scene px. Tentative default, easy to change: on the first-level preset a
## 250 px reach examines ~10 candidates and a 1500 px one ~200 at every board
## size, and 64/256 moved neither query much (`bench_euclid_gather.gd` sweeps
## it). An edit marks the index dirty; the next query rebuilds.
@export_range(32.0, 512.0, 1.0, "suffix:px") var spatial_cell_px: float = 128.0:
	set(value):
		spatial_cell_px = value
		_spatial_dirty = true

## The board's on-node readout policy (docs/domain/node-readouts.md). May be
## null: [method get_readout_policy] then hands out an all-AUTO fallback.
## Assigning it emits [signal readout_policy_changed] so live gates rebind.
@export var readout_policy: ReadoutPolicy:
	set(value):
		if readout_policy == value:
			return
		readout_policy = value
		readout_policy_changed.emit()

# The all-AUTO stand-in for a null export, created on first ask. Never written
# into the export: Graph is @tool, so a saved graph scene would bake it in.
var _fallback_readout_policy: ReadoutPolicy


## The one policy every readout on this board reads — the authored export, or
## the same lazily created all-AUTO fallback on every call.
func get_readout_policy() -> ReadoutPolicy:
	if readout_policy != null:
		return readout_policy
	if _fallback_readout_policy == null:
		_fallback_readout_policy = ReadoutPolicy.new()
	return _fallback_readout_policy

# Spatial index over SkillNode centres, beside the adjacency cache and dirtied
# by the same container hooks. Never rebuilds in play (allocation adds or
# removes no container child); a stake step only widens its margin, fed by
# each node's `radius_changed` through `_radius_feeds` (kept so exit can
# disconnect it).
var _spatial: SkillNodeGrid = SkillNodeGrid.new()
var _spatial_dirty: bool = true
var _radius_feeds: Dictionary[SkillNode, Callable] = {}

## SkillNode.stable_id -> SkillNode, for O(1) lookup that survives a
## container-index shift (a removed node reshuffles `_nodes`, but stable_id
## is assigned once and never reused). Rebuilt alongside the rest of the
## topology index; see [method get_by_stable_id].
var _by_stable_id: Dictionary[int, SkillNode] = {}
var _next_stable_id: int = 1

## Entity.entity_id -> Entity, the entity half of the same contract (#509).
## Minted EAGERLY on entry to `entities_container`, unlike stable_id which
## mints lazily inside [method _ensure_topology] — a Command built in the
## same frame as a spawn must already carry a real id, and there is no
## entity-side query that would force the lazy path. See
## [method get_by_entity_id].
var _by_entity_id: Dictionary[int, Entity] = {}
var _next_entity_id: int = 1


func _ready() -> void:
	_init_edge_mesh()
	edge_added.connect(_on_edge_added_render)
	edge_removed.connect(_on_edge_removed_render)
	for c: Node in [skill_nodes_container, edges_container]:
		c.child_entered_tree.connect(_mark_topology_dirty.unbind(1))
		c.child_exiting_tree.connect(_mark_topology_dirty.unbind(1))
	skill_nodes_container.child_entered_tree.connect(_feed_radius)
	skill_nodes_container.child_exiting_tree.connect(_unfeed_radius)
	for c in skill_nodes_container.get_children():
		_feed_radius(c)
	entities_container.child_entered_tree.connect(_mint_entity_id)
	entities_container.child_exiting_tree.connect(_drop_entity_id)
	# Backfill: `child_entered_tree` only fires for children added AFTER the
	# connect above, and a hand-authored level (dev_sandbox) parents its
	# Player/Enemy under $Entities long before Graph._ready runs. Same
	# authored-vs-spawned split stable_id handles in _ensure_topology.
	for c in entities_container.get_children():
		_mint_entity_id(c)
	# Backfill the edge MultiMesh wiring for authored edges above the editor
	# guard below: a `.tscn`-authored Edge never fires `edge_added` (that
	# signal is for procgen/runtime `add_edge` calls), so without this an
	# in-editor @tool panel (melee sandbox, spell playground) renders its
	# SkillNodes but not a single Edge — the render wiring only ever ran on
	# the emit below, which the editor guard skips entirely. Safe to run
	# unconditionally: `_on_edge_added_render` only touches Graph's own state
	# plus Edge (both @tool), unlike node_added/edge_added below, which reach
	# non-@tool listeners (Navigator, UI) and would throw "Invalid access to
	# property or key" if emitted during a non-playing editor load.
	_backfill_edge_render()
	if Engine.is_editor_hint():
		return
	# Re-emit signals for content already authored into the scene so
	# late-bound listeners (Navigator, UI) can build their initial state
	# uniformly with the procgen-add-at-runtime path. This re-invokes
	# `_on_edge_added_render` a second time per edge via the `edge_added`
	# connection above — harmless, since `_register_edge_slot` early-returns
	# once a slot exists and `push_render_state` just rewrites the same
	# transform/colors into it.
	for sn in get_skill_nodes():
		node_added.emit(sn)
	for e in get_edges():
		edge_added.emit(e)


## Wires every already-authored [Edge] into `edge_mesh` without going through
## `edge_added` — see the call site's comment in `_ready` for why this must
## run in both the editor and at runtime, and why it's safe to also run again
## via the runtime-only `edge_added.emit` loop just below its call site.
func _backfill_edge_render() -> void:
	for e in get_edges():
		_on_edge_added_render(e)


## Keep the runtime MultiMesh buffer OUT of the saved `.tscn`.
##
## `_backfill_edge_render` runs in the editor (that's the whole point of it —
## authored edges are invisible in a @tool panel otherwise), so the editor now
## populates `edge_mesh.multimesh` with real instance data. That data is a node
## property like any other, so the next scene save serializes it: a scene with
## 34 edges picked up an `instance_count`, a `visible_instance_count` and a
## multi-KB `buffer = PackedFloat32Array(...)` baked straight into the file.
## Pure derived state, committed as authored state — exactly what
## `.claude/rules/godot-tres-authoring.md` warns about, and it goes stale the
## moment a node moves.
##
## `NOTIFICATION_EDITOR_PRE_SAVE`/`_POST_SAVE` is the engine's designed hook for
## this: empty the buffer just before the writer reads the tree, refill it right
## after so the open editor keeps drawing. Runtime never sees either
## notification, so this costs a playing game nothing.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_EDITOR_PRE_SAVE:
			if edge_mesh != null and edge_mesh.multimesh != null:
				edge_mesh.multimesh.visible_instance_count = 0
				edge_mesh.multimesh.instance_count = 0
		NOTIFICATION_EDITOR_POST_SAVE:
			# Capacity was just zeroed, so the slot bookkeeping has to be rebuilt
			# from scratch rather than resumed — `_register_edge_slot` would
			# early-return on every edge it still believes it has a slot for.
			_edge_slot.clear()
			_edge_slot_owner.clear()
			_edge_mesh_capacity = 0
			_backfill_edge_render()


## Fresh `MultiMesh` every `_ready()` (editor and runtime both) — the buffer
## is pure runtime state, so there's nothing to preserve across a reload. It
## must also never reach the saved scene; since the editor populates it now,
## that's enforced by `_notification`'s pre-save hook above rather than by the
## editor simply never filling it in. One unit `QuadMesh`; per-instance
## transform stretches it
## along the segment, the shader (`graph/edge_mesh.gdshader`) expands it
## perpendicular to a screen-constant width at draw time.
func _init_edge_mesh() -> void:
	if edge_mesh == null:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = 0
	mm.visible_instance_count = 0
	edge_mesh.multimesh = mm
	_edge_slot.clear()
	_edge_slot_owner.clear()
	_edge_mesh_capacity = 0


## Draws this graph's edges at `zoom` instead of the board camera's global
## `edge_camera_zoom` — for a graph shown under its own camera in its own
## viewport (`RingView`); `0.0` follows the global again. Copies the shared edge
## material once, so the override never leaks onto another graph.
func set_edge_zoom_override(zoom: float) -> void:
	if edge_mesh == null:
		return
	if not _edge_material_is_own:
		edge_mesh.material = edge_mesh.material.duplicate()
		_edge_material_is_own = true
	(edge_mesh.material as ShaderMaterial).set_shader_parameter(&"zoom_override", zoom)


## Registers a freshly added [Edge] with its render target — every edge,
## self-loops included, gets `bind_render_target` (so its `_push_transform`/
## `_push_colors` calls have somewhere to go) and a mesh slot; self-loops push
## a ring transform/solid colour into the same shared buffer regular edges
## use (see `graph/edge_mesh.gdshader`'s header comment).
func _on_edge_added_render(edge: Edge) -> void:
	edge.bind_render_target(self)
	_register_edge_slot(edge)
	edge.push_render_state()


func _on_edge_removed_render(edge: Edge) -> void:
	_unregister_edge_slot(edge)


func _register_edge_slot(edge: Edge) -> void:
	if _edge_slot.has(edge):
		return
	var idx := _edge_slot_owner.size()
	_edge_slot_owner.append(edge)
	_edge_slot[edge] = idx
	_grow_edge_mesh_capacity(_edge_slot_owner.size())
	edge_mesh.multimesh.visible_instance_count = _edge_slot_owner.size()


## Swap-with-last removal: the edge that WAS at the last slot moves into the
## freed one, so its buffer entry (transform + colors) must be copied down
## and its own `_edge_slot` entry corrected to the new index.
func _unregister_edge_slot(edge: Edge) -> void:
	var idx: int = _edge_slot.get(edge, -1)
	if idx == -1:
		return
	var last_idx := _edge_slot_owner.size() - 1
	if idx != last_idx:
		var moved := _edge_slot_owner[last_idx]
		_edge_slot_owner[idx] = moved
		_edge_slot[moved] = idx
		var mm := edge_mesh.multimesh
		mm.set_instance_transform_2d(idx, mm.get_instance_transform_2d(last_idx))
		mm.set_instance_color(idx, mm.get_instance_color(last_idx))
		mm.set_instance_custom_data(idx, mm.get_instance_custom_data(last_idx))
	_edge_slot_owner.remove_at(last_idx)
	_edge_slot.erase(edge)
	edge_mesh.multimesh.visible_instance_count = _edge_slot_owner.size()


## `MultiMesh.instance_count` reallocates the GPU-side instance buffer and
## silently DISCARDS every previously-written transform/color/custom-data on
## ANY write — confirmed against a real (opengl3) renderer. Godot's headless
## dummy driver no-ops the whole per-instance read/write path instead of
## reproducing this, which is exactly why `_register_edge_slot` bumping
## `instance_count` once per edge (the pre-fix code) sailed through every
## headless probe and `mise run test` while silently zeroing out every
## edge's transform except the most recently added one — the actual cause of
## edges rendering invisible after #413, not the shader math a prior
## diagnosis pass suspected.
##
## Fix: `instance_count` (buffer capacity) is grown by doubling here, rare
## enough to afford repopulating every already-registered edge's slot from
## its own `Edge.render_*` mirrors (always kept in sync locally, independent
## of the GPU buffer) right after the reallocation. Day-to-day add/remove
## instead move `visible_instance_count` — draw-range only, never
## reallocates, never touches slots the buffer isn't discarding.
func _grow_edge_mesh_capacity(min_count: int) -> void:
	if min_count <= _edge_mesh_capacity:
		return
	var mm := edge_mesh.multimesh
	_edge_mesh_capacity = maxi(min_count, maxi(_edge_mesh_capacity * 2, 8))
	mm.instance_count = _edge_mesh_capacity
	for i in range(_edge_slot_owner.size()):
		var e := _edge_slot_owner[i]
		mm.set_instance_transform_2d(i, e.render_transform)
		var packed := e.render_color_b
		packed.a = e.render_vis_state
		mm.set_instance_color(i, e.render_color_a)
		mm.set_instance_custom_data(i, packed)


## Called by [Edge] whenever its segment/endpoints change. No-op if `edge`
## has no slot (self-loop, or not yet registered).
func set_edge_transform(edge: Edge, xform: Transform2D) -> void:
	var idx: int = _edge_slot.get(edge, -1)
	if idx == -1:
		return
	edge_mesh.multimesh.set_instance_transform_2d(idx, xform)


## Called by [Edge] whenever its lit/sensed/vision-visible state changes.
## `color_a`/`color_b` are the two endpoints' display colours (HDR lift
## baked in); `vis_state` is one of [constant Edge.VIS_HIDDEN] /
## [constant Edge.VIS_VISIBLE] / [constant Edge.VIS_SENSED], packed into the
## otherwise-redundant alpha of the custom-data channel — see
## `graph/edge_mesh.gdshader`'s header comment for the full packing.
func set_edge_colors(edge: Edge, color_a: Color, color_b: Color, vis_state: float) -> void:
	var idx: int = _edge_slot.get(edge, -1)
	if idx == -1:
		return
	var mm := edge_mesh.multimesh
	mm.set_instance_color(idx, color_a)
	var packed := color_b
	packed.a = vis_state
	mm.set_instance_custom_data(idx, packed)


## Every [SkillNode] in the graph. Returns a private copy — callers may mutate
## it (the spell playground appends the caster's node to the result).
func get_skill_nodes() -> Array[SkillNode]:
	if skill_nodes_container == null:
		return [] as Array[SkillNode]
	_ensure_topology()
	return _nodes.duplicate()


## Every [Edge] in the graph. Returns a private copy — see [method get_skill_nodes].
func get_edges() -> Array[Edge]:
	if edges_container == null:
		return [] as Array[Edge]
	_ensure_topology()
	return _edges.duplicate()


## Direct neighbours of [param node] — every other endpoint that shares an
## edge with it. Reads a cached adjacency index, no AStar dependency, so it
## works in editor context (spell playground, validation).
##
## Hot path: the vision system's sensed traversal calls this once per pop, so
## it must not be O(edges). Returns a fresh array — callers may mutate it.
## World-space bounding rect of every SkillNode's `global_position`. Empty
## `Rect2()` (zero position, zero size) if the graph has no nodes — callers
## must check `size == Vector2.ZERO` before using it as a camera/fog bound.
func get_node_bounds() -> Rect2:
	var nodes := get_skill_nodes()
	if nodes.is_empty():
		return Rect2()
	var bounds := Rect2(nodes[0].global_position, Vector2.ZERO)
	for i in range(1, nodes.size()):
		bounds = bounds.expand(nodes[i].global_position)
	return bounds


func get_neighbours(node: SkillNode) -> Array[SkillNode]:
	if edges_container == null or node == null:
		return [] as Array[SkillNode]
	_ensure_topology()
	var adj: Array = _adjacency.get(node, [])
	return adj.duplicate()


## O(1) lookup by [member SkillNode.stable_id] — stable across a container
## index shift (a removal reshuffles `_nodes`, ids are assigned once and
## never reused). Commands (#stable node identity) reference stable_id,
## never index or NodePath.
func get_by_stable_id(id: int) -> SkillNode:
	_ensure_topology()
	return _by_stable_id.get(id)


## The other direction, and the one a [Command] builder must use. Reading
## `node.stable_id` directly is a trap: ids are minted LAZILY here (unlike
## `Entity.entity_id`, which mints on entry), so a hand-authored or
## container-added node reads 0 until something forces a topology rebuild —
## and a command carrying 0 resolves to nothing, silently. Returns 0 only for
## null.
func get_stable_id(node: SkillNode) -> int:
	if node == null:
		return 0
	_ensure_topology()
	return node.stable_id


## Wire-restore only: forces [param node]'s `stable_id` to [param id] rather
## than letting [method _ensure_topology] mint the next free one — so a peer
## decoding a [GraphSnapshot] ends up with the SAME ids the host had, which is
## the whole point (a [Command] carrying a mismatched id resolves to nothing,
## silently). No-op for a null node or a non-positive id. Must run before
## anything on [param node] is queried through [method get_stable_id] /
## [method get_by_stable_id] — those would otherwise see `0` and mint fresh.
func restore_stable_id(node: SkillNode, id: int) -> void:
	if node == null or id <= 0:
		return
	node.stable_id = id
	if id >= _next_stable_id:
		_next_stable_id = id + 1
	_mark_topology_dirty()


## O(1) lookup by [member Entity.entity_id] — the entity half of
## [method get_by_stable_id], and the only way an applier resolves the
## `entity_id` a [Command] carries. Returns null for 0 (unminted) and for an
## entity that has left `entities_container`.
func get_by_entity_id(id: int) -> Entity:
	return _by_entity_id.get(id)


## Mint-on-entry. Idempotent: an entity that already carries an id (it was
## removed and re-added, or moved between containers) keeps it, so a command
## in flight still resolves. Ids are never reused — `_next_entity_id` only
## ever climbs, matching stable_id's contract.
func _mint_entity_id(node: Node) -> void:
	var e := node as Entity
	if e == null:
		return
	if e.entity_id == 0:
		e.entity_id = _next_entity_id
		_next_entity_id += 1
	_by_entity_id[e.entity_id] = e


func _drop_entity_id(node: Node) -> void:
	var e := node as Entity
	if e != null:
		_by_entity_id.erase(e.entity_id)


func _mark_topology_dirty() -> void:
	_topology_dirty = true
	_spatial_dirty = true


## Every [SkillNode] whose centre lies in a grid cell touching the circle
## `(centre, reach + largest node radius)` — a SUPERSET of the nodes whose
## hitbox touches a `reach` circle, in `stable_id` order per cell. CACHES:
## the index is rebuilt lazily after a container child add/remove (always in
## the editor, as [method _ensure_topology]), so this is a cell walk, not a
## board walk. A position written after the first query is unseen until a
## container child changes — see `.claude/rules/graph.md`. Returns a fresh
## array; [EuclideanRangeFinder] filters it by membership and `_reaches`.
func spatial_candidates(centre: Vector2, reach: float) -> Array[SkillNode]:
	if _spatial_dirty or Engine.is_editor_hint():
		_rebuild_spatial()
	return _spatial.candidates_within(centre, reach)


## Stays dirty before `_ready` (no container yet), so an early query can't
## latch an empty index over authored nodes that never fire a child hook.
func _rebuild_spatial() -> void:
	if skill_nodes_container == null:
		_spatial.rebuild([] as Array[SkillNode], spatial_cell_px)
		return
	_spatial_dirty = false
	var nodes := get_skill_nodes()
	nodes.sort_custom(func(a: SkillNode, b: SkillNode) -> bool: return a.stable_id < b.stable_id)
	_spatial.rebuild(nodes, spatial_cell_px)


func _feed_radius(child: Node) -> void:
	var sn := child as SkillNode
	if sn == null or _radius_feeds.has(sn):
		return
	var feed := _on_node_radius_changed.bind(sn)
	_radius_feeds[sn] = feed
	sn.radius_changed.connect(feed)


func _unfeed_radius(child: Node) -> void:
	var sn := child as SkillNode
	if sn == null or not _radius_feeds.has(sn):
		return
	sn.radius_changed.disconnect(_radius_feeds[sn])
	_radius_feeds.erase(sn)


## A dirty index recomputes `max_radius` exactly on its next query anyway.
func _on_node_radius_changed(sn: SkillNode) -> void:
	if not _spatial_dirty:
		_spatial.note_radius(sn.radius)


## Rebuild the node list, edge list, and adjacency index from the containers.
##
## Always rebuilds in the editor: an inspector edit to `Edge.from` / `Edge.to`
## re-points an edge without touching either container's child list, so the
## dirty flag would never fire. No editor path is hot enough to care.
func _ensure_topology() -> void:
	if skill_nodes_container == null or edges_container == null:
		return
	if not _topology_dirty and not Engine.is_editor_hint():
		return
	_topology_dirty = false

	_nodes = []
	for c in skill_nodes_container.get_children():
		if c is SkillNode:
			_nodes.append(c)

	# Assign once, never reassign or reclaim — a hand-authored scene's nodes
	# reach here with stable_id still 0 (never went through add_skill_node),
	# procgen/runtime nodes already got theirs there. Idempotent, so re-running
	# in the editor (see the always-rebuild note above) is safe.
	_by_stable_id = {}
	for n in _nodes:
		if n.stable_id == 0:
			n.stable_id = _next_stable_id
			_next_stable_id += 1
		_by_stable_id[n.stable_id] = n

	_edges = []
	for c in edges_container.get_children():
		if c is Edge:
			_edges.append(c)

	# One pass over the edges, appending each endpoint to the other's list.
	# Order within a node's list matches edge child order.
	_adjacency = {}
	for n in _nodes:
		_adjacency[n] = [] as Array[SkillNode]
	for e in _edges:
		if e.from == null or e.to == null:
			continue
		# Self-loop: per graph theory each endpoint counts independently, so a
		# single self-loop edge contributes the node itself twice (degree +2).
		# Consumers that BFS already dedupe via their own visited sets; this
		# keeps spell propagation (FanAllSpread etc.) consistent with the
		# "self-loop weaponisable by SUM merger" mechanic. See Resonator.
		if e.from == e.to:
			if _adjacency.has(e.from):
				_adjacency[e.from].append(e.from)
				_adjacency[e.from].append(e.from)
			continue
		if _adjacency.has(e.from):
			_adjacency[e.from].append(e.to)
		if _adjacency.has(e.to):
			_adjacency[e.to].append(e.from)


func add_skill_node(node: SkillNode) -> void:
	skill_nodes_container.add_child(node)
	node_added.emit(node)


func remove_skill_node(node: SkillNode) -> void:
	# Connected edges removed first so the Navigator sees a consistent
	# graph state at every signal step.
	for e in get_edges():
		if e.from == node or e.to == node:
			remove_edge(e)
	skill_nodes_container.remove_child(node)
	node_removed.emit(node)
	node.queue_free()

const EDGE = preload("res://graph/edge.tscn")
const GATE = preload("res://graph/gate.tscn")

func add_edge(from: SkillNode, to: SkillNode) -> Edge:
	var edge := EDGE.instantiate() as Edge
	edge.from = from
	edge.to = to
	edges_container.add_child(edge)
	edge_added.emit(edge)
	return edge


func remove_edge(edge: Edge) -> void:
	# `remove_child` fires Edge._exit_tree, which drops a loop from its node's
	# self_loops index — the Edge owns that bookkeeping.
	edges_container.remove_child(edge)
	edge_removed.emit(edge)
	edge.queue_free()


# ── Gates ──────────────────────────────────────────────────────────────────

## Every [Gate] in the graph, in child order.
func get_gates() -> Array[Gate]:
	var out: Array[Gate] = []
	if gates_container == null:
		return out
	for c in gates_container.get_children():
		if c is Gate:
			out.append(c)
	return out


## Mint a [Gate] between [param from] and [param to]. [param open] adds the
## joining edge when none exists yet; a closed gate never removes one.
func add_gate(from: SkillNode, to: SkillNode, open: bool = true) -> Gate:
	var gate := GATE.instantiate() as Gate
	gate.from = from
	gate.to = to
	gates_container.add_child(gate)
	if open and edge_between(from, to) == null:
		add_edge(from, to)
	return gate


## The [Edge] joining [param a] and [param b] in either direction, or null.
## O(degree) to reject a non-neighbour, O(edges) to find the one that is — a
## flip is a player action, never a per-frame query.
func edge_between(a: SkillNode, b: SkillNode) -> Edge:
	if a == null or b == null or edges_container == null:
		return null
	if not get_neighbours(a).has(b):
		return null
	for c in edges_container.get_children():
		var e := c as Edge
		if e != null and ((e.from == a and e.to == b) or (e.from == b and e.to == a)):
			return e
	return null


## The [Gate] on the pair [param a] / [param b] in either direction, or null.
func gate_between(a: SkillNode, b: SkillNode) -> Gate:
	if a == null or b == null:
		return null
	for g in get_gates():
		if (g.from == a and g.to == b) or (g.from == b and g.to == a):
			return g
	return null


## Flip each gate in turn: remove its edge if open, add one if closed. Pure
## topology — no ownership, no cascade (that is [method AllocationSystem.apply_gate_flip]).
func flip_gates(gates: Array[Gate]) -> void:
	for g in gates:
		if g == null or g.from == null or g.to == null:
			continue
		var edge := edge_between(g.from, g.to)
		if edge != null:
			remove_edge(edge)
		else:
			add_edge(g.from, g.to)
