extends GutTest

## An element addon on a swing is paid from its element's pool
## ([ElementPool]), never capped by the element's count: what the plan admits,
## what it bills ([method MeleeAttackPlan.element_bill]), and what a launch
## through the real [BattleSystem] takes.
##
## Board: a chain Source - M0 - M1 - M2 of the attacker's, and one hostile node
## that [method _far] parks out of reach and [method _near] puts on M0's arc.

const _HEAT := preload("res://skill_node/addons/defs/heat_addon.tscn")
const _CHARGE := preload("res://skill_node/addons/defs/charge_addon.tscn")
const _CLAMP := preload("res://skill_node/addons/defs/clamp_addon.tscn")
const _TOXIN := preload("res://skill_node/addons/defs/toxin_addon.tscn")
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


func _near() -> void:
	await _place_target(Vector2(0.0, 100.0))


## The swing's sweep queries the physics space, which moves a tick later.
func _place_target(at: Vector2) -> void:
	_target.global_position = at
	await get_tree().physics_frame
	await get_tree().physics_frame


func _pool(element: StringName) -> PoolStat:
	return _attacker.stat_board.get_stat(
			StatRegistry.facet_def(element, StatDef.Role.POOL).id) as PoolStat


## Make the attacker's pools hold exactly these points.
func _hold(fire: int, ice: int, lightning: int) -> void:
	var points: Array[int] = [fire, ice, lightning]
	for i in _ELEMENTS.size():
		var pool := _pool(_ELEMENTS[i])
		pool.deplete(pool.current)
		pool.replenish(float(points[i]))
	assert_eq(_held(), points, "fixture: the pools hold what was asked")


func _held() -> Array[int]:
	var out: Array[int] = []
	for element in _ELEMENTS:
		out.append(ElementPool.held(_attacker, element))
	return out


## Bring [param element]'s count to [param n] the way a grant does.
func _set_count(element: StringName, n: int) -> void:
	var count := _attacker.stat_board.facet(element, StatDef.Role.COUNT)
	var m := StatModifier.new()
	m.stat_id = count.definition.id
	m.operation = StatModifier.Operation.ADD_BASE
	m.value = float(n - int(count.get_value()))
	_attacker.grant_core_modifier(m)
	assert_eq(int(count.get_value()), n, "fixture: %s count is %d" % [element, n])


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


func _temps() -> int:
	var n := 0
	for m in _members:
		n += m.get_addons().filter(func(a: SkillNodeAddon) -> bool: return a.is_temporary).size()
	return n


# 1, 2: what the plan admits ----------------------------------------------------

func test_the_pool_caps_heat_addons_not_the_count() -> void:
	_set_count(&"fire", 3)
	_hold(1, 0, 0)
	var plan := _plan()
	assert_true(plan.apply_temp_upgrade(_members[0], _HEAT), "1 held pays one Heat")
	assert_false(plan.apply_temp_upgrade(_members[1], _HEAT), "and not a second, at count 3")
	assert_eq(plan.temp_upgrade_denial_reason(_members[1], _HEAT), "temp_upgrade_denied_pool")
	plan.reset()


func test_a_held_pool_pays_at_count_zero() -> void:
	_set_count(&"fire", 0)
	_hold(2, 0, 0)
	var plan := _plan()
	assert_true(plan.apply_temp_upgrade(_members[0], _HEAT), "first of 2 held")
	assert_true(plan.apply_temp_upgrade(_members[1], _HEAT), "second of 2 held")
	assert_false(plan.apply_temp_upgrade(_members[2], _HEAT), "no third")
	plan.reset()


func test_an_empty_pool_pays_nothing_at_count_five() -> void:
	_set_count(&"fire", 5)
	_hold(0, 4, 4)
	var plan := _plan()
	assert_false(plan.can_apply_temp_upgrade(_members[0], _HEAT), "nothing held")
	assert_false(plan.has_temp_upgrade_budget(_HEAT), "nor anywhere on the blade")


func test_a_short_aspect_and_a_short_blade_keep_their_own_reasons() -> void:
	_attacker.stat_board.facet(&"poison", StatDef.Role.COUNT).base_value = 0.0
	_hold(1, 0, 0)
	var plan := _plan()
	assert_eq(plan.temp_upgrade_denial_reason(_members[0], _TOXIN), "temp_upgrade_denied_aspect")
	_attacker.stat_board.blade_size.base_value = 3.0
	assert_false(plan.can_apply_temp_upgrade(_members[0], _HEAT), "sanity: the blade is full")
	assert_eq(plan.temp_upgrade_denial_reason(_members[0], _HEAT), "temp_upgrade_denied_budget",
			"a pool that can pay is not the reason")


func test_the_pool_reason_floats_its_own_words() -> void:
	assert_eq(FloaterDirector._denial_text("temp_upgrade_denied_pool"), "NO ELEMENT POINTS")


# 3, 5: the bill ----------------------------------------------------------------

func test_heat_and_charge_bill_one_point_each_by_element() -> void:
	_hold(2, 2, 2)
	var plan := _heat_and_charge()
	assert_eq(plan.element_bill(), {&"fire": 1, &"lightning": 1} as Dictionary[StringName, int])
	plan.reset()


func test_two_addons_of_one_element_sum_on_one_line() -> void:
	_hold(2, 0, 0)
	var plan := _plan()
	assert_true(plan.apply_temp_upgrade(_members[0], _HEAT))
	assert_true(plan.apply_temp_upgrade(_members[1], _HEAT))
	assert_eq(plan.element_bill(), {&"fire": 2} as Dictionary[StringName, int])
	plan.reset()


func test_permanent_and_elementless_addons_bill_nothing() -> void:
	_hold(2, 2, 2)
	_members[0].add_child(_HEAT.instantiate())
	await get_tree().process_frame
	var plan := _plan()
	assert_eq(plan.element_bill().size(), 0, "a permanent Heat is not the swing's to pay")
	assert_true(plan.apply_temp_upgrade(_members[1], _CLAMP), "fixture: a Clamp is placed")
	assert_eq(plan.element_bill().size(), 0, "a Clamp is priced in no element")
	plan.reset()


func test_an_element_addon_still_spends_one_blade_size() -> void:
	_hold(1, 0, 1)
	var plan := _heat_and_charge()
	assert_eq(plan.currency_spent(&"blade_size"), _members.size() + 2)
	plan.reset()


func test_an_element_overspend_is_the_bills_not_an_aspect_overrun() -> void:
	_hold(1, 0, 1)
	var plan := _heat_and_charge()
	_hold(0, 0, 0)
	assert_eq(plan.aspect_overrun(), 0, "judged once, by the bill")
	assert_false(ElementPool.can_pay(_attacker, plan.element_bill()), "which cannot be paid")
	plan.reset()


# 4: who pays, and when ---------------------------------------------------------

## Launch a Heat and Charge swing; returns how many of its hits are on
## the hostile node.
func _launch_heat_and_charge() -> int:
	var hits: Array[int] = []
	_bs.attack_committed.connect(func(o: AttackOutcome, _e: Entity) -> void:
		hits.append(o.hits.filter(func(h: HitInstance) -> bool: return h.target == _target).size()))
	await _bs.launch_attack(_heat_and_charge())
	await get_tree().process_frame
	assert_eq(hits.size(), 1, "the swing launched, once")
	return hits[0] if hits.size() == 1 else -1


func test_a_swing_that_misses_pays_once() -> void:
	_hold(3, 3, 3)
	assert_eq(await _launch_heat_and_charge(), 0, "fixture: nothing is in reach")
	assert_eq(_held(), [2, 3, 2] as Array[int])


func test_a_swing_that_lands_pays_once() -> void:
	await _near()
	_hold(3, 3, 3)
	assert_gt(await _launch_heat_and_charge(), 0, "fixture: the blade reaches the hostile")
	assert_eq(_held(), [2, 3, 2] as Array[int])


func test_placing_toggling_and_resetting_leave_the_pools_alone() -> void:
	_hold(1, 0, 1)
	var plan := _heat_and_charge()
	assert_eq(_held(), [1, 0, 1] as Array[int], "placed")
	plan.toggle_temp_upgrade(_members[0], _HEAT)
	assert_eq(_held(), [1, 0, 1] as Array[int], "toggled off")
	assert_eq(plan.element_bill(), {&"lightning": 1} as Dictionary[StringName, int],
			"and the bill drops its line")
	plan.reset()
	assert_eq(_held(), [1, 0, 1] as Array[int], "reset")


# 6: the wire -------------------------------------------------------------------

func test_a_rebuilt_plan_bills_the_same() -> void:
	_hold(1, 0, 1)
	var plan := _heat_and_charge()
	var wire := plan.to_dict(_graph)
	var bill := plan.element_bill()
	plan.reset()
	assert_eq(_temps(), 0, "fixture: the rebuild attaches its own addons")
	var back := MeleeAttackPlan.from_dict(wire, _graph, _CATALOG)
	assert_eq(back.element_bill(), bill)
	assert_eq(back.element_bill(), {&"fire": 1, &"lightning": 1} as Dictionary[StringName, int])
	back.reset()


func test_a_replay_pays_the_same_bill() -> void:
	_hold(3, 3, 3)
	var plan := _heat_and_charge()
	var cmd := _bs.build_launch_command(plan)
	assert_true(_bs.prepare_launch_command(cmd), "fixture: the authority computes a record")
	assert_eq(_held(), [3, 3, 3] as Array[int], "computing the record spends nothing")
	plan.reset()
	var applied: bool = await _bs.apply_launch_command(LaunchAttackCommand.from_dict(cmd.to_dict()))
	await get_tree().process_frame
	assert_true(applied, "fixture: the replay applies")
	assert_eq(_held(), [2, 3, 2] as Array[int])


func test_a_decoded_plan_the_pools_cannot_pay_is_refused_and_freed() -> void:
	_hold(1, 0, 1)
	_set_count(&"fire", 5)
	_set_count(&"lightning", 5)
	var plan := _heat_and_charge()
	var cmd := _bs.build_launch_command(plan)
	plan.reset()
	cmd.local_plan = null
	_hold(1, 0, 0)
	assert_eq(_temps(), 0, "fixture: only the decode's addons can be left behind")
	assert_false(_bs.prepare_launch_command(cmd), "Lightning is one short")
	await get_tree().process_frame
	assert_eq(_temps(), 0, "the decode's addons are freed")
	assert_eq(_held(), [1, 0, 0] as Array[int], "and the refusal spends nothing")
