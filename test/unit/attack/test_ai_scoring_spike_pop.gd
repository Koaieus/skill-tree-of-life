extends GutTest

## The AI's view of a swing that pops a blade vertex: [member
## AttackOutcome.popped_nodes] counts the attacker's own vertices a defender
## destroyed, and nothing else. The pop trigger is a Frozen defender
## ([FrozenGround]): its contact lands, then the vertex pops.
##
## The fixture is the one from `test_melee_swing_characterization.gd` (positions
## coincident at t=0, so the outcome does not depend on physics-server sync),
## widened to a second arm at a second radius: a full swing sweeps a complete
## TAU circle, so the only way to give one arm a target the OTHER arm cannot
## also reach is to put the two targets on different-radius circles. An
## edge contact never pops a vertex, so the long arm's edge sweeping over the
## short arm's target pops nothing.

const _BOARD := preload("res://entity/default_entity_board.tres")
const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")

const _SHORT := 150.0
const _LONG := 400.0

var _graph: Graph
var _alloc: AllocationSystem
var _attacker: Entity
var _defender: Entity
var _pivot: SkillNode
var _long_arm: SkillNode
var _short_arm: SkillNode
var _iced: SkillNode
var _plain: SkillNode


func _spawn(nm: String, pos: Vector2) -> SkillNode:
	var sn := _SKILL_NODE_SCENE.instantiate() as SkillNode
	sn.name = nm
	_graph.add_skill_node(sn)
	sn.global_position = pos
	return sn


func before_each() -> void:
	_graph = TestWorld.create(self).graph

	_alloc = TestWorld.allocator_for(_graph)

	_attacker = Entity.new()
	_attacker.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	_attacker.stat_board.blade_size.base_value = 2.0
	_graph.add_child(_attacker)

	_defender = Entity.new()
	_defender.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	# Explicit hostile camp — Entity's default `npc.tres` reads ALLIED, and the
	# blade passes through allied territory without touching it.
	var enemy_camp := Faction.new()
	enemy_camp.id = &"spike_pop_scoring_enemy"
	_defender.faction = enemy_camp
	_graph.add_child(_defender)

	# Pivot ── LongArm  (r=400, coincident with Iced)
	#       └─ ShortArm (r=150, coincident with Plain)
	# Two radii so the SHORT arm's TAU sweep cannot reach the long arm's target.
	_pivot = _spawn("Pivot", Vector2.ZERO)
	_long_arm = _spawn("LongArm", Vector2(_LONG, 0.0))
	_short_arm = _spawn("ShortArm", Vector2(_SHORT, 0.0))
	_graph.add_edge(_pivot, _long_arm)
	_graph.add_edge(_pivot, _short_arm)

	_iced = _spawn("Iced", Vector2(_LONG, 0.0))
	_plain = _spawn("Plain", Vector2(_SHORT, 0.0))

	await get_tree().process_frame

	_alloc.force_allocate(_attacker, _pivot)
	_alloc.force_allocate(_attacker, _long_arm)
	_alloc.force_allocate(_attacker, _short_arm)
	_attacker.core_location = _pivot
	_alloc.force_allocate(_defender, _iced)
	_alloc.force_allocate(_defender, _plain)
	_defender.core_location = _plain

	FrozenGround.freeze(_iced)

	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame


func _swing(arm: SkillNode) -> AttackOutcome:
	var plan := MeleeAttackPlan.new()
	plan.attacker = _attacker
	plan.source = _pivot
	plan.blade_nodes = [arm]
	assert_true(plan.is_valid(), "fixture plan should validate: %s" % str(plan.validate()))
	return plan.resolve()


# ---------------------------------------------------------------------------
# One arm: a Frozen contact pops, a plain one does not
# ---------------------------------------------------------------------------

func test_a_frozen_contact_pops_exactly_one_vertex() -> void:
	var outcome := _swing(_long_arm)

	assert_gt(_combat_hits(outcome).size(), 0,
			"the swing must produce a contact or this proves nothing")
	assert_eq(outcome.popped_nodes, 1, "the Frozen node popped exactly one vertex")


func test_an_unpopped_swing_still_banks_its_real_damage() -> void:
	var outcome := _swing(_short_arm)

	assert_eq(outcome.popped_nodes, 0, "a target that is not Frozen pops nothing")
	assert_gt(AiCombatScorer.expected_damage(outcome, _attacker), 0.0,
			"a real hit must still score — the fix must not zero everything")


## The advisor-flagged sanity check on the seam the fix crosses:
## `effective_amount` is computed against the SHADOW slice's armor
## ([method NodeCombat.take_damage]'s `host == null` branch), while the old
## scorer read the LIVE node through [method Mitigation.apply]. On a node with
## nonzero armor the two must still agree, or the shadow's board clone is lossy.
func test_shadow_effective_amount_agrees_with_live_mitigation() -> void:
	var mod := StatModifier.new()
	mod.stat_id = &"armor"
	mod.operation = StatModifier.Operation.ADD_BONUS
	mod.value = 2.0
	# A silent no-op otherwise (#779): without
	# add_local_modifier this armor never applied, so "on a node with nonzero
	# armor" was vacuous and the assertion below compared 0 against 0.
	_plain.add_local_modifier(mod)
	await get_tree().process_frame

	var outcome := _swing(_short_arm)

	assert_gt(_combat_hits(outcome).size(), 0, "the far arm must connect")
	for hit in _combat_hits(outcome):
		assert_almost_eq(hit.effective_amount, Mitigation.apply(hit, hit.target), 0.001,
				"shadow-resolved mitigation matches the live node's formula")


# ---------------------------------------------------------------------------
# The mixed swing — both arms land, only the one on ice pops
# ---------------------------------------------------------------------------

## Everything above swings ONE arm. A two-arm blade pops only the arm whose
## vertex met ice: LongArm pops on the Frozen node while ShortArm connects on
## the plain one and survives it.
func _mixed_swing() -> AttackOutcome:
	var plan := MeleeAttackPlan.new()
	plan.attacker = _attacker
	plan.source = _pivot
	plan.blade_nodes = [_long_arm, _short_arm]
	assert_true(plan.is_valid(), "fixture plan should validate: %s" % str(plan.validate()))
	return plan.resolve()


func test_a_mixed_swing_pops_only_the_arm_on_ice() -> void:
	assert_eq(_mixed_swing().popped_nodes, 1,
			"the long arm popped; the short arm hangs off the pivot and survives it")


# ---------------------------------------------------------------------------
# #799 — an ORPHAN is not a loss, however many of them one pop makes
# ---------------------------------------------------------------------------

## A chain blade, Pivot ── LongArm ── Outboard ── Tip, swung so LongArm pops on
## the Frozen node. Everything past LongArm loses its path to the pivot, so the
## gate's `dead_at` holds all THREE vertices — but only one of them was
## destroyed. Since #186 the other two coast on as a free fragment, still armed
## and still landing their own hits, which is why counting them as losses made
## the AI's shape-risk term over-avoid popping defenders.
##
## [b]Two orphans, not one, and that is the whole point of the fixture.[/b] A
## single orphan cannot tell the acceptance apart from an off-by-one: a
## dead-set of 2 makes "counts pops" and "counts pops + 1" indistinguishable.
## With two, the wrong answers are 3 (the whole severed set) and 2, while the
## right one stays at 1 however long the severed tail gets.
var _chain_plan: MeleeAttackPlan


func _chain_swing() -> AttackOutcome:
	# Three-node blade, so blade_size has to clear it — before_each authors 2.
	_attacker.stat_board.blade_size.base_value = 3.0
	var outboard := _spawn("Outboard", Vector2(_LONG * 2.0, 0.0))
	var tip := _spawn("Tip", Vector2(_LONG * 3.0, 0.0))
	await get_tree().process_frame
	_alloc.force_allocate(_attacker, outboard)
	_alloc.force_allocate(_attacker, tip)
	_graph.add_edge(_long_arm, outboard)
	_graph.add_edge(outboard, tip)
	await get_tree().process_frame
	await get_tree().physics_frame

	_chain_plan = MeleeAttackPlan.new()
	_chain_plan.attacker = _attacker
	_chain_plan.source = _pivot
	_chain_plan.blade_nodes = [_long_arm, outboard, tip]
	assert_true(_chain_plan.is_valid(),
			"fixture plan should validate: %s" % str(_chain_plan.validate()))
	return _chain_plan.resolve()


func test_an_orphaned_vertex_is_not_counted_as_a_loss() -> void:
	var outcome := await _chain_swing()
	var result := _chain_plan.last_live_gate.result

	assert_eq(result.pops.size(), 1, "fixture check: exactly one vertex was destroyed")
	assert_eq(result.severances.size(), 1, "fixture check: it severed one set")
	assert_eq(result.severances[0].vertices.size(), 2,
			"fixture check: that pop orphaned TWO more vertices")
	assert_eq(result.dead_at.size(), 1,
			"and since #801 they are not in `dead_at` at all — they coast on")
	assert_eq(outcome.popped_nodes, 1,
			"one pop is one loss no matter how many vertices it orphaned")


## The same rule on a vertex that is no longer steered. Under the owner's model
## a severed vertex is not a different KIND of thing — it is the same sim
## element with one constraint fewer — so ice that destroys it destroys it
## on exactly the terms a driven vertex is destroyed on, and it counts.
##
## [b]Deliberately mechanism-free.[/b] It names no free-flight symbol and reads
## no per-round gate: the statement is "put ice on the severed vertex's
## path and the loss count goes up by one", which is true of #186's separate
## coasting pass and stays true under #801, where severance becomes a constraint
## removal inside one sim and there is no second pass to name.
##
## Geometry: the coincident Frozen node is deallocated and thawed so the blade
## actually ROTATES before it pops (the fixture's targets sit on the arms at t=0, which would pop
## at t≈0.008 with no separation speed and leave the remainder sitting still).
## IcedFar sits a quarter turn round at the long arm's radius; the outboard
## vertex separates there at t≈0.383 and coasts out through the third quadrant.
## `_ON_PATH` is a sampled point of that coast, well outside the driven blade's
## own reach — which by then is the pivot alone, the long arm having died.
const _ON_PATH := Vector2(-246.7, 408.4)


func _severed_swing(ice_on_path: bool) -> AttackOutcome:
	_alloc.force_deallocate(_iced)
	# Thaw it too: Frozen ground pops a vertex whoever holds it.
	FrozenGround.thaw(_iced)
	var far := _spawn("IcedFar", Vector2(0.0, _LONG))
	var outboard := _spawn("Outboard", Vector2(_LONG * 2.0, 0.0))
	var on_path: SkillNode = _spawn("IcedOnPath", _ON_PATH) if ice_on_path else null
	await get_tree().process_frame
	_alloc.force_allocate(_defender, far)
	FrozenGround.freeze(far)
	_alloc.force_allocate(_attacker, outboard)
	_graph.add_edge(_long_arm, outboard)
	if on_path != null:
		_alloc.force_allocate(_defender, on_path)
		FrozenGround.freeze(on_path)
	await get_tree().process_frame
	await get_tree().physics_frame

	var plan := MeleeAttackPlan.new()
	plan.attacker = _attacker
	plan.source = _pivot
	plan.blade_nodes = [_long_arm, outboard]
	assert_true(plan.is_valid(), "fixture plan should validate: %s" % str(plan.validate()))
	return plan.resolve()


func test_a_severed_vertex_that_meets_nothing_costs_only_the_struck_arm() -> void:
	assert_eq((await _severed_swing(false)).popped_nodes, 1,
			"control: the severance itself is not a loss, so only the struck arm counts")


func test_ice_that_destroys_an_unsteered_vertex_still_costs_it() -> void:
	assert_eq((await _severed_swing(true)).popped_nodes, 2,
			"the severed vertex met ice of its own — one constraint fewer, still a loss")


## The attack's combat landings — every hit but the origin set's exertions.
func _combat_hits(outcome: AttackOutcome) -> Array[HitInstance]:
	var out: Array[HitInstance] = []
	for hit in outcome.hits:
		if not hit is ExertInstance:
			out.append(hit)
	return out
