extends GutTest

## The Scout action's two tray surfaces: the Scout button in the ranged body,
## which arms it, and the Scout body, which counts the scout arrows and fires
## them. The count is scout arrows only, from 1 up to the smaller of the scout
## stock and the shots left on the leaves that reach the target; the body has
## no element socket and no volleys line.
##
## Fixture (test_ranged_body's world, no fog): core `_mid` with three reaching
## leaves around the hostile target, 5 shots each; the quiver holds base and
## poison arrows beside the scouts each test adds.

const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _NPC_FACTION := preload("res://entity/factions/npc.tres")
const _ArmingCtl := preload("res://test/support/arming_ctl.gd")
const _RANGED_BODY := preload("res://ui/hud/command_tray/bodies/ranged_body.tscn")
const _SCOUT_BODY := preload("res://ui/hud/command_tray/bodies/scout_body.tscn")
const _SCOUT := &"scout"

var _world: TestWorld
var _graph: Graph
var _tm: TurnManager
var _battle: BattleSystem
var _ctl: PlayerInputController
var _attacker: Entity
var _leaves: Array[SkillNode] = []
var _target: SkillNode
var _body: CommandTrayBodyBase


func before_each() -> void:
	_world = TestWorld.create(self)
	_graph = _world.graph
	var mid := _world.add_node(&"", Vector2(200, 0))
	_leaves = []
	for pos in [Vector2(400, 0), Vector2(450, 150), Vector2(450, -300)]:
		var leaf := _world.add_node(&"", pos)
		_graph.add_edge(leaf, mid)
		_leaves.append(leaf)
	_target = _world.add_node(&"", Vector2(450, 0))

	_tm = autofree(TurnManager.new())
	add_child(_tm)
	_attacker = _world.add_entity("", null, _PLAYER_FACTION as Faction)
	var hostile := _world.add_entity("", null, _NPC_FACTION as Faction)
	await get_tree().process_frame

	var alloc := _world.allocator_with_turns(_tm)
	_attacker.core_location = mid
	alloc.force_allocate(_attacker, mid)
	for leaf in _leaves:
		alloc.force_allocate(_attacker, leaf)
		var m := StatModifier.new()
		m.stat_id = &"range"
		m.operation = StatModifier.Operation.ADD_BASE
		m.value = 1000.0
		leaf.add_local_modifier(m)
	hostile.core_location = _target
	alloc.force_allocate(hostile, _target)
	_quiver().add(AmmoTypeRoster.BASE_ID, 9)
	_quiver().add(&"poison", 2)
	_tm.start_turn(_attacker)

	_battle = autofree(BattleSystem.new())
	_battle.turn_manager = _tm
	_battle.allocation_system = alloc
	_battle.graph = _graph
	add_child(_battle)
	_ctl = _ArmingCtl.make(self, _graph, alloc, _battle, _tm, _attacker)


func after_each() -> void:
	if is_instance_valid(_body):
		_body.teardown()
	_body = null


func _quiver() -> Quiver:
	return _attacker.stat_board.arrows as Quiver


func _plan() -> RangedAttackPlan:
	return _ctl.armed_stack.attack_plan() as RangedAttackPlan


## Ranged armed, its body bound: where the unpressed Scout button stands.
func _ranged_body() -> RangedBody:
	assert_true(_ctl.arm_attack(BattleSystem.AttackMode.RANGED), "fixture: Ranged arms")
	_body = _RANGED_BODY.instantiate() as RangedBody
	add_child_autofree(_body)
	_body.bind(_attacker, _battle, _ctl)
	return _body as RangedBody


## Scout armed, its body bound.
func _scout_body() -> ScoutBody:
	assert_true(_ctl.arm_scout(), "fixture: Scout arms")
	_body = _SCOUT_BODY.instantiate() as ScoutBody
	add_child_autofree(_body)
	_body.bind(_attacker, _battle, _ctl)
	return _body as ScoutBody


func _scout_button() -> Button:
	return _body.get_node("%ScoutButton") as Button


func _launch_button() -> LaunchAttackButton:
	return _body.get_node("%LaunchButton") as LaunchAttackButton


func _hint() -> Label:
	return _body.get_node("%Hint") as Label


## Leaves the shots of every leaf at [param left], first to last.
func _leave_shots(left: Array[int]) -> void:
	for i in _leaves.size():
		_leaves[i].mark_shot_fired(_leaves[i].shots_left() - left[i])


# ── The Scout button in the ranged body ─────────────────────────────────────

func test_the_scout_button_pushes_the_scout_level() -> void:
	_quiver().add(_SCOUT, 3)
	_ranged_body()
	assert_false(_scout_button().disabled, "a scout arrow and a shot left: it arms")
	assert_eq(_scout_button().tooltip_text, ScoutBody.ARM_TOOLTIP)
	_scout_button().pressed.emit()
	assert_not_null(_ctl.armed_stack.find(ScoutMode), "the Scout level stands")
	assert_true(_plan() is ScoutShotPlan, "over the Scout plan")


func test_the_scout_button_is_disabled_with_no_scout_arrow_and_says_so() -> void:
	_ranged_body()
	assert_true(_scout_button().disabled, "nothing to fire")
	assert_eq(_scout_button().tooltip_text, ScoutBody.NO_SCOUTS)
	_quiver().add(_SCOUT, 1)
	assert_false(_scout_button().disabled, "live with the first scout arrow")
	_quiver().take(_SCOUT, 1)
	assert_true(_scout_button().disabled, "and dead again without it")


func test_the_scout_button_is_disabled_with_no_shot_left_and_says_so() -> void:
	_quiver().add(_SCOUT, 3)
	_ranged_body()
	_leave_shots([0, 0, 1])
	_plan().state_changed.emit()
	assert_false(_scout_button().disabled, "fixture: one leaf still has a shot")
	_leave_shots([0, 0, 0])
	_plan().state_changed.emit()
	assert_true(_scout_button().disabled, "no leaf can fire")
	assert_eq(_scout_button().tooltip_text, ScoutBody.NO_SHOTS)


# ── The Scout body ──────────────────────────────────────────────────────────

func test_the_count_starts_at_one_and_clamps_to_the_scout_stock() -> void:
	_quiver().add(_SCOUT, 3)
	var body := _scout_body()
	assert_eq(body.n(), 1, "one arrow before a target is aimed")
	assert_true(_plan().set_target(_target), "fixture: the target takes")
	assert_eq(body.n(), 1, "and one at the target")
	assert_eq(body.max_n(), 3, "min(scout stock 3, shots 5+5+5)")
	body.set_n(99)
	assert_eq(body.n(), 3, "clamped to the stock")
	assert_eq(_plan().ammo, [{"type": _SCOUT, "count": 3}] as Array[Dictionary],
			"scout arrows only: the base and poison bins never fire")
	body.adjust_n(-99)
	assert_eq(body.n(), 1, "never below one while one can fire")
	assert_eq((body.get_node("%VolleyBar") as VolleyBar).n, 1, "the bar reads the plan")
	assert_eq((body.get_node("%VolleyBar") as VolleyBar).max_n, 3)
	assert_eq(_plan().validate(), [] as Array[String], "what the body composes launches")


## Shift+scroll steps by one here, so the shared bar must not promise a wave.
func test_the_bar_promises_no_wave_step() -> void:
	_quiver().add(_SCOUT, 3)
	var body := _scout_body()
	_plan().set_target(_target)
	var bar := body.get_node("%VolleyBar") as VolleyBar
	assert_eq(bar.tooltip_text, "1 / 3 arrows · scroll ±1 · M = max")
	bar.step_requested.emit(1, true)
	assert_eq(body.n(), 2, "Shift+scroll is one arrow")


func test_the_count_clamps_to_the_shots_left_on_the_reaching_leaves() -> void:
	_quiver().add(_SCOUT, 8)
	_leave_shots([2, 0, 1])
	var body := _scout_body()
	_plan().set_target(_target)
	assert_eq(body.max_n(), 3, "min(scout stock 8, shots 2+0+1)")
	body.set_n(8)
	assert_eq(body.n(), 3, "clamped to the shots")
	assert_eq((body.get_node("%PriceLine") as Label).text, ScoutBody.PRICE_LINE % [3, 8, 3, 3],
			"the price reads in scout arrows and leaf shots")
	_quiver().take(_SCOUT, 6)
	assert_eq(body.n(), 2, "and follows the stock down")


func test_the_scout_body_shows_no_element_socket_and_no_volleys_line() -> void:
	_quiver().add(_SCOUT, 2)
	var body := _scout_body()
	_plan().set_target(_target)
	var sockets := body.find_children("*", "", true, false).filter(
			func(c: Node) -> bool: return c is InfusionSocket or c is AspectWheel)
	assert_eq(sockets, [], "no element socket and no wheel")
	assert_null(body.get_node_or_null("%VolleysLine"), "no volleys-per-target line")
	assert_true(_scout_button().button_pressed, "the pressed Scout button says what is armed")
	assert_false(_scout_button().disabled, "and stays live: it puts Scout away")


func test_a_target_out_of_reach_says_why_and_launches_nothing() -> void:
	_quiver().add(_SCOUT, 2)
	_scout_body()
	assert_false(_launch_button().enabled, "nothing aimed, nothing launches")
	var far := _world.add_node(&"", Vector2(9000, 0))
	assert_true(_plan().set_target(far), "fixture: with no fog any node takes the aim")
	var errors := _plan().validate()
	assert_false(errors.is_empty(), "fixture: the plan refuses")
	assert_eq(_hint().text, errors[0], "in the plan's own words")
	assert_false(_launch_button().enabled)
	_plan().set_target(_target)
	assert_true(_launch_button().enabled, "in reach: it launches")
	assert_eq((_body as ScoutBody).n(), 1, "with one arrow again")


func test_fire_sends_a_launch_that_decodes_as_the_scout_plan() -> void:
	FastPresentation.on_battle_system(_battle)
	_quiver().add(_SCOUT, 3)
	var body := _scout_body()
	_plan().set_target(_target)
	body.set_n(2)
	var sent: Array[Dictionary] = []
	_battle.in_flight_plan_changed.connect(func(p: AttackPlan) -> void:
		if p != null:
			sent.append(p.to_dict(_graph)))
	assert_true(_launch_button().enabled, "fixture: the shot launches")
	_launch_button().pressed.emit()
	await wait_until(func() -> bool: return not _battle.is_launching, 5.0)
	await get_tree().process_frame
	assert_eq(sent.size(), 1, "one launch")
	if sent.is_empty():
		return
	var decoded := AttackPlanCodec.from_dict(sent[0], _graph)
	assert_true(decoded is ScoutShotPlan, "the host rebuilds the Scout action, not a volley")
	assert_same((decoded as ScoutShotPlan).target, _target)
	assert_eq((decoded as ScoutShotPlan).ammo, [{"type": _SCOUT, "count": 2}] as Array[Dictionary])
	assert_eq(_quiver().stock_of(_SCOUT), 1, "the two scouts are spent")
	assert_eq(_quiver().stock_of(AmmoTypeRoster.BASE_ID), 9, "and no base arrow")
	assert_true(_plan() is ScoutShotPlan, "a scout arrow is left: the level re-armed")
	assert_eq(body.n(), 1, "the fresh plan starts at one again")


## Every scout arrow in one launch, with nothing left to re-arm on. The drain
## empties the bin while the shot flies, so the quiver's own signal repaints the
## body mid-flight: bar, texts and plan stand as they were launched.
func test_firing_the_whole_stock_holds_the_body_in_flight_then_puts_scout_away() -> void:
	FastPresentation.on_battle_system(_battle)
	_quiver().add(_SCOUT, 3)
	var body := _scout_body()
	var plan := _plan()
	plan.set_target(_target)
	_press(KEY_M)
	var bar := body.get_node("%VolleyBar") as VolleyBar
	var price := body.get_node("%PriceLine") as Label
	var fired := [{"type": _SCOUT, "count": 3}] as Array[Dictionary]
	assert_eq(plan.ammo, fired, "M loads the whole stock, so a key reaches the body")
	var segments := bar.segments.duplicate(true)
	var hint := _hint().text
	var price_text := price.text
	var launches: Array[bool] = []
	_battle.attack_launched.connect(func(_m: BattleSystem.AttackMode, _s: SpellDef) -> void:
		launches.append(true))
	var assert_held := func(when: String) -> void:
		assert_eq([bar.n, bar.max_n], [3, 3], "%s: the bar holds what flew" % when)
		assert_eq(bar.segments, segments, "%s: and its slices" % when)
		assert_eq(_hint().text, hint, "%s: the hint stands" % when)
		assert_eq(price.text, price_text, "%s: the price stands" % when)
		assert_eq(plan.ammo, fired, "%s: the plan is not rewritten" % when)
		assert_false(_launch_button().enabled, "%s: nothing to launch" % when)
	var seen: Array[String] = []
	# Connected after the body's own handler, so it reads the repainted body.
	_quiver().bin_changed.connect(func(_id: StringName) -> void:
		if _battle.is_launching:
			seen.append("drain")
			assert_held.call("at the drain"))
	_battle.attack_committed.connect(func(_o: AttackOutcome, _by: Entity) -> void:
		seen.append("commit")
		assert_eq(_quiver().stock_of(_SCOUT), 0, "the stock is spent at the commit")
		body.set_n(1)
		_press(KEY_M)
		_press(KEY_ENTER)
		assert_held.call("in flight"))
	_launch_button().pressed.emit()
	await wait_until(func() -> bool: return not _battle.is_launching, 5.0)
	await get_tree().process_frame
	assert_has(seen, "drain", "fixture: the drain repainted the body in flight")
	assert_has(seen, "commit", "fixture: the shot committed")
	assert_eq(launches.size(), 1, "Enter in flight launched nothing")
	assert_eq(_quiver().stock_of(_SCOUT), 0)
	assert_eq(_quiver().stock_of(AmmoTypeRoster.BASE_ID), 9, "no base arrow flew")
	assert_null(_ctl.armed_stack.find(ScoutMode), "no scout arrow left: the level popped")
	body.teardown()
	_ranged_body()
	assert_true(_scout_button().disabled, "and Scout cannot be armed again")
	assert_eq(_scout_button().tooltip_text, ScoutBody.NO_SCOUTS)


## Two of three scouts fly: a clamp on the release frame would cut the flown
## count to the one left in the quiver.
func test_the_release_of_a_shot_rewrites_nothing_of_it() -> void:
	FastPresentation.on_battle_system(_battle)
	_quiver().add(_SCOUT, 3)
	var body := _scout_body()
	var flown := _plan()
	flown.set_target(_target)
	body.set_n(2)
	var fired := [{"type": _SCOUT, "count": 2}] as Array[Dictionary]
	assert_eq(flown.ammo, fired, "fixture: two are loaded")
	var released: Array = []
	_ctl.player_can_act_changed.connect(func(_can: bool) -> void:
		if not _battle.is_launching and _plan() == flown:
			released.append(flown.ammo.duplicate(true)))
	_launch_button().pressed.emit()
	await wait_until(func() -> bool: return not _battle.is_launching, 5.0)
	await get_tree().process_frame
	assert_eq(released, [fired], "the release refresh leaves the count that flew")
	assert_eq(body.n(), 1, "control: the fresh plan starts at one")


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	get_viewport().push_input(event)
