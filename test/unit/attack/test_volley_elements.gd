extends GutTest

## A volley's two element settings on its plan — a reach (the `shape` field)
## and stacks (the `ride` field): the verbs that write them, their wire form
## and their bill, paid from the attacker's pools once at the launch. Whether
## an arrow carries them is the resolve's, never asserted here.
##
## Fixture: hub `_mid`(200,0) with three leaves reaching the hostile target
## (450,0), 10 shots a leaf, 30 arrows in the quiver.

const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _NPC_FACTION := preload("res://entity/factions/npc.tres")

const _ELEMENTS: Array[StringName] = [&"fire", &"ice", &"lightning"]
const _ARROW := &"arrow"

## A volley whose [method validate] never refuses. validate judges the same
## pools at the build, the prepare and the resolve, so this is what reaches the
## launch's own backstop. [method judged] is the verdict it hides.
class _Unjudged:
	extends RangedAttackPlan

	func validate() -> Array[String]:
		return []

	func judged() -> Array[String]:
		return super.validate()


var _graph: Graph
var _alloc: AllocationSystem
var _attacker: Entity
var _hostile: Entity
var _mid: SkillNode
var _leaves: Array[SkillNode] = []
var _target: SkillNode


func _set_stat(node: SkillNode, id: StringName, value: float) -> void:
	var m := StatModifier.new()
	m.stat_id = id
	m.operation = StatModifier.Operation.SET
	m.value = value
	node.add_local_modifier(m)


func _leaf(pos: Vector2) -> SkillNode:
	var leaf := _SKILL_NODE_SCENE.instantiate() as SkillNode
	leaf.position = pos
	_graph.add_skill_node(leaf)
	_graph.add_edge(leaf, _mid)
	return leaf


func before_each() -> void:
	_graph = TestWorld.create(self).graph
	_mid = _SKILL_NODE_SCENE.instantiate() as SkillNode
	_mid.position = Vector2(200, 0)
	_graph.add_skill_node(_mid)
	_leaves = [_leaf(Vector2(400, 0)), _leaf(Vector2(450, 150)), _leaf(Vector2(450, -300))]
	_target = _SKILL_NODE_SCENE.instantiate() as SkillNode
	_target.position = Vector2(450, 0)
	_graph.add_skill_node(_target)

	_attacker = Entity.new()
	_attacker.faction = _PLAYER_FACTION
	_attacker.stat_board = TestBoards.flat_entity_board()
	_graph.entities_container.add_child(_attacker)
	_hostile = Entity.new()
	_hostile.faction = _NPC_FACTION
	_hostile.stat_board = TestBoards.flat_entity_board()
	_graph.entities_container.add_child(_hostile)
	await get_tree().process_frame

	_alloc = TestWorld.allocator_for(_graph)
	_alloc.force_allocate(_attacker, _mid)
	for leaf in _leaves:
		_alloc.force_allocate(_attacker, leaf)
	_alloc.force_allocate(_hostile, _target)
	autofree(_attacker)
	autofree(_hostile)

	for leaf in _leaves:
		_set_stat(leaf, &"range", 1000.0)
		_set_stat(leaf, &"ranged_damage", 1.0)
		_set_stat(leaf, &"max_shots_per_leaf", 10.0)
	_attacker.stat_board.arrows.add(_ARROW, 30)
	_attacker.stat_board.action_points.base_value = 2.0
	_attacker.stat_board.action_points.current = 2.0


func _plan() -> RangedAttackPlan:
	var p := RangedAttackPlan.new()
	autofree(p)
	p.attacker = _attacker
	p.set_target(_target)
	return p


func _battle_system() -> BattleSystem:
	var tm := TurnManager.new()
	add_child_autofree(tm)
	tm.start_turn(_attacker)
	var vfx := AttackVFX.new()
	add_child_autofree(vfx)
	var bs := BattleSystem.new()
	bs.turn_manager = tm
	bs.allocation_system = _alloc
	bs.graph = _graph
	AttackPresenter.ensure_on(bs).attack_vfx = vfx
	# The ledger is what is asserted, never playback: land each launch at once.
	bs.instant_mutation = true
	add_child_autofree(bs)
	return bs


## A plan minted by [param bs] for the attacker, aimed, firing [param arrows].
func _armed(bs: BattleSystem, arrows: int) -> RangedAttackPlan:
	var plan := bs.new_plan(BattleSystem.AttackMode.RANGED, _attacker) as RangedAttackPlan
	plan.set_target(_target)
	plan.ammo = [{"type": _ARROW, "count": arrows}]
	return plan


## [param element]'s pool on the attacker, asserted present: a board without
## one would let every pool assert below pass on nothing.
func _pool(element: StringName) -> PoolStat:
	var def := StatRegistry.facet_def(element, StatDef.Role.POOL)
	var pool := _attacker.stat_board.get_stat(def.id) as PoolStat if def != null else null
	assert_not_null(pool, "fixture: the attacker has a %s pool" % element)
	return pool


## Make the attacker's pools hold exactly these points.
func _hold(fire: int, ice: int, lightning: int) -> void:
	var points := {&"fire": fire, &"ice": ice, &"lightning": lightning}
	for element in _ELEMENTS:
		var pool := _pool(element)
		pool.deplete(pool.current)
		pool.replenish(float(points[element]))
		assert_eq(ElementPool.held(_attacker, element), int(points[element]),
				"fixture: the %s pool holds %d" % [element, points[element]])


func _held() -> Array[int]:
	var out: Array[int] = []
	for element in _ELEMENTS:
		out.append(ElementPool.held(_attacker, element))
	return out


## The four fields of [param f]: reach element and points, stacks element and
## points.
func _fields(f: ElementFields) -> Array:
	return [f.shape_element, f.shape_points, f.ride_element, f.ride_points]


## What a launch can spend, read off the world: AP, arrows, shots left on each
## leaf, volleys launched, and the three pools.
func _ledger() -> Array:
	var shots: Array[int] = []
	for leaf in _leaves:
		shots.append(leaf.shots_left())
	return [_attacker.stat_board.action_points.available(),
			_attacker.stat_board.arrows.total_stock(), shots,
			_attacker.volleys_at(_target), _held()]


# ── The verbs ───────────────────────────────────────────────────────────────

func test_set_reach_and_set_stacks_write_the_fields_and_emit_once_each() -> void:
	var p := _plan()
	watch_signals(p)
	assert_true(p.set_reach(&"fire", 3), "a new reach changes the plan")
	assert_signal_emit_count(p, "state_changed", 1, "the reach emits once")
	assert_true(p.set_stacks(&"ice", 2), "new stacks change the plan")
	assert_signal_emit_count(p, "state_changed", 2, "the stacks emit once")
	assert_eq(_fields(p.elements), [&"fire", 3, &"ice", 2])


func test_a_write_that_changes_nothing_returns_false_and_emits_nothing() -> void:
	var p := _plan()
	p.set_reach(&"fire", 3)
	p.set_stacks(&"ice", 2)
	watch_signals(p)
	assert_false(p.set_reach(&"fire", 3), "the same reach again")
	assert_false(p.set_stacks(&"ice", 2), "the same stacks again")
	assert_signal_emit_count(p, "state_changed", 0)
	assert_eq(_fields(p.elements), [&"fire", 3, &"ice", 2], "sanity: both were set")


func test_set_stacks_with_a_second_element_replaces_the_first() -> void:
	var p := _plan()
	p.set_stacks(&"ice", 2)
	assert_true(p.set_stacks(&"fire", 1), "another element is a change")
	assert_eq(_fields(p.elements), [&"", 0, &"fire", 1], "one stack element a volley")


func test_ice_gives_a_volley_no_reach() -> void:
	var p := _plan()
	assert_true(p.can_reach_with(&"fire"), "Fire's band takes a shape")
	assert_true(p.can_reach_with(&"lightning"), "Lightning's band takes a shape")
	assert_false(p.can_reach_with(&"ice"), "no Ice band takes a shape")
	assert_false(p.can_reach_with(&"nope"), "an id the roster does not know")
	watch_signals(p)
	assert_false(p.set_reach(&"ice", 1), "Ice is refused as a reach")
	assert_signal_emit_count(p, "state_changed", 0)
	assert_eq(_fields(p.elements), [&"", 0, &"", 0], "and nothing changed")


## The order every verb keeps: the id is resolved first, then the element is
## judged, and only then do 0 points clear.
func test_an_id_that_is_refused_changes_nothing_whatever_its_points() -> void:
	var p := _plan()
	p.set_reach(&"fire", 3)
	p.set_stacks(&"ice", 2)
	watch_signals(p)
	assert_false(p.set_reach(&"", 0), "an empty id is no element, so no clear")
	assert_false(p.set_reach(&"nope", 2), "an unknown id")
	assert_false(p.set_reach(&"ice", 0), "an element that takes no shape, even at 0")
	assert_false(p.set_stacks(&"", 0), "an empty id is no element, so no clear")
	assert_false(p.set_stacks(&"nope", 2), "an unknown id")
	assert_signal_emit_count(p, "state_changed", 0)
	assert_eq(_fields(p.elements), [&"fire", 3, &"ice", 2], "both settings are held")


func test_zero_points_on_a_known_element_clear_the_setting() -> void:
	var p := _plan()
	p.set_reach(&"fire", 3)
	p.set_stacks(&"ice", 2)
	watch_signals(p)
	assert_true(p.set_reach(&"fire", 0), "0 points clear the reach")
	assert_signal_emit_count(p, "state_changed", 1)
	assert_true(p.set_stacks(&"ice", 0), "0 points clear the stacks")
	assert_signal_emit_count(p, "state_changed", 2)
	assert_eq(_fields(p.elements), [&"", 0, &"", 0])


func test_the_clear_verbs_emit_once_and_only_on_a_change() -> void:
	var p := _plan()
	watch_signals(p)
	assert_false(p.clear_reach(), "nothing to clear")
	assert_false(p.clear_stacks(), "nothing to clear")
	assert_signal_emit_count(p, "state_changed", 0)
	p.set_reach(&"lightning", 2)
	p.set_stacks(&"fire", 1)
	assert_signal_emit_count(p, "state_changed", 2, "sanity: both were set")
	assert_true(p.clear_reach())
	assert_eq(_fields(p.elements), [&"", 0, &"fire", 1], "the stacks stay")
	assert_true(p.clear_stacks())
	assert_eq(_fields(p.elements), [&"", 0, &"", 0])
	assert_signal_emit_count(p, "state_changed", 4)


# ── The wire ────────────────────────────────────────────────────────────────

func test_the_wire_holds_shape_and_ride_beside_ammo_and_reads_them_back() -> void:
	var p := _plan()
	p.set_reach(&"fire", 3)
	p.set_stacks(&"ice", 2)
	var d := p.to_dict(_graph)
	assert_eq(d.get("shape"), {"id": "fire", "points": 3})
	assert_eq(d.get("ride"), {"id": "ice", "points": 2})
	assert_true(d.has("ammo"), "beside the ammo list")
	var back := RangedAttackPlan.from_dict(d, _graph)
	autofree(back)
	assert_eq(_fields(back.elements), [&"fire", 3, &"ice", 2])


func test_a_setting_rides_the_wire_only_when_set() -> void:
	var p := _plan()
	p.set_stacks(&"lightning", 1)
	var d := p.to_dict(_graph)
	assert_true(d.has("ride"))
	assert_false(d.has("shape"))
	p.clear_stacks()
	p.set_reach(&"lightning", 1)
	d = p.to_dict(_graph)
	assert_true(d.has("shape"))
	assert_false(d.has("ride"))


func test_a_volley_with_no_element_writes_the_keys_it_always_wrote() -> void:
	var keys := _plan().to_dict(_graph).keys()
	keys.sort()
	assert_eq(keys, ["ammo", "attacker", "mode", "seed", "target"])


# ── The bill ────────────────────────────────────────────────────────────────

func test_a_reach_and_stacks_of_two_elements_bill_each_pool() -> void:
	var p := _plan()
	p.set_reach(&"fire", 3)
	p.set_stacks(&"lightning", 2)
	assert_eq(p.element_bill(), {&"fire": 3, &"lightning": 2} as Dictionary[StringName, int])


func test_a_reach_and_stacks_of_one_element_add_into_one_line() -> void:
	var p := _plan()
	p.set_reach(&"fire", 3)
	p.set_stacks(&"fire", 2)
	assert_eq(p.element_bill(), {&"fire": 5} as Dictionary[StringName, int])


func test_the_bill_is_the_volleys_not_the_arrows() -> void:
	var p := _plan()
	p.set_reach(&"fire", 3)
	p.set_stacks(&"lightning", 2)
	p.ammo = [{"type": _ARROW, "count": 1}]
	var one := p.element_bill()
	p.ammo = [{"type": _ARROW, "count": 30}]
	assert_eq(p.n(), 30, "sanity: the volley is 30 arrows")
	assert_eq(p.element_bill(), one, "30 arrows bill what 1 does")
	assert_eq(one, {&"fire": 3, &"lightning": 2} as Dictionary[StringName, int])


func test_a_plan_rebuilt_from_the_wire_bills_the_same() -> void:
	var p := _plan()
	p.set_reach(&"fire", 3)
	p.set_stacks(&"fire", 2)
	var back := RangedAttackPlan.from_dict(p.to_dict(_graph), _graph)
	autofree(back)
	assert_eq(back.element_bill(), {&"fire": 5} as Dictionary[StringName, int])


# ── validate ────────────────────────────────────────────────────────────────

func test_validate_refuses_a_bill_the_pools_cannot_pay_naming_the_element() -> void:
	_hold(2, 5, 5)
	var p := _plan()
	assert_eq(p.validate(), [] as Array[String], "fixture: the bare volley is valid")
	p.set_reach(&"fire", 2)
	assert_eq(p.validate(), [] as Array[String], "2 held pays a 2-point reach")
	p.set_stacks(&"fire", 1)
	var errors := p.validate()
	assert_eq(errors.size(), 1, "one refusal, for the summed Fire line: %s" % [errors])
	assert_string_contains(errors[0].to_lower() if errors.size() > 0 else "", "fire",
			"the refusal names the element")


func test_validate_refuses_a_reach_on_an_element_that_takes_no_shape() -> void:
	_hold(5, 5, 5)
	var p := _plan()
	assert_eq(p.validate(), [] as Array[String], "fixture: the bare volley is valid")
	# Past the verbs, as a peer's command could carry it.
	p.elements.set_shape(&"ice", 1)
	var errors := p.validate()
	assert_eq(errors.size(), 1, "one refusal, payable though it is: %s" % [errors])
	assert_string_contains(errors[0].to_lower() if errors.size() > 0 else "", "ice",
			"the refusal names the element")


# ── Through BattleSystem ────────────────────────────────────────────────────

func test_a_launch_the_pools_cannot_pay_is_refused_and_spends_nothing() -> void:
	var bs := _battle_system()
	_hold(2, 5, 5)
	var plan := _armed(bs, 5)
	assert_true(plan.is_valid(), "fixture: the bare volley is valid: %s" % str(plan.validate()))
	plan.set_reach(&"fire", 3)
	assert_eq(plan.element_bill(), {&"fire": 3} as Dictionary[StringName, int],
			"sanity: the plan bills more Fire than is held")
	var before := _ledger()
	await bs.launch_attack(plan)
	await get_tree().process_frame
	assert_eq(_ledger(), before, "no AP, no arrow, no leaf shot, no volley, no pool point")


## A 5-arrow volley with a 3-point Fire reach that hides its own refusal.
func _unjudged() -> _Unjudged:
	var plan := _Unjudged.new()
	autofree(plan)
	plan.attacker = _attacker
	plan.set_target(_target)
	plan.ammo = [{"type": _ARROW, "count": 5}]
	plan.set_reach(&"fire", 3)
	return plan


func test_the_launch_refuses_an_unpayable_volley_that_validate_let_through() -> void:
	var bs := _battle_system()
	_hold(2, 5, 5)
	var plan := _unjudged()
	var hidden := plan.judged()
	assert_eq(hidden.size(), 1, "fixture: the pool is all validate would refuse: %s" % [hidden])
	assert_string_contains(hidden[0].to_lower() if hidden.size() > 0 else "", "fire")
	var cmd := bs.build_launch_command(plan)
	assert_not_null(cmd, "fixture: the volley builds a command")
	if cmd == null:
		return
	assert_false(bs.prepare_launch_command(cmd), "2 held cannot pay a 3-point reach")
	assert_true(cmd.record.is_empty(), "and no record is written")
	var before := _ledger()
	await bs.launch_attack(plan)
	await get_tree().process_frame
	assert_eq(_ledger(), before, "no AP, no arrow, no leaf shot, no volley, no pool point")


func test_the_launch_lets_the_same_volley_through_once_the_pool_can_pay() -> void:
	var bs := _battle_system()
	_hold(3, 5, 5)
	var plan := _unjudged()
	assert_eq(plan.judged(), [] as Array[String], "fixture: validate has nothing to hide")
	var cmd := bs.build_launch_command(plan)
	assert_not_null(cmd, "fixture: the volley builds a command")
	if cmd != null:
		assert_true(bs.prepare_launch_command(cmd), "3 held pays a 3-point reach")


## The replay half alone, on a plan rebuilt from the command's dictionary: a
## mirror's pools end where the authority's do (the launches below).
func test_a_replayed_volley_pays_the_same_bill() -> void:
	var bs := _battle_system()
	_hold(5, 5, 5)
	var plan := _armed(bs, 5)
	plan.set_reach(&"fire", 3)
	plan.set_stacks(&"ice", 2)
	var cmd := bs.build_launch_command(plan)
	assert_not_null(cmd, "fixture: the volley builds a command")
	if cmd == null:
		return
	assert_true(bs.prepare_launch_command(cmd), "fixture: the authority computes a record")
	assert_eq(_held(), [5, 5, 5], "computing the record spends nothing")
	var stock := _attacker.stat_board.arrows.total_stock()
	var replay := LaunchAttackCommand.from_dict(cmd.to_dict())
	assert_null(replay.local_plan, "sanity: the wire copy carries no plan")
	assert_false(replay.computed_here, "sanity: the wire copy is a replay")
	var applied: bool = await bs.apply_launch_command(replay)
	await get_tree().process_frame
	assert_true(applied, "sanity: the replay applies")
	assert_eq(_attacker.stat_board.arrows.total_stock(), stock - 5, "sanity: the volley's 5 arrows went")
	assert_eq(_held(), [2, 3, 5], "the replay pays what the authority's launch pays")


func _launch_fire_reach_and_ice_stacks(arrows: int) -> void:
	var bs := _battle_system()
	_hold(5, 5, 5)
	var plan := _armed(bs, arrows)
	plan.set_reach(&"fire", 3)
	plan.set_stacks(&"ice", 2)
	assert_true(plan.is_valid(), "fixture: the volley is valid: %s" % str(plan.validate()))
	var stock := _attacker.stat_board.arrows.total_stock()
	await bs.launch_attack(plan)
	await get_tree().process_frame
	assert_eq(_attacker.stat_board.arrows.total_stock(), stock - arrows,
			"sanity: the volley of %d launched" % arrows)
	assert_eq(_held(), [2, 3, 5], "3 Fire and 2 Ice, once, for %d arrow(s)" % arrows)


func test_a_one_arrow_volley_pays_its_reach_and_stacks_once() -> void:
	await _launch_fire_reach_and_ice_stacks(1)


func test_a_thirty_arrow_volley_pays_its_reach_and_stacks_once() -> void:
	await _launch_fire_reach_and_ice_stacks(30)


func test_arming_editing_and_cancelling_spend_nothing() -> void:
	var bs := _battle_system()
	_hold(5, 5, 5)
	var plan := _armed(bs, 5)
	plan.set_reach(&"fire", 2)
	plan.set_stacks(&"ice", 3)
	plan.set_reach(&"lightning", 1)
	plan.clear_stacks()
	assert_eq(plan.element_bill(), {&"lightning": 1} as Dictionary[StringName, int],
			"sanity: the plan holds a bill")
	plan.reset()
	assert_eq(_held(), [5, 5, 5], "a plan that never launches spends nothing")
