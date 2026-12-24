extends GutTest

## #527 — the wire format's own acceptance: a joining client receives a
## serialized graph rather than regenerating one, and the round trip preserves
## everything [WorldFingerprint] folds (ownership, topology, accumulated
## per-node state). See #527's
## acceptance spec.
##
## [b]Why fingerprints, not field-by-field asserts.[/b] [WorldFingerprint] is
## the SAME contract the join handshake itself checks at link-up
## (`network/world_sync_channel.gd`'s `_on_hello_accepted`) — proving decode reproduces a
## matching fingerprint is proving the thing that actually gets checked live,
## not a parallel notion of "correct" this test invented.

const _BOARD := preload("res://entity/default_entity_board.tres")
const _CLAMP_ADDON := preload("res://skill_node/addons/defs/clamp_addon.tscn")
const _TEST_STATUS := preload("res://test/support/status/test_status.tres")


func _new_graph() -> Graph:
	var graph := TestWorld.create(self).graph
	await get_tree().process_frame
	return graph


func _procgen_graph(node_count: int, seed_value: int) -> Graph:
	var graph := await _new_graph()
	var cfg := GraphProcgenConfig.new()
	cfg.topology = GraphProcgenTopology.new()
	cfg.topology.node_count = node_count
	cfg.seed = seed_value
	cfg.shape = GraphProcgenShape.new()
	cfg.shape.shape_mask = CircularShapeMask.new()
	await GraphProcgen.generate(cfg, graph)
	return graph


func _new_owner(graph: Graph) -> Entity:
	var e: Entity = autofree(Entity.new())
	e.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	graph.entities_container.add_child(e)
	return e


func test_pristine_round_trip_fingerprints_agree() -> void:
	var source := await _procgen_graph(24, 20260822)
	var target := await _new_graph()

	var bytes := GraphSnapshot.encode(source)
	GraphSnapshot.decode(bytes, target)

	assert_eq(WorldFingerprint.compute(target), WorldFingerprint.compute(source),
			"decoded graph diverged from source: %s vs %s" %
			[WorldFingerprint.describe(target), WorldFingerprint.describe(source)])
	assert_eq(target.get_skill_nodes().size(), source.get_skill_nodes().size(),
			"node count did not survive the round trip")
	assert_eq(target.get_edges().size(), source.get_edges().size(),
			"edge count did not survive the round trip")


## The case that motivated the whole decision (#527's acceptance spec):
## ownership, damage, stake/regen state, and an attached addon must all
## survive. Source and target each mint their OWNER entity first (entity_id=1
## on both, per-graph), so ownership resolves without needing #528's roster —
## matching ids across peers is that unit's job, not this one's.
func test_non_pristine_round_trip_fingerprints_agree() -> void:
	var source := await _procgen_graph(16, 555)
	var target := await _new_graph()

	var source_owner := _new_owner(source)
	_new_owner(target)  # same mint order -> same entity_id (1) on target

	var nodes := source.get_skill_nodes()
	var owned_node: SkillNode = nodes[0]
	owned_node.owned_by = source_owner
	owned_node.stake_level = 2
	owned_node.allocation_level = 1
	owned_node.regen_stacks = 3
	owned_node.add_child(_CLAMP_ADDON.instantiate())
	owned_node.restore_current_hp(maxf(owned_node.get_max_hp() - 15.0, 0.0))
	var bytes := GraphSnapshot.encode(source)
	GraphSnapshot.decode(bytes, target)

	assert_eq(WorldFingerprint.compute(target), WorldFingerprint.compute(source),
			"decoded graph diverged from source: %s vs %s" %
			[WorldFingerprint.describe(target), WorldFingerprint.describe(source)])

	var decoded_node := target.get_by_stable_id(source.get_stable_id(owned_node))
	assert_not_null(decoded_node, "decoded graph is missing the owned node's stable_id")
	assert_true(decoded_node.has_addon(ClampAddon), "attached addon did not survive the round trip")


## #879's Resync acceptance: a node's `(status id, power)` survives the round
## trip, [WorldFingerprint] actually folds it (not just carries it inert), and
## decode leaves the node genuinely TICKING at its owner's turn end — not merely
## holding the right dict entry. `apply_status`/`release_statuses` do the
## restore (see `GraphSnapshot._reconcile_statuses`).
func test_status_round_trip_preserves_id_and_power_and_ticks_after_decode() -> void:
	var source := await _procgen_graph(12, 20260914)
	var target := await _new_graph()

	var source_owner := _new_owner(source)
	var target_owner := _new_owner(target)  # same mint order -> entity_id 1 on both

	var node: SkillNode = source.get_skill_nodes()[0]
	node.owned_by = source_owner
	node.get_combat().apply_status(_TEST_STATUS, 3.0)

	var bytes := GraphSnapshot.encode(source)
	GraphSnapshot.decode(bytes, target)

	assert_eq(WorldFingerprint.compute(target), WorldFingerprint.compute(source),
			"decoded graph diverged from source: %s vs %s" %
			[WorldFingerprint.describe(target), WorldFingerprint.describe(source)])

	var decoded := target.get_by_stable_id(source.get_stable_id(node))
	assert_not_null(decoded, "decoded graph is missing the statused node's stable_id")
	assert_eq(decoded.get_combat().get_status_power(&"test_status"), 3.0,
			"status id/power did not survive the round trip")

	# The mirror ticks afterwards: the owner's turn-end step sweeps the decoded
	# node, so decode must have put it in the owner's owned set, not just
	# written the power into the dict.
	target_owner.resolve_turn_end()
	assert_lt(decoded.get_combat().get_status_power(&"test_status"), 3.0,
			"decoded node must be subscribed to the sparse tick channel after resync")

	# WorldFingerprint actually folds status power: a divergence must move it.
	decoded.get_combat().apply_status(_TEST_STATUS, 10.0)  # REFRESH, clamps to power_max 5
	assert_ne(WorldFingerprint.compute(target), WorldFingerprint.compute(source),
			"a status power difference between peers must move the fingerprint")


## Size guard (#527's acceptance): don't generate 2000 nodes inside the unit
## suite (5-10s of procgen in a 105s run) — measure bytes/node at small N and
## assert the extrapolation instead. What this actually guards is that
## resource REFERENCES are interned rather than pathed: a per-node archetype
## path alone (`res://archetypes/....tres`, tens of bytes) repeated instead of
## a one-byte index is the regression this would catch.
func test_bytes_per_node_extrapolates_under_the_naive_ceiling() -> void:
	var graph := await _procgen_graph(40, 777)
	var bpn := GraphSnapshot.bytes_per_node(graph)
	assert_lt(bpn, 80.0,
			"bytes/node (%f) is high enough to suggest paths, not indices, are crossing per node" % bpn)
	# The issue's own ceiling: ~680 KB naive (positional but un-interned) at
	# 2000 nodes. Interned + positional should land well under it.
	assert_lt(bpn * 2000.0, 300000.0,
			"extrapolated 2000-node payload (%f bytes) would blow the naive-encoding ceiling" % (bpn * 2000.0))


## #783 — procgen ramps `base_radius` per node, and only the host generates
## (ADR 0013): a joining client must RECEIVE each node's radius or it draws
## every node at the scene default, with a different reach than the host's.
func test_round_trip_preserves_per_node_radius() -> void:
	var source := await _procgen_graph(12, 783)
	var nodes := source.get_skill_nodes()
	var a := nodes[0]
	var b := nodes[1]
	a.base_radius = 44.0
	a.base_inner_radius = 36.0
	b.base_radius = 28.0
	b.base_inner_radius = 20.0
	var target := await _new_graph()
	GraphSnapshot.decode(GraphSnapshot.encode(source), target)
	var ta := target.get_by_stable_id(source.get_stable_id(a))
	var tb := target.get_by_stable_id(source.get_stable_id(b))
	assert_not_null(ta)
	assert_not_null(tb)
	assert_almost_eq(ta.base_radius, 44.0, 0.001)
	assert_almost_eq(ta.base_inner_radius, 36.0, 0.001)
	assert_almost_eq(tb.base_radius, 28.0, 0.001)
	assert_almost_eq(tb.base_inner_radius, 20.0, 0.001)


## #330 — an authored keystone scene placed by procgen is the node's whole
## content (colour, name, effects, radius). Only the host generates (ADR
## 0013), so a client must RE-INSTANTIATE that scene on the create path or
## it draws a plain skill_node with the reconciled tier only.
func test_round_trip_reinstantiates_an_authored_scene_node() -> void:
	const TITAN_PATH := "res://skill_node/keystone/instances/titan_node.tscn"
	var source := await _procgen_graph(12, 330)
	var titan: SkillNode = load(TITAN_PATH).instantiate()
	titan.position = Vector2(9000.0, 9000.0)
	source.add_skill_node(titan)
	var target := await _new_graph()
	GraphSnapshot.decode(GraphSnapshot.encode(source), target)
	var t := target.get_by_stable_id(source.get_stable_id(titan))
	assert_not_null(t)
	assert_eq(t.scene_file_path, TITAN_PATH, "the authored scene is re-instantiated, not a plain skill_node")
	assert_eq(t.get_display_name(), titan.get_display_name(), "#179's name rides in the scene")
	assert_eq(t.base_type_color, titan.base_type_color, "the scene's colour rides in the scene")
	assert_almost_eq(t.base_radius, titan.base_radius, 0.001)
	# #929: the landmark's payload is SubResource modifiers of the scene — they
	# ride in the re-instantiated scene and the reconcile pass must leave them
	# (a `.tres`-only reconcile would wipe them, and a joining client would
	# allocate a landmark that grants nothing). Twice, so a #561 resync into
	# an already-built world is covered too.
	assert_eq(t.modifiers.size(), titan.modifiers.size(), "the scene's own modifiers survive the create path")
	assert_true(t.modifiers.size() > 0 and (t.modifiers[0] as StatModifier).stat_id == &"strength",
			"the decoded landmark keeps its authored grant")
	GraphSnapshot.decode(GraphSnapshot.encode(source), target)
	assert_eq(t.modifiers.size(), titan.modifiers.size(), "the scene's own modifiers survive a resync")
	# Plain nodes stay plain: the slot is only set for a non-default scene.
	var plain := target.get_by_stable_id(source.get_stable_id(source.get_skill_nodes()[0]))
	assert_eq(plain.scene_file_path, "res://skill_node/skill_node.tscn")


## Three nodes at fixed positions, edges added in [param pairs]' order and
## direction (indices into the node list; equal indices make a self-loop).
func _hand_graph(pairs: Array) -> Graph:
	var graph := await _new_graph()
	var w := TestWorld.around(graph)
	var nodes: Array[SkillNode] = []
	for i in 3:
		var n := w.add_node(&"", Vector2(200 * i, 0))
		nodes.append(n)
	for p in pairs:
		w.link(nodes[p[0]], nodes[p[1]])
	return graph


## The same topology built in a different edge order, with every edge
## reversed, encodes to the same bytes — decode re-adds edges by unordered
## pair, so a live-order encode would make capture → apply → capture drift.
func test_encode_is_independent_of_edge_order_and_direction() -> void:
	var a := await _hand_graph([[0, 1], [1, 2], [0, 0], [2, 2]])
	var b := await _hand_graph([[2, 2], [2, 1], [0, 0], [1, 0]])
	assert_eq(GraphSnapshot.encode(b), GraphSnapshot.encode(a),
			"edge order and direction must not reach the bytes")


## #1452: a row's ramp position ([member NodeStatus.decay_step]) crosses the
## round trip, so a ramping decay resumes where the source left it.
func test_status_decay_step_survives_the_round_trip() -> void:
	var source := await _procgen_graph(12, 20260914)
	var target := await _new_graph()
	var source_owner := _new_owner(source)
	_new_owner(target)
	var node: SkillNode = source.get_skill_nodes()[0]
	node.owned_by = source_owner
	node.get_combat().apply_status(_TEST_STATUS, 3.0)
	node.get_combat().tick_statuses()
	node.get_combat().tick_statuses()
	var src_row: NodeStatus = node.get_combat().get_statuses()[0]
	assert_eq(src_row.decay_step, 2, "two rest ticks advanced the step")

	GraphSnapshot.decode(GraphSnapshot.encode(source), target)

	var decoded := target.get_by_stable_id(source.get_stable_id(node))
	var rows := decoded.get_combat().get_statuses()
	assert_eq(rows.size(), 1)
	if rows.size() == 1:
		assert_eq(rows[0].decay_step, 2, "decay_step restored through restore_status_row")


## #1457: a row's ramp position is world state, so two peers whose steps differ
## must not fingerprint equal.
func test_fingerprint_differs_by_status_decay_step() -> void:
	var a := await _procgen_graph(12, 20260914)
	var b := await _procgen_graph(12, 20260914)
	for g in [a, b]:
		var node: SkillNode = g.get_skill_nodes()[0]
		node.owned_by = _new_owner(g)
		node.get_combat().restore_status_row(_TEST_STATUS, 3.0, true, &"", 0, 0 if g == a else 2)
	assert_ne(WorldFingerprint.compute(a), WorldFingerprint.compute(b),
			"decay_step must fold into the status rows")


## #1367: two rows of one def on one node fold in a deterministic order and
## carry their key — insertion order is invisible, a different key is not.
func test_fingerprint_status_rows_fold_the_key_deterministically() -> void:
	var worlds: Array[Graph] = []
	for keys in [[1, 2], [2, 1], [1, 3]]:
		var g := await _procgen_graph(12, 20260914)
		var node: SkillNode = g.get_skill_nodes()[0]
		node.owned_by = _new_owner(g)
		for k in keys:
			node.get_combat().restore_status_row(_TEST_STATUS, 3.0, k)
		worlds.append(g)
	assert_eq(WorldFingerprint.compute(worlds[0]), WorldFingerprint.compute(worlds[1]),
			"application order of keyed rows must not reach the fold")
	assert_ne(WorldFingerprint.compute(worlds[0]), WorldFingerprint.compute(worlds[2]),
			"a different row key must fingerprint differently")


## Terrain (#1794): both ints round-trip, the receiving fingerprint agrees, and
## a 20-column row (a v13 save's body) decodes as no terrain.
func test_terrain_round_trips_and_a_twenty_column_row_decodes_to_none() -> void:
	var source := await _procgen_graph(12, 20261111)
	var nodes := source.get_skill_nodes()
	var cold: SkillNode = nodes[0]
	var charged: SkillNode = nodes[1]
	var roster := ElementRoster.shared()
	cold.get_combat().add_terrain(roster.by_id(&"ice"), 4)
	charged.get_combat().add_terrain(roster.by_id(&"lightning"), 3)
	var bytes := GraphSnapshot.encode(source)

	var target := await _new_graph()
	GraphSnapshot.decode(bytes, target)
	var by_id := {}
	for n in target.get_skill_nodes():
		by_id[target.get_stable_id(n)] = n
	assert_eq((by_id[source.get_stable_id(cold)] as SkillNode).state.terrain_t, -4)
	assert_eq((by_id[source.get_stable_id(charged)] as SkillNode).state.charge, 3)
	assert_eq(WorldFingerprint.compute(target), WorldFingerprint.compute(source),
			"decoded terrain diverged: %s vs %s" %
			[WorldFingerprint.describe(target), WorldFingerprint.describe(source)])

	var payload := GraphSnapshot._unpack(bytes)
	for row in (payload["nodes"] as Array):
		(row as Array).resize(20)
	var short := await _new_graph()
	GraphSnapshot.decode(GraphSnapshot._pack(payload), short)
	for n in short.get_skill_nodes():
		assert_eq(n.state.terrain_t, 0, "a short row decodes t as 0")
		assert_eq(n.state.charge, 0, "a short row decodes charge as 0")
	CombatWorld.reset_live()


## A Catalyst row's cap k × T reads graph degree, so a decode over a graph
## whose node has fewer edges than the payload must not trim the row to the
## stale cap: a restore is the authority's settled row, never trimmed.
## The same bytes into a fresh graph (the join) agree too.
func test_catalyst_row_survives_a_decode_over_fewer_edges() -> void:
	var catalyst := load("res://effects/status/catalyst.tres") as StatusDef
	var source := await _hand_graph([[0, 1], [0, 2]])
	var target := await _hand_graph([[0, 1]])
	var src_node: SkillNode = source.get_skill_nodes()[0]
	var id := source.get_stable_id(src_node)
	var tgt_node := target.get_by_stable_id(id)
	src_node.owned_by = _new_owner(source)
	tgt_node.owned_by = _new_owner(target)
	var src_cap := src_node.get_combat().terrain_cap()
	var stale_cap := tgt_node.get_combat().terrain_cap()
	assert_true(0 < stale_cap and stale_cap < src_cap,
			"fixture: the target's cap %d sits under the source's %d" % [stale_cap, src_cap])
	src_node.get_combat().restore_status_row(catalyst, float(src_cap), true)
	assert_eq(int(src_node.get_combat().get_status_power(&"catalyst")), src_cap,
			"fixture: the source row sits at its own cap")
	var bytes := GraphSnapshot.encode(source)

	GraphSnapshot.decode(bytes, target)

	assert_same(target.get_by_stable_id(id), tgt_node, "decoded in place, not re-minted")
	assert_eq(int(tgt_node.get_combat().get_status_power(&"catalyst")), src_cap,
			"the row is never trimmed on restore, not even to the stale cap %d" % stale_cap)
	assert_eq(WorldFingerprint.compute(target), WorldFingerprint.compute(source),
			"a decode over fewer edges diverged: %s vs %s" %
			[WorldFingerprint.describe(target), WorldFingerprint.describe(source)])

	var fresh := await _new_graph()
	_new_owner(fresh)
	GraphSnapshot.decode(bytes, fresh)
	assert_eq(WorldFingerprint.compute(fresh), WorldFingerprint.compute(source),
			"a fresh-graph decode diverged: %s vs %s" %
			[WorldFingerprint.describe(fresh), WorldFingerprint.describe(source)])
	CombatWorld.reset_live()


## A gate flip lowers a node's degree and nothing re-trims its Catalyst row, so
## the authority can hold a row above its own cap. The join decodes that row
## verbatim: the restore is the authority's settled state, never re-capped.
func test_an_over_cap_catalyst_row_joins_verbatim() -> void:
	var catalyst := load("res://effects/status/catalyst.tres") as StatusDef
	var source := await _hand_graph([[0, 1], [0, 2]])
	var nodes := source.get_skill_nodes()
	var node: SkillNode = nodes[0]
	node.owned_by = _new_owner(source)
	var wide_cap := node.get_combat().terrain_cap()
	node.get_combat().restore_status_row(catalyst, float(wide_cap), true)
	source.remove_edge(source.edge_between(node, nodes[2]))
	assert_gt(int(node.get_combat().get_status_power(&"catalyst")), node.get_combat().terrain_cap(),
			"fixture: the authority's row sits above its own cap after the flip")
	var fresh := await _new_graph()
	_new_owner(fresh)

	GraphSnapshot.decode(GraphSnapshot.encode(source), fresh)

	assert_eq(WorldFingerprint.compute(fresh), WorldFingerprint.compute(source),
			"an over-cap row was re-capped on the join: %s vs %s" %
			[WorldFingerprint.describe(fresh), WorldFingerprint.describe(source)])
	CombatWorld.reset_live()


## Two owned nodes below max HP with a ramp running: the first hit since its
## last upkeep (gate closed), the second already past the upkeep that consumed
## its hit (gate open).
func _hit_and_rested(graph: Graph) -> Array[SkillNode]:
	var owner_ := _new_owner(graph)
	var pair: Array[SkillNode] = [graph.get_skill_nodes()[0], graph.get_skill_nodes()[1]]
	for node in pair:
		node.owned_by = owner_
		node.allocation_level = 1
	_hit(pair[1])
	pair[1].apply_turn_regen()
	_hit(pair[0])
	for node in pair:
		node.regen_stacks = 2
	return pair


func _hit(node: SkillNode) -> void:
	var before := node.get_current_hp()
	var hit := DamageInstance.new()
	hit.type = DamageInstance.Type.TRUE
	hit.amount = 10.0
	node.take_damage(hit.amount, hit)
	assert_between(node.get_current_hp(), 0.1, before - 0.1, "fixture: the hit landed and did not kill")


## The regen gate is accumulated state: a node hit since its last upkeep must
## still get no heal, and lose its ramp, at the upkeep after a restore.
func test_a_hit_since_the_last_upkeep_still_gates_regen_after_a_restore() -> void:
	var source := await _hand_graph([[0, 1]])
	var pair := _hit_and_rested(source)
	var target := await _new_graph()
	_new_owner(target)

	GraphSnapshot.decode(GraphSnapshot.encode(source), target)

	var hurt := target.get_by_stable_id(source.get_stable_id(pair[0]))
	var rested := target.get_by_stable_id(source.get_stable_id(pair[1]))
	assert_true(hurt.state.damaged_since_upkeep, "the closed gate crosses")
	assert_false(rested.state.damaged_since_upkeep, "the open gate crosses")
	var hurt_hp := hurt.get_current_hp()
	var rested_hp := rested.get_current_hp()
	hurt.apply_turn_regen()
	rested.apply_turn_regen()
	assert_eq(hurt.get_current_hp(), hurt_hp, "a node hit since its last upkeep regenerated")
	assert_eq(hurt.regen_stacks, 0, "and its ramp resets")
	assert_gt(rested.get_current_hp(), rested_hp, "control: a node left alone does regenerate")


## A resync replaces the flag, it does not keep the peer's own: the authority's
## open gate wins, and so does the default of a 22-column (v19) row.
func test_a_restore_opens_a_stale_regen_gate() -> void:
	for columns: int in [0, 22]:  # 0 = the full row
		var source := await _hand_graph([[0, 1]])
		var target := await _hand_graph([[0, 1]])
		var stale := _hit_and_rested(target)[0]
		assert_true(stale.state.damaged_since_upkeep, "fixture: the peer's gate is closed")
		_new_owner(source)
		var payload := GraphSnapshot._unpack(GraphSnapshot.encode(source))
		if columns > 0:
			for row in (payload["nodes"] as Array):
				(row as Array).resize(columns)

		GraphSnapshot.decode(GraphSnapshot._pack(payload), target)

		assert_false(stale.state.damaged_since_upkeep,
				"a stale closed gate outlived the restore (%d columns)" % columns)


## The per-turn values a resync carries must also be able to ask for one: a peer
## that drifted in the shots a leaf fired, and in nothing else, is detected.
func test_the_fingerprint_folds_the_shots_a_leaf_fired() -> void:
	var graph := await _hand_graph([[0, 1]])
	var nodes := graph.get_skill_nodes()
	var bare := WorldFingerprint.compute(graph)
	nodes[0].shots_fired_this_turn = 1
	var one := WorldFingerprint.compute(graph)
	assert_ne(one, bare, "a fired shot folds")
	nodes[0].shots_fired_this_turn = 2
	assert_ne(WorldFingerprint.compute(graph), one, "and so does the count")
	nodes[0].shots_fired_this_turn = 0
	nodes[1].shots_fired_this_turn = 1
	assert_ne(WorldFingerprint.compute(graph), one, "and the leaf it was fired from")
	nodes[1].shots_fired_this_turn = 0
	assert_eq(WorldFingerprint.compute(graph), bare, "a world with none folds as before")


func test_the_fingerprint_folds_the_regen_gate() -> void:
	var graph := await _hand_graph([[0, 1]])
	var nodes := graph.get_skill_nodes()
	var bare := WorldFingerprint.compute(graph)
	nodes[0].state.damaged_since_upkeep = true
	var hurt := WorldFingerprint.compute(graph)
	assert_ne(hurt, bare, "a closed gate folds")
	nodes[0].state.damaged_since_upkeep = false
	nodes[1].state.damaged_since_upkeep = true
	assert_ne(WorldFingerprint.compute(graph), hurt, "and so does which node it is on")
	nodes[1].state.damaged_since_upkeep = false
	assert_eq(WorldFingerprint.compute(graph), bare, "a world with none folds as before")
