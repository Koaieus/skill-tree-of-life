extends GutTest

## The ranged tray's one element socket, the stacks (%StacksSocket), driven
## through the tray as a player drives it — the socket's click opens the wheel,
## the wheel's pick writes the plan and the seat's [VolleyPreference] — and the
## trimmed write every compose makes of what the seat remembers. A volley has
## no reach of its own: the tray holds no socket and no line for one.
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
var _was_tunables: HitGatherTunables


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
	_was_tunables = HitGather.tunables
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


func after_each() -> void:
	HitGather.tunables = _was_tunables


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


## One wheel tick on the stacks socket: up adds a step, down takes one off.
func _scroll(direction: int) -> void:
	_press(_stacks(), MOUSE_BUTTON_WHEEL_UP if direction > 0 else MOUSE_BUTTON_WHEEL_DOWN)


## [param points] of [param id] in the empty stacks socket, as a player puts
## them there: a pick, then a scroll a point.
func _load(id: StringName, points: int) -> void:
	_pick(_stacks(), id)
	for _i in points - 1:
		_scroll(1)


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


## The stacks a point buys an arrow, on a copy of the tunables.
func _knob(stacks_per_point: float) -> void:
	var t := _was_tunables.duplicate() as HitGatherTunables
	t.volley_stacks_per_point = stacks_per_point
	HitGather.tunables = t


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


## The plan's stacks: `[id, points]`.
func _carried() -> Array:
	var e := _plan.elements
	return [e.ride_element, e.ride_points]


## Disarm and arm ranged again, as after a launch: a fresh plan, the same seat.
func _rearm() -> void:
	_ctl.armed_stack.clear_to_root()
	_ctl.arm_attack(BattleSystem.AttackMode.RANGED)
	_plan = _ctl.armed_stack.attack_plan() as RangedAttackPlan
	assert_not_null(_plan, "fixture: ranged armed again")


# ── 1: the one socket ───────────────────────────────────────────────────────

func test_an_armed_tray_holds_one_empty_stacks_socket_and_no_reach() -> void:
	var sockets := _body.find_children("*", "InfusionSocket", true, false)
	assert_eq(sockets.size(), 1, "a volley has no reach: the tray holds one element socket")
	var lines := (_body.get_node("%Readout") as Control).get_children().map(
			func(n: Node) -> String: return String(n.name))
	assert_eq(lines, ["StacksLine", "PoolLines", "PoolNotice", "VolleysLine"],
			"and its readout holds no line for one")
	assert_not_null(_stacks(), "the tray holds a stacks socket")
	if _stacks() == null:
		return
	assert_eq(_stacks().state, InfusionSocket.State.EMPTY, "empty on a fresh seat")
	assert_false(_stacks().disabled, "and live")
	assert_eq(_stacks().index, RIDE, "the stacks are the ride socket of the picker's seam")
	assert_true(InfusionChoices.entries(_plan, SHAPE).is_empty(), "the picker offers a volley no reach")
	assert_eq(_wish(), {}, "a fresh seat remembers no settings")
	assert_eq(_plan.element_bill(), {} as Dictionary[StringName, int], "and the volley carries none")


# ── 2: what the socket offers ───────────────────────────────────────────────

func test_the_stacks_offer_all_three_elements_and_a_clear_once_set() -> void:
	for id in [_FIRE, _ICE, _LIGHTNING]:
		TestPools.hold(self, _attacker, id, 3)
	_press(_stacks())
	assert_true(_wheel().visible, "the stacks socket's click opens the wheel")
	assert_true(_stacks().is_open, "marked open")
	assert_eq(_offered(RIDE), ["fire", "ice", "lightning"], "the stacks take all three")
	assert_eq(_wheel().entry_count(), 3, "the wheel shows exactly those")
	_wheel().picked.emit(_ICE)
	_press(_stacks())
	assert_not_null(_wedge(RIDE, InfusionChoices.CLEAR), "a set socket offers a clear")
	assert_eq(_wheel().entry_count(), 4, "on the wheel too")
	_wheel().picked.emit(InfusionChoices.CLEAR)
	assert_eq(_carried(), [&"", 0], "the clear wedge empties the socket")
	assert_eq(_wish(), {}, "and the remembered setting")


# ── 3: the steps, read back from the plan ───────────────────────────────────

func test_the_stacks_step_a_point_a_scroll_whatever_the_element() -> void:
	TestPools.hold(self, _attacker, _ICE, 3)
	TestPools.hold(self, _attacker, _LIGHTNING, 10)
	_pick(_stacks(), _LIGHTNING)
	for want in [1, 2, 3, 4]:
		if want > 1:
			_scroll(1)
		assert_eq(_carried(), [_LIGHTNING, want], "Lightning stacks step a point a scroll, never a level")
	assert_eq(_stacks().shown_id, _LIGHTNING, "the socket shows its element")
	assert_eq(_stacks().line_text(), "4/10", "and its points over the pool")
	_pick(_stacks(), _ICE)
	assert_eq(_carried(), [_ICE, 1], "another element starts over at one")
	_scroll(1)
	assert_eq(_carried(), [_ICE, 2])
	assert_eq(_stacks().shown_id, _ICE)
	assert_eq(_stacks().line_text(), "2/3")
	assert_eq(_wish(), _plan.elements.to_dict(), "each edit is what the seat remembers")
	assert_eq(_wish(), {"ride": {"id": "ice", "points": 2}}, "the stacks and nothing else")
	assert_eq(_plan.elements.shape_points, 0, "no edit gives the volley a reach")


func test_a_right_click_clears_the_stacks_and_their_memory() -> void:
	TestPools.hold(self, _attacker, _FIRE, 5)
	_pick(_stacks(), _FIRE)
	_press(_stacks(), MOUSE_BUTTON_RIGHT)
	assert_eq(_carried(), [&"", 0], "the stacks are gone")
	assert_eq(_wish(), {}, "and so the seat remembers")
	assert_eq(_stacks().state, InfusionSocket.State.EMPTY)


func test_a_scroll_steps_the_stacks_both_ways_and_the_memory_with_them() -> void:
	TestPools.hold(self, _attacker, _FIRE, 5)
	_load(_FIRE, 2)
	_scroll(1)
	assert_eq(_carried(), [_FIRE, 3])
	assert_eq(_wish(), {"ride": {"id": "fire", "points": 3}}, "remembered")
	_scroll(-1)
	_scroll(-1)
	assert_eq(_carried(), [_FIRE, 1])
	_scroll(-1)
	assert_eq(_carried(), [&"", 0], "the last step down empties it")
	assert_eq(_stacks().state, InfusionSocket.State.EMPTY)
	assert_eq(_wish(), {}, "and the memory's entry is gone")


func test_a_scroll_past_the_pool_changes_neither_the_plan_nor_the_memory() -> void:
	TestPools.hold(self, _attacker, _FIRE, 2)
	_pick(_stacks(), _FIRE)
	_scroll(1)
	assert_eq(_carried(), [_FIRE, 2], "up to all the pool holds")
	var wish := _wish().duplicate(true)
	_scroll(1)
	assert_eq(_carried(), [_FIRE, 2])
	assert_eq(_wish(), wish)


func test_a_flying_volley_takes_no_scroll() -> void:
	TestPools.hold(self, _attacker, _FIRE, 6)
	_load(_FIRE, 2)
	assert_eq(_carried(), [_FIRE, 2], "control: a scroll steps the socket before the launch")
	var wish := _wish().duplicate(true)
	await _fly_volley(func() -> void:
		for direction: int in [1, -1]:
			_scroll(direction)
			assert_eq(_carried(), [_FIRE, 2], "the arrows fly with what they were loaded with")
			assert_eq(_wish(), wish))


func test_a_disabled_stacks_socket_takes_no_scroll() -> void:
	TestPools.hold(self, _attacker, _FIRE, 5)
	_load(_FIRE, 2)
	assert_eq(_carried(), [_FIRE, 2], "control: a scroll steps the live socket")
	var wish := _wish().duplicate(true)
	_stacks().disabled = true
	_scroll(1)
	assert_eq(_carried(), [_FIRE, 2])
	assert_eq(_wish(), wish)


func test_a_waiting_setting_takes_no_scroll() -> void:
	TestPools.hold(self, _attacker, _FIRE, 3)
	_load(_FIRE, 2)
	assert_eq(_carried(), [_FIRE, 2], "control: a scroll steps the forged socket")
	var wish := _wish().duplicate(true)
	ElementPool.pay(_attacker, {&"fire": 3} as Dictionary[StringName, int])
	assert_true(_stacks().is_remembered(), "fixture: the setting only waits")
	for direction: int in [1, -1]:
		_scroll(direction)
		assert_eq(_carried(), [&"", 0])
		assert_eq(_wish(), wish)


# ── 4: a pick the pools cannot pay ──────────────────────────────────────────

func test_a_pick_the_pool_cannot_pay_is_refused() -> void:
	TestPools.hold(self, _attacker, _FIRE, 2)
	_load(_FIRE, 2)
	var carried := _carried()
	var wish := _wish().duplicate(true)
	_press(_stacks())
	var wedge := _wedge(RIDE, _ICE)
	assert_false(wedge.is_pickable(), "the Ice pool is empty: its wedge is greyed")
	assert_eq(wedge.disabled_reason, "no %s left" % _noun(_ICE), "and says why, as the cast's does")
	_wheel().picked.emit(_ICE)
	assert_eq(_carried(), carried, "the plan is as it was")
	_scroll(1)
	assert_eq(_carried(), carried, "nor is a third Fire point taken of a pool of two")
	assert_eq(_wish(), wish, "and the preference is as it was")


# ── 5: the memory and the trim ──────────────────────────────────────────────

func test_the_stacks_come_back_on_the_next_arm_trimmed_to_what_the_pool_holds() -> void:
	TestPools.hold(self, _attacker, _LIGHTNING, 10)
	_load(_LIGHTNING, 3)
	assert_eq(_carried(), [_LIGHTNING, 3], "fixture: three stacks")
	var wish := _wish().duplicate(true)
	_rearm()
	assert_eq(_carried(), [_LIGHTNING, 3], "arming again carries the same setting")
	assert_eq(_stacks().line_text(), "3/10", "and shows it")
	TestPools.hold(self, _attacker, _LIGHTNING, 2)
	_rearm()
	assert_eq(_carried(), [_LIGHTNING, 2], "a short pool: the stacks fall to the points it can pay")
	assert_true(ElementPool.can_pay(_attacker, _plan.element_bill()), "the trimmed volley is payable")
	TestPools.hold(self, _attacker, _LIGHTNING, 0)
	_rearm()
	assert_eq(_carried(), [&"", 0], "an empty pool carries nothing")
	assert_eq(_stacks().state, InfusionSocket.State.EMPTY)
	assert_eq(_wish(), wish, "no trim rewrote what was picked")
	TestPools.hold(self, _attacker, _LIGHTNING, 10)
	_rearm()
	assert_eq(_carried(), [_LIGHTNING, 3], "whole again once the pool can pay")


## Nothing writes a reach into the seat's memory, and one found there is not
## the volley's to carry: it takes no point from the stacks either.
func test_a_reach_in_the_seats_memory_is_never_carried() -> void:
	TestPools.hold(self, _attacker, _FIRE, 3)
	_wish()["shape"] = {"id": "fire", "points": 2}
	_wish()["ride"] = {"id": "fire", "points": 3}
	_rearm()
	assert_eq(_plan.elements.shape_points, 0, "the volley carries no reach")
	assert_eq(_carried(), [_FIRE, 3], "and the stacks take the whole pool")
	assert_eq(_plan.element_bill(), {&"fire": 3} as Dictionary[StringName, int], "the bill is the stacks'")
	assert_null(_trim(RIDE), "nothing is cut short")


func test_a_setting_the_pool_cannot_pay_shows_dimmed_with_its_reason() -> void:
	TestPools.hold(self, _attacker, _FIRE, 3)
	_load(_FIRE, 3)
	assert_false(_stacks().is_remembered(), "loaded: nothing is waiting")
	ElementPool.pay(_attacker, {&"fire": 3} as Dictionary[StringName, int])
	assert_eq(_carried(), [&"", 0], "the volley carries none of it")
	assert_eq(_stacks().state, InfusionSocket.State.EMPTY, "the socket is empty")
	assert_true(_stacks().is_remembered(), "and says a setting waits behind it")
	assert_eq(_stacks().shown_id, _FIRE)
	var trim := _trim(RIDE)
	assert_eq([trim.carried, trim.wished, trim.held], [0, 3, 0], "three wanted, none held")
	assert_eq(_stacks().line_text(), trim.line(), "in the cast's words")
	assert_string_contains(_stacks().tooltip_text, trim.sentence())
	assert_string_contains(_stacks().tooltip_text, "right-click")


func test_a_right_click_forgets_a_setting_the_pool_cannot_pay_for_good() -> void:
	TestPools.hold(self, _attacker, _FIRE, 3)
	_pick(_stacks(), _FIRE)
	ElementPool.pay(_attacker, {&"fire": 3} as Dictionary[StringName, int])
	assert_eq(_carried(), [&"", 0], "fixture: the stacks are not payable")
	assert_true(_stacks().is_remembered(), "fixture: they wait")
	_press(_stacks(), MOUSE_BUTTON_RIGHT)
	assert_eq(_wish(), {}, "the stacks are forgotten")
	assert_false(_stacks().is_remembered(), "the socket is plainly empty")
	assert_eq(_stacks().line_text(), "")
	ElementPool.fill(_attacker)
	assert_eq(_carried(), [&"", 0], "a full pool loads no stacks")
	_rearm()
	assert_eq(_carried(), [&"", 0], "nor does the next arm")


## No action point, arrow or plan edit moves here: the pools alone repaint. The
## wheel draws a wedge against the largest one, so Lightning holds the scale.
func test_a_pool_change_alone_repaints_the_socket_and_an_open_wheel() -> void:
	TestPools.hold(self, _attacker, _FIRE, 3)
	_load(_FIRE, 3)
	TestPools.hold(self, _attacker, _LIGHTNING, 3)
	_press(_stacks())
	var wedge := InfusionChoices.entries(_plan, RIDE).map(
			func(e: AspectWheelEntry) -> StringName: return e.id).find(_FIRE)
	assert_ne(wedge, -1, "fixture: the wheel offers Fire")
	var drawn := _wheel().fill_radius(wedge)
	ElementPool.pay(_attacker, {&"fire": 2} as Dictionary[StringName, int])
	var trim := _trim(RIDE)
	assert_eq([trim.carried, trim.wished, trim.held], [1, 3, 1], "trimmed to what the pool holds now")
	assert_eq(_stacks().line_text(), trim.line(), "and says so")
	assert_true(_wheel().visible, "the wheel stays open")
	assert_lt(_wheel().fill_radius(wedge), drawn, "and its Fire wedge shrinks with the pool")
	_body.teardown()
	ElementPool.fill(_attacker)
	assert_eq(_carried(), [_FIRE, 1], "a torn-down tray watches nothing")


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
func test_a_restored_pool_alone_brings_the_stacks_back() -> void:
	TestPools.hold(self, _attacker, _FIRE, 3)
	_load(_FIRE, 3)
	var pool_id := ElementRoster.shared().by_id(_FIRE).pool.id
	var saved: Dictionary = _attacker.stat_board.get_stat(pool_id).to_dict()
	ElementPool.pay(_attacker, {&"fire": 2} as Dictionary[StringName, int])
	assert_eq(_carried(), [_FIRE, 1], "fixture: trimmed to the short pool")
	assert_not_null(_trim(RIDE), "fixture: the rest waits")
	_attacker.stat_board.read_dict({String(pool_id): saved})
	assert_eq(_carried(), [_FIRE, 3], "the stacks whole")
	assert_eq(_stacks().line_text(), "3/3")
	assert_null(_trim(RIDE), "and nothing waits")


## A volley in flight has paid its bill: the pool it left is no reason to cut
## the stacks the arrows are flying with.
func test_a_flying_volley_keeps_its_stacks() -> void:
	TestPools.hold(self, _attacker, _FIRE, 4)
	_load(_FIRE, 3)
	var wish := _wish().duplicate(true)
	await _fly_volley(func() -> void:
		assert_eq(ElementPool.held(_attacker, _FIRE), 1, "fixture: the stacks are paid")
		_attacker.stat_board.arrows.take(&"arrow", 1)
		assert_eq(_carried(), [_FIRE, 3], "the refresh a draining bin makes trims nothing mid-flight")
		assert_eq(_stacks().line_text(), "3/4", "and the socket holds what it showed"))
	assert_eq(_carried(), [_FIRE, 1], "control back: trimmed to the paid pool")
	assert_eq(_wish(), wish, "the preference whole throughout")


## The arrows fly with what they were loaded with: a socket that takes no edit
## then neither offers one nor answers a click.
func test_a_flying_volleys_socket_says_why_it_takes_no_click() -> void:
	TestPools.hold(self, _attacker, _FIRE, 4)
	_pick(_stacks(), _FIRE)
	var wish := _wish().duplicate(true)
	assert_string_contains(_stacks().tooltip_text, "Scroll to step", "fixture: an idle filled socket offers a click")
	await _fly_volley(func() -> void:
		var s := _stacks()
		assert_false(s.tooltip_text.to_lower().contains("click"), "offers none: '%s'" % s.tooltip_text)
		assert_string_contains(s.tooltip_text, "stacks", "and says why")
		assert_false(s.tooltip_text.to_lower().contains("reach"), "naming no reach: '%s'" % s.tooltip_text)
		_press(s)
		assert_false(_wheel().visible, "a click opens nothing")
		_press(s, MOUSE_BUTTON_RIGHT)
		assert_eq(_carried(), [_FIRE, 1], "nor does a right-click empty it"))
	assert_eq(_wish(), wish, "the memory is as it was")
	assert_string_contains(_stacks().tooltip_text, "Scroll to step", "control back: the offer is too")


## Off turn with the plan still held (a resync took the turn away) the offer is
## true: the edit is the seat's own until launch, so it is taken and shown.
func test_off_turn_a_held_plans_socket_takes_the_click_it_offers() -> void:
	TestPools.hold(self, _attacker, _FIRE, 3)
	_tm.adopt_turn(null, _tm.turns_taken)
	_ctl.player_can_act_changed.emit(false)
	assert_false(_ctl.can_player_act(), "fixture: not the player's turn")
	assert_string_contains(_stacks().tooltip_text, "Click")
	_pick(_stacks(), _FIRE)
	assert_eq(_stacks().line_text(), "1/3", "taken and shown")
	assert_eq(_wish(), {"ride": {"id": "fire", "points": 1}}, "and remembered")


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
	_load(_FIRE, 2)
	assert_eq(_said("%StacksLine"), _stacks_text(_FIRE, 2, 5, 10))
	_body.set_n(3)
	assert_eq(_said("%StacksLine"), _stacks_text(_FIRE, 2, 3, 6), "the same repaint")
	_plan.reset()
	assert_eq(_said("%StacksLine"), "", "no arrow composed, no stacks to count")


func test_the_pool_lines_are_the_plans_and_go_while_it_flies() -> void:
	TestPools.hold(self, _attacker, _FIRE, 8)
	_pick(_stacks(), _FIRE)
	assert_eq(_pool_said().size(), 1, "one an element drawn on")
	assert_eq(_pool_said(), _bill_said())
	var stacks := _said("%StacksLine")
	assert_ne(stacks, "", "fixture: the stacks speak")
	await _fly_volley(func() -> void:
		_attacker.stat_board.arrows.take(&"arrow", 1)
		assert_eq(_pool_said(), [] as Array[String], "paid: nothing is held back")
		assert_eq(_said("%StacksLine"), stacks, "the arrows still fly with their stacks"))


func test_the_notice_names_a_trimmed_setting_until_the_pool_pays_it() -> void:
	TestPools.hold(self, _attacker, _LIGHTNING, 6)
	_load(_LIGHTNING, 3)
	var wish := _wish().duplicate(true)
	assert_eq(_said("%PoolNotice"), "", "whole: nothing waits")
	TestPools.hold(self, _attacker, _LIGHTNING, 1)
	var trim := _trim(RIDE)
	assert_eq([trim.carried, trim.wished], [1, 3], "fixture: three wanted, one paid")
	assert_eq(_said("%PoolNotice"), ReadoutLines.pool_notice_text([trim] as Array[InfusionSocket.Trim]))
	assert_eq(_stacks().line_text(), trim.line(), "the socket says it too")
	assert_eq(_wish(), wish)
	TestPools.hold(self, _attacker, _LIGHTNING, 6)
	assert_eq(_said("%PoolNotice"), "", "refilled: gone")
	assert_eq(_stacks().line_text(), "3/6")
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
	TestPools.hold(self, _attacker, _FIRE, 3)
	_load(_FIRE, 3)
	TestPools.hold(self, _attacker, _FIRE, 1)
	_take_volleys(1)
	_body.size = Vector2(930.0, _body.get_combined_minimum_size().y)
	for _i in 3:
		await get_tree().process_frame
	for path in ["%StacksLine", "%PoolNotice", "%VolleysLine"]:
		assert_ne(_said(path), "", "fixture: %s speaks" % path)
	assert_eq(_pool_said().size(), 1, "fixture: the stacks' pool")
	var min_size := _body.get_combined_minimum_size()
	gut.p("full readout: body min %s" % min_size)
	assert_lt(min_size.x, 891.0)
	assert_lt(min_size.y, 231.0)


func test_points_too_few_to_plant_a_stack_say_so() -> void:
	_knob(0.5)
	TestPools.hold(self, _attacker, _ICE, 3)
	_pick(_stacks(), _ICE)
	assert_eq(_carried(), [_ICE, 1], "fixture: one point, half a stack")
	assert_null(ReadoutLines.volley_stacks(_plan), "no arrow plants a stack")
	var status := ElementRoster.shared().by_id(_ICE).terrain.identity.noun
	assert_eq(_said("%StacksLine"), RangedBody.TOO_FEW_LINE % status)
	assert_eq(_pool_said(), _bill_said(), "the point is billed all the same")
	assert_false(_pool_said().is_empty())
	_scroll(1)
	assert_eq(_said("%StacksLine"), _stacks_text(_ICE, 1, _plan.n(), _plan.n()), "two points plant one")


# ── 6: a scout shot ─────────────────────────────────────────────────────────

func test_a_scout_shot_disables_the_stacks_socket_and_keeps_the_memory() -> void:
	TestPools.hold(self, _attacker, _ICE, 3)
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
	_press(_stacks())
	assert_true(_wheel().visible, "fixture: a chooser is open as the target turns")
	_plan.viewer_vision = vision
	_plan.reset()
	_plan.set_target(_target)
	assert_true(_plan.is_scout_shot(), "fixture: the plan sees a scout shot")
	assert_false((_body.get_node("%Readout") as Control).visible, "nothing is said of a load it does not carry")
	assert_false(_wheel().visible, "the open chooser closed with it")
	assert_true(_stacks().disabled, "a scout shot carries no element: disabled")
	assert_eq(_stacks().state, InfusionSocket.State.EMPTY, "and reads empty")
	_press(_stacks())
	assert_false(_wheel().visible, "its click opens nothing")
	assert_eq(_plan.effective_elements().bill(), {} as Dictionary[StringName, int], "the shot carries none")
	_knob(0.5)
	assert_null(ReadoutLines.volley_too_few(_plan), "nor is it said to carry too few points")
	HitGather.tunables = _was_tunables
	assert_eq(_wish(), wish, "the preference is unchanged")
	_plan.viewer_vision = null
	_plan.reset()
	_plan.set_target(_target)
	assert_false(_stacks().disabled, "a seen target: live again")
	assert_eq(_carried(), [_ICE, 1], "with the setting it had")
	assert_eq(_stacks().line_text(), "1/3")
