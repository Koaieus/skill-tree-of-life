extends GutTest

## The forge's two element sockets beside the aspect sockets: the shape socket
## and the ride socket each show their field ([method Infusion.shape_of] /
## [method Infusion.ride_of]), mark a pick as adds / replaces against that
## field's authored default, grey a refused element in the ride socket only,
## and offer what an element's pool holds less the other socket's spend on it.

const _BOLT: SpellDef = preload("res://attack/spell/defs/lightning_bolt.tres")
const _SPARK: SpellDef = preload("res://attack/spell/defs/spark.tres")
const _SOCKETS_SCENE := preload("res://ui/hud/command_tray/bodies/infusion_sockets.tscn")

const SHAPE := InfusionChoices.SHAPE_SOCKET
const RIDE := InfusionChoices.RIDE_SOCKET

var h: SpellTestHelper


func before_each() -> void:
	h = SpellTestHelper.new()


## Every aspect zeroed but poison ([param poison]); each element's pool holds
## [param held]'s entry (0 when absent) and its count is 0; INT [param intelligence].
func _caster(held: Dictionary = {}, intelligence: float = 100.0, poison: float = 2.0) -> Entity:
	var graph := h.make_graph([[0, 1]], self)
	var atk := h.make_entity(graph, "ATK", Color.RED)
	var board := atk.stat_board
	board.intelligence.base_value = intelligence
	for aspect in AspectRoster.shared().aspects:
		if aspect.stat != null and board.get_stat(aspect.stat.id) != null:
			board.get_stat(aspect.stat.id).base_value = 0.0
	board.facet(&"poison", StatDef.Role.COUNT).base_value = poison
	for element in ElementRoster.shared().elements:
		board.get_stat(element.stat.id).base_value = 0.0
		TestPools.hold(self, atk, element.id(), int(held.get(element.id(), 0)))
	return atk


func _plan(caster: Entity, spell: SpellDef = _BOLT) -> MagicAttackPlan:
	var plan := MagicAttackPlan.new()
	plan.attacker = caster
	plan.set_spell(spell)
	return plan


func _entry(plan: MagicAttackPlan, field: int, id: StringName) -> AspectWheelEntry:
	for e in InfusionChoices.entries(plan, field):
		if e.id == id:
			return e
	return null


## A copy of spark whose one ride row is [param id] at rate 0.
func _refusing(id: StringName) -> SpellDef:
	var spell: SpellDef = _SPARK.duplicate()
	var row := AspectIntake.new()
	row.identity = ElementRoster.shared().by_id(id).identity
	row.affinity_gain = 0
	var rows: Array[AspectIntake] = [row]
	spell.intakes = rows
	return spell


# ── AC2: what each socket shows, and its marks ──────────────────────────────

func test_nothing_forged_each_socket_shows_its_field() -> void:
	var plan := _plan(_caster({&"fire": 3, &"lightning": 3}))
	var sockets: InfusionSockets = _SOCKETS_SCENE.instantiate()
	add_child_autofree(sockets)
	sockets.bind(plan)
	assert_eq(plan.infusion.ride_of(plan.spell), &"lightning", "lightning_bolt's innate ride")
	assert_eq(sockets.socket(RIDE).shown_id, plan.infusion.ride_of(plan.spell), "the ride socket shows ride_of")
	assert_eq(sockets.socket(SHAPE).shown_id, plan.infusion.shape_of(plan.spell), "the shape socket shows shape_of")
	assert_eq(sockets.socket(SHAPE).state, InfusionSocket.State.EMPTY, "no v1 shape default")
	assert_eq(sockets.socket_count(), AspectCurrency.cap_of(plan.attacker, &"infusion_slots"),
			"the element sockets are not counted among the aspect sockets")


func test_ride_marks_against_the_innate_ride() -> void:
	var plan := _plan(_caster({&"fire": 3, &"lightning": 3}))
	assert_eq(_entry(plan, RIDE, &"fire").mark, AspectWheelEntry.MARK_REPLACES, "Heat over Charge replaces")
	assert_eq(_entry(plan, RIDE, &"lightning").mark, AspectWheelEntry.MARK_ADDS, "Charge on Charge adds")
	for e in InfusionChoices.entries(plan, SHAPE):
		assert_eq(e.mark, AspectWheelEntry.MARK_NONE, "%s: no shape default to mark against" % e.id)
	var plain := _plan(_caster({&"fire": 3}), _SPARK)
	for e in InfusionChoices.entries(plain, RIDE):
		assert_eq(e.mark, AspectWheelEntry.MARK_NONE, "%s: no ride default to mark against" % e.id)


func test_element_sockets_offer_the_three_elements_only() -> void:
	var plan := _plan(_caster({&"fire": 1}))
	for field in [SHAPE, RIDE]:
		var ids := InfusionChoices.entries(plan, field).map(func(e: AspectWheelEntry) -> StringName: return e.id)
		var want := ElementRoster.shared().elements.map(func(e: Element) -> StringName: return e.id())
		assert_eq(ids, want, "field %d offers the roster's elements" % field)


func test_shape_and_ride_are_independent() -> void:
	var plan := _plan(_caster({&"fire": 3, &"ice": 3}))
	assert_true(InfusionChoices.pick_element(plan, RIDE, &"ice"), "ride pick")
	var ride := plan.infusion.ride_of(plan.spell)
	assert_true(InfusionChoices.pick_element(plan, SHAPE, &"fire"), "shape pick")
	assert_eq(plan.infusion.ride_of(plan.spell), ride, "setting the shape leaves the ride")
	var shape := plan.infusion.shape_of(plan.spell)
	assert_true(InfusionChoices.pick_element(plan, RIDE, &"fire"), "ride re-pick")
	assert_eq(plan.infusion.shape_of(plan.spell), shape, "setting the ride leaves the shape")


func test_element_sockets_take_a_pick_with_aspect_sockets_full() -> void:
	var full := _plan(_caster({&"fire": 2}, 10.0))
	full.set_socket(0, &"poison")
	assert_eq(full.infusion.slots_used(), AspectCurrency.cap_of(full.attacker, &"infusion_slots"), "aspects full")
	var before := full.infusion.slots_used()
	assert_true(InfusionChoices.pick_element(full, SHAPE, &"fire"), "shape takes a pick")
	assert_true(InfusionChoices.pick_element(full, RIDE, &"fire"), "ride takes a pick")
	assert_eq(full.infusion.slots_used(), before, "no aspect slot taken")
	var none := _plan(_caster({&"fire": 2}, 1.0))
	assert_eq(AspectCurrency.cap_of(none.attacker, &"infusion_slots"), 0, "a caster with 0 slots")
	assert_true(InfusionChoices.pick_element(none, SHAPE, &"fire"), "shape takes a pick at 0 slots")
	assert_true(InfusionChoices.pick_element(none, RIDE, &"fire"), "ride takes a pick at 0 slots")
	assert_eq(none.infusion.slots_used(), 0, "slots_used unchanged")


func test_a_step_adds_one_point_up_to_the_offer() -> void:
	var plan := _plan(_caster({&"fire": 2}))
	InfusionChoices.pick_element(plan, SHAPE, &"fire")
	assert_eq(plan.infusion.shape_points, 1, "a first pick forges one point")
	InfusionChoices.step_element(plan, SHAPE, 1)
	assert_eq(plan.infusion.shape_points, 2, "a step adds one")
	InfusionChoices.step_element(plan, SHAPE, 1)
	assert_eq(plan.infusion.shape_points, 2, "never past what the pool holds")


func test_right_click_clears_the_ride_only() -> void:
	var plan := _plan(_caster({&"fire": 2}, 100.0))
	plan.set_socket(0, &"poison")
	assert_true(InfusionChoices.pick_element(plan, RIDE, &"fire"), "fixture: the ride pick is taken")
	assert_eq(plan.infusion.ride_points, 1, "fixture: a ride to clear")
	var points := plan.infusion.points.duplicate()
	assert_false(points.is_empty(), "fixture: an aspect to leave alone")
	var sockets: InfusionSockets = _SOCKETS_SCENE.instantiate()
	add_child_autofree(sockets)
	sockets.bind(plan)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	sockets.socket(RIDE)._gui_input(ev)
	assert_eq(plan.infusion.ride_points, 0, "the ride is cleared")
	assert_eq(plan.infusion.points, points, "the aspects untouched")
	assert_eq(plan.infusion.slots_used(), points.size(), "slots_used untouched")


# ── AC3: ride refusal ───────────────────────────────────────────────────────

func test_ride_socket_greys_a_refused_element_and_ignores_its_pick() -> void:
	var spell := _refusing(&"fire")
	var plan := _plan(_caster({&"fire": 3}), spell)
	assert_true(Infusion.rate_of(spell, &"fire") <= 0.0, "the fixture refuses fire")
	var e := _entry(plan, RIDE, &"fire")
	assert_false(e.is_pickable(), "greyed in the ride socket")
	assert_string_contains(e.disabled_reason, spell.name, "the reason names the spell")
	var ride := plan.infusion.ride_of(spell)
	var element := plan.infusion.ride_element
	assert_false(InfusionChoices.pick_element(plan, RIDE, &"fire"), "the pick is refused")
	assert_eq(plan.infusion.ride_of(spell), ride, "ride_of unchanged")
	assert_eq(plan.infusion.ride_element, element, "no forged ride element")
	assert_eq(plan.infusion.ride_points, 0, "no forged ride points")
	assert_true(_entry(plan, SHAPE, &"fire").is_pickable(), "the shape socket does not grey it")


# ── AC3a: one pool, two sockets ─────────────────────────────────────────────

func test_one_pool_feeds_both_sockets() -> void:
	var caster := _caster({&"fire": 3, &"ice": 2})
	var plan := _plan(caster, _SPARK)
	var n := ElementPool.held(caster, &"fire")
	plan.set_shape(&"fire", n - 1)
	var k := plan.infusion.shape_points
	assert_eq(k, n - 1, "fixture: the shape took N - 1")
	assert_eq(_entry(plan, RIDE, &"fire").value, n - k, "the ride is offered N - k")
	assert_eq(_entry(plan, RIDE, &"ice").value, ElementPool.held(caster, &"ice"), "another element: its full pool")
	plan.set_shape(&"", 0)
	plan.set_ride(&"fire", n - 1)
	k = plan.infusion.ride_points
	assert_eq(k, n - 1, "fixture: the ride took N - 1")
	assert_eq(_entry(plan, SHAPE, &"fire").value, n - k, "the shape is offered N - k")
	assert_eq(_entry(plan, RIDE, &"fire").value, n, "a socket's own spend is not held against it")


func test_the_offer_and_the_socket_text_follow_the_pool_not_the_count() -> void:
	var caster := _caster({&"fire": 1})
	caster.stat_board.facet(&"fire", StatDef.Role.COUNT).base_value = 3.0
	var plan := _plan(caster, _SPARK)
	assert_eq(_entry(plan, SHAPE, &"fire").value, 1, "count 3 with 1 held offers 1")
	plan.set_shape(&"fire", 1)
	var sockets: InfusionSockets = _SOCKETS_SCENE.instantiate()
	add_child_autofree(sockets)
	sockets.bind(plan)
	assert_eq(sockets.socket(SHAPE).line_text(), "1/1")


# ── The click path: socket → MagicMode → InfusionPickMode → the plan ────────

const _PLAYER_FACTION := preload("res://entity/factions/player.tres")


## A real stack: magic armed with lightning_bolt on a caster holding 3 Fire.
func _armed() -> PlayerInputController:
	var world := TestWorld.create(self)
	var node := world.add_node(&"Home", Vector2.ZERO)
	var attacker := TestWorld.new_entity("", null, _PLAYER_FACTION)
	world.graph.add_child(attacker)
	var alloc := TestWorld.around(world.graph).allocator()
	alloc.force_allocate(attacker, node)
	var tm := TurnManager.new()
	add_child_autofree(tm)
	tm.start_turn(attacker)
	var bs := BattleSystem.new()
	bs.turn_manager = tm
	bs.allocation_system = alloc
	bs.graph = world.graph
	add_child_autofree(bs)
	var ctl := PlayerInputController.new()
	ctl.graph = world.graph
	ctl.allocation_system = alloc
	ctl.turn_manager = tm
	ctl.battle_system = bs
	ctl.player = attacker
	add_child_autofree(ctl)
	attacker.stat_board.intelligence.base_value = 100.0
	TestPools.hold(self, attacker, &"fire", 3)
	ctl.armed_stack.select_spell(ctl.player, _BOLT)
	ctl.arm_attack(BattleSystem.AttackMode.MAGIC)
	return ctl


func _click(sockets: InfusionSockets, at: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = at
	ev.global_position = at
	sockets._input(ev)


func _open_ride(ctl: PlayerInputController) -> InfusionSockets:
	var plan := ctl.armed_stack.attack_plan() as MagicAttackPlan
	var sockets: InfusionSockets = _SOCKETS_SCENE.instantiate()
	add_child_autofree(sockets)
	sockets.bind(plan, ctl.armed_stack)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	sockets.socket(RIDE)._gui_input(ev)
	return sockets


func test_a_ride_socket_click_opens_its_chooser_and_each_pick_closes_it() -> void:
	var ctl := _armed()
	var plan := ctl.armed_stack.attack_plan() as MagicAttackPlan
	assert_not_null(plan, "precondition: magic armed")
	var points := plan.infusion.points.duplicate()
	var sockets := _open_ride(ctl)
	var picker := ctl.armed_stack.find(InfusionPickMode) as InfusionPickMode
	assert_not_null(picker, "the ride socket's click opens a chooser")
	assert_eq(picker.socket, RIDE, "on the ride field")
	assert_true(sockets.wheel().visible, "the wheel shows")
	assert_eq(sockets.wheel().entry_count(), ElementRoster.shared().elements.size(), "the roster's elements")
	sockets.wheel().picked.emit(&"fire")
	assert_eq(plan.infusion.ride_points, 1, "one pick, one point")
	assert_null(ctl.armed_stack.find(InfusionPickMode), "an element pick closes the chooser")
	assert_false(sockets.wheel().visible, "the wheel hides")
	var again := ctl.armed_stack.find(MagicMode) as MagicMode
	again.toggle_socket(RIDE)
	sockets.wheel().picked.emit(&"fire")
	assert_eq(plan.infusion.ride_element, &"fire", "the ride forged")
	assert_eq(plan.infusion.ride_points, 1, "a pick of the element in the socket moves no point")
	assert_false(sockets.wheel().visible, "and closes the wheel all the same")
	assert_eq(plan.infusion.points, points, "the aspects untouched")


func test_the_chooser_offers_a_clear_wedge_only_when_forged_and_it_clears_and_closes() -> void:
	var ctl := _armed()
	var plan := ctl.armed_stack.attack_plan() as MagicAttackPlan
	assert_false(InfusionChoices.field_entries(plan, RIDE).any(
			func(e: AspectWheelEntry) -> bool: return e.id == InfusionChoices.CLEAR),
			"nothing forged: no clear wedge")
	plan.set_ride(&"fire", 2)
	var sockets := _open_ride(ctl)
	assert_eq(sockets.wheel().entry_count(), ElementRoster.shared().elements.size() + 1, "a clear wedge joins")
	var clear: AspectWheelEntry = InfusionChoices.field_entries(plan, RIDE).filter(
			func(e: AspectWheelEntry) -> bool: return e.id == InfusionChoices.CLEAR).front()
	assert_true(clear.is_pickable(), "pickable")
	sockets.wheel().picked.emit(InfusionChoices.CLEAR)
	assert_eq(plan.infusion.ride_points, 0, "the ride is cleared")
	assert_eq(plan.infusion.ride_element, &"", "no forged ride element")
	assert_null(ctl.armed_stack.find(InfusionPickMode), "and the chooser closes")


func test_an_open_socket_draws_no_line_and_its_neighbour_keeps_its_own() -> void:
	var ctl := _armed()
	var plan := ctl.armed_stack.attack_plan() as MagicAttackPlan
	plan.set_shape(&"fire", 1)
	plan.set_ride(&"fire", 1)
	var sockets: InfusionSockets = _SOCKETS_SCENE.instantiate()
	add_child_autofree(sockets)
	sockets.bind(plan, ctl.armed_stack)
	var ride := sockets.socket(RIDE)
	var shape := sockets.socket(SHAPE)
	var ride_line := ride.line_text()
	var shape_line := shape.line_text()
	assert_ne(ride_line, "", "precondition: the ride holds a line")
	assert_ne(shape_line, "", "precondition: so does the shape")
	assert_eq(ride.drawn_line(), ride_line, "closed: the ride draws its line")
	assert_eq(shape.drawn_line(), shape_line, "closed: the shape draws its line")
	ride.flash_hint("hint")
	assert_eq(ride.drawn_line(), "hint", "closed: a flashing hint takes the line's place")
	_press(ride, MOUSE_BUTTON_LEFT)
	assert_true(sockets.wheel().visible, "precondition: the ride's wheel is open")
	assert_eq(ride.drawn_line(), "", "open: the ride draws none")
	ride.flash_hint("another")
	assert_eq(ride.drawn_line(), "", "a flashing hint included")
	assert_eq(shape.drawn_line(), shape_line, "the shape is not the open one")
	assert_eq([ride.line_text(), shape.line_text()], [ride_line, shape_line], "the texts stand")
	ride.flash_hint("")
	_press(ride, MOUSE_BUTTON_LEFT)
	assert_false(sockets.wheel().visible, "precondition: the wheel is closed")
	assert_eq(ride.drawn_line(), ride_line, "closed again: the line is back")
	assert_eq(shape.drawn_line(), shape_line)
	assert_eq([ride.line_text(), shape.line_text()], [ride_line, shape_line], "the texts stand")


func test_a_click_outside_the_wheel_closes_it_but_a_socket_or_the_wheel_does_not() -> void:
	var ctl := _armed()
	var sockets := _open_ride(ctl)
	var wheel := sockets.wheel()
	_click(sockets, wheel.get_global_rect().get_center())
	assert_not_null(ctl.armed_stack.find(InfusionPickMode), "a click on the wheel leaves it open")
	var s := sockets.socket(RIDE)
	_click(sockets, s.get_global_rect().get_center())
	assert_not_null(ctl.armed_stack.find(InfusionPickMode), "a click on a socket is the socket's to toggle")
	_click(sockets, wheel.get_global_rect().end + Vector2(500, 500))
	assert_null(ctl.armed_stack.find(InfusionPickMode), "a click elsewhere closes the chooser")
	_click(sockets, Vector2(9999, 9999))
	assert_null(ctl.armed_stack.find(InfusionPickMode), "closing twice is harmless")


## What the seat remembers of lightning_bolt's shape and ride.
func _wish(ctl: PlayerInputController) -> Dictionary:
	return ctl.armed_stack.memory_for(ctl.player).magic.last_fields.get(_BOLT.id, {})


func test_only_the_forges_own_edits_move_the_wish() -> void:
	var ctl := _armed()
	var sockets := _open_ride(ctl)
	sockets.wheel().picked.emit(&"fire")
	assert_eq(_wish(ctl), {"ride": {"id": "fire", "points": 1}}, "a pick writes the wish")
	_press(sockets.socket(RIDE), MOUSE_BUTTON_WHEEL_UP)
	assert_eq(_wish(ctl), {"ride": {"id": "fire", "points": 2}}, "and so does a step")
	TestPools.hold(self, ctl.player, &"fire", 1)
	ctl.armed_stack.cancel_attack()
	ctl.arm_attack(BattleSystem.AttackMode.MAGIC)
	var plan := ctl.armed_stack.attack_plan() as MagicAttackPlan
	assert_eq(plan.infusion.ride_points, 1, "the arming is trimmed")
	sockets.bind(plan, ctl.armed_stack)
	_press(sockets.socket(RIDE), MOUSE_BUTTON_WHEEL_UP)
	assert_eq(_wish(ctl), {"ride": {"id": "fire", "points": 2}}, "a step the pool stops writes nothing")
	assert_eq(plan.infusion.ride_points, 1, "fixture: a ride to clear")
	_press(sockets.socket(RIDE), MOUSE_BUTTON_RIGHT)
	assert_eq(plan.infusion.ride_points, 0, "the right-click clears")
	assert_eq(_wish(ctl), {}, "and the wish goes with it")


func test_a_scroll_over_the_forge_steps_that_socket_alone_until_it_is_held() -> void:
	var ctl := _armed()
	var plan := ctl.armed_stack.attack_plan() as MagicAttackPlan
	plan.set_shape(&"fire", 1)
	var sockets := _open_ride(ctl)
	sockets.wheel().picked.emit(&"fire")
	_press(sockets.socket(RIDE), MOUSE_BUTTON_WHEEL_UP)
	assert_eq(plan.infusion.ride_points, 2, "the ride steps")
	assert_eq(plan.infusion.shape_points, 1, "the shape is untouched")
	assert_eq(_wish(ctl).get("ride"), {"id": "fire", "points": 2}, "the wish follows")
	sockets.held_reason = "in flight"
	_press(sockets.socket(RIDE), MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(plan.infusion.ride_points, 2, "held: nothing moves")
	assert_eq(_wish(ctl).get("ride"), {"id": "fire", "points": 2}, "nor does the wish")
	sockets.held_reason = ""
	_press(sockets.socket(RIDE), MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(plan.infusion.ride_points, 1, "let go, the same scroll steps it")


# ── A wish the pools do not pay whole is shown ──────────────────────────────

## Sockets on a fresh arming of lightning_bolt, its [param shape] and
## [param ride] (each `[element, points]`) forged earlier from full pools,
## which now hold [param held].
func _rearmed(shape: Array, ride: Array, held: Dictionary) -> InfusionSockets:
	var caster := _caster({&"fire": 9, &"ice": 9, &"lightning": 9})
	var stack := ArmedStack.new()
	add_child_autofree(stack)
	var forged := _plan(caster)
	forged.set_shape(shape[0], shape[1])
	forged.set_ride(ride[0], ride[1])
	stack.remember_fields(forged, {})
	for id: StringName in [&"fire", &"ice", &"lightning"]:
		TestPools.hold(self, caster, id, int(held.get(id, 0)))
	var plan := _plan(caster)
	stack.restore_infusion(plan)
	var sockets: InfusionSockets = _SOCKETS_SCENE.instantiate()
	add_child_autofree(sockets)
	sockets.bind(plan, stack)
	sockets.set_meta(&"plan", plan)
	sockets.set_meta(&"stack", stack)
	return sockets


func _pick(sockets: InfusionSockets, index: int, id: StringName) -> void:
	var plan: MagicAttackPlan = sockets.get_meta(&"plan")
	var before := plan.infusion.fields_to_dict()
	InfusionChoices.pick_element(plan, index, id)
	(sockets.get_meta(&"stack") as ArmedStack).remember_fields(plan, before)


func test_a_trimmed_shape_reads_carried_wished_and_banked() -> void:
	var s := _rearmed([&"lightning", 6], [&"", 0], {&"lightning": 4}).socket(SHAPE)
	assert_eq(s.line_text(), "3 of 6 · 4 banked")
	assert_string_contains(s.tooltip_text, "Set to 6; the pool pays 3 now and is 2 short of the rest.")
	assert_almost_eq(s.wished_run(), 1.0, 0.001, "a wish past the pool runs the whole edge")


func test_a_wish_carried_whole_reads_as_it_always_did() -> void:
	var s := _rearmed([&"lightning", 6], [&"", 0], {&"lightning": 6}).socket(SHAPE)
	assert_eq(s.line_text(), "6/6")
	assert_false(s.tooltip_text.contains("Set to"), s.tooltip_text)
	assert_eq(s.wished_run(), 0.0)


func test_a_trimmed_ride_reads_its_own_wish_beside_a_whole_shape() -> void:
	var sockets := _rearmed([&"lightning", 6], [&"lightning", 3], {&"lightning": 7})
	assert_eq(sockets.socket(SHAPE).line_text(), "6/7")
	assert_eq(sockets.socket(RIDE).line_text(), "1 of 3 · 7 banked")
	assert_string_contains(sockets.socket(RIDE).tooltip_text, "2 short of the rest", "9 for both, 7 banked")
	assert_almost_eq(sockets.socket(RIDE).wished_run(), 3.0 / 7.0, 0.001)


func test_a_ride_given_up_whole_shows_its_badge_waiting() -> void:
	var s := _rearmed([&"lightning", 6], [&"lightning", 3], {&"lightning": 6}).socket(RIDE)
	assert_true(s.is_remembered(), "inert, not filled and not innate")
	assert_eq(s.shown_id, &"lightning")
	assert_eq(s.line_text(), "0 of 3 · 6 banked")
	assert_string_contains(s.tooltip_text, "Set to 3; the pool pays 0 now and is 3 short of the rest.")


## The wished element shows, never the spell's innate Lightning.
func test_a_given_up_ride_shows_the_wished_element_and_a_right_click_forgets_it() -> void:
	var sockets := _rearmed([&"lightning", 6], [&"fire", 3], {&"lightning": 4, &"fire": 0})
	var ride := sockets.socket(RIDE)
	assert_eq(ride.shown_id, &"fire")
	assert_eq(ride.line_text(), "0 of 3 · 0 banked")
	_press(ride, MOUSE_BUTTON_RIGHT)
	assert_eq(ride.line_text(), "innate", "forgotten: the spell's default again")
	assert_eq(sockets.socket(SHAPE).line_text(), "3 of 6 · 4 banked", "the shape's wish stands")


func test_a_scroll_leaves_a_waiting_wish_alone() -> void:
	var sockets := _rearmed([&"lightning", 6], [&"fire", 3], {&"lightning": 4, &"fire": 0})
	var plan: MagicAttackPlan = sockets.get_meta(&"plan")
	assert_true(sockets.socket(RIDE).is_remembered(), "fixture: the ride only waits")
	_press(sockets.socket(SHAPE), MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(plan.infusion.shape_points, 1, "the forged shape steps down a level")
	for button: MouseButton in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
		_press(sockets.socket(RIDE), button)
		assert_eq(plan.infusion.ride_points, 0, "nothing forged, nothing stepped")
		assert_eq(sockets.socket(RIDE).line_text(), "0 of 3 · 0 banked", "the ride's wish stands")


## The pool pays the ride again once the shape is stepped down, and nothing
## re-fits a standing plan: the socket says how to get it, not what is missing.
func test_a_wish_the_pool_now_pays_says_to_arm_again() -> void:
	var sockets := _rearmed([&"lightning", 6], [&"lightning", 3], {&"lightning": 4})
	assert_eq(sockets.socket(RIDE).line_text(), "1 of 3 · 4 banked")
	assert_string_contains(sockets.socket(RIDE).tooltip_text, "5 short of the rest")
	_press(sockets.socket(SHAPE), MOUSE_BUTTON_RIGHT)
	_pick(sockets, SHAPE, &"lightning")
	assert_eq(sockets.socket(RIDE).line_text(), "1 of 3 · 4 banked")
	assert_string_contains(sockets.socket(RIDE).tooltip_text, "Set to 3; the pool pays it now, arm again to take it.")


func test_a_pool_moving_under_a_standing_plan_repaints_the_sockets() -> void:
	var sockets := _rearmed([&"lightning", 6], [&"", 0], {&"lightning": 4})
	var plan: MagicAttackPlan = sockets.get_meta(&"plan")
	TestPools.hold(self, plan.attacker, &"lightning", 5)
	assert_eq(sockets.socket(SHAPE).line_text(), "3 of 6 · 5 banked")
	TestPools.hold(self, plan.attacker, &"lightning", 6)
	(sockets.get_meta(&"stack") as ArmedStack).restore_fields(plan)
	assert_eq(sockets.socket(SHAPE).line_text(), "6/6", "the wish put back")
	assert_eq(sockets.socket(SHAPE).wished_run(), 0.0)


## A cast in flight has paid: its sockets keep the line they showed at the
## launch, over the pool as it was, until control is back.
func test_sockets_that_take_no_edit_hold_their_line_over_a_payment() -> void:
	var sockets := _rearmed([&"lightning", 6], [&"", 0], {&"lightning": 9})
	var plan: MagicAttackPlan = sockets.get_meta(&"plan")
	assert_eq(sockets.socket(SHAPE).line_text(), "6/9", "fixture")
	sockets.held_reason = "in flight"
	ElementPool.pay(plan.attacker, plan.element_bill())
	assert_eq(ElementPool.held(plan.attacker, &"lightning"), 3, "fixture: the shape is paid")
	assert_eq(sockets.socket(SHAPE).line_text(), "6/9", "what it showed at the launch")
	sockets.held_reason = ""
	assert_eq(sockets.socket(SHAPE).line_text(), "6/3", "let go: the pool as it stands")


# ── The readout follows an element socket's hover ───────────────────────────

func test_hovering_the_ride_socket_expands_only_the_ride_line() -> void:
	var plan := _plan(_caster({&"fire": 3, &"ice": 2}), _SPARK)
	plan.set_ride(&"fire", 2)
	plan.set_shape(&"ice", 1)
	var readout: CrucibleReadout = preload("res://ui/hud/command_tray/bodies/crucible_readout.tscn").instantiate()
	add_child_autofree(readout)
	readout.bind(plan)
	readout.set_hovered_socket(RIDE)
	var expanded := readout.line_nodes().filter(func(n: CrucibleReadoutLine) -> bool: return n.is_expanded())
	assert_eq(expanded.size(), 1, "one line expands")
	if expanded.size() == 1:
		assert_eq(expanded[0].line().kind, ReadoutLines.Kind.RIDE, "the ride line")
	readout.set_hovered_socket(SHAPE)
	var lit := readout.line_nodes().filter(func(n: CrucibleReadoutLine) -> bool: return n.is_highlighted())
	assert_eq(lit.size(), 1, "one line lights (a shape line has no detail to expand yet)")
	if lit.size() == 1:
		assert_eq(lit[0].line().kind, ReadoutLines.Kind.SHAPE, "the shape line")
	readout.set_hovered_socket(-1)
	assert_false(readout.line_nodes().any(func(n: CrucibleReadoutLine) -> bool: return n.is_expanded()),
			"unhover collapses")


# ── A socket on its own, and a plan that is not a cast ───────────────────────

const _SOCKET_SCENE := preload("res://ui/hud/command_tray/bodies/infusion_socket.tscn")


func _bare_socket() -> InfusionSocket:
	var s: InfusionSocket = _SOCKET_SCENE.instantiate()
	add_child_autofree(s)
	return s


func _volley(caster: Entity) -> RangedAttackPlan:
	var plan := RangedAttackPlan.new()
	plan.attacker = caster
	return plan


func _press(socket: InfusionSocket, button: MouseButton) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	socket._gui_input(ev)


func test_a_bare_socket_shows_a_volleys_stacks_and_nothing_for_a_reach() -> void:
	var plan := _volley(_caster({&"fire": 5}))
	plan.set_stacks(&"fire", 2)
	var stacks := _bare_socket()
	stacks.show_field(InfusionChoices.field_of(plan, RIDE))
	assert_eq(stacks.state, InfusionSocket.State.FILLED, "the stacks socket is filled")
	assert_eq(stacks.shown_id, &"fire")
	assert_eq(stacks.line_text(), "2/5", "its points over the pool: nothing else of a volley draws on it")
	assert_null(InfusionChoices.field_of(plan, SHAPE), "a volley has no reach field")
	var reach := _bare_socket()
	reach.show_field(InfusionChoices.field_of(plan, SHAPE))
	assert_eq(reach.state, InfusionSocket.State.EMPTY, "a socket shown no field reads empty")
	plan.clear_stacks()
	stacks.show_field(InfusionChoices.field_of(plan, RIDE))
	assert_eq(stacks.state, InfusionSocket.State.EMPTY, "no stacks and no default: empty")


func test_a_filled_element_socket_names_itself_in_its_tooltip() -> void:
	var plan := _plan(_caster({&"lightning": 10, &"fire": 7}), _SPARK)
	var s := _bare_socket()
	plan.set_shape(&"lightning", 6)
	s.show_field(InfusionChoices.field_of(plan, SHAPE))
	assert_eq(s.tooltip_text,
			"Shape: Lightning, 6 points (level 3), 10 banked. Scroll to step, click to change, right-click to empty",
			"a shape that climbs names its level")
	assert_eq(s.line_text(), "6/10", "the line under the socket is as it was")
	plan.set_shape(&"fire", 1)
	s.show_field(InfusionChoices.field_of(plan, SHAPE))
	assert_eq(s.tooltip_text, "Shape: Fire, 1 point, 7 banked. Scroll to step, click to change, right-click to empty",
			"a Fire shape has no level")
	plan.set_ride(&"fire", 3)
	s.show_field(InfusionChoices.field_of(plan, RIDE))
	assert_eq(s.tooltip_text, "Ride: Fire, 3 points, 7 banked. Scroll to step, click to change, right-click to empty")


func test_a_wheel_tick_on_an_element_socket_asks_for_one_step() -> void:
	var plan := _volley(_caster({&"fire": 5}))
	plan.set_stacks(&"fire", 2)
	var s := _bare_socket()
	s.index = RIDE
	s.show_field(InfusionChoices.field_of(plan, RIDE))
	watch_signals(s)
	_press(s, MOUSE_BUTTON_WHEEL_UP)
	assert_signal_emitted_with_parameters(s, "stepped", [RIDE, 1])
	_press(s, MOUSE_BUTTON_WHEEL_DOWN)
	assert_signal_emitted_with_parameters(s, "stepped", [RIDE, -1])
	s.show_empty()
	_press(s, MOUSE_BUTTON_WHEEL_UP)
	assert_signal_emit_count(s, "stepped", 3, "an empty one asks too: the rule says no, not the view")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_WHEEL_UP
	release.pressed = false
	s._gui_input(release)
	assert_signal_emit_count(s, "stepped", 3, "a tick's released half is no second step")
	s.disabled = true
	_press(s, MOUSE_BUTTON_WHEEL_UP)
	assert_signal_emit_count(s, "stepped", 3, "a disabled one asks for nothing")
	s.disabled = false
	s.index = 0
	_press(s, MOUSE_BUTTON_WHEEL_UP)
	assert_signal_emit_count(s, "stepped", 3, "nor does an aspect socket")


## A tick on an element socket never reaches the board's zoom; one on an aspect
## socket does. Pushed through the viewport, as a real tick arrives.
func test_an_element_socket_keeps_the_scroll_from_the_board() -> void:
	var s := _bare_socket()
	s.size = s.get_combined_minimum_size()
	await get_tree().process_frame
	for case: Array in [[RIDE, false, true], [SHAPE, true, true], [0, false, false]]:
		s.index = case[0]
		s.disabled = case[1]
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_WHEEL_UP
		ev.pressed = true
		ev.position = s.get_global_rect().get_center()
		ev.global_position = ev.position
		var unhandled := UnhandledProbe.new()
		add_child(unhandled)
		s.get_viewport().push_input(ev, true)
		assert_eq(unhandled.seen, 0 if case[2] else 1, "index %d, disabled %s" % [case[0], case[1]])
		unhandled.free()


class UnhandledProbe extends Node:
	var seen := 0

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			seen += 1


## "Banked" is the pool.
func test_a_volleys_stacks_socket_names_what_the_pool_holds() -> void:
	var plan := _volley(_caster({&"fire": 5}))
	plan.set_stacks(&"fire", 1)
	var stacks := _bare_socket()
	stacks.show_field(InfusionChoices.field_of(plan, RIDE))
	assert_eq(stacks.line_text(), "1/5", "fixture: the line reads over the pool")
	assert_string_contains(stacks.tooltip_text, "Fire, 1 point, 5 banked", "one pool, one figure")


## The tooltip's word is the tray's own caption over the socket.
func test_a_volleys_and_a_swings_sockets_are_named_as_their_trays_caption_them() -> void:
	var caster := _caster({&"fire": 5})
	var volley := _volley(caster)
	volley.set_stacks(&"fire", 1)
	var s := _bare_socket()
	s.show_field(InfusionChoices.field_of(volley, RIDE))
	assert_true(s.tooltip_text.begins_with("Stacks: Fire, 1 point"), s.tooltip_text)
	var swing := MeleeAttackPlan.new()
	swing.attacker = caster
	swing.elements.set_shape(&"fire", 2)
	s.show_field(InfusionChoices.field_of(swing, SHAPE))
	assert_true(s.tooltip_text.begins_with("Reach: Fire, 2 points"), s.tooltip_text)


func test_an_empty_element_socket_keeps_its_invitation_and_no_other_paint_keeps_the_name() -> void:
	var plan := _plan(_caster({&"fire": 7}), _SPARK)
	var s := _bare_socket()
	s.empty_tooltip = "Click to forge the shape's element"
	s.show_field(InfusionChoices.field_of(plan, SHAPE))
	assert_eq(s.tooltip_text, "Click to forge the shape's element", "nothing forged: the authored invitation")
	plan.set_shape(&"fire", 2)
	s.show_field(InfusionChoices.field_of(plan, SHAPE))
	assert_string_contains(s.tooltip_text, "Shape: Fire, 2 points", "fixture: filled, it names itself")
	s.show_remembered(ElementRoster.shared().by_id(&"fire").identity, "2/7", "No Fire left")
	assert_false(s.tooltip_text.contains("Shape:"), "a remembered setting reads its own tooltip")
	s.show_field(InfusionChoices.field_of(plan, SHAPE))
	s.held_reason = "in flight"
	assert_eq(s.tooltip_text, "in flight", "a held socket says why, as before")
	s.held_reason = ""
	plan.set_shape(&"", 0)
	s.show_field(InfusionChoices.field_of(plan, SHAPE))
	assert_eq(s.tooltip_text, "Click to forge the shape's element", "emptied: the invitation again")


func test_the_casts_sockets_read_over_the_whole_pool() -> void:
	var plan := _plan(_caster({&"fire": 5}), _SPARK)
	var sockets: InfusionSockets = _SOCKETS_SCENE.instantiate()
	add_child_autofree(sockets)
	sockets.bind(plan)
	plan.set_shape(&"fire", 2)
	plan.set_ride(&"fire", 1)
	assert_eq(sockets.socket(SHAPE).line_text(), "2/5")
	assert_eq(sockets.socket(RIDE).line_text(), "1/5")


func test_a_disabled_socket_reads_empty_and_neither_click_leaves_it() -> void:
	var plan := _volley(_caster({&"fire": 5}))
	plan.set_stacks(&"fire", 2)
	var s := _bare_socket()
	s.show_field(InfusionChoices.field_of(plan, RIDE))
	s.disabled = true
	assert_eq(s.state, InfusionSocket.State.EMPTY, "disabling empties what it showed")
	s.show_field(InfusionChoices.field_of(plan, RIDE))
	assert_eq(s.state, InfusionSocket.State.EMPTY, "and it reads empty whatever it is shown")
	assert_eq(s.line_text(), "")
	watch_signals(s)
	_press(s, MOUSE_BUTTON_LEFT)
	_press(s, MOUSE_BUTTON_RIGHT)
	assert_signal_not_emitted(s, "toggled")
	assert_signal_not_emitted(s, "cleared")
	s.disabled = false
	s.show_field(InfusionChoices.field_of(plan, RIDE))
	assert_eq(s.state, InfusionSocket.State.FILLED, "enabled again, it shows its field")
	_press(s, MOUSE_BUTTON_LEFT)
	assert_signal_emitted(s, "toggled")
