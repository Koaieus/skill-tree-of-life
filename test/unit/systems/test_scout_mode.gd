extends GutTest

## The Scout armed level ([ScoutMode]): the seat's door onto the Scout action.
## It owns the one write to [member VisionSystem.pick_sensed] — up only while
## Scout is armed and the seat holds a scout arrow — so a sensed outline takes
## a click under Scout and never under Ranged, and every seen or sensed node in
## reach reads as a candidate whoever owns it.
##
## Fixture: the attacker owns core–leaf; the leaf sees 50 px and senses one
## hop, so `near` (hostile) is seen, `target` (hostile) and `fog` (unowned) are
## sensed-only and `neighbour` (two hops) is dark.

const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const _BOARD := preload("res://entity/default_entity_board.tres")
const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _NPC_FACTION := preload("res://entity/factions/npc.tres")
const _ArmingCtl := preload("res://test/support/arming_ctl.gd")
const _SCOUT := &"scout"
const _IN_RANGE := HighlightProvider.HighlightRole.IN_RANGE

var _nodes: Dictionary = {}
var _attacker: Entity
var _vision: VisionSystem
var _bs: BattleSystem
var _ctl: PlayerInputController


func _set_local(node: SkillNode, stat_id: StringName, value: float) -> void:
	var m := StatModifier.new()
	m.stat_id = stat_id
	m.operation = StatModifier.Operation.SET
	m.value = value
	node.add_local_modifier(m)


func _build(scout_stock: int) -> void:
	var graph: Graph = TestWorld.create(self).graph
	_nodes = {}
	for entry in [["core", Vector2(0, 0)], ["leaf", Vector2(100, 0)],
			["near", Vector2(130, 0)], ["target", Vector2(300, 0)],
			["fog", Vector2(300, 150)], ["neighbour", Vector2(450, 0)]]:
		var node := _SKILL_NODE_SCENE.instantiate() as SkillNode
		node.name = str(entry[0])
		graph.add_skill_node(node)
		node.global_position = entry[1] as Vector2
		_nodes[entry[0]] = node
	graph.add_edge(_nodes.core, _nodes.leaf)
	graph.add_edge(_nodes.leaf, _nodes.near)
	graph.add_edge(_nodes.leaf, _nodes.target)
	graph.add_edge(_nodes.leaf, _nodes.fog)
	graph.add_edge(_nodes.target, _nodes.neighbour)

	_attacker = Entity.new()
	_attacker.display_name = "Attacker"
	_attacker.faction = _PLAYER_FACTION
	_attacker.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	if scout_stock > 0:
		assert_eq(_quiver().add(_SCOUT, scout_stock), scout_stock, "fixture: the quiver holds the scouts")
	_quiver().add(AmmoTypeRoster.BASE_ID, 8)
	graph.entities_container.add_child(_attacker)

	var defender := Entity.new()
	defender.display_name = "Defender"
	defender.faction = _NPC_FACTION
	defender.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	graph.entities_container.add_child(defender)

	await get_tree().process_frame

	var alloc := TestWorld.allocator_for(graph)
	alloc.force_allocate(_attacker, _nodes.core)
	alloc.force_allocate(_attacker, _nodes.leaf)
	_attacker.core_location = _nodes.core
	alloc.force_allocate(defender, _nodes.near)
	alloc.force_allocate(defender, _nodes.target)
	alloc.force_allocate(defender, _nodes.neighbour)
	defender.core_location = _nodes.neighbour

	for leaf in [_nodes.leaf, _nodes.core]:
		_set_local(leaf, &"range", 400.0)
		_set_local(leaf, &"vision_range", 50.0)
	_set_local(_nodes.core, &"sensor_range", 0.0)
	_set_local(_nodes.leaf, &"sensor_range", 1.0)
	_set_local(_nodes.leaf, &"max_shots_per_leaf", 5.0)
	_set_local(_nodes.core, &"max_shots_per_leaf", 0.0)

	_vision = VisionSystem.new()
	_vision.graph = graph
	_vision.allocation_system = alloc
	_vision.viewers = [_attacker]
	add_child_autofree(_vision)

	var tm := TurnManager.new()
	add_child_autofree(tm)
	tm.start_turn(_attacker)

	_bs = BattleSystem.new()
	_bs.turn_manager = tm
	_bs.allocation_system = alloc
	_bs.graph = graph
	_bs.instant_mutation = true
	add_child_autofree(_bs)

	_ctl = _ArmingCtl.make(self, graph, alloc, _bs, tm, _attacker)
	_ctl.vision_system = _vision

	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	_vision._recompute()
	assert_true(_vision.is_visible(_nodes.near), "fixture: near is seen")
	assert_true(_vision.is_sensed(_nodes.target) and not _vision.is_visible(_nodes.target), "fixture: target is sensed-only")
	assert_true(_vision.is_sensed(_nodes.fog) and not _vision.is_visible(_nodes.fog), "fixture: fog is sensed-only")
	assert_false(_vision.is_sensed(_nodes.neighbour) or _vision.is_visible(_nodes.neighbour), "fixture: neighbour is dark")


func _quiver() -> Quiver:
	return _attacker.stat_board.arrows as Quiver


func _level() -> ScoutMode:
	return _ctl.armed_stack.find(ScoutMode) as ScoutMode


func _plan() -> RangedAttackPlan:
	return _ctl.armed_stack.attack_plan() as RangedAttackPlan


## A pick as the engine makes it: a node that is not `input_pickable` never
## raises its click, so the route is never entered for it.
func _click(node: SkillNode) -> void:
	if node.input_pickable:
		_ctl.route_left_click(node)


## Fire the armed Scout plan at [param target] with [param count] scout arrows
## and wait for the level's deferred re-arm.
func _fire(target: SkillNode, count: int) -> void:
	var plan := _plan()
	assert_true(plan.set_target(target), "fixture: the target takes")
	plan.ammo = [{"type": _SCOUT, "count": count}] as Array[Dictionary]
	assert_eq(plan.validate(), [] as Array[String], "fixture: the shot launches")
	_bs.launch_attack(plan)
	await wait_until(func() -> bool: return not _bs.is_launching, 5.0)
	await get_tree().process_frame
	await get_tree().process_frame


# ── The lever ───────────────────────────────────────────────────────────────

func test_arming_scout_raises_the_lever_and_arming_ranged_leaves_it_down() -> void:
	await _build(1)
	assert_false(_vision.pick_sensed, "down before any level")
	assert_true(_ctl.arm_scout(), "fixture: Scout arms")
	assert_true(_vision.pick_sensed, "up while Scout is armed with a scout arrow")
	assert_true(_ctl.arm_attack(BattleSystem.AttackMode.RANGED), "fixture: Ranged arms")
	assert_false(_vision.pick_sensed, "an armed Ranged plan never raises it")


func test_the_lever_stays_down_for_a_melee_plan_with_scout_stock() -> void:
	await _build(1)
	assert_true(_ctl.arm_attack(BattleSystem.AttackMode.MELEE), "fixture: melee armed")
	assert_false(_vision.pick_sensed, "a melee plan never picks sensed")


func test_spending_the_last_scout_arrow_drops_the_lever_without_a_rearm() -> void:
	await _build(1)
	assert_true(_ctl.arm_scout())
	var level := _level()
	var plan := _plan()
	_quiver().take(_SCOUT, 1)
	assert_false(_vision.pick_sensed, "down the moment the last scout arrow is gone")
	assert_same(_level(), level, "the level still stands")
	assert_same(_plan(), plan, "on the plan it had: no re-arm ran")
	_quiver().add(_SCOUT, 1)
	assert_true(_vision.pick_sensed, "and up again with the stock")


func test_popping_the_level_drops_the_lever() -> void:
	await _build(1)
	assert_true(_ctl.arm_scout())
	_ctl.arm_attack(BattleSystem.AttackMode.NONE)
	assert_null(_level(), "fixture: Scout is put away")
	assert_false(_vision.pick_sensed, "down with the level")
	_quiver().add(_SCOUT, 1)
	assert_false(_vision.pick_sensed, "and a popped level no longer follows the quiver")


func test_arming_scout_with_no_scout_arrow_is_refused() -> void:
	await _build(0)
	assert_false(_ctl.arm_scout(), "nothing to fire: refused")
	assert_null(_level(), "no Scout level stands")
	assert_null(_ctl.armed_stack.attack_plan(), "and no plan")
	assert_false(_vision.pick_sensed)


func test_a_repeat_arm_keeps_the_plan_and_ranged_replaces_it() -> void:
	await _build(1)
	assert_true(_ctl.arm_scout())
	var plan := _plan()
	assert_true(plan is ScoutShotPlan, "the level mints the Scout plan")
	assert_true(_ctl.arm_scout(), "a repeat request stays armed")
	assert_same(_plan(), plan, "on the same plan")
	assert_true(_ctl.arm_attack(BattleSystem.AttackMode.RANGED), "Ranged is another level, same mode or not")
	assert_false(_plan() is ScoutShotPlan, "with a volley of its own")
	assert_null(_level())


# ── The launch ──────────────────────────────────────────────────────────────

func test_the_level_rearms_after_a_shot_and_pops_with_the_last_arrow() -> void:
	await _build(2)
	assert_true(_ctl.arm_scout())
	var first := _plan()
	await _fire(_nodes.fog, 1)
	assert_not_null(_level(), "a scout arrow is left: the level re-armed")
	assert_true(_plan() is ScoutShotPlan and _plan() != first, "over a fresh Scout plan")
	assert_true(_vision.pick_sensed, "and the lever is up for it")
	await _fire(_nodes.fog, 1)
	assert_eq(ScoutShotPlan.scout_stock(_quiver()), 0, "fixture: the last scout arrow is spent")
	assert_null(_level(), "nothing left to fire: the level popped")
	assert_false(_vision.pick_sensed)


# ── The click ───────────────────────────────────────────────────────────────

func test_a_sensed_outline_takes_the_click_under_scout() -> void:
	await _build(1)
	assert_true(_ctl.arm_scout())
	_vision._recompute()
	assert_true((_nodes.fog as SkillNode).input_pickable, "the lever opens the outline to a pick")
	_click(_nodes.fog)
	assert_same(_plan().target, _nodes.fog, "the click aims the Scout plan")


func test_a_sensed_outline_takes_no_click_under_ranged() -> void:
	await _build(1)
	assert_true(_ctl.arm_attack(BattleSystem.AttackMode.RANGED))
	_vision._recompute()
	assert_false((_nodes.fog as SkillNode).input_pickable, "no lever, no pick")
	_click(_nodes.fog)
	assert_null(_plan().target, "the volley is aimed nowhere")


# ── The marks ───────────────────────────────────────────────────────────────

func test_every_seen_or_sensed_node_in_reach_is_a_candidate_whoever_owns_it() -> void:
	await _build(1)
	assert_true(_ctl.arm_scout())
	var plan := _plan()
	assert_eq(plan.get_node_role(_nodes.near), _IN_RANGE, "a seen hostile")
	assert_eq(plan.get_node_role(_nodes.target), _IN_RANGE, "a sensed hostile")
	assert_eq(plan.get_node_role(_nodes.fog), _IN_RANGE, "a sensed node nobody owns")
	assert_eq(plan.get_node_role(_nodes.neighbour), HighlightProvider.HighlightRole.NONE,
			"a dark node is no candidate")
