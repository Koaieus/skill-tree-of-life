extends GutTest

## A swing's reach on its plan: the verbs that set it, what validate refuses,
## what it bills beside the element addons
## ([method MeleeAttackPlan.element_bill]), what crosses the wire, and what a
## launch through the real [BattleSystem] takes from the pools. What a reach
## lands is not asked here.
##
## Board: a chain Source - M0 - M1 - M2 of the attacker's, and one hostile node
## parked out of every swing's reach.

const _HEAT := preload("res://skill_node/addons/defs/heat_addon.tscn")
const _CHARGE := preload("res://skill_node/addons/defs/charge_addon.tscn")
const _CATALOG := preload("res://attack/melee/temp_upgrade_catalog.tres")
const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _ELEMENTS: Array[StringName] = [&"fire", &"ice", &"lightning"]

var _graph: Graph
var _bs: BattleSystem
var _attacker: Entity
var _hostile: Entity
var _source: SkillNode
var _members: Array[SkillNode]
var _target: SkillNode


func _make_entity(ent_name: String, faction: Faction = null) -> Entity:
	var e := Entity.new()
	e.name = ent_name
	e.display_name = ent_name
	e.stat_board = TestBoards.flat_entity_board()
	e.stat_board.get_stat(&"crit_chance").base_value = 0.0
	e.stat_board.blade_size.base_value = 10.0
	if faction != null:
		e.faction = faction
	_graph.entities_container.add_child(e)
	return e


func before_each() -> void:
	var world := TestWorld.create(self)
	_graph = world.graph
	_source = world.add_node(&"Source")
	_members = []
	var prev := _source
	for i in 3:
		var m: SkillNode = world.add_node(StringName("M%d" % i))
		world.link(prev, m)
		_members.append(m)
		prev = m
	_target = world.add_node(&"Target")
	var alloc := TestWorld.around(_graph).allocator()
	var tm: TurnManager = autofree(TurnManager.new())
	add_child(tm)

	_bs = autofree(BattleSystem.new())
	FastPresentation.on_battle_system(_bs)
	_bs.temp_upgrade_catalog = _CATALOG
	_bs.spell_catalog = TestSpells.CATALOG
	_bs.turn_manager = tm
	_bs.allocation_system = alloc
	_bs.graph = _graph
	_bs.instant_mutation = true
	add_child(_bs)
	var applier := CommandApplier.new()
	applier.graph = _graph
	applier.allocation_system = alloc
	applier.battle_system = _bs
	applier.turn_manager = tm
	add_child_autofree(applier)
	_bs.command_applier = applier

	_attacker = _make_entity("Attacker")
	_hostile = _make_entity("Hostile", _PLAYER_FACTION)
	await get_tree().process_frame
	alloc.force_allocate(_attacker, _source)
	_attacker.core_location = _source
	for m in _members:
		alloc.force_allocate(_attacker, m)
	alloc.force_allocate(_hostile, _target)
	_hostile.core_location = _target
	_source.global_position = Vector2.ZERO
	for i in _members.size():
		_members[i].global_position = Vector2(100.0 * (i + 1), 0.0)
	await _far()
	tm.start_turn(_attacker)


func _far() -> void:
	await _place_target(Vector2(5000.0, 5000.0))


## The swing's sweep queries the physics space, which moves a tick later.
func _place_target(at: Vector2) -> void:
	_target.global_position = at
	await get_tree().physics_frame
	await get_tree().physics_frame


func _held() -> Array[int]:
	var out: Array[int] = []
	for element in _ELEMENTS:
		out.append(ElementPool.held(_attacker, element))
	return out


func _plan() -> MeleeAttackPlan:
	var plan := _bs.new_plan(BattleSystem.AttackMode.MELEE, _attacker) as MeleeAttackPlan
	plan.set_pivot(_source)
	for m in _members:
		plan.toggle_member(m)
	assert_eq(plan.blade_nodes.size(), _members.size(), "fixture: every member is on the blade")
	return plan


## Heat on M0, Charge on M1.
func _heat_and_charge() -> MeleeAttackPlan:
	var plan := _plan()
	assert_true(plan.apply_temp_upgrade(_members[0], _HEAT), "fixture: Heat is placed")
	assert_true(plan.apply_temp_upgrade(_members[1], _CHARGE), "fixture: Charge is placed")
	return plan


const _FULL_BILL: Dictionary[StringName, int] = {&"fire": 4, &"lightning": 1}


## Fire reach 3 over a Heat and a Charge addon: 4 Fire, 1 Lightning.
func _reach_heat_and_charge() -> MeleeAttackPlan:
	var plan := _heat_and_charge()
	assert_true(plan.set_reach(&"fire", 3), "fixture: the reach is taken")
	return plan


func _reach(plan: MeleeAttackPlan) -> Array:
	return [plan.elements.shape_element, plan.elements.shape_points]


func _errors_naming(plan: MeleeAttackPlan, element: String) -> int:
	return plan.validate().filter(func(e: String) -> bool: return e.contains(element)).size()


# The verbs ---------------------------------------------------------------------

func test_only_an_element_whose_shape_is_a_go_off_gives_a_reach() -> void:
	var plan := _plan()
	assert_true(plan.can_reach_with(&"fire"))
	assert_true(plan.can_reach_with(&"lightning"))
	assert_false(plan.can_reach_with(&"ice"))
	assert_false(plan.can_reach_with(&"nope"))
	assert_false(plan.can_reach_with(&""))


func test_set_and_clear_emit_once_and_only_on_a_change() -> void:
	var plan := _plan()
	watch_signals(plan)
	assert_true(plan.set_reach(&"lightning", 2))
	assert_eq(_reach(plan), [&"lightning", 2])
	assert_signal_emit_count(plan, "state_changed", 1)
	assert_false(plan.set_reach(&"lightning", 2), "the same reach again")
	assert_signal_emit_count(plan, "state_changed", 1)
	assert_true(plan.clear_reach())
	assert_eq(_reach(plan), [&"", 0])
	assert_signal_emit_count(plan, "state_changed", 2)
	assert_false(plan.clear_reach(), "nothing left to clear")
	assert_signal_emit_count(plan, "state_changed", 2)


func test_a_refused_id_changes_nothing_and_zero_points_clear() -> void:
	var plan := _plan()
	plan.set_reach(&"fire", 2)
	watch_signals(plan)
	for id: StringName in [&"ice", &"nope", &""]:
		for points: int in [0, 1]:
			assert_false(plan.set_reach(id, points), "%s at %d" % [id, points])
	assert_eq(_reach(plan), [&"fire", 2])
	assert_signal_emit_count(plan, "state_changed", 0)
	assert_true(plan.set_reach(&"lightning", 0), "0 points of a reach element clear")
	assert_eq(_reach(plan), [&"", 0])


# Where it clears ---------------------------------------------------------------

func test_a_new_plan_has_no_reach_and_clearing_the_pivot_drops_it() -> void:
	var plan := _plan()
	assert_eq(_reach(plan), [&"", 0], "new")
	plan.set_reach(&"fire", 2)
	assert_eq(_reach(plan), [&"fire", 2], "sanity: set")
	watch_signals(plan)
	plan.clear_pivot()
	assert_eq(_reach(plan), [&"", 0], "cleared")
	assert_signal_emit_count(plan, "state_changed", 1)


func test_a_reach_set_before_the_first_pivot_survives_it_and_not_the_next() -> void:
	var plan := _bs.new_plan(BattleSystem.AttackMode.MELEE, _attacker) as MeleeAttackPlan
	plan.set_reach(&"fire", 2)
	plan.set_pivot(_source)
	assert_eq(_reach(plan), [&"fire", 2], "no pivot was cleared")
	plan.set_pivot(_members[0])
	assert_eq(_reach(plan), [&"", 0], "re-pivoting clears the old one")


func test_a_reform_over_an_armed_pivot_drops_the_reach() -> void:
	var plan := _plan()
	plan.set_reach(&"fire", 2)
	assert_eq(_reach(plan), [&"fire", 2], "sanity: set")
	assert_true(plan.try_reform(_source, _members.duplicate()), "fixture: it reforms")
	assert_eq(_reach(plan), [&"", 0])


func test_reset_clears_a_reach_with_no_pivot() -> void:
	var plan := _bs.new_plan(BattleSystem.AttackMode.MELEE, _attacker) as MeleeAttackPlan
	assert_true(plan.set_reach(&"fire", 2))
	watch_signals(plan)
	plan.reset()
	assert_eq(_reach(plan), [&"", 0])
	assert_signal_emit_count(plan, "state_changed", 1)


# The bill ----------------------------------------------------------------------

func test_the_reach_bills_beside_the_addons() -> void:
	TestPools.hold_all(self, _attacker, 5, 0, 1)
	var plan := _reach_heat_and_charge()
	assert_eq(plan.element_bill(), _FULL_BILL)
	assert_eq(plan.currency_spent(_count_id(&"fire")), 4, "one number for the gate and the tray")
	assert_eq(plan.currency_spent(_count_id(&"lightning")), 1)
	plan.reset()


func test_a_reach_leaves_an_addon_only_what_is_left_of_the_pool() -> void:
	TestPools.hold_all(self, _attacker, 3, 0, 0)
	var plan := _plan()
	plan.set_reach(&"fire", 3)
	assert_eq(plan.temp_upgrade_denial_reason(_members[0], _HEAT), "temp_upgrade_denied_pool")
	plan.set_reach(&"fire", 2)
	assert_true(plan.apply_temp_upgrade(_members[0], _HEAT), "the third point pays it")
	plan.reset()


# The AI's pick beside the addons ------------------------------------------------

## Pick a load for [param plan], put its reach on and hold the plan payable.
func _pick_onto(plan: MeleeAttackPlan) -> Array:
	var load := AiElementLoad.pick(_attacker, plan)
	plan.set_reach(load.shape_element, load.shape_points)
	assert_true(plan.is_valid(), "picked %s:%d: %s"
			% [load.shape_element, load.shape_points, ", ".join(plan.validate())])
	return [load.shape_element, load.shape_points]


func test_a_pick_reads_what_the_addons_leave_of_the_pools() -> void:
	TestPools.hold_all(self, _attacker, 4, 0, 1)
	var plan := _heat_and_charge()
	assert_eq(_pick_onto(plan), [&"fire", 3])
	plan.reset()


func test_a_reach_already_on_the_plan_does_not_count_against_the_pick() -> void:
	TestPools.hold_all(self, _attacker, 4, 0, 1)
	var plan := _reach_heat_and_charge()
	assert_eq(_pick_onto(plan), [&"fire", 3])
	plan.reset()


func test_a_picked_lightning_reach_is_a_level_the_rest_of_the_pool_pays() -> void:
	TestPools.hold_all(self, _attacker, 0, 0, 3)
	var plan := _plan()
	assert_true(plan.apply_temp_upgrade(_members[0], _CHARGE), "fixture: Charge is placed")
	assert_eq(_pick_onto(plan), [&"lightning", 1], "2 are left, and level 2 costs 3")
	plan.reset()


func test_addons_that_take_the_whole_pool_leave_no_pick() -> void:
	TestPools.hold_all(self, _attacker, 1, 0, 1)
	var plan := _heat_and_charge()
	assert_eq(_pick_onto(plan), [&"", 0])
	plan.reset()


func test_the_trim_cuts_a_ride_by_what_is_spent_elsewhere() -> void:
	TestPools.hold_all(self, _attacker, 4, 0, 0)
	var wish := ElementFields.new()
	wish.set_ride(&"fire", 4)
	var spent: Dictionary[StringName, int] = {&"fire": 3}
	assert_eq(ArmedStack.clamp_fields(_attacker, wish, spent).ride_points, 1)
	spent[&"fire"] = 5
	assert_eq(ArmedStack.clamp_fields(_attacker, wish, spent).ride_points, 0, "overspent")


func _count_id(element: StringName) -> StringName:
	return StatRegistry.facet_def(element, StatDef.Role.COUNT).id


# What validate refuses ---------------------------------------------------------

func test_validate_refuses_a_reach_and_addons_past_the_pool_naming_the_element() -> void:
	TestPools.hold_all(self, _attacker, 3, 0, 0)
	var plan := _plan()
	assert_true(plan.apply_temp_upgrade(_members[0], _HEAT))
	assert_true(plan.set_reach(&"fire", 3), "the verb is not gated by the pools")
	assert_eq(_errors_naming(plan, "fire"), 1)
	assert_true(plan.set_reach(&"fire", 2))
	assert_eq(plan.validate(), [] as Array[String])
	plan.reset()


func test_a_decoded_ice_reach_is_kept_and_refused() -> void:
	TestPools.hold_all(self, _attacker, 0, 5, 0)
	var wire := _plan().to_dict(_graph)
	wire["shape"] = {"id": "ice", "points": 1}
	var back := MeleeAttackPlan.from_dict(wire, _graph, _CATALOG)
	assert_eq(_reach(back), [&"ice", 1], "never dropped or altered")
	assert_eq(_errors_naming(back, "ice"), 1, "the pool can pay, so this is the reach's refusal")


# Who pays, and when ------------------------------------------------------------

func test_a_launch_that_touches_nothing_pays_the_whole_bill_once() -> void:
	TestPools.hold_all(self, _attacker, 5, 5, 5)
	var hits: Array[int] = []
	_bs.attack_committed.connect(func(o: AttackOutcome, _e: Entity) -> void:
		hits.append(o.hits.filter(func(h: HitInstance) -> bool: return h.target == _target).size()))
	await _bs.launch_attack(_reach_heat_and_charge())
	await get_tree().process_frame
	assert_eq(hits, [0] as Array[int], "fixture: launched once, into nothing")
	assert_eq(_held(), [1, 5, 4] as Array[int])


func test_setting_clearing_and_predicting_spend_nothing() -> void:
	TestPools.hold_all(self, _attacker, 5, 5, 5)
	var held: Array[int] = [5, 5, 5]
	var plan := _reach_heat_and_charge()
	assert_eq(_held(), held, "set")
	plan.refresh_prediction()
	assert_not_null(plan.prediction(), "fixture: it predicted")
	assert_eq(_held(), held, "predicted")
	var world := CombatWorld.shadow()
	plan.resolve_against(world)
	world.free_shadow()
	assert_eq(_held(), held, "resolved on a shadow")
	assert_true(plan.clear_reach())
	assert_eq(_held(), held, "cleared")
	plan.set_reach(&"fire", 3)
	plan.reset()
	assert_eq(_held(), held, "reset")


func test_a_new_reach_drops_the_prediction() -> void:
	TestPools.hold_all(self, _attacker, 5, 5, 5)
	var plan := _plan()
	plan.refresh_prediction()
	assert_not_null(plan.prediction(), "fixture: it predicted")
	plan.set_reach(&"fire", 1)
	assert_null(plan.prediction(), "the reach is an input to the resolve")


func test_a_moved_world_drops_the_prediction_and_keeps_the_swing() -> void:
	TestPools.hold_all(self, _attacker, 5, 5, 5)
	var plan := _plan()
	assert_true(plan.set_reach(&"fire", 1), "fixture: a reach is set")
	plan.refresh_prediction()
	assert_not_null(plan.prediction(), "fixture: it predicted")
	watch_signals(plan)
	plan.world_moved()
	assert_null(plan.prediction(), "the world is an input to the resolve")
	assert_signal_emit_count(plan, "state_changed", 1, "the surfaces hear it once")
	assert_eq(plan.blade_nodes, _members, "the blade stands")
	assert_eq(_reach(plan), [&"fire", 1], "and so does the reach")
	plan.refresh_prediction()
	assert_not_null(plan.prediction(), "it predicts again")


func test_a_plan_the_pools_cannot_pay_has_no_prediction() -> void:
	TestPools.hold_all(self, _attacker, 3, 0, 0)
	var plan := _plan()
	assert_true(plan.apply_temp_upgrade(_members[0], _HEAT), "fixture: Heat is placed")
	assert_true(plan.set_reach(&"fire", 3), "fixture: one Fire point short")
	plan.refresh_prediction()
	assert_null(plan.prediction(), "an invalid plan predicts nothing, and returns")
	plan.reset()


func test_a_launch_the_pools_cannot_pay_is_refused_and_spends_nothing() -> void:
	TestPools.hold_all(self, _attacker, 3, 0, 1)
	var plan := _reach_heat_and_charge()
	watch_signals(_bs)
	await _bs.launch_attack(plan)
	assert_signal_emit_count(_bs, "attack_committed", 0)
	assert_eq(_held(), [3, 0, 1] as Array[int])
	plan.reset()


func test_the_host_refuses_a_decoded_plan_that_overspends_a_pool() -> void:
	TestPools.hold_all(self, _attacker, 4, 0, 1)
	var plan := _reach_heat_and_charge()
	var cmd := _bs.build_launch_command(plan)
	assert_not_null(cmd, "fixture: payable where it was planned")
	var sent := cmd.to_dict()
	plan.reset()
	TestPools.hold_all(self, _attacker, 3, 0, 1)
	var short := LaunchAttackCommand.from_dict(sent)
	assert_false(_bs.prepare_launch_command(short), "Fire is one short")
	assert_true(short.record.is_empty(), "a refused command carries no record")
	assert_false(await _bs.apply_launch_command(short), "and without one it is not applied")
	assert_eq(_held(), [3, 0, 1] as Array[int])
	# The control: the pool is all that refused it.
	TestPools.hold_all(self, _attacker, 4, 0, 1)
	var payable := LaunchAttackCommand.from_dict(sent)
	assert_true(_bs.prepare_launch_command(payable), "the same decoded plan is taken once Fire covers it")
	if payable.local_plan != null:
		payable.local_plan.reset()


func test_a_peer_that_rebuilds_the_command_reaches_the_same_pools() -> void:
	TestPools.hold_all(self, _attacker, 5, 5, 5)
	var plan := _reach_heat_and_charge()
	var cmd := _bs.build_launch_command(plan)
	assert_true(_bs.prepare_launch_command(cmd), "fixture: the authority computes a record")
	assert_eq(_held(), [5, 5, 5] as Array[int], "computing the record spends nothing")
	plan.reset()
	var applied: bool = await _bs.apply_launch_command(LaunchAttackCommand.from_dict(cmd.to_dict()))
	await get_tree().process_frame
	assert_true(applied, "fixture: the replay applies")
	assert_eq(_held(), [1, 5, 4] as Array[int])
