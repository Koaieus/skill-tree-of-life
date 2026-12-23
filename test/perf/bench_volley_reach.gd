extends GutTest
## What a volley's reach costs to resolve at the shipped level's scale. A reach
## copies every arrow onto every hostile node of the shape around the target
## ([member RangedAttackPlan.elements]), so one 30-arrow volley resolves and
## ships many times the hits of a volley without one. Two limits are pinned:
## no case above [constant _CEILING_MS], and 30 arrows at most
## [constant _GROWTH_LIMIT] times what 15 cost under the same reach.
## Cases A to D also carry one Fire point of stacks, and the go-offs those
## stacks set off across the shape are timed too: E, the reach with
## no stacks, is the cost of a reach alone.
##
## Run: [code]mise run test:one -- res://test/perf/bench_volley_reach.gd[/code]
## Not collected by the suite (see `bench_allocation_cost.gd` for why `test/perf/`
## + the `bench_` prefix is the whole opt-out).
##
## Fixture: `bench_authoritative_resolve_cost.gd`'s two territories on the
## 800-node `first_level.tres`, duplicated rather than imported. The target is
## the defender node with the most defender nodes inside each reach. Every
## defender node is given health enough to outlive the volley: one killed early
## gates the hits behind it, and the case would time a shorter volley.
##
## The timer wraps [method RangedAttackPlan.resolve_against] alone, on a fresh
## shadow world a run, so the shadow's lazy node snapshots are in the number.
##
## [b]2026-12-23, Intel Xeon @ 2.10GHz, 4 cores shared (load 1.8 to 2.0)[/b],
## the sixth smallest of 10 runs. Both limits FAIL as recorded; only case A is under the ceiling:
## [codeblock]
## case                               ms   hits   record bytes   nodes   go-offs
## A 30 arrows, no reach           237.8    358          46964      27        78
## B 30 arrows, Lightning 10      3284.1   5201         610136      91      1032
## C 30 arrows, Fire 9            5172.9  10179        1164192      96      1501
## D 15 arrows, Lightning 10       653.6   1326         158504      47       256
## B / D: 5.02
## [/codeblock]
## E came later the same day on the same box (load 1.2 to 2.3), after B was
## measured again in the same run for scale; it is over the ceiling too:
## [codeblock]
## B 30 arrows, Lightning 10      2525.0   5201         610136      91      1032
## E B's reach with no stacks      463.6    940          94324      30        30
## [/codeblock]
## B is the noisy row (2606.6 to 4256.4 ms over the 10 runs of the first table),
## and B / D with it.
## Twice the arrows make 3.9 times the hits, so B / D sits above 2.5 on hits alone.
##
## Numbers move with the machine AND with box load: record the CPU and `uptime`
## (both printed) beside any row you cite.

const _GRAPH_SCENE := preload("res://graph/graph.tscn")
const _ENTITY_SCENE := preload("res://entity/entity.tscn")
const _PRESET := preload("res://procgen/presets/first_level/first_level.tres")
const _CORE_CLASS := preload("res://entity/core/balanced_core.tres")
const _POLICY := preload("res://procgen/placement/greedy_bfs_ball.tres")
const _PLAYER_FACTION := preload("res://entity/factions/player.tres")

const _SEED := 0x57A17EE
const _DEFENDER_OWNED := 100
const _ATTACKER_OWNED := 90
const _MAX_FRONTIER_SEARCH := 400

const _FIRE := &"fire"
const _LIGHTNING := &"lightning"
const _ARROWS := 30
const _LIGHTNING_POINTS := 10
## One under the pool's cap of 10: reach and stacks on one element are one bill.
const _FIRE_POINTS := 9
const _STACK_POINTS := 1
const _LEAF_RANGE := 1000000.0
const _STURDY := 1000000.0
const _MIN_REACHED := 20

const _RUNS := 10
const _CEILING_MS := 250.0
const _GROWTH_LIMIT := 2.5

var _graph: Graph
var _alloc: AllocationSystem
var _attacker: Entity
var _defender: Entity
var _frontline: SkillNode
var _target: SkillNode
var _built := false


## One case's measurements.
class Row:
	var median_ms := 0.0
	var hits := 0
	## Distinct defender nodes hit, the target excluded.
	var reached := 0


func _ensure_fixture() -> void:
	if _built:
		return
	_built = true

	var cfg: GraphProcgenConfig = _PRESET.private_copy()
	cfg.seed = _SEED
	cfg.camp_sizes = [2]

	_graph = _GRAPH_SCENE.instantiate()
	add_child(_graph)

	var result: Dictionary = await GraphProcgen.generate(cfg, _graph)
	var starting_nodes: Array = result.get("starting_nodes", [])
	assert_true(starting_nodes.size() >= 2, "need a player core and an AI-starter core")
	if starting_nodes.size() < 2:
		return

	_alloc = AllocationSystem.new()
	_alloc.graph = _graph
	add_child(_alloc)

	_attacker = _ENTITY_SCENE.instantiate() as Entity
	_attacker.name = "BenchAttacker"
	_attacker.core_class = _CORE_CLASS
	_attacker.faction = _PLAYER_FACTION
	_graph.entities_container.add_child(_attacker)

	_defender = _ENTITY_SCENE.instantiate() as Entity
	_defender.name = "BenchDefender"
	_defender.core_class = _CORE_CLASS
	_graph.entities_container.add_child(_defender)
	await get_tree().process_frame

	_alloc.force_allocate(_defender, starting_nodes[1])
	_defender.core_location = starting_nodes[1]

	var policy: AllocationPolicy = _POLICY.duplicate(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = _SEED ^ 0x8EEDED
	policy.rng = rng
	_grow(_defender, _DEFENDER_OWNED, policy)

	_frontline = _find_frontline_node()
	assert_not_null(_frontline, "defender territory must border an unclaimed node")
	if _frontline == null:
		return
	_alloc.force_allocate(_attacker, _frontline)
	_attacker.core_location = _frontline
	var attacker_policy: AllocationPolicy = _POLICY.duplicate(true)
	var arng := RandomNumberGenerator.new()
	arng.seed = _SEED ^ 0xB1ADE
	attacker_policy.rng = arng
	_grow(_attacker, _ATTACKER_OWNED, attacker_policy)

	_arm()
	await get_tree().process_frame

	gut.p("--- fixture: %s, node_count=%d, edges=%d, seed=0x%X ---"
		% [_PRESET.resource_path.get_file(), _graph.get_skill_nodes().size(),
			_graph.get_edges().size(), _SEED])
	gut.p("defender owned: %d, attacker owned: %d, firing leaves: %d"
		% [_defender.navigator.get_mirrored_nodes().size(),
			_attacker.navigator.get_mirrored_nodes().size(),
			_attacker.navigator.get_leaf_nodes().size()])


## Give the attacker range, shots, arrows and points for any case here, the
## defender health to outlive it, and pick the target.
func _arm() -> void:
	for leaf in _attacker.navigator.get_leaf_nodes():
		VolleyBoardFixture.set_stat(leaf, &"range", _LEAF_RANGE)
		VolleyBoardFixture.set_stat(leaf, &"max_shots_per_leaf", float(_ARROWS))
	_attacker.stat_board.arrows.add(Quiver.BASE_ID, _ARROWS)
	ElementPool.fill(_attacker)
	for n in _defender.navigator.get_mirrored_nodes():
		VolleyBoardFixture.set_stat(n, &"node_health", _STURDY)
		n.refill(true)
	_target = _densest_target()


## The defender node, its core aside, with the most defender nodes inside the
## smaller of the two reaches; ties go to the lower stable id.
func _densest_target() -> SkillNode:
	var fire := ElementRoster.shared().by_id(_FIRE)
	var disc := HitGather.shape_band(fire).go_off as DiscGoOff
	var hops := EdgeGoOff.level_for_points(_LIGHTNING_POINTS)
	var finder := EuclideanRangeFinder.new()
	var best: SkillNode = null
	var best_count := -1
	for n in _defender.navigator.get_mirrored_nodes():
		if n == _defender.core_location:
			continue
		var by_hops := _defender.navigator.nodes_within(n, hops).size() - 1
		var radius := disc.shape_disc_radius(fire.shape_power(_FIRE_POINTS), 0.0, n.radius)
		var by_disc := 0
		for m: SkillNode in finder.gather_reach(n, _graph.navigator, radius):
			if m != n and m.owned_by == _defender:
				by_disc += 1
		var count := mini(by_hops, by_disc)
		if count > best_count or (count == best_count and n.stable_id < best.stable_id):
			best = n
			best_count = count
	gut.p("target: node %d, at least %d defender nodes inside each reach" % [best.stable_id, best_count])
	return best


func _find_frontline_node() -> SkillNode:
	for owned_node in _defender.navigator.get_mirrored_nodes():
		for neighbour in _graph.get_neighbours(owned_node):
			if neighbour.owned_by == null:
				return neighbour
	return null


func _frontier(entity: Entity) -> Array[SkillNode]:
	var frontier: Array[SkillNode] = []
	var seen: Dictionary[SkillNode, bool] = {}
	for owned_node in entity.navigator.get_mirrored_nodes():
		for neighbour in _graph.get_neighbours(owned_node):
			if neighbour.owned_by == null and not seen.has(neighbour):
				seen[neighbour] = true
				frontier.append(neighbour)
	return frontier


func _grow(entity: Entity, target: int, policy: AllocationPolicy) -> void:
	var guard := 0
	while entity.navigator.get_mirrored_nodes().size() < target and guard < _MAX_FRONTIER_SEARCH:
		guard += 1
		var frontier := _frontier(entity)
		if frontier.is_empty():
			return
		var pick: SkillNode = policy.pick_next(entity, frontier, null)
		if pick == null:
			return
		_alloc.force_allocate(entity, pick)


func after_all() -> void:
	for n in [_attacker, _defender, _alloc, _graph]:
		if is_instance_valid(n):
			n.free()


## The upper of the two middle samples ([constant _RUNS] is even): the sixth
## smallest of ten, the statistic of every recorded row.
func _median(times: Array[int]) -> float:
	if times.is_empty():
		return 0.0
	times.sort()
	@warning_ignore("integer_division")  # intended truncation: index/count/offset
	return float(times[times.size() / 2])


func _plan(arrows: int, reach: StringName, points: int, stacks: int) -> RangedAttackPlan:
	var plan := RangedAttackPlan.new()
	plan.attacker = _attacker
	plan.resolve_seed = _SEED
	assert_true(plan.set_target(_target), "the target is a hostile node")
	plan.ammo = [{"type": AmmoTypeRoster.BASE_ID, "count": arrows}]
	if points > 0:
		assert_true(plan.set_reach(reach, points), "the reach is set")
	if stacks > 0:
		assert_true(plan.set_stacks(_FIRE, stacks), "the stacks are set")
	return plan


## Prove the case real on one untimed resolve, then time [constant _RUNS] more
## and print the row.
func _measure(label: String, arrows: int, reach: StringName, points: int,
		bill: Dictionary[StringName, int], stacks: int = _STACK_POINTS) -> Row:
	var row := Row.new()
	var plan := _plan(arrows, reach, points, stacks)
	assert_eq(plan.element_bill(), bill, "%s: the bill is the case's" % label)
	for element in bill:
		assert_gte(ElementPool.held(_attacker, element), bill[element], "%s: the %s pool holds the bill" % [label, element])
	assert_true(plan.is_valid(), "%s: the volley is valid: %s" % [label, str(plan.validate())])
	assert_eq(plan.n(), arrows, "%s: the volley's arrows" % label)

	var world := CombatWorld.shadow()
	var outcome := plan.resolve_against(world)
	_assert_full_volley(label, outcome, world, arrows)
	world.free_shadow()
	row.hits = outcome.hits.size()
	var reached: Dictionary[SkillNode, bool] = {}
	var marks: Dictionary[BlastMark, bool] = {}
	for hit in outcome.hits:
		if hit.target != null and hit.target != _target and hit.target.owned_by == _defender:
			reached[hit.target] = true
		if hit.blast_mark != null:
			marks[hit.blast_mark] = true
	row.reached = reached.size()
	var bytes := var_to_bytes(AttackRecord.capture(outcome, _graph)).size()

	var samples: Array[int] = []
	for _s in _RUNS:
		world = CombatWorld.shadow()
		var t := Time.get_ticks_usec()
		outcome = plan.resolve_against(world)
		samples.append(Time.get_ticks_usec() - t)
		world.free_shadow()
		assert_eq(outcome.hits.size(), row.hits, "%s: every run resolves the same volley" % label)
	row.median_ms = _median(samples) / 1000.0
	gut.p("%s | upper middle run %.1f ms (min %.1f, max %.1f) | %d hits | %d bytes | %d nodes reached | %d go-offs"
		% [label, row.median_ms, samples.min() / 1000.0, samples.max() / 1000.0,
			row.hits, bytes, row.reached, marks.size()])
	return row


## Every arrow and every copy landed, and nobody died of them. [param world] is
## the shadow [param outcome] landed on.
func _assert_full_volley(label: String, outcome: AttackOutcome, world: CombatWorld, arrows: int) -> void:
	var flown := 0
	var gated := 0
	for hit in outcome.hits:
		if hit is RangedDamageFormula.RangedHitInstance and hit.paired == null:
			flown += 1
		if hit.gated:
			gated += 1
	assert_eq(flown, arrows, "%s: every arrow is in the outcome" % label)
	assert_eq(gated, 0, "%s: no hit was gated" % label)
	var lost := 0
	for n in _defender.navigator.get_mirrored_nodes() + _attacker.navigator.get_leaf_nodes():
		if not world.combat_for(n).is_allocated():
			lost += 1
	assert_eq(lost, 0, "%s: no node died mid-volley" % label)


func _shell(command: String, args: PackedStringArray) -> String:
	var out := []
	OS.execute(command, args, out)
	return str(out[0]).strip_edges() if not out.is_empty() else "n/a"


func test_a_volleys_reach_at_full_size() -> void:
	await _ensure_fixture()
	if _target == null:
		fail_test("no target: the fixture did not build")
		return
	gut.p("--- cpu: %s | load: %s ---" % [OS.get_processor_name(), _shell("uptime", [])])
	var a := _measure("A: 30 arrows, no reach", _ARROWS, &"", 0, {_FIRE: _STACK_POINTS})
	var b := _measure("B: 30 arrows, Lightning 10", _ARROWS, _LIGHTNING, _LIGHTNING_POINTS,
			{_LIGHTNING: _LIGHTNING_POINTS, _FIRE: _STACK_POINTS})
	var c := _measure("C: 30 arrows, Fire 9", _ARROWS, _FIRE, _FIRE_POINTS,
			{_FIRE: _FIRE_POINTS + _STACK_POINTS})
	@warning_ignore("integer_division")  # intended: half the arrows
	var d := _measure("D: 15 arrows, Lightning 10", _ARROWS / 2, _LIGHTNING, _LIGHTNING_POINTS,
			{_LIGHTNING: _LIGHTNING_POINTS, _FIRE: _STACK_POINTS})
	var e := _measure("E: 30 arrows, Lightning 10, no stacks", _ARROWS, _LIGHTNING, _LIGHTNING_POINTS,
			{_LIGHTNING: _LIGHTNING_POINTS}, 0)
	gut.p("B / D: %.2f | load: %s" % [b.median_ms / maxf(d.median_ms, 0.001), _shell("uptime", [])])

	assert_lt(e.hits, b.hits, "the stacks add hits of their own")
	for row: Row in [b, c, d, e]:
		assert_gte(row.reached, _MIN_REACHED, "the reach lands on a full-size patch")
	for row: Row in [b, c, d]:
		assert_gt(row.hits, a.hits, "a reach adds hits")
	assert_lte(b.median_ms, d.median_ms * _GROWTH_LIMIT, "30 arrows against 15 under one reach")
	for row: Row in [a, b, c, d, e]:
		assert_lte(row.median_ms, _CEILING_MS, "a volley resolves under the ceiling")
