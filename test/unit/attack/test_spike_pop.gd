extends GutTest

## #170 — a popped blade vertex deals no more damage and *disconnects*
## everything downstream of it from the driven handle (those vertices coast).
## Drives BladePopResolver directly with hand-built events + a BladeState so
## the kill + disconnection logic is tested deterministically, without the
## physics server. The pop is triggered by a one-shot vertex
## (`vertex_one_shot`), or by a Frozen node where a contact must land first.
## Also covers the SkillNode.get_spike_power predicate.

const _BOARD := preload("res://entity/default_entity_board.tres")
const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const _SPIKE_SCENE := preload("res://skill_node/addons/defs/spike_ring_addon.tscn")

const _SPIKE_POWER := 5.0


func _spawn_node(graph: Node, nm: String) -> SkillNode:
	var node := _SKILL_NODE_SCENE.instantiate() as SkillNode
	node.name = nm
	graph.skill_nodes_container.add_child(node)
	return node


func _make_entity(graph: Node) -> Entity:
	var board: EntityStatBoard = _BOARD.duplicate(true)
	var entity: Entity = autofree(Entity.new())
	entity.stat_board = board
	graph.add_child(entity)
	return entity


## Attacker owns nothing here that the resolver reads; defender owns a spiked
## node, a plain node and a struck node (the plain pop target). Returns graph,
## both entities, and the three target nodes.
func _setup() -> Dictionary:
	var graph := TestWorld.create(self).graph
	var attacker := _make_entity(graph)
	var defender := _make_entity(graph)

	var spike_node := _spawn_node(graph, "Spiked")
	var plain_node := _spawn_node(graph, "Plain")
	var struck := _spawn_node(graph, "Struck")
	await get_tree().process_frame

	var alloc := TestWorld.allocator_for(graph)
	alloc.force_allocate(defender, spike_node)
	alloc.force_allocate(defender, plain_node)
	alloc.force_allocate(defender, struck)

	# Spike is a plain direct child of the carrier (#334).
	var spike := _SPIKE_SCENE.instantiate() as SpikeRingAddon
	var mod := StatModifier.new()
	mod.stat_id = &"blade_damage"
	mod.operation = StatModifier.Operation.ADD_BONUS
	mod.value = _SPIKE_POWER
	spike.local_modifiers = [mod]
	spike_node.add_child(spike)

	return {
		"graph": graph, "attacker": attacker, "defender": defender,
		"spike_node": spike_node, "plain_node": plain_node, "struck": struck,
	}


## A chain blade pivot(0)-A(1)-B(2)-C(3); the vertices in [param one_shot]
## pop on their first admitted contact.
func _chain_state(one_shot: Array[int] = []) -> BladeState:
	var positions: Array[Vector2] = [
		Vector2.ZERO, Vector2(50, 0), Vector2(100, 0), Vector2(150, 0)]
	var radii: Array[float] = [16.0, 16.0, 16.0, 16.0]
	var edges: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 2), Vector2i(2, 3)]
	var s := BladeState.build(positions, 0, edges, radii)
	for i in one_shot:
		s.vertex_one_shot[i] = 1
	return s


func _ev(t: float, particle_idx: int, target: SkillNode) -> BladeHitEvent:
	return BladeHitEvent.new(t, particle_idx, -1, target)


## Run a whole event set through the gate, in time order — what the deleted
## batch pass (`BladePopResolver.resolve`) used to answer in one call, now asked
## of the ONE implementation (#536). Same shape, same `Result`; the difference
## is that each event is judged against the world as it stands when that event
## consumes, which is the property the batch pass could not have.
func _gate_all(events: Array[BladeHitEvent], state: BladeState,
		attacker: Entity) -> BladePopResolver.Result:
	var gate := BladePopResolver.LiveGate.new(state, attacker)
	var ordered := events.duplicate()
	ordered.sort_custom(func(a: BladeHitEvent, b: BladeHitEvent) -> bool:
		return a.t < b.t)
	for ev in ordered:
		gate.admit(ev, CombatWorld.live())
	return gate.result


## [method _gate_all] as a landing asks: an admitted contact then gets its
## Frozen snap ([method BladePopResolver.LiveGate.snap]), as
## `BladeDamageInstance` lands it with no terrain rider.
func _land_all(events: Array[BladeHitEvent], state: BladeState,
		attacker: Entity) -> BladePopResolver.Result:
	var gate := BladePopResolver.LiveGate.new(state, attacker)
	for ev in events:
		if gate.admit(ev, CombatWorld.live()):
			gate.snap(ev, ev.target as SkillNode)
	return gate.result


# ── Predicate ────────────────────────────────────────────────────────────────

func test_get_spike_power() -> void:
	var ctx: Dictionary = await _setup()
	assert_almost_eq((ctx.spike_node as SkillNode).get_spike_power(), _SPIKE_POWER,
			0.001, "spiked node reports its spike power")
	assert_almost_eq((ctx.plain_node as SkillNode).get_spike_power(), 0.0,
			0.001, "unspiked node reports 0")


# ── Pop kills the vertex + severs the downstream remainder ───────────────────

## #801: the pop DESTROYS the vertex it hit and SEVERS what was behind it. The
## severed vertices are not dead — nothing is pulling on them any more, so they
## coast on through the rest of the same trajectory, armed.
func test_pop_kills_and_severs_downstream() -> void:
	var ctx: Dictionary = await _setup()
	var state := _chain_state([1])
	# Vertex 1 (A), one-shot, sweeps into the struck node at t=0.3.
	var events: Array[BladeHitEvent] = [_ev(0.3, 1, ctx.struck)]
	var res := _gate_all(events, state, ctx.attacker)

	assert_eq(res.pops.size(), 1, "one killing contact")
	assert_eq(res.pops[0].particle_idx, 1, "vertex 1 was popped")
	assert_eq(res.pops[0].defender, ctx.struck, "pop records the struck node")

	# A is killed; B(2) and C(3) lose their path to the pivot and coast.
	assert_true(res.is_dead(1, 0.3), "killed vertex is dead at contact time")
	assert_false(res.is_dead(2, 0.3), "downstream B coasts on — it was not destroyed")
	assert_false(res.is_dead(3, 0.3), "nor was C")
	assert_eq(res.severances.size(), 1, "one severance, recorded at the contact time")
	assert_eq(res.severances[0].t, 0.3, "at the moment the path was lost")
	assert_eq(Array(res.severances[0].vertices), [2, 3], "B and C, ascending")
	assert_false(res.is_dead(0, 1.0), "pivot never dies")


func test_pre_kill_hits_still_land() -> void:
	var ctx: Dictionary = await _setup()
	var state := _chain_state()
	FrozenGround.freeze(ctx.struck)
	# Vertex 1 hits a plain node at t=0.1, THEN the Frozen node at t=0.3.
	var events: Array[BladeHitEvent] = [
		_ev(0.1, 1, ctx.plain_node), _ev(0.3, 1, ctx.struck)]
	var res := _land_all(events, state, ctx.attacker)
	assert_false(res.is_dead(1, 0.1), "hit before the pop still lands")
	assert_true(res.is_dead(1, 0.3), "the killing contact and later are dropped")


## The inverse of the MVP rule, and the point of #801: a SEVERED vertex keeps
## its later hits. It is the same sim element with one constraint fewer, still
## moving, still armed — only the vertex the pop actually destroyed is silenced.
func test_a_severed_vertex_keeps_landing_its_later_hits() -> void:
	var ctx: Dictionary = await _setup()
	var state := _chain_state([1])
	# A pops at 0.3; B is severed by it and hits a plain node at 0.5 anyway.
	var events: Array[BladeHitEvent] = [
		_ev(0.3, 1, ctx.struck), _ev(0.5, 2, ctx.plain_node)]
	var res := _gate_all(events, state, ctx.attacker)
	assert_false(res.is_dead(2, 0.5), "the severed vertex is alive and still swinging")
	assert_true(res.is_dead(1, 0.5), "the DESTROYED one is the only thing silenced")


# ── Guards ───────────────────────────────────────────────────────────────────

func test_pivot_is_exempt() -> void:
	var ctx: Dictionary = await _setup()
	var state := _chain_state([0])
	# Pivot (0) flagged one-shot must still not self-kill the blade.
	var events: Array[BladeHitEvent] = [_ev(0.2, 0, ctx.struck)]
	var res := _gate_all(events, state, ctx.attacker)
	assert_eq(res.pops.size(), 0, "pivot contact produces no pop")
	assert_false(res.is_dead(0, 1.0), "pivot stays alive")


func test_plain_node_does_not_pop() -> void:
	var ctx: Dictionary = await _setup()
	var state := _chain_state()
	var events: Array[BladeHitEvent] = [_ev(0.3, 1, ctx.plain_node)]
	var res := _gate_all(events, state, ctx.attacker)
	assert_eq(res.pops.size(), 0, "an unspiked enemy node never pops the blade")
	assert_false(res.is_dead(1, 0.3), "vertex survives a plain contact")


func test_attacker_own_spike_does_not_pop() -> void:
	var ctx: Dictionary = await _setup()
	var state := _chain_state()
	# Re-own the spiked node to the attacker: your own spikes can't pop your blade.
	(ctx.spike_node as SkillNode).owned_by = ctx.attacker
	var events: Array[BladeHitEvent] = [_ev(0.3, 1, ctx.spike_node)]
	var res := _gate_all(events, state, ctx.attacker)
	assert_eq(res.pops.size(), 0, "own-territory spike is not a defensive pop")


# ── LiveGate (#502): the consumption-time gate ────────────────────────────────

## Acceptance: a swing that kills a node whose islanded remainder carries
## SpikeAddons must not pop blade vertices on that remainder. LiveGate.admit()
## reads node.is_allocated() LIVE, at the moment each event is consumed — so a
## real cascade (force-dealloc from an earlier hit in the SAME swing) landing
## between two admit() calls changes the second one's answer. The batch pass
## that could NOT see that is gone (#536); this is the only implementation, and
## the tests above reach it through `_gate_all`.
func test_live_gate_pops_on_a_live_hit() -> void:
	var ctx: Dictionary = await _setup()
	var state := _chain_state([1])
	var gate := BladePopResolver.LiveGate.new(state, ctx.attacker)
	gate.admit(_ev(0.3, 1, ctx.struck), CombatWorld.live())
	assert_eq(gate.result.pops.size(), 1, "the pop is recorded")


func test_live_gate_does_not_pop_on_a_node_the_swing_already_killed() -> void:
	var ctx: Dictionary = await _setup()
	var state := _chain_state([1])
	var gate := BladePopResolver.LiveGate.new(state, ctx.attacker)
	# Vertex 2 hits the plain node first — an ordinary, live-admitted contact.
	assert_true(gate.admit(_ev(0.1, 2, ctx.plain_node), CombatWorld.live()), "a live target admits")
	# Simulate the real cascade this same swing's earlier damage would have
	# triggered (force_deallocate on an islanded remainder) landing BEFORE
	# vertex 1 reaches the struck node.
	(ctx.struck as SkillNode).owned_by = null
	assert_false(gate.admit(_ev(0.3, 1, ctx.struck), CombatWorld.live()),
			"dead target: no damage lands, indistinguishable from a miss")
	assert_eq(gate.result.pops.size(), 0,
			"an already-dead node must not pop the blade vertex")
	assert_eq(gate.result.dead_at.size(), 0,
			"no disintegration either — the blade never actually got popped")


func test_persistent_pops_every_call() -> void:
	var ctx: Dictionary = await _setup()
	var state := _chain_state([1])
	var events: Array[BladeHitEvent] = [_ev(0.3, 1, ctx.struck)]
	var first := _gate_all(events, state, ctx.attacker)
	var second := _gate_all(events, state, ctx.attacker)
	assert_eq(first.pops.size(), 1, "first swing pops")
	assert_eq(second.pops.size(), 1, "a fresh swing pops again")


# ── The pop cue is a RECORDED model event (#504, #536) ───────────────────────

## The cue used to be announced by `MeleePreview` during the animation replay,
## which #504 replaced with an emit from [BladePopResolver.LiveGate] itself so
## the pop lands on the mutation clock alongside the damage.
##
## #536 moved the emit one step further out without moving the clock: the
## authority now runs the gate against a SHADOW world, where an announcement
## has no audience, so the gate RECORDS the pop onto the hit
## ([member HitInstance.popped_vertex]), [AttackRecord] carries it, and
## [method OutcomeApplier.land_one] emits it as that hit lands on the live
## world. Same beat, and now a peer gets the cue too — the animation-replay
## emitter this descends from could only ever fire on the machine that swung.


func test_the_gate_reports_the_pop_it_just_made() -> void:
	var ctx: Dictionary = await _setup()
	var state := _chain_state([1])
	var gate := BladePopResolver.LiveGate.new(state, ctx.attacker)

	gate.admit(_ev(0.3, 1, ctx.struck), CombatWorld.live())
	var pop: BladePopResolver.Pop = gate.last_pop()
	assert_not_null(pop, "the contact was a pop, and says so")
	assert_eq(pop.defender, ctx.struck, "the cue names the struck defender")


## `last_pop()` answers about THE LAST admit, not about the swing so far — a
## vertex that has already disintegrated must not re-report a pop on a later
## contact, or the cue would fire twice for one kill.
func test_last_pop_clears_on_an_admit_that_popped_nothing() -> void:
	var ctx: Dictionary = await _setup()
	var state := _chain_state([1])
	var gate := BladePopResolver.LiveGate.new(state, ctx.attacker)

	gate.admit(_ev(0.3, 1, ctx.struck), CombatWorld.live())
	assert_not_null(gate.last_pop(), "the killing contact reports its pop")
	gate.admit(_ev(0.5, 1, ctx.plain_node), CombatWorld.live())
	assert_null(gate.last_pop(), "an already-dead vertex reports nothing")


## A dead target pops nothing, so there is nothing to report — #502's "no dud
## for melee", now also true of the cue.
func test_no_pop_reported_when_the_target_is_already_dead() -> void:
	var ctx: Dictionary = await _setup()
	var state := _chain_state([1])
	var gate := BladePopResolver.LiveGate.new(state, ctx.attacker)
	(ctx.struck as SkillNode).owned_by = null

	assert_false(gate.admit(_ev(0.3, 1, ctx.struck), CombatWorld.live()))
	assert_null(gate.last_pop())


## The gate itself must never touch the bus. `ai_blade_rollout` drives it for
## scoring, so an emit from in there would put a simulation on the global bus —
## and, historically, off the main thread. The emit lives in
## [method OutcomeApplier.land_one] now, which a rollout's shadow world silences
## on its own.
func test_the_gate_emits_nothing_by_itself() -> void:
	var ctx: Dictionary = await _setup()
	var state := _chain_state([1])
	var events: Array[BladeHitEvent] = [_ev(0.3, 1, ctx.struck)]

	watch_signals(Events)
	var res := _gate_all(events, state, ctx.attacker)
	assert_eq(res.pops.size(), 1, "the gate still records the pop")
	assert_signal_emit_count(Events, "blade_vertex_popped", 0,
			"but announcing it is the applier's job, on the mutation clock")
