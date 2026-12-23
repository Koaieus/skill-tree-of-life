extends GutTest

## #756 — the mirror never starts a turn on its own.
##
## Every peer used to open its own first turn on its own seated hero
## ([method GameRoot._ready]'s `TurnManager.opens_first_turn` block), so the host opened on
## Player 1 and the client opened on Player 2. Nothing corrected it: the turn
## cursor is a host DECISION and neither leg of the sync model carried it. Every
## later [EndTurnCommand] then reproduced [method TurnManager._tick_until_ready]
## from a different starting cursor, turn-start upkeep ran for the wrong entity
## on the wrong turn, and the ACCUMULATED fingerprint tier drifted apart while
## ownership and topology stayed identical — exactly the shape rung 4 measured.
##
## Two doors onto the cursor, so two halves here: [StartTurnCommand] (the run's
## opening, command-ordered like every other handoff) and the resync
## ([method EntitySnapshot.restore_turn_cursor], for a peer whose world was
## encoded after the host had already started).

const _Rig := preload("res://test/support/link_rig.gd")
const _BOARD := preload("res://entity/default_entity_board.tres")


# --- fixtures ---------------------------------------------------------------

## A hand-built line of nodes with pinned stable ids, so the two worlds below
## address the same nodes by the same numbers.
func _line_graph(label: String, count: int) -> Graph:
	var w := TestWorld.create(self, "Graph_%s" % label)
	var graph := w.graph
	await get_tree().process_frame
	var previous: SkillNode = null
	for i in count:
		var node := w.add_node(&"", Vector2(i * 100.0, 0.0))
		graph.restore_stable_id(node, i + 1)
		if previous != null:
			w.link(previous, node)
		previous = node
	return graph


func _new_entity(graph: Graph, display_name: String) -> Entity:
	var w := TestWorld.around(graph)
	var e: Entity = w.add_entity(display_name, _BOARD.duplicate(true) as EntityStatBoard)
	return e


## A whole peer: graph, two heroes on their own cores, an
## [AllocationSystem], a [TurnManager] and a [CommandApplier]. Deliberately NOT
## started — opening the turn is what these tests are about.
func _build_world(label: String) -> Dictionary:
	var graph := await _line_graph(label, 4)
	var w := TestWorld.around(graph)

	var tm: TurnManager = autofree(TurnManager.new())
	tm.name = "TurnManager_%s" % label
	add_child(tm)

	var alloc := w.allocator_with_turns(tm)

	var p1 := _new_entity(graph, "P1_%s" % label)
	var p2 := _new_entity(graph, "P2_%s" % label)
	await get_tree().process_frame

	var nodes := graph.get_skill_nodes()
	p1.core_location = nodes[0]
	alloc.force_allocate(p1, nodes[0])
	p2.core_location = nodes[3]
	alloc.force_allocate(p2, nodes[3])

	var applier := CommandApplier.new()
	applier.graph = graph
	applier.allocation_system = alloc
	applier.turn_manager = tm
	add_child_autofree(applier)

	return {"graph": graph, "tm": tm, "applier": applier, "p1": p1, "p2": p2, "alloc": alloc}


func _make_link(world: Dictionary, transport: NetworkTransport,
		mode: NetworkConfig.Role) -> NetworkLink:
	var link: NetworkLink = _Rig.compose(self, transport, world["applier"], mode, world["graph"], world["tm"])
	return link


# --- 1. the command ---------------------------------------------------------

func test_it_round_trips_through_the_codec() -> void:
	var command := StartTurnCommand.new(7)
	var decoded := CommandCodec.from_dict(command.to_dict())
	assert_true(decoded is StartTurnCommand,
			"the codec must know the tag, or a mirror silently drops the opening cursor")
	assert_eq(decoded.entity_id, 7, "the actor IS the payload")
	assert_eq(decoded.type_tag(), StartTurnCommand.TAG)


func test_the_wire_form_carries_no_fingerprint() -> void:
	# `test/support/outcome/*.tres` IS a serialized command dictionary — see
	# [member Command.pre_fingerprint]. `host_fingerprint` joined it as transient
	# applier state and must stay out of `to_dict` for the same reason.
	var command := StartTurnCommand.new(3)
	command.pre_fingerprint = 111
	command.host_fingerprint = 222
	var d := command.to_dict()
	assert_false(d.has("pre_fingerprint"), "pre_fingerprint is transient, not a wire field")
	assert_false(d.has("host_fingerprint"), "host_fingerprint is transient, not a wire field")


func test_it_opens_the_turn_and_fills_the_actors_clock() -> void:
	var world := await _build_world("solo")
	var tm: TurnManager = world["tm"]
	var p1: Entity = world["p1"]
	p1.stat_board.initiative.current = 0.0

	(world["applier"] as CommandApplier).submit(StartTurnCommand.new(p1.entity_id))
	await get_tree().process_frame

	assert_eq(tm.current_entity, p1, "the command is what opens the run's clock")
	assert_eq(tm.turns_taken, 1)
	# The clock was FILLED — `restore_to_full` moved out of `GameRoot._ready` and
	# into the command so it lands at the same point of the stream on every peer.
	# It reads 0 again afterwards on purpose: `initiative` is a
	# [CyclicPoolStatDef], so reaching its cap deducts the cycle and carries the
	# overshoot forward. What the fill actually buys is READINESS, and
	# [method TurnManager.start_turn] consuming it is the observable.
	assert_false(p1.is_in_group(Entity.READY_GROUP),
			"the actor's readiness is consumed by the turn it just opened")


func test_a_second_start_turn_is_refused() -> void:
	var world := await _build_world("solo")
	var tm: TurnManager = world["tm"]
	var applier: CommandApplier = world["applier"]
	var p1: Entity = world["p1"]
	var p2: Entity = world["p2"]

	applier.submit(StartTurnCommand.new(p1.entity_id))
	await get_tree().process_frame

	var refused_turns := tm.turns_taken
	applier.submit(StartTurnCommand.new(p2.entity_id))
	await get_tree().process_frame

	assert_eq(tm.current_entity, p1, "a mid-run start_turn is a duplicate, not a handoff")
	assert_eq(tm.turns_taken, refused_turns, "and it must not tally a turn either")


# --- 2. the loopback regression --------------------------------------------

## The bug itself: the host opens on ITS P1 and the mirror must end up on ITS
## OWN P1 — not on the hero this machine happens to seat.
func test_the_host_opening_turn_reaches_the_mirrors_own_p1() -> void:
	var host := await _build_world("host")
	var client := await _build_world("client")
	var pair := LoopbackTransport.pair()
	add_child_autofree(pair[0])
	add_child_autofree(pair[1])
	_make_link(host, pair[0], NetworkConfig.Role.HOST)
	_make_link(client, pair[1], NetworkConfig.Role.CLIENT)

	assert_null((client["tm"] as TurnManager).current_entity,
			"sanity: a mirror holds no cursor of its own before the host speaks")

	(host["applier"] as CommandApplier).submit(
			StartTurnCommand.new((host["p1"] as Entity).entity_id))
	await get_tree().process_frame

	assert_eq((host["tm"] as TurnManager).current_entity, host["p1"], "sanity: the host opened")
	assert_eq((client["tm"] as TurnManager).current_entity, client["p1"],
			"the mirror's clock opens on ITS OWN P1, received from the host — "
			+ "opening on this machine's seated hero is #756")


## And it stays in step: two end_turns off the same starting cursor leave both
## TurnManagers with the same tally. Before #756 the two `_tick_until_ready`s
## started from different cursors and never re-converged, and the tally is the
## reported half of that — [member RunOutcome.turn_count] is exactly this
## number, and host 48 / client 38 for the same run was #756's second symptom.
##
## [b]It deliberately does not assert WHICH entity ends up holding the turn.[/b]
## Two worlds share one [SceneTree] here, and with no
## [member TurnManager.entity_root] set both [method TurnManager._tick_until_ready]
## and [method TurnManager.tick] read `Entity.GROUP` / `Entity.READY_GROUP` off
## that tree — so each peer's clock
## replenishes the OTHER peer's entities too and their initiative values are
## fixture noise. The opening cursor (the test above) is not affected: it is
## named outright by the command. Asserting identity after a handoff needs two
## trees, which is `mise run mp:e2e`'s job and is where #756 was actually found.
func test_the_cursor_stays_in_step_across_end_turns() -> void:
	var host := await _build_world("host")
	var client := await _build_world("client")
	var pair := LoopbackTransport.pair()
	add_child_autofree(pair[0])
	add_child_autofree(pair[1])
	_make_link(host, pair[0], NetworkConfig.Role.HOST)
	_make_link(client, pair[1], NetworkConfig.Role.CLIENT)

	var host_tm: TurnManager = host["tm"]
	var client_tm: TurnManager = client["tm"]
	var applier: CommandApplier = host["applier"]

	applier.submit(StartTurnCommand.new((host["p1"] as Entity).entity_id))
	await get_tree().process_frame
	for _i in 2:
		applier.submit(EndTurnCommand.new(host_tm.current_entity.entity_id))
		await get_tree().process_frame

	assert_eq(host_tm.turns_taken, 3, "sanity: the opening plus two handoffs")
	assert_eq(client_tm.turns_taken, host_tm.turns_taken,
			"RunOutcome.turn_count reads this — host 48 / client 38 was #756's second symptom")


# --- 3. the resync half -----------------------------------------------------

## A peer whose world arrives AFTER the host has already started cannot receive
## the [StartTurnCommand] — it was sent before this peer had a socket. The
## cursor rides inside the snapshot instead.
func test_the_snapshot_carries_the_turn_cursor() -> void:
	var source := await _build_world("src")
	var target := await _build_world("dst")
	var src_tm: TurnManager = source["tm"]
	var dst_tm: TurnManager = target["tm"]

	src_tm.start_turn(source["p1"])
	src_tm.end_turn()
	assert_gt(src_tm.turns_taken, 1, "sanity: the source has a history to carry")

	var bytes := EntitySnapshot.encode(source["graph"])
	EntitySnapshot.decode(bytes, target["graph"])
	EntitySnapshot.resolve_graph_refs(bytes, target["graph"])
	EntitySnapshot.restore_turn_cursor(bytes, target["graph"], dst_tm)

	assert_eq(dst_tm.turns_taken, src_tm.turns_taken, "the level's tally is adopted outright")
	assert_eq((dst_tm.current_entity as Entity).entity_id,
			(src_tm.current_entity as Entity).entity_id,
			"and so is WHO holds the turn — a cursor a mirror invents for itself is #756")


## [member Entity.turns_taken] gates the first-turn upkeep skip, so a decoded
## entity reading 0 would re-grant that skip on the next turn it served and
## silently skip a turn of income the authority took.
func test_the_snapshot_carries_each_entitys_turn_tally() -> void:
	var source := await _build_world("src")
	var target := await _build_world("dst")
	var src_p1: Entity = source["p1"]
	src_p1.turns_taken = 5

	var bytes := EntitySnapshot.encode(source["graph"])
	EntitySnapshot.decode(bytes, target["graph"])

	assert_eq((target["p1"] as Entity).turns_taken, 5,
			"turns_taken crosses since #756 — a snapshotted peer heard none of "
			+ "the turn_started emits that produced it")


## [method TurnManager.adopt_turn] must not run the upkeep the payload already
## holds. The whole point of adopting rather than starting.
func test_adopting_a_cursor_runs_no_upkeep() -> void:
	var world := await _build_world("solo")
	var tm: TurnManager = world["tm"]
	var p1: Entity = world["p1"]
	p1.turns_taken = 4
	var xp_before: float = p1.stat_board.xp.current

	tm.adopt_turn(p1, 9)

	assert_eq(tm.current_entity, p1, "the cursor IS adopted")
	assert_eq(tm.turns_taken, 9)
	assert_eq(p1.turns_taken, 4, "adopting is not a turn served — the snapshot already counted it")
	assert_eq(p1.stat_board.xp.current, xp_before,
			"per-turn upkeep must not re-run: the board that arrived already holds its result")


func test_adopting_the_cursor_it_already_holds_is_a_no_op() -> void:
	var world := await _build_world("solo")
	var tm: TurnManager = world["tm"]
	var p1: Entity = world["p1"]
	var started: Array[Entity] = []
	tm.turn_started.connect(func(e: Entity) -> void: started.append(e))

	tm.adopt_turn(p1, 3)
	tm.adopt_turn(p1, 3)

	assert_eq(started.size(), 1,
			"a mid-run repair whose cursor already agrees must be silent — every "
			+ "other step of a resync decode is idempotent too")


# --- 4. the owner mirrors ---------------------------------------------------

## [method GraphSnapshot._decode_node] writes `owned_by` directly, which is the
## write [EntityNavigator]'s mutation contract says will drift the mirror. The
## drift is silent and cumulative: [method Entity.begin_turn] runs the D-9
## regen sweep over `navigator.get_mirrored_nodes()`, so an unmirrored node
## never heals on that peer while it heals on the authority.
func test_a_decoded_world_repairs_its_owner_mirrors() -> void:
	var source := await _build_world("src")
	var target := await _build_world("dst")
	var src_alloc: AllocationSystem = source["alloc"]
	var src_p1: Entity = source["p1"]
	src_alloc.force_allocate(src_p1, (source["graph"] as Graph).get_skill_nodes()[1])

	var entity_bytes := EntitySnapshot.encode(source["graph"])
	var graph_bytes := GraphSnapshot.encode(source["graph"])
	EntitySnapshot.decode(entity_bytes, target["graph"])
	GraphSnapshot.decode(graph_bytes, target["graph"])
	EntitySnapshot.resolve_graph_refs(entity_bytes, target["graph"])

	var dst_p1: Entity = target["p1"]
	assert_eq(dst_p1.navigator.get_mirrored_nodes().size(),
			src_p1.navigator.get_mirrored_nodes().size(),
			"the decoded peer's owned-subgraph mirror must hold what it now owns — "
			+ "a node it never mirrored simply never regens there (#756)")


## #1257: the round state crosses with the tally. A repaired mirror counting
## its own rounds would end a turn-limited run on a different turn than the
## host — #756's `turns_taken` bug, repeated one counter over.
func test_the_snapshot_carries_the_round_state() -> void:
	var source := await _build_world("src")
	var target := await _build_world("dst")
	var src_tm: TurnManager = source["tm"]
	var dst_tm: TurnManager = target["tm"]
	src_tm.entity_root = source["graph"]
	dst_tm.entity_root = target["graph"]

	src_tm.start_turn(source["p1"])
	for _i in 2:
		src_tm.end_turn()
	assert_gt(src_tm.rounds_completed, 0, "sanity: the source has rounds to carry")
	assert_false(src_tm.round_waiting().is_empty(), "sanity: an open round with waiters")

	var bytes := EntitySnapshot.encode(source["graph"])
	EntitySnapshot.decode(bytes, target["graph"])
	EntitySnapshot.resolve_graph_refs(bytes, target["graph"])
	EntitySnapshot.restore_turn_cursor(bytes, target["graph"], dst_tm)

	assert_eq(dst_tm.rounds_completed, src_tm.rounds_completed, "rounds adopted outright")
	var ids := func(tm: TurnManager) -> Array:
		return tm.round_waiting().map(func(e: Entity) -> int: return e.entity_id)
	assert_eq(ids.call(dst_tm), ids.call(src_tm), "and so is the open round's roster")


## ADR 0055: the world turn's progress crosses with the round state — a mirror
## counting its own would tick turnless hosts on a different turn end.
func test_the_snapshot_carries_the_world_turn_progress() -> void:
	var source := await _build_world("src")
	var target := await _build_world("dst")
	var src_tm: TurnManager = source["tm"]
	var dst_tm: TurnManager = target["tm"]
	src_tm.entity_root = source["graph"]
	dst_tm.entity_root = target["graph"]

	src_tm.start_turn(source["p1"])
	for _i in 3:
		src_tm.end_turn()
	assert_eq(src_tm.world_turn_progress, 1, "sanity: 1 of 2 played turn ends")

	var bytes := EntitySnapshot.encode(source["graph"])
	EntitySnapshot.decode(bytes, target["graph"])
	EntitySnapshot.resolve_graph_refs(bytes, target["graph"])
	EntitySnapshot.restore_turn_cursor(bytes, target["graph"], dst_tm)

	assert_eq(dst_tm.world_turn_progress, 1, "the world turn's progress adopted outright")


## A five-element cursor (an older save) still decodes, with progress 0.
func test_a_five_element_cursor_decodes_with_no_world_progress() -> void:
	var source := await _build_world("src")
	var target := await _build_world("dst")
	var src_tm: TurnManager = source["tm"]
	var dst_tm: TurnManager = target["tm"]
	src_tm.entity_root = source["graph"]
	dst_tm.entity_root = target["graph"]

	src_tm.start_turn(source["p1"])
	for _i in 3:
		src_tm.end_turn()
	dst_tm.adopt_turn(null, 0, 0, false, [], 1)
	var payload := GraphSnapshot._unpack(EntitySnapshot.encode(source["graph"]))
	var cursor: Array = payload["turn"]
	assert_eq(cursor.size(), 6, "sanity: today's cursor has six elements")
	payload["turn"] = cursor.slice(0, 5)
	var bytes := GraphSnapshot._pack(payload)
	EntitySnapshot.decode(bytes, target["graph"])
	EntitySnapshot.resolve_graph_refs(bytes, target["graph"])
	EntitySnapshot.restore_turn_cursor(bytes, target["graph"], dst_tm)

	assert_eq(dst_tm.rounds_completed, src_tm.rounds_completed, "the round state still lands")
	assert_eq(dst_tm.world_turn_progress, 0, "a missing sixth element is 0")


# --- 5. readiness ------------------------------------------------------------

## A world whose three entities crossed the initiative cap in one tick: the
## first is served, the other two wait in [constant Entity.READY_GROUP] with
## their clocks already wrapped. Ticked there, never written there.
func _build_ready_world(label: String) -> Dictionary:
	var world := await _build_world(label)
	var tm: TurnManager = world["tm"]
	tm.entity_root = world["graph"]
	world["p3"] = _new_entity(world["graph"], "P3_%s" % label)
	await get_tree().process_frame
	for key in ["p1", "p2", "p3"]:
		(world[key] as Entity).stat_board.initiative.current = 0.0
	for _i in 1000:
		if (world["p1"] as Entity).is_in_group(Entity.READY_GROUP):
			break
		tm.tick()
	for key in ["p1", "p2", "p3"]:
		assert_true((world[key] as Entity).is_in_group(Entity.READY_GROUP),
				"fixture: %s crossed the cap in the same tick" % key)
	return world


func _apply_image(source: Dictionary, target: Dictionary) -> void:
	WorldImage.capture(source["graph"]).apply(target["graph"], Callable(), target["tm"])


## The ids served by the next [param turns] handoffs, and how many ticks they took.
func _serve(tm: TurnManager, turns: int) -> Dictionary:
	var ticks := [0]
	var count := func() -> void: ticks[0] += 1
	tm.ticked.connect(count)
	var ids: Array[int] = []
	for _i in turns:
		tm.end_turn()
		ids.append(tm.current_entity.entity_id)
	tm.ticked.disconnect(count)
	return {"ids": ids, "ticks": ticks[0]}


func _forecast_ids(tm: TurnManager) -> Array:
	return tm.forecast(3).map(func(e: Entity) -> int: return e.entity_id)


## An entity that crossed its cap but has not been served keeps its turn across
## a load: its clock has wrapped, so nothing else says it is due.
func test_a_restore_keeps_the_waiting_entities_turns() -> void:
	var source := await _build_ready_world("src")
	var target := await _build_world("dst")
	_new_entity(target["graph"], "P3_dst")
	await get_tree().process_frame
	var src_tm: TurnManager = source["tm"]
	var dst_tm: TurnManager = target["tm"]
	dst_tm.entity_root = target["graph"]
	src_tm.start_turn(source["p1"])

	_apply_image(source, target)

	var want := _serve(src_tm, 2)
	assert_eq(want.ids, [source["p2"].entity_id, source["p3"].entity_id], "fixture: both were due")
	assert_eq(want.ticks, 0, "fixture: with no tick between")
	assert_eq(_serve(dst_tm, 2), want, "a waiting entity lost its turn across the restore")


## A resync replaces the group: the peer's own stale membership goes, though
## its cursor and every clock already agree, and the forecast is told. The
## same for a row that predates the column.
func test_a_resync_clears_stale_readiness_and_reannounces_the_forecast() -> void:
	for columns: int in [0, 17]:  # 0 = the full row
		var source := await _build_ready_world("src%d" % columns)
		var target := await _build_ready_world("dst%d" % columns)
		var src_tm: TurnManager = source["tm"]
		var dst_tm: TurnManager = target["tm"]
		for world in [source, target]:
			(world["tm"] as TurnManager).start_turn(world["p1"])
		for key in ["p2", "p3"]:
			(source[key] as Entity).remove_from_group(Entity.READY_GROUP)
		var seen: Array = [[]]
		dst_tm.forecast_changed.connect(func() -> void: seen[0] = _forecast_ids(dst_tm))

		var image := WorldImage.capture(source["graph"])
		if columns > 0:
			var payload := GraphSnapshot._unpack(image.entity_bytes)
			for row in (payload["entities"] as Array):
				(row as Array).resize(columns)
			image.entity_bytes = GraphSnapshot._pack(payload)
		image.apply(target["graph"], Callable(), dst_tm)

		for key in ["p1", "p2", "p3"]:
			assert_false((target[key] as Entity).is_in_group(Entity.READY_GROUP),
					"%s kept a stale readiness (%d columns)" % [key, columns])
		assert_eq(seen[0], _forecast_ids(src_tm),
				"the last forecast announced is the authority's (%d columns)" % columns)
