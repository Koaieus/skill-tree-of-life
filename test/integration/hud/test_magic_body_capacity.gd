extends GutTest

## The composed magic tray body over the cap in force (ADR 0089): the tally's
## cap reads [method MagicAttackPlan.capacity], a "back to base" control shows
## while the aspects sit above the base cap and trims them there, and a notice
## line follows a pick that trimmed the loadout.
##
## Board: ATK owns n0 - n1 - n2 (owned degrees 1 / 2 / 1); hostile targets t3
## (reached by n1 and n2), t4 (n1 only) and t5 (n0 only). A min_degree-1 spell:
## n0 and n2 carry the base cap B, n1 carries one degree more.

const _BODY_SCENE := preload("res://ui/hud/command_tray/bodies/magic_body.tscn")
const _B := 4.0
const _K := 3

var _host: SubViewport
var _body: MagicBody
var _ctl: PlayerInputController
var _n: Array[SkillNode] = []
var _unarmed_tally := "unset"


func after_each() -> void:
	if is_instance_valid(_body) and _ctl != null:
		_body.teardown()
	_ctl = null


func _spell() -> SpellDef:
	var spell := SpellDef.new()
	spell.name = "Test Bolt"
	spell.infusion_capacity = _B
	spell.infusion_capacity_per_degree = _K
	spell.min_degree = 1
	var t := NodeTargeting.new()
	t.ownership_filter = SkillNode.Ownership.HOSTILE
	var f := HopRangeFinder.new()
	f.max_hops = 0
	t.range_finder = f
	spell.targeting = t
	spell.propagation = TestSpells.SPARK.propagation
	spell.on_hit_effects = TestSpells.SPARK.on_hit_effects
	return spell


func _arm() -> void:
	_host = SubViewport.new()
	_host.size = Vector2i(1000, 400)
	add_child_autofree(_host)
	_body = _BODY_SCENE.instantiate() as MagicBody
	_host.add_child(_body)
	var h := SpellTestHelper.new()
	var graph := h.make_graph([[0, 1], [1, 2], [2, 3], [1, 3], [1, 4], [0, 5]], self)
	var atk := h.make_entity(graph, "ATK", Color.RED)
	var def := h.make_entity(graph, "DEF", Color.BLUE)
	h.assign_owner(graph, atk, [0, 1, 2])
	h.assign_owner(graph, def, [3, 4, 5])
	_n.assign(graph.get_skill_nodes())
	var board := atk.stat_board
	board.intelligence.base_value = 100.0  # one slot; more INT widens the cast reach
	for aspect in AspectRoster.shared().aspects:
		if aspect.stat != null and board.get_stat(aspect.stat.id) != null:
			board.get_stat(aspect.stat.id).base_value = 0.0
	for id in [&"poison", &"curse"]:
		board.facet(id, StatDef.Role.COUNT).base_value = 50.0
	var tm := TurnManager.new()
	add_child_autofree(tm)
	tm.start_turn(atk)
	var bs := BattleSystem.new()
	bs.turn_manager = tm
	bs.graph = graph
	add_child_autofree(bs)
	_ctl = PlayerInputController.new()
	_ctl.graph = graph
	# Without one the controller wires none of the gate the launch moves.
	_ctl.allocation_system = TestWorld.around(graph).allocator()
	_ctl.turn_manager = tm
	_ctl.battle_system = bs
	_ctl.player = atk
	add_child_autofree(_ctl)
	_body.bind(atk, bs, _ctl)
	_unarmed_tally = _body.tally()
	_ctl.armed_stack.select_spell(atk, _spell())
	_ctl.arm_attack(BattleSystem.AttackMode.MAGIC)
	await wait_frames(2)


func _plan() -> MagicAttackPlan:
	return _ctl.armed_stack.attack_plan() as MagicAttackPlan


func _control(unique: String) -> Control:
	return _body.get_node_or_null(unique) as Control


func test_the_base_reset_shows_above_base_and_trims_to_it() -> void:
	await _arm()
	var plan := _plan()
	var reset := _control("%BaseCapReset") as Button
	assert_not_null(reset)
	if reset == null:
		return
	var base := plan.base_capacity()
	plan.set_infusion(&"poison", base)
	assert_false(reset.visible, "at the base cap: hidden")
	plan.set_socket(0, &"poison")
	assert_gt(plan.infusion.total_points(), base, "guard: filled past base to the best caster's cap")
	assert_true(reset.visible, "above the base cap: shown")
	reset.pressed.emit()
	assert_lte(plan.infusion.total_points(), base)
	assert_eq(plan.aspect_overrun(), 0)
	assert_false(reset.visible, "back at base: hidden again")


func test_the_notice_follows_a_trimming_pick_only() -> void:
	await _arm()
	var plan := _plan()
	var notice := _control("%TrimNotice")
	assert_not_null(notice)
	if notice == null:
		return
	assert_false(notice.visible, "nothing trimmed yet")
	plan.set_infusion(&"poison", plan.spell.capacity_at(plan.spell.min_degree + 1))
	assert_true(plan.set_target(_n[5]), "a base-only target, below the loadout")
	assert_true(notice.visible, "the trimming pick shows the notice")
	plan.set_target(_n[4])
	assert_false(notice.visible, "a pick that trims nothing hides it")


func test_the_tally_cap_reads_the_cap_in_force() -> void:
	await _arm()
	var plan := _plan()
	var tally := _control("%Tally") as Label
	plan.set_target(_n[4])
	assert_ne(plan.capacity(), plan.base_capacity(), "guard: the best caster reaching t4 is above min_degree")
	assert_eq(tally.text, "%d / %d" % [plan.infusion.total_points(), plan.capacity()])
	plan.set_target(_n[5])
	assert_eq(tally.text, "%d / %d" % [plan.infusion.total_points(), plan.base_capacity()])


func test_no_armed_spell_shows_no_tally() -> void:
	await _arm()
	assert_eq(_unarmed_tally, "", "bound before magic is armed: no tally")


func test_the_notice_and_the_reset_never_grow_the_tray() -> void:
	await _arm()
	var plan := _plan()
	var hidden := _body.get_combined_minimum_size().y
	var over := plan.spell.capacity_at(plan.spell.min_degree + 1)
	plan.set_infusion(&"poison", over)
	assert_true(_control("%BaseCapReset").visible, "guard: the reset shows")
	await wait_frames(2)
	assert_eq(_body.get_combined_minimum_size().y, hidden, "the reset fits the body's height")
	plan.set_target(_n[5])
	assert_true(_control("%TrimNotice").visible, "guard: the notice shows")
	await wait_frames(2)
	assert_eq(_body.get_combined_minimum_size().y, hidden, "the notice fits the body's height")


# ── Why the cast is refused ──────────────────────────────────────────────────

func _reason() -> String:
	var label := _control("%Reason") as Label
	assert_not_null(label, "the body has a reason line")
	return label.text if label != null and label.visible else ""


func test_an_unpayable_cast_shows_the_plans_own_reason() -> void:
	await _arm()
	var plan := _plan()
	var launch := _control("%LaunchButton") as LaunchAttackButton
	ElementPool.fill(plan.attacker)
	plan.set_ride(&"fire", ElementPool.held(plan.attacker, &"fire") + 1)
	assert_eq(_reason(), "", "nothing aimed yet: nothing to refuse")
	assert_true(plan.set_target(_n[3]), "fixture: the target is taken")
	assert_false(plan.is_valid(), "fixture: the ride is past the pool")
	assert_eq(_reason(), "\n".join(plan.validate()), "the plan's own reason, verbatim")
	assert_ne(_reason(), "")
	assert_true(launch.disabled, "fixture: and the button is dark")
	plan.set_ride(&"fire", 0)
	assert_eq(_reason(), "", "payable again")
	plan.attacker.stat_board.action_points.set_current(0.0)
	assert_eq(_reason(), "Not enough AP", "a legal cast short of AP says so")


func test_the_reason_stays_inside_the_tray_budget() -> void:
	await _arm()
	var plan := _plan()
	plan.set_target(_n[3])
	await wait_frames(2)
	var before := _body.get_combined_minimum_size()
	plan.set_infusion(&"poison", plan.spell.capacity_at(plan.spell.min_degree + 1))
	plan.set_target(_n[5])
	assert_true(_control("%TrimNotice").visible, "fixture: the trim notice is up too")
	plan.set_shape(&"ice", 40)
	plan.set_ride(&"fire", 40)
	assert_ne(_reason(), "", "fixture: a reason is up")
	await wait_frames(2)
	var after := _body.get_combined_minimum_size()
	assert_almost_eq(after.x, before.x, 0.5, "no wider")
	assert_lt(after.y, 231.0, "inside the tray budget")


func test_a_paid_cast_in_flight_is_not_refused() -> void:
	await _arm()
	var plan := _plan()
	var bs := _ctl.battle_system
	FastPresentation.on_battle_system(bs)
	TestPools.hold(self, plan.attacker, &"fire", 3)
	plan.set_ride(&"fire", 3)
	assert_true(plan.set_target(_n[3]), "fixture: the target is taken")
	assert_true(plan.is_valid(), "fixture: the pool pays the ride: %s" % str(plan.validate()))
	var seen: Array = []
	bs.attack_committed.connect(func(_outcome: AttackOutcome, _by: Entity) -> void:
		_ctl.player_can_act_changed.emit(false)
		seen.append([plan.is_valid(), _reason()]))
	bs.launch_attack(plan)
	await wait_until(func() -> bool: return not bs.is_launching, 5.0)
	assert_eq(seen.size(), 1, "fixture: the cast committed")
	if seen.is_empty():
		return
	assert_false(seen[0][0], "fixture: the payment left the pool under the bill")
	assert_eq(seen[0][1], "", "a cast in flight is not refused")


func _sockets() -> InfusionSockets:
	return _control("%InfusionSockets") as InfusionSockets


func _press(socket: InfusionSocket, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	socket._gui_input(ev)


## The cast flies with what it was forged with: a socket that takes no edit then
## neither offers one nor answers a click. The locked ghost says what it always
## says.
func test_a_flying_casts_sockets_say_why_they_take_no_click() -> void:
	await _arm()
	var plan := _plan()
	var bs := _ctl.battle_system
	FastPresentation.on_battle_system(bs)
	TestPools.hold(self, plan.attacker, &"fire", 3)
	plan.set_ride(&"fire", 2)
	plan.set_socket(0, &"poison")
	assert_true(plan.set_target(_n[3]), "fixture: the target is taken")
	assert_true(plan.is_valid(), "fixture: the cast is payable: %s" % str(plan.validate()))
	var sockets := _sockets()
	var owned: Array[int] = [0, InfusionChoices.SHAPE_SOCKET, InfusionChoices.RIDE_SOCKET]
	for i in owned:
		assert_string_contains(sockets.socket(i).tooltip_text.to_lower(), "click",
				"fixture: idle socket %d offers a click" % i)
	var ghost := sockets.socket(sockets.socket_count())
	assert_not_null(ghost, "fixture: a locked ghost shows")
	var ghost_says := ghost.tooltip_text if ghost != null else ""
	var loaded := [plan.infusion.points.duplicate(), plan.infusion.fields_to_dict()]
	var ride_line := sockets.socket(InfusionChoices.RIDE_SOCKET).line_text()
	assert_eq(ride_line, "2/3", "fixture: the ride over the pool")
	var ran: Array = []
	bs.attack_committed.connect(func(_outcome: AttackOutcome, _by: Entity) -> void:
		ran.append(true)
		assert_eq(ElementPool.held(plan.attacker, &"fire"), 1, "fixture: the ride is paid")
		assert_eq(sockets.socket(InfusionChoices.RIDE_SOCKET).line_text(), ride_line,
				"the socket holds what it showed at the launch")
		for i in owned:
			var s := sockets.socket(i)
			assert_false(s.tooltip_text.to_lower().contains("click"),
					"socket %d offers none: '%s'" % [i, s.tooltip_text])
			assert_ne(s.tooltip_text, "", "and says why")
			_press(s)
			assert_false(sockets.wheel().visible, "a click on socket %d opens nothing" % i)
			_press(s, MOUSE_BUTTON_RIGHT)
		assert_eq([plan.infusion.points, plan.infusion.fields_to_dict()], loaded, "nor does a right-click empty it")
		assert_eq(ghost.tooltip_text, ghost_says, "the ghost still names its threshold"))
	bs.launch_attack(plan)
	await wait_until(func() -> bool: return not bs.is_launching, 5.0)
	assert_eq(ran.size(), 1, "fixture: the cast committed")
	await wait_frames(2)
	assert_string_contains(sockets.socket(InfusionChoices.RIDE_SOCKET).tooltip_text.to_lower(), "click",
			"control back: the offer is too")


## Off turn with the plan still held (a resync took the turn away) the offer is
## true: the edit is the seat's own until launch, so it is taken and shown.
func test_off_turn_a_held_casts_sockets_take_the_click_they_offer() -> void:
	await _arm()
	var plan := _plan()
	TestPools.hold(self, plan.attacker, &"fire", 3)
	var tm := _ctl.turn_manager
	tm.adopt_turn(null, tm.turns_taken)
	_ctl.player_can_act_changed.emit(false)
	assert_false(_ctl.can_player_act(), "fixture: not the player's turn")
	assert_eq(_plan(), plan, "fixture: the plan is held")
	var ride := _sockets().socket(InfusionChoices.RIDE_SOCKET)
	assert_string_contains(ride.tooltip_text.to_lower(), "click")
	_press(ride)
	assert_true(_sockets().wheel().visible, "the click opens the wheel")
	_sockets().wheel().picked.emit(&"fire")
	assert_eq(plan.infusion.fields.ride_points, 1, "and the pick is taken")
	assert_eq(ride.line_text(), "1/3", "and shown")
