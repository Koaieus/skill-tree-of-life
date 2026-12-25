extends GutTest

## The Scout action through the composed seat: the real tray, mode bar,
## controller, fog and battle system. Ranged tab, Scout button, a click on a
## sensed outline nobody owns, Launch — and that node hosts the seat's camp's
## Scouted stacks.
##
## Fixture: the attacker owns core–leaf; the leaf sees 50 px and senses one
## hop, so `fog` (unowned, one hop off the leaf) is sensed and not seen.

const _TRAY_SCENE := preload("res://ui/hud/command_tray/command_tray.tscn")
const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _SCOUTED: ScoutStatus = preload("res://effects/status/scouted.tres")
const _ArmingCtl := preload("res://test/support/arming_ctl.gd")

var _tray: CommandTray


func after_each() -> void:
	if is_instance_valid(_tray) and _tray.body() != null:
		_tray.body().teardown()
	_tray = null


func _set_local(node: SkillNode, stat_id: StringName, value: float) -> void:
	var m := StatModifier.new()
	m.stat_id = stat_id
	m.operation = StatModifier.Operation.SET
	m.value = value
	node.add_local_modifier(m)


## The stacks of the Scouted row [param by]'s camp holds on [param node].
func _scouted(node: SkillNode, by: Entity) -> float:
	for row in node.get_combat().get_statuses():
		if row.def == _SCOUTED and row.key == _SCOUTED.group_key(by.faction.id, by.entity_id):
			return row.power
	return 0.0


func test_scout_armed_from_the_tray_lights_a_sensed_node_nobody_owns() -> void:
	var world := TestWorld.create(self)
	var graph := world.graph
	var core := world.add_node(&"", Vector2(0, 0))
	var leaf := world.add_node(&"", Vector2(100, 0))
	var fog := world.add_node(&"", Vector2(300, 150))
	graph.add_edge(core, leaf)
	graph.add_edge(leaf, fog)

	var tm: TurnManager = autofree(TurnManager.new())
	add_child(tm)
	var attacker := world.add_entity("Attacker", null, _PLAYER_FACTION as Faction)
	await get_tree().process_frame
	var alloc := world.allocator_with_turns(tm)
	attacker.core_location = core
	alloc.force_allocate(attacker, core)
	alloc.force_allocate(attacker, leaf)
	for node in [core, leaf]:
		_set_local(node, &"range", 400.0)
		_set_local(node, &"vision_range", 50.0)
	_set_local(core, &"sensor_range", 0.0)
	_set_local(leaf, &"sensor_range", 1.0)
	assert_eq(attacker.stat_board.arrows.add(&"scout", 2), 2, "fixture: two scout arrows")
	tm.start_turn(attacker)

	var vision := VisionSystem.new()
	vision.graph = graph
	vision.allocation_system = alloc
	vision.viewers = [attacker]
	add_child_autofree(vision)

	var bs: BattleSystem = autofree(BattleSystem.new())
	bs.turn_manager = tm
	bs.allocation_system = alloc
	bs.graph = graph
	add_child(bs)
	FastPresentation.on_battle_system(bs)

	var ctl: PlayerInputController = _ArmingCtl.make(self, graph, alloc, bs, tm, attacker)
	ctl.vision_system = vision
	_tray = _TRAY_SCENE.instantiate() as CommandTray
	add_child_autofree(_tray)
	_tray.bind(bs, ctl)
	_tray.set_player(attacker)

	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	vision._recompute()
	assert_true(vision.is_sensed(fog) and not vision.is_visible(fog), "fixture: fog is sensed-only")
	assert_null(fog.owned_by, "fixture: and nobody owns it")
	assert_false(fog.input_pickable, "fixture: closed to a pick before Scout is armed")

	# The Ranged tab, then the Scout button in its body.
	for tab in _tray.attack_mode_bar.get_children():
		if tab is AttackModeButton and (tab as AttackModeButton).attack_mode == BattleSystem.AttackMode.RANGED:
			(tab as AttackModeButton).button_pressed = true
			(tab as AttackModeButton).pressed.emit()
	assert_true(_tray.body() is RangedBody, "fixture: the ranged body is up")
	var scout_button := _tray.body().get_node("%ScoutButton") as Button
	assert_false(scout_button.disabled, "Scout can be armed")
	scout_button.button_pressed = true
	scout_button.pressed.emit()
	assert_true(_tray.body() is ScoutBody, "the Scout body is up")

	# The click, as the engine makes it: only a pickable node raises one.
	vision._recompute()
	assert_true(fog.input_pickable, "armed Scout opens the outline to a pick")
	ctl.route_left_click(fog)
	var plan := ctl.armed_stack.attack_plan() as ScoutShotPlan
	assert_not_null(plan, "the armed plan is the Scout action")
	assert_same(plan.target, fog, "aimed at the outline")

	var launch := _tray.body().get_node("%LaunchButton") as LaunchAttackButton
	assert_true(launch.enabled, "the shot launches: %s" % str(plan.validate()))
	launch.pressed.emit()
	await wait_until(func() -> bool: return not bs.is_launching, 10.0)
	await get_tree().process_frame

	assert_gt(_scouted(fog, attacker), 0.0, "the node hosts the seat's camp's Scouted stacks")
	assert_null(fog.owned_by, "and is still nobody's")
	assert_eq(attacker.stat_board.arrows.stock_of(&"scout"), 1, "one scout arrow spent")
