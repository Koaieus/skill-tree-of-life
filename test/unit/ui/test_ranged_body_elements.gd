extends GutTest

## The ranged tray's two element sockets: the reach (%ReachSocket) and the
## stacks (%StacksSocket), driven through the tray as a player drives them — a
## socket's click opens the wheel, the wheel's pick writes the plan and the
## seat's [VolleyPreference] — and the trimmed write every compose makes of
## what the seat remembers.
##
## Fixture: core `_mid`(200,0) with one reaching leaf `_near`(400,0), a hostile
## target T(450,0); bin {arrow: 9}; ranged armed on a real [ArmedStack] and the
## body bound, the target aimed.

const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _NPC_FACTION := preload("res://entity/factions/npc.tres")
const _ArmingCtl := preload("res://test/support/arming_ctl.gd")
const _BODY_SCENE := preload("res://ui/hud/command_tray/bodies/ranged_body.tscn")

const SHAPE := InfusionChoices.SHAPE_SOCKET
const RIDE := InfusionChoices.RIDE_SOCKET
const _FIRE := &"fire"
const _ICE := &"ice"
const _LIGHTNING := &"lightning"

var _world: TestWorld
var _graph: Graph
var _alloc: AllocationSystem
var _tm: TurnManager
var _battle: BattleSystem
var _ctl: PlayerInputController
var _attacker: Entity
var _hostile: Entity
var _mid: SkillNode
var _near: SkillNode
var _target: SkillNode
var _plan: RangedAttackPlan
var _body: RangedBody


func _set_stat(node: SkillNode, id: StringName, value: float) -> void:
	var m := StatModifier.new()
	m.stat_id = id
	m.operation = StatModifier.Operation.ADD_BASE
	m.value = value
	node.add_local_modifier(m)


func _set_local(node: SkillNode, id: StringName, value: float, priority := 0) -> void:
	var m := StatModifier.new()
	m.stat_id = id
	m.operation = StatModifier.Operation.SET
	m.value = value
	m.priority = priority
	node.add_local_modifier(m)


func before_each() -> void:
	_world = TestWorld.create(self)
	_graph = _world.graph
	_mid = _world.add_node(&"", Vector2(200, 0))
	_near = _world.add_node(&"", Vector2(400, 0))
	_graph.add_edge(_near, _mid)
	_target = _world.add_node(&"", Vector2(450, 0))

	_tm = autofree(TurnManager.new())
	add_child(_tm)
	_attacker = _world.add_entity("", null, _PLAYER_FACTION as Faction)
	_hostile = _world.add_entity("", null, _NPC_FACTION as Faction)
	await get_tree().process_frame

	_alloc = _world.allocator_with_turns(_tm)
	_attacker.core_location = _mid
	for n in [_mid, _near]:
		_alloc.force_allocate(_attacker, n)
	_hostile.core_location = _target
	_alloc.force_allocate(_hostile, _target)
	_set_stat(_near, &"range", 1000.0)
	_set_stat(_near, &"ranged_damage", 3.0)
	_attacker.stat_board.arrows.add(&"arrow", 9)
	_tm.start_turn(_attacker)
	_attacker.stat_board.action_points.restore_to_full()
	for id in [_FIRE, _ICE, _LIGHTNING]:
		TestPools.hold(self, _attacker, id, 0)

	_battle = autofree(BattleSystem.new())
	_battle.turn_manager = _tm
	_battle.allocation_system = _alloc
	_battle.graph = _graph
	add_child(_battle)
	_ctl = _ArmingCtl.make(self, _graph, _alloc, _battle, _tm, _attacker)
	_ctl.arm_attack(BattleSystem.AttackMode.RANGED)
	_plan = _ctl.armed_stack.attack_plan() as RangedAttackPlan

	_body = _BODY_SCENE.instantiate() as RangedBody
	add_child_autofree(_body)
	_body.bind(_attacker, _battle, _ctl)
	_plan.set_target(_target)


func _reach() -> InfusionSocket:
	return _body.get_node_or_null("%ReachSocket") as InfusionSocket


func _stacks() -> InfusionSocket:
	return _body.get_node_or_null("%StacksSocket") as InfusionSocket


func _wheel() -> AspectWheel:
	return _body.get_node_or_null("%ElementWheel") as AspectWheel


func _press(socket: InfusionSocket, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	socket._gui_input(ev)


## A player's pick: the socket's click opens the wheel, the wheel's wedge picks.
func _pick(socket: InfusionSocket, id: StringName) -> void:
	_press(socket)
	assert_true(_wheel().visible, "the socket's click opens the wheel")
	_wheel().picked.emit(id)
	assert_false(_wheel().visible, "a pick closes the wheel")


## The wedge the open chooser on [param index] offers for [param id], or null.
func _wedge(index: int, id: StringName) -> AspectWheelEntry:
	for e in InfusionChoices.entries(_plan, index):
		if e.id == id:
			return e
	return null


## The ids the open chooser on [param index] offers, sorted by name.
func _offered(index: int) -> Array:
	var ids := []
	for e in InfusionChoices.entries(_plan, index):
		ids.append(String(e.id))
	ids.sort()
	return ids


## What the seat remembers of the volley's settings.
func _wish() -> Dictionary:
	return _ctl.armed_stack.memory_for(_attacker).ranged.fields


## What socket [param index] carries short of the seat's memory, or null.
func _trim(index: int) -> InfusionSocket.Trim:
	var wish := ElementFields.new()
	wish.read(_wish())
	return InfusionSocket.trim_of(InfusionChoices.field_of(_plan, index), wish)


## The readout line at [param path] as prose, "" while it does not show.
func _said(path: String) -> String:
	var line := _body.get_node(path) as Control
	if not line.is_visible_in_tree():
		return ""
	return (line as BadgeLabel).plain_text() if line is BadgeLabel else (line as Label).text


## The pool lines as printed, empty while they do not show.
func _pool_said() -> Array[String]:
	var out: Array[String] = []
	var box := _body.get_node("%PoolLines") as Control
	if box.is_visible_in_tree():
		for row in box.get_children():
			out.append((row as CrucibleReadoutLine).main_text())
	return out


func _bill_said() -> Array[String]:
	var out: Array[String] = []
	for line in ReadoutLines.pool_lines(_plan):
		out.append(BadgeText.strip(line.text()))
	return out


func _noun(element: StringName) -> String:
	return ElementRoster.shared().by_id(element).identity.noun


func _stacks_text(element: StringName, each: int, arrows: int, in_all: int) -> String:
	var status := ElementRoster.shared().by_id(element).terrain.identity.noun
	return RangedBody.STACKS_LINE % ["%d %s" % [each, status], ReadoutLines.counted(arrows, "arrow"), in_all]


## [param taken] volleys spent at the target, which is aimed again: the restore
## moves no plan state.
func _take_volleys(taken: int) -> void:
	_attacker.restore_volleys_by_target({_target: taken} as Dictionary[SkillNode, int])
	_plan.reset()
	_plan.set_target(_target)


## The plan's raw reach and stacks: `[reach id, points, stacks id, points]`.
func _carried() -> Array:
	var e := _plan.elements
	return [e.shape_element, e.shape_points, e.ride_element, e.ride_points]


## Disarm and arm ranged again, as after a launch: a fresh plan, the same seat.
func _rearm() -> void:
	_ctl.armed_stack.clear_to_root()
	_ctl.arm_attack(BattleSystem.AttackMode.RANGED)
	_plan = _ctl.armed_stack.attack_plan() as RangedAttackPlan
	assert_not_null(_plan, "fixture: ranged armed again")


# ── 1: the two sockets ──────────────────────────────────────────────────────

func test_an_armed_tray_holds_an_empty_reach_and_stacks_socket() -> void:
	assert_not_null(_reach(), "the tray holds a reach socket")
	assert_not_null(_stacks(), "the tray holds a stacks socket")
	if _reach() == null or _stacks() == null:
		return
	for s in [_reach(), _stacks()]:
		assert_eq(s.state, InfusionSocket.State.EMPTY, "empty on a fresh seat")
		assert_false(s.disabled, "and live")
	assert_eq(_reach().index, SHAPE, "the reach is the shape socket of the picker's seam")
	assert_eq(_stacks().index, RIDE, "the stacks its ride socket")
	assert_eq(_wish(), {}, "a fresh seat remembers no settings")
	assert_eq(_plan.element_bill(), {} as Dictionary[StringName, int], "and the volley carries none")


# ── 2: what each socket offers ──────────────────────────────────────────────

func test_the_reach_offers_fire_and_lightning_and_the_stacks_all_three() -> void:
	for id in [_FIRE, _ICE, _LIGHTNING]:
		TestPools.hold(self, _attacker, id, 3)
	_press(_reach())
	assert_true(_wheel().visible, "the reach socket's click opens the wheel")
	assert_true(_reach().is_open, "marked open")
	assert_eq(_offered(SHAPE), ["fire", "lightning"], "Ice gives a volley no reach")
	assert_eq(_wheel().entry_count(), 2, "the wheel shows exactly those")
	_press(_stacks())
	assert_true(_stacks().is_open and not _reach().is_open, "the chooser moved to the stacks")
	assert_eq(_offered(RIDE), ["fire", "ice", "lightning"], "the stacks take all three")
	assert_eq(_wheel().entry_count(), 3)
	_wheel().picked.emit(_ICE)
	_press(_stacks())
	assert_not_null(_wedge(RIDE, InfusionChoices.CLEAR), "a set socket offers a clear")
	assert_eq(_wheel().entry_count(), 4, "on the wheel too")
	_wheel().picked.emit(InfusionChoices.CLEAR)
	assert_eq(_carried(), [&"", 0, &"", 0], "the clear wedge empties the socket")
	assert_eq(_wish(), {}, "and the remembered setting")


# ── 3: the steps, read back from the plan ───────────────────────────────────

func test_fire_steps_a_point_lightning_a_level_and_stacks_a_point() -> void:
	TestPools.hold(self, _attacker, _FIRE, 5)
	TestPools.hold(self, _attacker, _ICE, 3)
	TestPools.hold(self, _attacker, _LIGHTNING, 10)
	for want in [1, 2, 3]:
		_pick(_reach(), _FIRE)
		assert_eq(_carried(), [_FIRE, want, &"", 0], "a Fire reach steps a point a pick")
	assert_eq(_reach().shown_id, _FIRE, "the socket shows its element")
	assert_eq(_reach().line_text(), "3/5", "and its points over the pool")
	for want in [1, 3, 6, 10]:
		_pick(_reach(), _LIGHTNING)
		assert_eq(_carried(), [_LIGHTNING, want, &"", 0], "a Lightning reach steps level to level")
	assert_eq(_reach().line_text(), "10/10")
	for want in [1, 2]:
		_pick(_stacks(), _ICE)
		assert_eq(_carried(), [_LIGHTNING, 10, _ICE, want], "the stacks step a point a pick")
	assert_eq(_stacks().shown_id, _ICE)
	assert_eq(_stacks().line_text(), "2/3")
	assert_eq(_wish(), _plan.elements.to_dict(), "each pick is what the seat remembers")


func test_on_one_element_each_socket_reads_what_the_other_leaves() -> void:
	TestPools.hold(self, _attacker, _FIRE, 5)
	_pick(_reach(), _FIRE)
	_pick(_reach(), _FIRE)
	_pick(_stacks(), _FIRE)
	assert_eq(_reach().line_text(), "2/4", "the reach over what the stacks leave of 5")
	assert_eq(_stacks().line_text(), "1/3", "the stacks over what the reach leaves")


func test_a_right_click_clears_its_own_socket_and_its_own_memory() -> void:
	TestPools.hold(self, _attacker, _FIRE, 5)
	_pick(_reach(), _FIRE)
	_pick(_stacks(), _FIRE)
	_press(_stacks(), MOUSE_BUTTON_RIGHT)
	assert_eq(_carried(), [_FIRE, 1, &"", 0], "the stacks are gone, the reach stands")
	assert_eq(_wish(), {"shape": {"id": "fire", "points": 1}}, "and so the seat remembers")
	assert_eq(_stacks().state, InfusionSocket.State.EMPTY)


# ── 4: a pick the pools cannot pay ──────────────────────────────────────────

func test_a_pick_the_pool_cannot_pay_beside_the_other_setting_is_refused() -> void:
	TestPools.hold(self, _attacker, _FIRE, 2)
	_pick(_reach(), _FIRE)
	_pick(_reach(), _FIRE)
	var carried := _carried()
	var wish := _wish().duplicate(true)
	_press(_stacks())
	var wedge := _wedge(RIDE, _FIRE)
	assert_false(wedge.is_pickable(), "the reach took the pool: the Fire wedge is greyed")
	assert_eq(wedge.disabled_reason, "no Fire left", "and says why, as the cast's does")
	_wheel().picked.emit(_FIRE)
	assert_eq(_carried(), carried, "the plan is as it was")
	assert_eq(_wish(), wish, "and so is the preference")


func test_a_lightning_level_the_pool_cannot_pay_is_refused() -> void:
	TestPools.hold(self, _attacker, _LIGHTNING, 4)
	_pick(_reach(), _LIGHTNING)
	_pick(_reach(), _LIGHTNING)
	assert_eq(_carried(), [_LIGHTNING, 3, &"", 0], "fixture: level 2 forged")
	var wish := _wish().duplicate(true)
	_press(_reach())
	assert_true(_wedge(SHAPE, _LIGHTNING).hub_text.begins_with("3 more for level 3"),
			"the wedge leads with the points still missing")
	_wheel().picked.emit(_LIGHTNING)
	assert_eq(_carried(), [_LIGHTNING, 3, &"", 0], "level 3 costs 6: not taken")
	assert_eq(_wish(), wish, "the preference is as it was")


# ── 5: the memory and the trim ──────────────────────────────────────────────

func test_settings_come_back_on_the_next_arm_trimmed_to_what_the_pools_hold() -> void:
	TestPools.hold(self, _attacker, _LIGHTNING, 10)
	for _i in 3:
		_pick(_reach(), _LIGHTNING)
		_pick(_stacks(), _LIGHTNING)
	assert_eq(_carried(), [_LIGHTNING, 6, _LIGHTNING, 3], "fixture: reach level 3, three stacks")
	var wish := _wish().duplicate(true)
	_rearm()
	assert_eq(_carried(), [_LIGHTNING, 6, _LIGHTNING, 3], "arming again carries the same settings")
	assert_eq(_reach().line_text(), "6/7", "and shows them")
	assert_eq(_stacks().line_text(), "3/4")
	TestPools.hold(self, _attacker, _LIGHTNING, 7)
	_rearm()
	assert_eq(_carried(), [_LIGHTNING, 6, _LIGHTNING, 1], "a short pool: the stacks give way first")
	TestPools.hold(self, _attacker, _LIGHTNING, 4)
	_rearm()
	assert_eq(_carried(), [_LIGHTNING, 3, _LIGHTNING, 1], "then the reach falls to the level it can pay")
	assert_true(ElementPool.can_pay(_attacker, _plan.element_bill()), "the trimmed volley is payable")
	TestPools.hold(self, _attacker, _LIGHTNING, 0)
	_rearm()
	assert_eq(_carried(), [&"", 0, &"", 0], "an empty pool carries nothing")
	assert_eq(_reach().state, InfusionSocket.State.EMPTY)
	assert_eq(_wish(), wish, "no trim rewrote what was picked")
	TestPools.hold(self, _attacker, _LIGHTNING, 10)
	_rearm()
	assert_eq(_carried(), [_LIGHTNING, 6, _LIGHTNING, 3], "whole again once the pool can pay")


func test_a_fire_reach_falls_to_the_points_it_can_pay() -> void:
	TestPools.hold(self, _attacker, _FIRE, 4)
	for _i in 4:
		_pick(_reach(), _FIRE)
	TestPools.hold(self, _attacker, _FIRE, 2)
	_rearm()
	assert_eq(_carried(), [_FIRE, 2, &"", 0], "point by point")
	assert_eq(_wish(), {"shape": {"id": "fire", "points": 4}}, "the preference holds what was picked")


func test_a_pick_on_a_trimmed_arm_leaves_the_other_sockets_memory() -> void:
	TestPools.hold(self, _attacker, _FIRE, 4)
	TestPools.hold(self, _attacker, _ICE, 3)
	for _i in 3:
		_pick(_stacks(), _ICE)
	_pick(_reach(), _FIRE)
	TestPools.hold(self, _attacker, _ICE, 1)
	_rearm()
	assert_eq(_carried(), [_FIRE, 1, _ICE, 1], "fixture: the stacks are trimmed")
	_pick(_reach(), _FIRE)
	assert_eq(_wish(), {"shape": {"id": "fire", "points": 2}, "ride": {"id": "ice", "points": 3}},
			"the reach pick wrote the reach alone: the stacks' three are still wanted")


func test_a_setting_the_pool_cannot_pay_shows_dimmed_with_its_reason() -> void:
	TestPools.hold(self, _attacker, _FIRE, 3)
	for _i in 3:
		_pick(_stacks(), _FIRE)
	assert_false(_stacks().is_remembered(), "loaded: nothing is waiting")
	ElementPool.pay(_attacker, {&"fire": 3} as Dictionary[StringName, int])
	assert_eq(_carried(), [&"", 0, &"", 0], "the volley carries none of it")
	assert_eq(_stacks().state, InfusionSocket.State.EMPTY, "the socket is empty")
	assert_true(_stacks().is_remembered(), "and says a setting waits behind it")
	assert_eq(_stacks().shown_id, _FIRE)
	var trim := _trim(RIDE)
	assert_eq([trim.carried, trim.wished, trim.held], [0, 3, 0], "three wanted, none held")
	assert_eq(_stacks().line_text(), trim.line(), "in the cast's words")
	assert_string_contains(_stacks().tooltip_text, trim.sentence())
	assert_string_contains(_stacks().tooltip_text, "right-click")
	assert_false(_reach().is_remembered(), "the reach was never set: plainly empty")
	assert_eq(_reach().line_text(), "")


func test_a_right_click_forgets_a_setting_the_pool_cannot_pay_for_good() -> void:
	TestPools.hold(self, _attacker, _FIRE, 3)
	_pick(_reach(), _FIRE)
	_pick(_stacks(), _FIRE)
	ElementPool.pay(_attacker, {&"fire": 3} as Dictionary[StringName, int])
	assert_eq(_carried(), [&"", 0, &"", 0], "fixture: neither is payable")
	_press(_stacks(), MOUSE_BUTTON_RIGHT)
	assert_eq(_wish(), {"shape": {"id": "fire", "points": 1}}, "the stacks are forgotten, the reach is not")
	assert_false(_stacks().is_remembered(), "the socket is plainly empty")
	assert_eq(_stacks().line_text(), "")
	assert_true(_reach().is_remembered(), "the reach still waits")
	ElementPool.fill(_attacker)
	assert_eq(_carried(), [_FIRE, 1, &"", 0], "a full pool loads the reach and no stacks")
	_rearm()
	assert_eq(_carried(), [_FIRE, 1, &"", 0], "nor does the next arm")


## No action point, arrow or plan edit moves here: the pools alone repaint. The
## wheel draws a wedge against the largest one, so Lightning holds the scale.
func test_a_pool_change_alone_repaints_the_sockets_and_an_open_wheel() -> void:
	TestPools.hold(self, _attacker, _FIRE, 3)
	for _i in 3:
		_pick(_reach(), _FIRE)
	TestPools.hold(self, _attacker, _LIGHTNING, 3)
	_press(_reach())
	var wedge := InfusionChoices.entries(_plan, SHAPE).map(
			func(e: AspectWheelEntry) -> StringName: return e.id).find(_FIRE)
	assert_ne(wedge, -1, "fixture: the wheel offers Fire")
	var drawn := _wheel().fill_radius(wedge)
	ElementPool.pay(_attacker, {&"fire": 2} as Dictionary[StringName, int])
	var trim := _trim(SHAPE)
	assert_eq([trim.carried, trim.wished, trim.held], [1, 3, 1], "trimmed to what the pool holds now")
	assert_eq(_reach().line_text(), trim.line(), "and says so")
	assert_true(_wheel().visible, "the wheel stays open")
	assert_lt(_wheel().fill_radius(wedge), drawn, "and its Fire wedge shrinks with the pool")
	_body.teardown()
	ElementPool.fill(_attacker)
	assert_eq(_carried(), [_FIRE, 1, &"", 0], "a torn-down tray watches nothing")


## [param check] runs while the armed volley is in the air, its bill paid; back
## once control is, on the fresh plan the level re-armed with, aimed again.
func _fly_volley(check: Callable) -> void:
	FastPresentation.on_battle_system(_battle)
	assert_true(_plan.is_valid(), "fixture: the volley launches: %s" % str(_plan.validate()))
	var ran: Array = []
	_battle.attack_committed.connect(func(_outcome: AttackOutcome, _by: Entity) -> void:
		ran.append(true)
		check.call(), CONNECT_ONE_SHOT)
	_battle.launch_attack(_plan)
	await wait_until(func() -> bool: return not _battle.is_launching, 5.0)
	assert_eq(ran.size(), 1, "fixture: the volley committed")
	await get_tree().process_frame
	_plan = _ctl.armed_stack.attack_plan() as RangedAttackPlan
	assert_not_null(_plan, "fixture: the arm is back with a fresh plan")


## A resync restores the action points and the quiver ahead of the pools, so the
## trim made meanwhile is stale: the pool's own restore puts it right.
func test_a_restored_pool_alone_brings_the_sockets_back() -> void:
	TestPools.hold(self, _attacker, _FIRE, 3)
	for _i in 2:
		_pick(_reach(), _FIRE)
	_pick(_stacks(), _FIRE)
	var pool_id := ElementRoster.shared().by_id(_FIRE).pool.id
	var saved: Dictionary = _attacker.stat_board.get_stat(pool_id).to_dict()
	ElementPool.pay(_attacker, {&"fire": 2} as Dictionary[StringName, int])
	assert_eq(_carried(), [_FIRE, 1, &"", 0], "fixture: trimmed to the short pool")
	assert_true(_stacks().is_remembered(), "fixture: the stacks wait")
	_attacker.stat_board.read_dict({String(pool_id): saved})
	assert_eq(_carried(), [_FIRE, 2, _FIRE, 1], "both settings whole")
	assert_eq(_reach().line_text(), "2/2")
	assert_eq(_stacks().line_text(), "1/1")
	assert_false(_stacks().is_remembered(), "and nothing waits")


## A volley in flight has paid its bill: the pool it left is no reason to cut
## the settings the arrows are flying with.
func test_a_flying_volley_keeps_its_settings() -> void:
	TestPools.hold(self, _attacker, _FIRE, 4)
	for _i in 3:
		_pick(_reach(), _FIRE)
	var wish := _wish().duplicate(true)
	await _fly_volley(func() -> void:
		assert_eq(ElementPool.held(_attacker, _FIRE), 1, "fixture: the reach is paid")
		_attacker.stat_board.arrows.take(&"arrow", 1)
		assert_eq(_carried(), [_FIRE, 3, &"", 0], "the refresh a draining bin makes trims nothing mid-flight")
		assert_eq(_reach().line_text(), "3/4", "and the socket holds what it showed"))
	assert_eq(_carried(), [_FIRE, 1, &"", 0], "control back: trimmed to the paid pool")
	assert_eq(_wish(), wish, "the preference whole throughout")


## The arrows fly with what they were loaded with: a socket that takes no edit
## then neither offers one nor answers a click.
func test_a_flying_volleys_sockets_say_why_they_take_no_click() -> void:
	TestPools.hold(self, _attacker, _FIRE, 4)
	_pick(_reach(), _FIRE)
	var wish := _wish().duplicate(true)
	assert_string_contains(_reach().tooltip_text, "Click to step up", "fixture: an idle filled socket offers a click")
	assert_string_contains(_stacks().tooltip_text, "Click", "fixture: and so does an empty one")
	await _fly_volley(func() -> void:
		for s: InfusionSocket in [_reach(), _stacks()]:
			assert_false(s.tooltip_text.to_lower().contains("click"), "offers none: '%s'" % s.tooltip_text)
			assert_ne(s.tooltip_text, "", "and says why")
			_press(s)
			assert_false(_wheel().visible, "a click opens nothing")
			_press(s, MOUSE_BUTTON_RIGHT)
		assert_eq(_carried(), [_FIRE, 1, &"", 0], "nor does a right-click empty it"))
	assert_eq(_wish(), wish, "the memory is as it was")
	assert_string_contains(_reach().tooltip_text, "Click to step up", "control back: the offer is too")


## Off turn with the plan still held (a resync took the turn away) the offer is
## true: the edit is the seat's own until launch, so it is taken and shown.
func test_off_turn_a_held_plans_sockets_take_the_click_they_offer() -> void:
	TestPools.hold(self, _attacker, _FIRE, 3)
	_tm.adopt_turn(null, _tm.turns_taken)
	_ctl.player_can_act_changed.emit(false)
	assert_false(_ctl.can_player_act(), "fixture: not the player's turn")
	assert_string_contains(_reach().tooltip_text, "Click")
	_pick(_reach(), _FIRE)
	assert_eq(_reach().line_text(), "1/3", "taken and shown")
	assert_eq(_wish(), {"shape": {"id": "fire", "points": 1}}, "and remembered")


# ── the readout: what the load does ─────────────────────────────────────────

func test_an_unloaded_volley_at_a_fresh_target_says_nothing() -> void:
	assert_false((_body.get_node("%Readout") as Control).visible)


func test_the_stacks_line_counts_the_arrows_as_composed() -> void:
	TestPools.hold(self, _attacker, _FIRE, 8)
	_attacker.stat_board.arrows.take(&"arrow", 9)
	_attacker.stat_board.arrows.add(&"arrow", 5)
	_set_stat(_near, &"max_shots_per_leaf", 5.0)
	_body.set_n(5)
	assert_eq(_plan.n(), 5, "fixture: five arrows")
	_pick(_stacks(), _FIRE)
	_pick(_stacks(), _FIRE)
	assert_eq(_said("%StacksLine"), _stacks_text(_FIRE, 2, 5, 10))
	_body.set_n(3)
	assert_eq(_said("%StacksLine"), _stacks_text(_FIRE, 2, 3, 6), "the same repaint")
	_plan.reset()
	assert_eq(_said("%StacksLine"), "", "no arrow composed, no stacks to count")


func test_the_reach_line_reads_a_level_or_points() -> void:
	TestPools.hold(self, _attacker, _LIGHTNING, 8)
	TestPools.hold(self, _attacker, _FIRE, 8)
	_pick(_reach(), _LIGHTNING)
	_pick(_reach(), _LIGHTNING)
	assert_eq(_plan.elements.shape_points, 3, "fixture")
	var level := EdgeGoOff.level_for_points(3)
	assert_eq(_said("%ReachLine"), RangedBody.REACH_LEVEL_LINE % [_noun(_LIGHTNING), level,
			ReadoutLines.counted(level, "hop")])
	_pick(_reach(), _FIRE)
	assert_eq(_said("%ReachLine"), RangedBody.REACH_POINTS_LINE % [_noun(_FIRE),
			ReadoutLines.counted(_plan.elements.shape_points, "point")])
	_press(_reach(), MOUSE_BUTTON_RIGHT)
	assert_eq(_said("%ReachLine"), "", "no reach, no line")


func test_the_pool_lines_are_the_plans_and_go_while_it_flies() -> void:
	TestPools.hold(self, _attacker, _FIRE, 8)
	TestPools.hold(self, _attacker, _LIGHTNING, 8)
	_pick(_reach(), _LIGHTNING)
	_pick(_stacks(), _FIRE)
	assert_eq(_pool_said().size(), 2, "one an element drawn on")
	assert_eq(_pool_said(), _bill_said())
	var reach := _said("%ReachLine")
	assert_ne(reach, "", "fixture: the reach speaks")
	await _fly_volley(func() -> void:
		_attacker.stat_board.arrows.take(&"arrow", 1)
		assert_eq(_pool_said(), [] as Array[String], "paid: nothing is held back")
		assert_eq(_said("%ReachLine"), reach, "the arrows still fly with their reach"))


func test_the_notice_names_a_trimmed_setting_until_the_pool_pays_it() -> void:
	TestPools.hold(self, _attacker, _LIGHTNING, 6)
	for _i in 3:
		_pick(_reach(), _LIGHTNING)
	var wish := _wish().duplicate(true)
	assert_eq(_said("%PoolNotice"), "", "whole: nothing waits")
	TestPools.hold(self, _attacker, _LIGHTNING, 3)
	var trim := _trim(SHAPE)
	assert_eq([trim.carried, trim.wished], [3, 6], "fixture: six wanted, three paid")
	assert_eq(_said("%PoolNotice"), ReadoutLines.pool_notice_text([trim] as Array[InfusionSocket.Trim]))
	assert_eq(_reach().line_text(), trim.line(), "the socket says it too")
	assert_eq(_wish(), wish)
	TestPools.hold(self, _attacker, _LIGHTNING, 6)
	assert_eq(_said("%PoolNotice"), "", "refilled: gone")
	assert_eq(_reach().line_text(), "6/6")
	assert_eq(_wish(), wish, "the memory unchanged throughout")


func test_the_volleys_line_counts_against_the_stat() -> void:
	var limit := int(_attacker.stat_board.volleys_per_target.value)
	assert_gt(limit, 1, "fixture: a second volley is allowed")
	assert_eq(_said("%VolleysLine"), "", "a fresh target")
	_take_volleys(1)
	assert_eq(_said("%VolleysLine"), RangedBody.VOLLEYS_LINE % [2, limit])
	var m := StatModifier.new()
	m.stat_id = &"volleys_per_target"
	m.operation = StatModifier.Operation.ADD_BASE
	m.value = 1.0
	_attacker.stat_board.add_modifier(m)
	_take_volleys(1)
	assert_eq(_said("%VolleysLine"), RangedBody.VOLLEYS_LINE % [2, limit + 1])
	_take_volleys(limit + 1)
	assert_eq(_said("%VolleysLine"), "", "spent: the refusal speaks instead")
	assert_true((_body.get_node("%Hint") as Label).visible)


## Every line at once, inside the slot the empty tray is held to.
func test_the_whole_readout_stays_inside_the_tray_budget() -> void:
	TestPools.hold(self, _attacker, _LIGHTNING, 6)
	TestPools.hold(self, _attacker, _FIRE, 3)
	for _i in 3:
		_pick(_reach(), _LIGHTNING)
		_pick(_stacks(), _FIRE)
	TestPools.hold(self, _attacker, _LIGHTNING, 4)
	TestPools.hold(self, _attacker, _FIRE, 1)
	_take_volleys(1)
	_body.size = Vector2(930.0, _body.get_combined_minimum_size().y)
	for _i in 3:
		await get_tree().process_frame
	for path in ["%ReachLine", "%StacksLine", "%PoolNotice", "%VolleysLine"]:
		assert_ne(_said(path), "", "fixture: %s speaks" % path)
	assert_eq(_pool_said().size(), 2, "fixture: both pools")
	var min_size := _body.get_combined_minimum_size()
	gut.p("full readout: body min %s" % min_size)
	assert_lt(min_size.x, 891.0)
	assert_lt(min_size.y, 231.0)


# ── 6: a scout shot ─────────────────────────────────────────────────────────

func test_a_scout_shot_disables_both_sockets_and_keeps_the_memory() -> void:
	TestPools.hold(self, _attacker, _FIRE, 3)
	TestPools.hold(self, _attacker, _ICE, 3)
	_pick(_reach(), _FIRE)
	_pick(_stacks(), _ICE)
	var wish := _wish().duplicate(true)
	_take_volleys(1)
	assert_ne(_said("%VolleysLine"), "", "fixture: the readout speaks at a seen target")
	_attacker.stat_board.arrows.add(&"scout", 2)
	_graph.add_edge(_near, _target)
	for n in [_mid, _near]:
		_set_local(n, &"vision_range", 10.0)
		_set_local(n, &"sensor_range", 0.0)
	_set_local(_near, &"sensor_range", 1.0, 1)
	var vision := VisionSystem.new()
	vision.graph = _graph
	vision.viewers = [_attacker]
	add_child_autofree(vision)
	await get_tree().process_frame
	vision._recompute()
	_press(_reach())
	assert_true(_wheel().visible, "fixture: a chooser is open as the target turns")
	_plan.viewer_vision = vision
	_plan.reset()
	_plan.set_target(_target)
	assert_true(_plan.is_scout_shot(), "fixture: the plan sees a scout shot")
	assert_false((_body.get_node("%Readout") as Control).visible, "nothing is said of a load it does not carry")
	assert_false(_wheel().visible, "the open chooser closed with it")
	for s in [_reach(), _stacks()]:
		assert_true(s.disabled, "a scout shot carries no element: disabled")
		assert_eq(s.state, InfusionSocket.State.EMPTY, "and reads empty")
		_press(s)
		assert_false(_wheel().visible, "its click opens nothing")
	assert_eq(_plan.effective_elements().bill(), {} as Dictionary[StringName, int], "the shot carries none")
	assert_eq(_wish(), wish, "the preference is unchanged")
	_plan.viewer_vision = null
	_plan.reset()
	_plan.set_target(_target)
	assert_false(_reach().disabled, "a seen target: live again")
	assert_eq(_carried(), [_FIRE, 1, _ICE, 1], "with the settings it had")
	assert_eq(_reach().line_text(), "1/3")
