extends GutTest
## What a volley with stacks costs to resolve, record and replay at the shipped
## level's scale: every arrow plants its stacks on the one target, and the
## go-offs those stacks set off across the patch around it are timed with the
## arrows. Twenty cases; the limits bind Charge alone (Fire is printed): no
## likely case above [constant _CEILING_MS], and 200 arrows at most
## [constant _GROWTH_LIMIT] times what 100 cost, for the resolve and the replay
## each.
##
## Run: [code]mise run test:one -- res://test/perf/bench_volley_stacks.gd[/code]
## Not collected by the suite (see `bench_allocation_cost.gd` for why `test/perf/`
## + the `bench_` prefix is the whole opt-out).
##
## Fixture: `bench_authoritative_resolve_cost.gd`'s two territories on the
## 800-node `first_level.tres`, duplicated rather than imported. The target is
## the defender node with the most defender nodes around it ([method
## _densest_target]). The defender and its nodes are given health enough to
## outlive the volley: a node killed early gates the hits behind it, and the
## case would time a shorter volley.
##
## The columns, each on fresh shadow worlds a run, so a shadow's lazy node
## snapshots are in the number:
## [br]- landings: the rows of [member AttackOutcome.hits], not arrows;
## [br]- go-offs: the record's blast rows, one per go-off that reached a node: every
## Charge go-off here, while a Fire disc too small to reach a neighbour spends
## its Heat and is not in the count;
## [br]- resolve: [method RangedAttackPlan.resolve_against] alone;
## [br]- capture: [method AttackRecord.capture] and `var_to_bytes`;
## [br]- rebuild: `bytes_to_var` and [method AttackRecord.rebuild];
## [br]- replay: the rebuild and [method OutcomeApplier.apply] on the instant
## clock, all a peer pays.
##
## [b]2026-12-24, Intel Xeon @ 2.10GHz, 4 cores shared (load 1.1 to 1.9)[/b],
## the sixth smallest of 10 runs, Charge being `lightning`. Over the ceiling:
## the resolve of 100 x 1, 100 x 2 and 30 x 10. The box's own speed swings by
## half at the same load, and 100 x 1 has read 168 ms on it in a fast spell.
## [codeblock]
## element   arrows points landings go-offs resolve ms capture ms rebuild ms replay ms record bytes
## lightning     30      1      106       9       98.8        3.0        7.3      59.4        16664
## lightning     30      2      164      23      129.5        3.9       10.5      70.0        23824
## lightning     30      5      328      53      245.9        7.2       20.1     123.7        43644
## lightning     30     10      689     101      488.8       13.9       44.2     217.5        85948
## lightning    100      1      386      43      261.4        8.1       23.8     118.5        56928
## lightning    100      2      606      95      415.2       12.5       37.6     182.5        83948
## lightning    100      5     1392     246      949.6       29.1       89.9     388.5       178472
## lightning    100     10     2865     462     1948.3       60.0      193.8     770.1       351536
## lightning    200      1      822      99      566.9       17.8       57.6     236.6       118724
## lightning    200      5     3014     543     1928.3       58.7      191.4     753.4       383152
## lightning    200     10     6318    1052     4029.3      130.1      399.2    1552.4       772264
## fire          30      1      105       9       98.6        3.1        7.3      59.1        16440
## fire          30      5      350      65      271.0        7.5       22.8     125.4        46136
## fire          30     10      709     118      545.4       15.2       48.5     231.3        88532
## fire         100      1      386      47      280.0        8.4       23.8     119.2        56676
## fire         100      5     1399     299     1013.3       30.4       96.0     403.6       179772
## fire         100     10     2749     526     1842.4       55.5      180.0     696.0       339156
## fire         200      1      836     117      516.0       16.0       51.1     208.9       120088
## fire         200      5     2938     650     1976.3       57.1      195.3     744.9       375576
## fire         200     10     5697    1119     3740.9      118.7      385.4    1430.5       701096
## [/codeblock]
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
const _CHARGE := &"lightning"
## The largest case's arrows: the stock and the shots [method _arm] sees to.
const _MAX_ARROWS := 200
## The two sizes [method _densest_target] counts a node's patch by: a Lightning
## arc's hops at these points and a Fire disc's radius at those.
const _LIGHTNING_POINTS := 10
const _FIRE_POINTS := 9
const _LEAF_RANGE := 1000000.0
const _NODE_HEALTH := 1.0e9
const _DEFENDER_HEALTH := 1.0e12

const _RUNS := 10
const _CEILING_MS := 250.0
const _GROWTH_LIMIT := 2.5

## Each case as (arrows, stack points).
const _CHARGE_CASES: Array[Vector2i] = [
	Vector2i(30, 1), Vector2i(30, 2), Vector2i(30, 5), Vector2i(30, 10),
	Vector2i(100, 1), Vector2i(100, 2), Vector2i(100, 5), Vector2i(100, 10),
	Vector2i(200, 1), Vector2i(200, 5), Vector2i(200, 10),
]
const _FIRE_CASES: Array[Vector2i] = [
	Vector2i(30, 1), Vector2i(30, 5), Vector2i(30, 10),
	Vector2i(100, 1), Vector2i(100, 5), Vector2i(100, 10),
	Vector2i(200, 1), Vector2i(200, 5), Vector2i(200, 10),
]
## The Charge cases likely in play, the only ones [constant _CEILING_MS] binds.
const _CEILING_CASES: Array[Vector2i] = [
	Vector2i(30, 1), Vector2i(30, 2), Vector2i(100, 1), Vector2i(100, 2), Vector2i(30, 10),
]
## The points at which 200 arrows are held against 100.
const _GROWTH_POINTS: Array[int] = [1, 5, 10]

var _graph: Graph
var _alloc: AllocationSystem
var _attacker: Entity
var _defender: Entity
var _frontline: SkillNode
var _target: SkillNode
var _built := false


## One case's medians, in ms.
class Row:
	var resolve_ms := 0.0
	var capture_ms := 0.0
	var rebuild_ms := 0.0
	var replay_ms := 0.0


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
## defender health to outlive it, pick the target, and check the largest volley
## can fly at it.
func _arm() -> void:
	for leaf in _attacker.navigator.get_leaf_nodes():
		VolleyBoardFixture.set_stat(leaf, &"range", _LEAF_RANGE)
		VolleyBoardFixture.set_stat(leaf, &"max_shots_per_leaf", float(_MAX_ARROWS))
	_set_board_stat(_attacker, &"arrows", _MAX_ARROWS)
	_attacker.stat_board.arrows.add(Quiver.BASE_ID, _MAX_ARROWS)
	ElementPool.fill(_attacker)
	_set_board_stat(_defender, &"health", _DEFENDER_HEALTH)
	(_defender.stat_board.get_stat(&"health") as PoolStat).restore_to_full()
	for n in _defender.navigator.get_mirrored_nodes():
		VolleyBoardFixture.set_stat(n, &"node_health", _NODE_HEALTH)
		n.refill(true)
	_target = _densest_target()
	var plan := RangedAttackPlan.new()
	plan.attacker = _attacker
	assert_true(plan.set_target(_target), "the target is a hostile node")
	assert_gte(_attacker.stat_board.arrows.stock_of(Quiver.BASE_ID), _MAX_ARROWS, "the quiver holds the largest volley")
	assert_gte(plan.max_n(), _MAX_ARROWS, "the leaves in range have the shots for the largest volley")


## Pin a stat of [param entity]'s own board with a SET modifier.
func _set_board_stat(entity: Entity, id: StringName, value: float) -> void:
	var m := StatModifier.new()
	m.stat_id = id
	m.operation = StatModifier.Operation.SET
	m.value = value
	entity.stat_board.add_modifier(m)


## The defender node, its core aside, with the most defender nodes inside the
## smaller of a Lightning arc's hop ball and a Fire disc around it; ties go to
## the lower stable id.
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
	gut.p("target: node %d, at least %d defender nodes around it" % [best.stable_id, best_count])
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


func _plan(element: StringName, arrows: int, points: int) -> RangedAttackPlan:
	var plan := RangedAttackPlan.new()
	plan.attacker = _attacker
	plan.resolve_seed = _SEED
	assert_true(plan.set_target(_target), "the target is a hostile node")
	plan.ammo = [{"type": AmmoTypeRoster.BASE_ID, "count": arrows}]
	assert_true(plan.set_stacks(element, points), "the stacks are set")
	return plan


## Prove the case real on one untimed run, then time [constant _RUNS] more and
## print the row.
func _measure(element: StringName, case: Vector2i) -> Row:
	var arrows := case.x
	var points := case.y
	var label := "%s %d x %d" % [element, arrows, points]
	var plan := _plan(element, arrows, points)
	var bill: Dictionary[StringName, int] = {element: points}
	assert_eq(plan.element_bill(), bill, "%s: the bill is the case's" % label)
	assert_true(ElementPool.can_pay(_attacker, bill), "%s: the pool holds the bill" % label)
	assert_true(plan.is_valid(), "%s: the volley is valid: %s" % [label, str(plan.validate())])
	assert_eq(plan.n(), arrows, "%s: the volley's arrows" % label)

	var world := CombatWorld.shadow()
	var outcome := plan.resolve_against(world)
	_assert_full_volley(label, outcome, world, arrows)
	var stacks := _defender_stacks(element, world)
	world.free_shadow()
	assert_gt(stacks, 0, "%s: the resolve leaves stacks to compare" % label)
	var landings := outcome.hits.size()
	var record := AttackRecord.capture(outcome, _graph)
	var go_offs := _go_offs(record)
	assert_gt(go_offs, 0, "%s: at least one node went off" % label)
	var bytes := var_to_bytes(record)
	world = CombatWorld.shadow()
	await OutcomeApplier.apply(AttackRecord.rebuild(bytes_to_var(bytes), _graph), world)
	assert_eq(_defender_stacks(element, world), stacks, "%s: the replay leaves the resolve's stacks" % label)
	world.free_shadow()

	var resolves: Array[int] = []
	var captures: Array[int] = []
	var rebuilds: Array[int] = []
	var replays: Array[int] = []
	for _s in _RUNS:
		world = CombatWorld.shadow()
		var t := Time.get_ticks_usec()
		outcome = plan.resolve_against(world)
		resolves.append(Time.get_ticks_usec() - t)
		world.free_shadow()
		assert_eq(outcome.hits.size(), landings, "%s: every run resolves the same volley" % label)

		t = Time.get_ticks_usec()
		bytes = var_to_bytes(AttackRecord.capture(outcome, _graph))
		captures.append(Time.get_ticks_usec() - t)

		world = CombatWorld.shadow()
		t = Time.get_ticks_usec()
		var rebuilt := AttackRecord.rebuild(bytes_to_var(bytes), _graph)
		rebuilds.append(Time.get_ticks_usec() - t)
		await OutcomeApplier.apply(rebuilt, world)
		replays.append(Time.get_ticks_usec() - t)
		world.free_shadow()

	var row := Row.new()
	row.resolve_ms = _median(resolves) / 1000.0
	row.capture_ms = _median(captures) / 1000.0
	row.rebuild_ms = _median(rebuilds) / 1000.0
	row.replay_ms = _median(replays) / 1000.0
	gut.p("%-9s %6d %6d %8d %7d %10.1f %10.1f %10.1f %9.1f %12d" % [element, arrows, points,
			landings, go_offs, row.resolve_ms, row.capture_ms, row.rebuild_ms, row.replay_ms, bytes.size()])
	return row


## The go-offs [param record] carries: one per row of its blast table.
func _go_offs(record: Dictionary) -> int:
	var centres: PackedInt32Array = record.get(AttackRecord.KEY_BLAST_CENTRE, PackedInt32Array())
	return centres.size()


## [param element]'s stacks on the defender's nodes in [param world].
func _defender_stacks(element: StringName, world: CombatWorld) -> int:
	var e := ElementRoster.shared().by_id(element)
	var total := 0
	for n in _defender.navigator.get_mirrored_nodes():
		total += world.combat_for(n).terrain_count(e)
	return total


## Every arrow landed, and nobody died of the volley. [param world] is the
## shadow [param outcome] landed on.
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


## Build the fixture and measure [param cases] in order, `case -> Row`; empty
## when there is no target to fire at.
func _measure_all(element: StringName, cases: Array[Vector2i]) -> Dictionary[Vector2i, Row]:
	var rows: Dictionary[Vector2i, Row] = {}
	await _ensure_fixture()
	if _target == null:
		fail_test("no target: the fixture did not build")
		return rows
	gut.p("--- cpu: %s | load: %s | runs: %d ---" % [OS.get_processor_name(), _shell("uptime", []), _RUNS])
	gut.p("element   arrows points landings go-offs resolve ms capture ms rebuild ms replay ms record bytes")
	for case in cases:
		rows[case] = await _measure(element, case)
	gut.p("--- load: %s ---" % _shell("uptime", []))
	return rows


func test_a_charge_volley_stays_under_the_limits() -> void:
	var rows := await _measure_all(_CHARGE, _CHARGE_CASES)
	if rows.is_empty():
		return
	for case in _CEILING_CASES:
		var label := "charge %d x %d" % [case.x, case.y]
		assert_lte(rows[case].resolve_ms, _CEILING_MS, "%s: the resolve under the ceiling" % label)
		assert_lte(rows[case].replay_ms, _CEILING_MS, "%s: the replay under the ceiling" % label)
	for points in _GROWTH_POINTS:
		var small := rows[Vector2i(100, points)]
		var large := rows[Vector2i(200, points)]
		gut.p("charge x %d, 200 arrows / 100: resolve %.2f, replay %.2f" % [points,
				large.resolve_ms / maxf(small.resolve_ms, 0.001), large.replay_ms / maxf(small.replay_ms, 0.001)])
		assert_lte(large.resolve_ms, small.resolve_ms * _GROWTH_LIMIT,
				"charge x %d: the resolve of 200 arrows against 100" % points)
		assert_lte(large.replay_ms, small.replay_ms * _GROWTH_LIMIT,
				"charge x %d: the replay of 200 arrows against 100" % points)


## Printed only: no limit binds a Fire row.
func test_a_fire_volley_is_recorded() -> void:
	await _measure_all(_FIRE, _FIRE_CASES)
