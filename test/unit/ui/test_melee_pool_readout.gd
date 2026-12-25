extends GutTest

## The melee tray's reach socket (%ReachSocket), driven as a player drives it —
## a socket click opens the wheel, a wheel pick writes the plan — and its pool
## readout: per element the armed swing draws on, the
## points it holds back (reach plus addons) and what the pool keeps; the reason
## an unpayable blade is refused; and an element addon card's price in pool
## points. Driven through the plan's own verbs and the real launch.
##
## Board (all the attacker's, core = Pivot): Pivot – B1 =G1= B2 – B3, so a G1
## fuse strands B2 and B3.

const _CATALOG := preload("res://attack/melee/temp_upgrade_catalog.tres")
const _MELEE_BODY := preload("res://ui/hud/command_tray/bodies/melee_body.tscn")
const _HEAT := preload("res://skill_node/addons/defs/heat_addon.tscn")
const _MAX_TRAY_WIDTH := 890.0
const _SPACING := 150.0

var _bs: BattleSystem
var _ctl: PlayerInputController
var _attacker: Entity
var _pivot: SkillNode
var _members: Array[SkillNode] = []
var _gate: Gate
var _body: MeleeBody


func before_each() -> void:
	var world := TestWorld.create(self)
	var graph := world.graph
	var tm: TurnManager = autofree(TurnManager.new())
	add_child(tm)
	var alloc := world.allocator_with_turns(tm)
	_bs = autofree(BattleSystem.new())
	FastPresentation.on_battle_system(_bs)
	_bs.temp_upgrade_catalog = _CATALOG
	_bs.spell_catalog = TestSpells.CATALOG
	_bs.graph = graph
	_bs.allocation_system = alloc
	_bs.turn_manager = tm
	_bs.instant_mutation = true
	add_child(_bs)

	_attacker = world.add_entity("Player")
	_attacker.turns_taken = 1
	_attacker.stat_board.blade_size.base_value = 8.0
	_attacker.stat_board.action_points.base_value = 4.0
	_attacker.stat_board.action_points.current = 4.0
	tm.start_turn(_attacker)

	_pivot = world.add_node(&"Pivot", Vector2.ZERO)
	_members = []
	for i in 3:
		_members.append(world.add_node(StringName("B%d" % (i + 1)),
				Vector2(_SPACING * (i + 1), 0.0)))
	graph.add_edge(_pivot, _members[0])
	_gate = graph.add_gate(_members[0], _members[1], true)
	graph.add_edge(_members[1], _members[2])
	await get_tree().process_frame
	await get_tree().physics_frame
	alloc.force_allocate(_attacker, _pivot)
	for m in _members:
		alloc.force_allocate(_attacker, m)
	_attacker.core_location = _pivot

	_ctl = PlayerInputController.new()
	_ctl.graph = graph
	_ctl.allocation_system = alloc
	_ctl.battle_system = _bs
	_ctl.turn_manager = tm
	_ctl.player = _attacker
	add_child_autofree(_ctl)

	_ctl.arm_attack(BattleSystem.AttackMode.MELEE)
	_body = _MELEE_BODY.instantiate() as MeleeBody
	add_child_autofree(_body)
	_body.bind(_attacker, _bs, _ctl)
	_ctl.temp_quickbar().swap(0, _HEAT)


## Make the attacker's [param element] pool hold exactly [param points].
func _fund(element: StringName, points: int) -> void:
	var pool := _attacker.stat_board.get_stat(
			StatRegistry.facet_def(element, StatDef.Role.POOL).id) as PoolStat
	pool.deplete(pool.current)
	pool.replenish(float(points))
	assert_eq(ElementPool.held(_attacker, element), points, "fixture: %s points" % element)


func _plan() -> MeleeAttackPlan:
	return _ctl.armed_stack.attack_plan() as MeleeAttackPlan


## The whole chain picked by clicks: a card arms only once the blade level is up.
func _blade() -> MeleeAttackPlan:
	_ctl.route_left_click(_pivot)
	for m in _members:
		_ctl.route_left_click(m)
	var plan := _plan()
	assert_eq(plan.blade_nodes.size(), 3, "fixture: the whole chain is the blade")
	return plan


## The tray's pool lines as printed; empty while the strip is hidden.
func _lines() -> Array[String]:
	var out: Array[String] = []
	var box := _body.get_node_or_null(^"%PoolLines") as Control
	assert_not_null(box, "melee_body.tscn carries %PoolLines")
	if box == null or not box.visible:
		return out
	for child in box.get_children():
		out.append((child as CrucibleReadoutLine).main_text())
	return out


## The refusal shown, "" while hidden.
func _reason() -> String:
	var label := _body.get_node_or_null(^"%Reason") as Label
	assert_not_null(label, "melee_body.tscn carries %Reason")
	return label.text if label != null and label.visible else ""


func _heat_card() -> TempUpgradeButton:
	var card := _body.get_node(^"%Quickbar").get_child(0) as TempUpgradeButton
	assert_not_null(card, "fixture: Heat is on slot 1")
	return card


func _socket() -> InfusionSocket:
	return _body.get_node_or_null(^"%ReachSocket") as InfusionSocket


func _wheel() -> AspectWheel:
	return _body.get_node_or_null(^"%ElementWheel") as AspectWheel


## False, on an assert, when the tray carries no socket or wheel.
func _has_socket() -> bool:
	assert_not_null(_socket(), "melee_body.tscn carries %ReachSocket")
	assert_not_null(_wheel(), "melee_body.tscn carries %ElementWheel")
	return _socket() != null and _wheel() != null


func _press(button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	_socket()._gui_input(ev)


func _pick(id: StringName) -> void:
	_press()
	assert_true(_wheel().visible, "the socket's click opens the wheel")
	_wheel().picked.emit(id)
	assert_false(_wheel().visible, "a pick closes the wheel")


## One wheel tick on the reach socket: up adds a step, down takes one off.
func _scroll(direction: int) -> void:
	_press(MOUSE_BUTTON_WHEEL_UP if direction > 0 else MOUSE_BUTTON_WHEEL_DOWN)


## The reach on the plan, as `[element, points]`.
func _reach() -> Array:
	return [_plan().elements.shape_element, _plan().elements.shape_points]


## Set the reach as a player does: a pick, then scrolls up to [param points].
func _set_by_socket(id: StringName, points: int) -> void:
	_pick(id)
	for _i in points:
		if _plan().elements.shape_points >= points:
			break
		_scroll(1)
	assert_eq(_reach(), [id, points], "fixture: the socket set the reach")


## What the seat remembers of the reach.
func _wish() -> Dictionary:
	return _ctl.armed_stack.memory_for(_attacker).melee.fields


func _shape_wish(id: StringName, points: int) -> Dictionary:
	var fields := ElementFields.new()
	fields.set_shape(id, points)
	return fields.to_dict()


func _drop_pivot() -> void:
	_ctl.armed_stack.pop(_ctl.armed_stack.find(BladeMode))
	assert_null(_plan().source, "fixture: the pivot is gone")


## A new blade's pivot, armed again when a launch disarmed the mode.
func _new_pivot() -> void:
	if _plan() == null:
		_ctl.arm_attack(BattleSystem.AttackMode.MELEE)
	_ctl.route_left_click(_pivot)
	assert_eq(_plan().source, _pivot, "fixture: a new blade is begun")


# ── The prompt ───────────────────────────────────────────────────────────────

func _prompt(body: MeleeBody) -> String:
	return (body.get_node(^"%Hint") as Label).text


func test_the_prompt_follows_the_pivot() -> void:
	assert_eq(_prompt(_body), MeleeBody.PROMPT_NO_PIVOT, "no pivot yet")
	_ctl.route_left_click(_pivot)
	assert_eq(_plan().source, _pivot, "fixture: the click set the pivot")
	assert_eq(_prompt(_body), MeleeBody.PROMPT_PIVOT % _plan().max_blades(), "a pivot set")
	assert_true(_ctl.pop_armed_level(), "fixture: the right-click's pop is taken")
	assert_null(_plan().source, "fixture: the pop dropped the pivot")
	assert_eq(_prompt(_body), MeleeBody.PROMPT_NO_PIVOT, "the pivot dropped")


func test_the_scene_authors_the_no_pivot_prompt() -> void:
	var unbound := _MELEE_BODY.instantiate() as MeleeBody
	autoqfree(unbound)
	assert_eq(_prompt(unbound), MeleeBody.PROMPT_NO_PIVOT)


# ── The reach socket ─────────────────────────────────────────────────────────

func test_the_socket_waits_for_a_pivot_then_stands_empty() -> void:
	if not _has_socket():
		return
	_fund(&"fire", 3)
	assert_true(_socket().disabled, "no pivot: off, as the addon cards are")
	assert_eq(_heat_card().state, TempUpgradeButton.State.UNAFFORDABLE)
	_press()
	assert_false(_wheel().visible, "and a click opens nothing")
	_ctl.route_left_click(_pivot)
	assert_false(_socket().disabled, "a pivot switches it on")
	assert_eq(_socket().state, InfusionSocket.State.EMPTY)


func test_the_wheel_offers_fire_and_lightning_and_no_ice() -> void:
	if not _has_socket():
		return
	for id: StringName in [&"fire", &"ice", &"lightning"]:
		_fund(id, 3)
	_blade()
	var ids := InfusionChoices.entries(_plan(), InfusionChoices.SHAPE_SOCKET).map(
			func(e: AspectWheelEntry) -> StringName: return e.id)
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	assert_eq(ids, [&"fire", &"lightning"])
	assert_null(InfusionChoices.field_of(_plan(), InfusionChoices.RIDE_SOCKET),
			"a swing carries no stacks")


func test_fire_steps_a_point_and_lightning_a_level() -> void:
	if not _has_socket():
		return
	_fund(&"fire", 5)
	_fund(&"lightning", 10)
	_blade()
	_pick(&"fire")
	for points in [1, 2, 3]:
		if points > 1:
			_scroll(1)
		assert_eq(_reach(), [&"fire", points])
		assert_eq(_socket().line_text(), "%d/5" % points)
	assert_eq(_lines(), ["Fire: 3 points held back, 2 left in the pool"] as Array[String])
	_pick(&"lightning")
	for points in [1, 3, 6, 10]:
		if points > 1:
			_scroll(1)
		assert_eq(_reach(), [&"lightning", points])
		assert_eq(_socket().shown_id, &"lightning")
		assert_eq(_socket().line_text(), "%d/10" % points)
	_press(MOUSE_BUTTON_RIGHT)
	assert_eq(_plan().elements.shape_points, 0, "a right-click empties it")
	assert_eq(_socket().state, InfusionSocket.State.EMPTY)


func test_a_step_past_what_the_addons_leave_is_refused_out_loud() -> void:
	if not _has_socket():
		return
	_fund(&"fire", 2)
	_fund(&"lightning", 2)
	var plan := _blade()
	assert_true(plan.toggle_temp_upgrade(_members[0], _HEAT), "fixture: Heat goes on")
	watch_signals(Events)
	_pick(&"fire")
	assert_eq(_socket().line_text(), "1/1", "the socket reads what Heat leaves")
	assert_signal_not_emitted(Events, "node_action_denied")
	_scroll(1)
	assert_eq(_reach(), [&"fire", 1], "Heat holds the other point")
	assert_eq(_socket().line_text(), "1/1")
	assert_signal_emitted_with_parameters(Events, "node_action_denied",
			[_pivot, "temp_upgrade_denied_pool"])
	assert_signal_emit_count(Events, "node_action_denied", 1)
	_pick(&"lightning")
	_scroll(1)
	assert_eq(_reach(), [&"lightning", 1], "level 2 costs 3 of a pool of 2")
	assert_signal_emit_count(Events, "node_action_denied", 2)
	_pick(InfusionChoices.CLEAR)
	assert_eq(_plan().elements.shape_points, 0)
	assert_signal_emit_count(Events, "node_action_denied", 2, "a clear is no refusal")


func test_a_scroll_down_takes_a_lightning_reach_down_its_ladder() -> void:
	if not _has_socket():
		return
	_fund(&"lightning", 10)
	_blade()
	_set_by_socket(&"lightning", 10)
	for want: Array in [[&"lightning", 6], [&"lightning", 3], [&"lightning", 1], [&"", 0]]:
		_scroll(-1)
		assert_eq(_reach(), want)
	assert_eq(_socket().state, InfusionSocket.State.EMPTY)


func test_only_a_refused_step_up_is_said_out_loud() -> void:
	if not _has_socket():
		return
	_fund(&"fire", 3)
	_blade()
	watch_signals(Events)
	_pick(&"fire")
	_scroll(1)
	_scroll(1)
	assert_eq(_reach(), [&"fire", 3], "up to what the pool holds")
	assert_signal_not_emitted(Events, "node_action_denied")
	_scroll(1)
	assert_eq(_reach(), [&"fire", 3])
	assert_signal_emit_count(Events, "node_action_denied", 1)
	assert_signal_emitted_with_parameters(Events, "node_action_denied",
			[_pivot, "temp_upgrade_denied_pool"])
	_pick(&"fire")
	assert_eq(_reach(), [&"fire", 3], "a pick of the element in the socket moves nothing")
	assert_signal_emit_count(Events, "node_action_denied", 1, "and is no refusal")
	_press(MOUSE_BUTTON_RIGHT)
	for direction: int in [1, -1]:
		_scroll(direction)
		assert_eq(_reach(), [&"", 0], "an empty socket takes no step")
	assert_signal_emit_count(Events, "node_action_denied", 1, "nor says anything")


func test_off_turn_a_scroll_changes_nothing() -> void:
	if not _has_socket():
		return
	_fund(&"fire", 5)
	_blade()
	_pick(&"fire")
	_scroll(1)
	assert_eq(_reach(), [&"fire", 2], "control: on the player's turn it steps")
	var tm := _bs.turn_manager
	tm.adopt_turn(null, tm.turns_taken)
	_ctl.player_can_act_changed.emit(false)
	assert_false(_ctl.can_player_act(), "fixture: not the player's turn")
	for direction: int in [1, -1]:
		_scroll(direction)
		assert_eq(_reach(), [&"fire", 2])


func test_a_reset_and_a_cleared_pivot_drop_the_reach_and_the_wheel() -> void:
	if not _has_socket():
		return
	_fund(&"fire", 2)
	for clear: Callable in [
			func() -> void: _ctl.armed_stack.reset_plan(),
			func() -> void: _ctl.armed_stack.pop(_ctl.armed_stack.find(BladeMode))]:
		_blade()
		_pick(&"fire")
		assert_eq(_reach(), [&"fire", 1], "fixture: the pick wrote a reach")
		_press()
		assert_true(_wheel().visible, "fixture: the wheel is open")
		clear.call()
		assert_null(_plan().source, "fixture: the pivot is gone")
		assert_eq(_plan().elements.shape_points, 0)
		assert_true(_socket().disabled)
		assert_false(_wheel().visible)


func test_the_wheel_takes_the_node_menus_place_and_keeps_the_cursor_badge() -> void:
	if not _has_socket():
		return
	_fund(&"fire", 2)
	_blade()
	var badge := _ctl.get_armed_icon()
	_ctl.route_left_click(_members[0])
	assert_not_null(_ctl.armed_stack.find(BladeNodeMenuMode), "fixture: the menu is open")
	_press()
	assert_true(_wheel().visible)
	assert_null(_ctl.armed_stack.find(BladeNodeMenuMode), "never two choosers at once")
	assert_eq(_ctl.get_armed_icon(), badge, "the blade's badge stays")


func test_off_turn_the_reach_stays_shown_but_takes_no_edit() -> void:
	if not _has_socket():
		return
	_fund(&"fire", 3)
	_blade()
	_pick(&"fire")
	_press()
	assert_true(_wheel().visible, "fixture: the wheel is open")
	# Handed over rather than ended: with one entity, end_turn() ticks back to it.
	var tm := _bs.turn_manager
	tm.adopt_turn(null, tm.turns_taken)
	_ctl.player_can_act_changed.emit(false)
	assert_false(_ctl.can_player_act(), "fixture: not the player's turn")
	assert_false(_wheel().visible, "an open wheel closes")
	assert_eq(_socket().line_text(), "1/3", "the reach stays shown")
	_press()
	assert_false(_wheel().visible, "a click opens nothing")
	_press(MOUSE_BUTTON_RIGHT)
	assert_eq(_reach(), [&"fire", 1], "nor empties it")
	assert_false(_socket().tooltip_text.contains("click"),
			"so it offers none: '%s'" % _socket().tooltip_text)
	assert_ne(_socket().tooltip_text, "", "and says why")
	_wish().clear()
	_plan().clear_reach()
	assert_eq(_socket().state, InfusionSocket.State.EMPTY, "fixture: the socket is empty")
	assert_false(_socket().tooltip_text.contains("Click"),
			"an empty socket offers none either: '%s'" % _socket().tooltip_text)
	tm.start_turn(_attacker)
	_ctl.player_can_act_changed.emit(true)
	if _plan() == null or _plan().source == null:
		_ctl.arm_attack(BattleSystem.AttackMode.MELEE)
		_ctl.route_left_click(_pivot)
	assert_string_contains(_socket().tooltip_text, "Click", "the turn's return brings the offer back")


## A tray that grows or slides under an open wheel takes the wheel along. The
## second move is the one a one-shot notification would miss.
func test_an_open_wheel_follows_its_socket() -> void:
	if not _has_socket():
		return
	_fund(&"fire", 3)
	_blade()
	_body.position = Vector2(100.0, 300.0)
	_press()
	assert_true(_wheel().visible, "fixture: the wheel is open")
	for y: float in [280.0, 250.0]:
		var before := _wheel().global_position - _socket().global_position
		_body.position.y = y
		_socket().force_update_transform()
		assert_almost_eq(_wheel().global_position - _socket().global_position, before,
				Vector2.ONE * 0.5, "the wheel moved with the tray to y %d" % int(y))


func test_the_turn_start_income_is_in_the_tray_the_moment_the_turn_opens() -> void:
	if not _has_socket():
		return
	_fund(&"fire", 1)
	_blade()
	_pick(&"fire")
	var tm := _bs.turn_manager
	tm.adopt_turn(null, tm.turns_taken)
	tm.start_turn(_attacker)
	var held := ElementPool.held(_attacker, &"fire")
	assert_gt(held, 1, "fixture: the turn's upkeep banked fire")
	assert_eq(_reach(), [&"fire", 1], "fixture: the blade stands")
	assert_eq(_socket().line_text(), "1/%d" % held)
	assert_eq(_lines(), ["Fire: 1 point held back, %d left in the pool" % (held - 1)] as Array[String])


# ── The readout ──────────────────────────────────────────────────────────────

func test_a_swing_that_draws_on_no_pool_shows_no_line() -> void:
	_fund(&"fire", 3)
	_blade()
	assert_eq(_lines(), [] as Array[String])


func test_the_lines_follow_a_reach_an_addon_and_a_reset_without_a_frame() -> void:
	_fund(&"fire", 5)
	_fund(&"lightning", 3)
	var plan := _blade()
	_pick(&"fire")
	_scroll(1)
	assert_eq(_lines(), ["Fire: 2 points held back, 3 left in the pool"] as Array[String],
			"a reach pick")
	assert_true(plan.toggle_temp_upgrade(_members[0], _HEAT), "fixture: Heat goes on")
	assert_eq(_lines(), ["Fire: 3 points held back, 2 left in the pool"] as Array[String],
			"an addon adds to the reach's points")
	_pick(&"lightning")
	assert_eq(_lines().size(), 2, "one line per element drawn on")
	assert_has(_lines(), "Lightning: 1 point held back, 2 left in the pool")
	assert_has(_lines(), "Fire: 1 point held back, 4 left in the pool")
	plan.toggle_temp_upgrade(_members[0], _HEAT)
	assert_eq(_lines().size(), 1, "the refund gives the Fire point back")
	plan.reset()
	assert_eq(_lines(), [] as Array[String], "a reset")


func test_an_unpayable_addon_says_why_the_blade_is_gone() -> void:
	_fund(&"fire", 1)
	var plan := _blade()
	assert_true(plan.toggle_temp_upgrade(_members[0], _HEAT), "fixture: Heat goes on")
	assert_eq(_reason(), "", "a payable blade says nothing")
	_fund(&"fire", 0)
	assert_eq(_lines(), ["Fire: 1 point held back, 1 short"] as Array[String])
	assert_eq(_reason(), "\n".join(plan.validate()), "the plan's own reason, verbatim")
	assert_ne(_reason(), "")
	_fund(&"fire", 1)
	assert_eq(_reason(), "", "payable again")


## No action point or plan edit moves here: the pool alone repaints. The wheel
## draws a wedge against the largest one, so Lightning holds the scale.
func test_a_pool_change_alone_repaints_the_tray_and_trims_the_reach() -> void:
	_fund(&"fire", 3)
	var plan := _blade()
	_set_by_socket(&"fire", 3)
	assert_eq(_socket().line_text(), "3/3", "fixture: the reach is payable")
	_fund(&"lightning", 3)
	_press()
	assert_true(_wheel().visible, "fixture: the wheel is open")
	var wedge := InfusionChoices.entries(plan, InfusionChoices.SHAPE_SOCKET).map(
			func(e: AspectWheelEntry) -> StringName: return e.id).find(&"fire")
	var drawn := _wheel().fill_radius(wedge)
	ElementPool.pay(_attacker, {&"fire": 2} as Dictionary[StringName, int])
	assert_eq(_reach(), [&"fire", 1], "the reach falls to what the pool pays")
	assert_eq(_socket().line_text(), "1 of 3 · 1 banked", "and the socket says so")
	assert_eq(_lines(), ["Fire: 1 point held back, 0 left in the pool"] as Array[String])
	assert_eq(_reason(), "", "so nothing is refused")
	assert_lt(_wheel().fill_radius(wedge), drawn, "the open wheel's Fire wedge shrinks with the pool")


func test_a_plan_with_no_blade_yet_gives_no_reason() -> void:
	_fund(&"fire", 0)
	assert_true(_plan().set_pivot(_pivot), "fixture: the pivot is taken")
	assert_false(_plan().is_valid(), "fixture: the plan has errors to keep quiet about")
	assert_eq(_reason(), "", "the hint already says what to pick")


func test_the_tray_stays_bounded_with_every_line_and_a_reason_up() -> void:
	_fund(&"lightning", 10)
	_fund(&"fire", 1)
	var plan := _blade()
	_set_by_socket(&"lightning", 10)
	assert_true(plan.toggle_temp_upgrade(_members[0], _HEAT), "fixture: Heat goes on")
	_fund(&"lightning", 1)
	_fund(&"fire", 0)
	assert_eq(_socket().line_text(), "1 of 10 · 1 banked", "fixture: the socket's longest line")
	assert_eq(_lines().size(), 2, "fixture: both pool lines are up")
	assert_ne(_reason(), "", "fixture: a reason is up")
	await get_tree().process_frame
	assert_lte(_body.get_combined_minimum_size().x, _MAX_TRAY_WIDTH)


# ── The card's price ─────────────────────────────────────────────────────────

func test_a_heat_card_is_priced_in_fire_pool_points() -> void:
	_fund(&"fire", 2)
	_blade()
	var card := _heat_card()
	var fire := ElementRoster.shared().by_id(&"fire").identity
	var badge: PriceBadge = card.price_badges().back()
	assert_eq(badge.count_text(), "1")
	assert_eq(badge.icon, fire.icon, "the badge wears Fire's glyph")
	assert_eq(badge.tint, fire.tint, "and Fire's hue")
	assert_string_contains(card.tooltip_text, "1 Fire pool point")


func test_a_heat_card_is_disabled_once_the_pool_is_all_held_back() -> void:
	_fund(&"fire", 2)
	var plan := _blade()
	assert_eq(_heat_card().state, TempUpgradeButton.State.AVAILABLE, "2 free")
	plan.toggle_temp_upgrade(_members[0], _HEAT)
	assert_eq(_heat_card().state, TempUpgradeButton.State.AVAILABLE, "1 free beside an addon")
	_pick(&"fire")
	assert_eq(_heat_card().state, TempUpgradeButton.State.UNAFFORDABLE,
			"reach and addon hold the whole pool")


# ── Mid-swing ────────────────────────────────────────────────────────────────

func test_a_flying_swing_takes_no_scroll() -> void:
	_fund(&"fire", 6)
	var plan := _blade()
	_pick(&"fire")
	_scroll(1)
	assert_eq(_reach(), [&"fire", 2], "control: a scroll steps it before the launch")
	var seen: Array = []
	_bs.attack_committed.connect(func(_outcome: AttackOutcome, _by: Entity) -> void:
		for direction: int in [1, -1]:
			_scroll(direction)
			seen.append([plan.elements.shape_element, plan.elements.shape_points]))
	_bs.launch_attack(plan)
	await wait_until(func() -> bool: return not _bs.is_launching, 5.0)
	assert_eq(seen, [[&"fire", 2], [&"fire", 2]], "in flight it changes nothing")


func test_a_paid_launch_keeps_the_stranded_chip_and_holds_nothing_back() -> void:
	_fund(&"fire", 1)
	var plan := _blade()
	_pick(&"fire")
	var scrubber := _body.get_node(^"%FuseScrubber") as FuseScrubber
	scrubber.drag(_gate, 0.5)
	assert_eq(scrubber.stranded_count(), 2, "fixture: the fuse strands B2 and B3")

	var seen: Array = []
	_bs.attack_committed.connect(func(_outcome: AttackOutcome, _by: Entity) -> void:
		_ctl.player_can_act_changed.emit(false)
		seen.append([plan.is_valid(), scrubber.stranded_count(), _lines(), _reason(),
				_socket().disabled, _socket().tooltip_text]))
	_bs.launch_attack(plan)
	await wait_until(func() -> bool: return not _bs.is_launching, 5.0)
	assert_eq(seen.size(), 1, "fixture: the swing committed")
	if seen.is_empty():
		return
	assert_true(seen[0][4], "the socket takes no pick while its swing flies")
	assert_false(String(seen[0][5]).contains("pivot"),
			"and does not ask for a pivot that is up: '%s'" % seen[0][5])
	assert_false(seen[0][0], "fixture: the payment left the pool under the bill")
	assert_eq(seen[0][1], 2, "the launched swing still strands them")
	assert_eq(seen[0][2], [] as Array[String], "paid points are no longer held back")
	assert_eq(seen[0][3], "", "a swing in flight is not refused")
	assert_eq(scrubber.stranded_count(), 0, "the next blade starts clean")
	assert_true(_socket().disabled, "no blade is up after a launch")
	_ctl.arm_attack(BattleSystem.AttackMode.MELEE)
	_ctl.route_left_click(_pivot)
	assert_eq(_plan().source, _pivot, "fixture: a new blade is begun")
	assert_eq(_plan().elements.shape_points, 0, "the launch emptied the pool: nothing pays the reach")
	assert_false(_socket().disabled)
	assert_eq(_socket().state, InfusionSocket.State.EMPTY)
	assert_true(_socket().is_remembered(), "the reach waits behind the empty socket")


# ── The remembered reach ─────────────────────────────────────────────────────

func test_a_new_blade_carries_the_reach_last_set() -> void:
	_fund(&"fire", 5)
	_blade()
	_set_by_socket(&"fire", 3)
	for clear: Callable in [
			func() -> void: _ctl.armed_stack.reset_plan(),
			func() -> void: _ctl.armed_stack.pop(_ctl.armed_stack.find(BladeMode))]:
		clear.call()
		assert_null(_plan().source, "fixture: the pivot is gone")
		assert_eq(_plan().elements.shape_points, 0, "the reach went with the blade")
		assert_true(_socket().disabled)
		_new_pivot()
		assert_eq(_reach(), [&"fire", 3], "the new blade carries it, no click made")
		assert_eq(_socket().line_text(), "3/5")


func test_the_blade_after_a_launch_carries_what_the_launch_left() -> void:
	_fund(&"fire", 5)
	var plan := _blade()
	_set_by_socket(&"fire", 3)
	_bs.launch_attack(plan)
	await wait_until(func() -> bool: return not _bs.is_launching, 5.0)
	assert_eq(ElementPool.held(_attacker, &"fire"), 2, "fixture: the launch paid 3")
	assert_eq(_wish(), _shape_wish(&"fire", 3), "a launch leaves the memory alone")
	_new_pivot()
	assert_eq(_reach(), [&"fire", 2])


func test_a_reach_is_trimmed_to_the_pool_and_comes_back_whole() -> void:
	_fund(&"lightning", 6)
	_blade()
	_set_by_socket(&"lightning", 6)
	_drop_pivot()
	_fund(&"lightning", 4)
	_new_pivot()
	assert_eq(_reach(), [&"lightning", 3], "the highest level 4 points pay")
	assert_eq(_socket().line_text(), "3 of 6 · 4 banked")
	_fund(&"lightning", 6)
	assert_eq(_reach(), [&"lightning", 6], "whole again, no click made")


func test_a_reach_nothing_pays_waits_until_a_right_click_forgets_it() -> void:
	_fund(&"fire", 3)
	_blade()
	_set_by_socket(&"fire", 3)
	_fund(&"fire", 0)
	assert_eq(_reach(), [&"", 0])
	assert_eq(_socket().state, InfusionSocket.State.EMPTY)
	assert_true(_socket().is_remembered())
	_fund(&"fire", 3)
	assert_eq(_reach(), [&"fire", 3], "control: a refill brings a waiting reach back")
	_fund(&"fire", 0)
	_press(MOUSE_BUTTON_RIGHT)
	assert_false(_socket().is_remembered())
	assert_eq(_wish(), {})
	_fund(&"fire", 3)
	assert_eq(_reach(), [&"", 0], "a forgotten reach is not carried")


func test_launch_and_the_cards_read_the_carried_plan() -> void:
	_fund(&"fire", 3)
	_blade()
	_set_by_socket(&"fire", 3)
	var launch := _body.get_node(^"%LaunchButton") as LaunchAttackButton
	assert_true(launch.enabled, "fixture: the blade can launch")
	ElementPool.pay(_attacker, {&"fire": 2} as Dictionary[StringName, int])
	assert_eq(_reach(), [&"fire", 1])
	assert_true(launch.enabled, "the trimmed reach is payable")
	(_attacker.stat_board.get_stat(StatRegistry.facet_def(&"fire", StatDef.Role.POOL).id)
			as PoolStat).replenish(2.0)
	assert_eq(_reach(), [&"fire", 3])
	assert_eq(_heat_card().state, TempUpgradeButton.State.UNAFFORDABLE,
			"the carried reach holds the whole pool")


func test_only_the_players_edit_writes_the_memory() -> void:
	_fund(&"fire", 3)
	_fund(&"lightning", 1)
	_blade()
	_pick(&"fire")
	assert_eq(_wish(), _shape_wish(&"fire", 1), "a pick writes it")
	_scroll(1)
	assert_eq(_wish(), _shape_wish(&"fire", 2), "a step up")
	_scroll(1)
	_scroll(-1)
	assert_eq(_wish(), _shape_wish(&"fire", 2), "a step down")
	_fund(&"fire", 1)
	assert_eq(_reach(), [&"fire", 1], "fixture: the reach is trimmed")
	assert_eq(_wish(), _shape_wish(&"fire", 2), "a trim writes nothing")
	_scroll(1)
	assert_eq(_wish(), _shape_wish(&"fire", 2), "nor a refused step")
	_pick(&"fire")
	assert_eq(_wish(), _shape_wish(&"fire", 2), "nor a pick of the element in the socket")
	_drop_pivot()
	assert_eq(_wish(), _shape_wish(&"fire", 2), "nor a cleared pivot")
	_new_pivot()
	_ctl.armed_stack.reset_plan()
	assert_eq(_wish(), _shape_wish(&"fire", 2), "nor a reset")
	_new_pivot()
	_pick(&"lightning")
	assert_eq(_wish(), _shape_wish(&"lightning", 1), "a pick of another element writes it")
	_press(MOUSE_BUTTON_RIGHT)
	assert_eq(_wish(), {}, "a clear erases it")


func test_the_carry_leaves_the_addons_their_points() -> void:
	_fund(&"fire", 3)
	var plan := _blade()
	_set_by_socket(&"fire", 2)
	assert_true(plan.toggle_temp_upgrade(_members[0], _HEAT), "fixture: Heat goes on")
	assert_eq(_reach(), [&"fire", 2], "3 points pay both")
	ElementPool.pay(_attacker, {&"fire": 1} as Dictionary[StringName, int])
	assert_eq(_reach(), [&"fire", 1], "Heat keeps its point of the 2 left")
	assert_eq(plan.validate(), [] as Array[String])


func test_a_reach_trimmed_beside_an_addon_says_what_the_pool_is_short_of() -> void:
	_fund(&"fire", 3)
	var plan := _blade()
	_set_by_socket(&"fire", 2)
	assert_true(plan.toggle_temp_upgrade(_members[0], _HEAT), "fixture: Heat goes on")
	ElementPool.pay(_attacker, {&"fire": 1} as Dictionary[StringName, int])
	assert_eq(_reach(), [&"fire", 1], "fixture: Heat holds the other of the 2 left")
	assert_string_contains(_socket().tooltip_text,
			"Set to 2; the pool pays 1 now and is 1 short of the rest.")


## The launch paid 2 of 3, so a carry on the release frame would trim the flown
## reach to 1 and the fuse warning would resolve the spent plan once more.
func test_the_release_of_a_swing_resolves_it_no_second_time() -> void:
	_fund(&"fire", 3)
	var plan := _blade()
	_set_by_socket(&"fire", 2)
	var scrubber := _body.get_node(^"%FuseScrubber") as FuseScrubber
	scrubber.drag(_gate, 0.5)
	assert_eq(scrubber.stranded_count(), 2, "fixture: the fuse warning resolved the swing")
	var runs := plan.prediction_runs
	var released: Array = []
	_ctl.player_can_act_changed.connect(func(_can: bool) -> void:
		if not _bs.is_launching and _plan() == plan:
			released.append([plan.elements.shape_points, plan.prediction_runs - runs]))
	_bs.launch_attack(plan)
	await wait_until(func() -> bool: return not _bs.is_launching, 5.0)
	assert_eq(released, [[2, 0]], "the release refresh: [reach, resolves since the launch]")
	_new_pivot()
	assert_eq(_reach(), [&"fire", 1], "control: the next blade is trimmed")


func test_a_flying_swing_keeps_the_reach_it_paid_for() -> void:
	_fund(&"fire", 3)
	var plan := _blade()
	_set_by_socket(&"fire", 2)
	var seen: Array = []
	_bs.attack_committed.connect(func(_outcome: AttackOutcome, _by: Entity) -> void:
		_ctl.player_can_act_changed.emit(false)
		seen.append([ElementPool.held(_attacker, &"fire"),
				plan.elements.shape_element, plan.elements.shape_points]))
	_bs.launch_attack(plan)
	await wait_until(func() -> bool: return not _bs.is_launching, 5.0)
	assert_eq(seen, [[1, &"fire", 2]], "1 point left, and the flying plan still reads 2")
	_new_pivot()
	assert_eq(_reach(), [&"fire", 1], "control: the next blade is trimmed")


func test_off_turn_a_waiting_reach_is_not_forgotten() -> void:
	_fund(&"fire", 1)
	_blade()
	_pick(&"fire")
	_fund(&"fire", 0)
	assert_true(_socket().is_remembered(), "fixture: the reach waits")
	var tm := _bs.turn_manager
	tm.adopt_turn(null, tm.turns_taken)
	_ctl.player_can_act_changed.emit(false)
	_press(MOUSE_BUTTON_RIGHT)
	assert_eq(_wish(), _shape_wish(&"fire", 1), "off turn a right-click forgets nothing")
	tm.start_turn(_attacker)
	_fund(&"fire", 0)
	_ctl.player_can_act_changed.emit(true)
	_press(MOUSE_BUTTON_RIGHT)
	assert_eq(_wish(), {}, "control: on the turn it does")
