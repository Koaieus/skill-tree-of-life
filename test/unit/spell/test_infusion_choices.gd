extends GutTest

## [method InfusionChoices.entries]: the socket wheel's wedges — every aspect
## the caster holds, in roster order, with its held value, a check when it sits
## in another socket, a disabled reason when refused or out of capacity, and the
## exchange line "if socketed here". Plus the ghost socket's threshold:
## [method EntityStatBoard.next_threshold] over the `infusion_slots` ladder.

var h: SpellTestHelper


func before_each() -> void:
	h = SpellTestHelper.new()


## Each id in [param held] gets that count, and an element's pool as many points.
func _caster(held: Dictionary, intelligence: float = 10000.0) -> Entity:
	var graph := h.make_graph([[0, 1]], self)
	var atk := h.make_entity(graph, "ATK", Color.RED)
	var board := atk.stat_board
	board.intelligence.base_value = intelligence
	for aspect in AspectRoster.shared().aspects:
		if aspect.stat != null and board.get_stat(aspect.stat.id) != null:
			board.get_stat(aspect.stat.id).base_value = 0.0
	for id in held:
		board.facet(id, StatDef.Role.COUNT).base_value = float(held[id])
		if board.facet(id, StatDef.Role.POOL) != null:
			TestPools.hold(self, atk, id, int(held[id]))
	return atk


func _spell(capacity: float = INF, ingest_gain: int = 1) -> SpellDef:
	var spell := SpellDef.new()
	spell.name = "Test Bolt"
	spell.infusion_capacity = capacity
	spell.ingest_gain = ingest_gain
	return spell


func _plan(caster: Entity, spell: SpellDef) -> MagicAttackPlan:
	var plan := MagicAttackPlan.new()
	plan.attacker = caster
	plan.set_spell(spell)
	return plan


func _by_id(entries: Array[AspectWheelEntry]) -> Dictionary:
	var out := {}
	for e in entries:
		out[e.id] = e
	return out


func test_only_held_aspects_in_roster_order_with_their_values() -> void:
	var plan := _plan(_caster({&"poison": 5, &"curse": 3}), _spell())
	var entries := InfusionChoices.entries(plan, 0)
	var ids: Array[StringName] = []
	for e in entries:
		if ElementRoster.shared().by_id(e.id) == null:
			ids.append(e.id)
	var expected: Array[StringName] = []
	for aspect in AspectRoster.shared().aspects:
		if aspect.id() in [&"poison", &"curse"]:
			expected.append(aspect.id())
	assert_eq(ids, expected, "held only, roster order")
	var by := _by_id(entries)
	assert_eq((by[&"poison"] as AspectWheelEntry).value, 5)
	assert_eq((by[&"curse"] as AspectWheelEntry).value, 3)
	assert_not_null((by[&"poison"] as AspectWheelEntry).identity, "tint and badge source")
	assert_eq((by[&"poison"] as AspectWheelEntry).hub_text,
			InfusionExchange.line(plan.spell, &"poison", 5), "the line if socketed here")


func test_a_refused_aspect_is_disabled_with_a_reason() -> void:
	var plan := _plan(_caster({&"poison": 5}), _spell(INF, 0))
	var e: AspectWheelEntry = InfusionChoices.entries(plan, 0)[0]
	assert_false(e.is_pickable())
	assert_string_contains(e.disabled_reason, "refused by Test Bolt")
	assert_eq(e.hub_text, "refused")


func test_an_aspect_in_another_socket_is_checked() -> void:
	var plan := _plan(_caster({&"poison": 5, &"curse": 3}), _spell())
	plan.set_socket(0, &"poison")
	var by := _by_id(InfusionChoices.entries(plan, 1))
	assert_true((by[&"poison"] as AspectWheelEntry).checked, "in socket 0")
	assert_false((by[&"curse"] as AspectWheelEntry).checked)
	var own := _by_id(InfusionChoices.entries(plan, 0))
	assert_false((own[&"poison"] as AspectWheelEntry).checked, "its own socket is not 'another'")


func test_exhausted_capacity_disables_and_the_line_reads_capacity_left() -> void:
	var plan := _plan(_caster({&"poison": 4, &"curse": 3}), _spell(6.0))
	plan.set_socket(0, &"poison")
	var by := _by_id(InfusionChoices.entries(plan, 1))
	assert_eq((by[&"curse"] as AspectWheelEntry).hub_text,
			InfusionExchange.line(plan.spell, &"curse", 2), "6 - 4 = 2 left")
	plan.set_socket(0, &"")
	var spell := _spell(4.0)
	var full := _plan(_caster({&"poison": 4, &"curse": 3}), spell)
	full.set_socket(0, &"poison")
	var curse: AspectWheelEntry = _by_id(InfusionChoices.entries(full, 1))[&"curse"]
	assert_false(curse.is_pickable(), "no capacity left")
	assert_string_contains(curse.disabled_reason.to_lower(), "capacity")


## The capacity reason names the cap in force ([method MagicAttackPlan.capacity]),
## not the spell's base: ATK owns n0 - n1 - n2 (owned degrees 1 / 2 / 1) and a
## min_degree-1 spell, so with no target the best eligible caster (n1) carries
## one degree above base.
func test_the_capacity_reason_names_the_cap_in_force() -> void:
	var graph := h.make_graph([[0, 1], [1, 2], [1, 3]], self)
	var atk := h.make_entity(graph, "ATK", Color.RED)
	var def := h.make_entity(graph, "DEF", Color.BLUE)
	h.assign_owner(graph, atk, [0, 1, 2])
	h.assign_owner(graph, def, [3])
	var board := atk.stat_board
	board.intelligence.base_value = 1000.0
	for aspect in AspectRoster.shared().aspects:
		if aspect.stat != null and board.get_stat(aspect.stat.id) != null:
			board.get_stat(aspect.stat.id).base_value = 0.0
	for id in [&"poison", &"curse"]:
		board.facet(id, StatDef.Role.COUNT).base_value = 50.0
	var spell := _spell(4.0)
	spell.min_degree = 1
	spell.infusion_capacity_per_degree = 3
	var t := NodeTargeting.new()
	t.ownership_filter = SkillNode.Ownership.HOSTILE
	var f := HopRangeFinder.new()
	f.max_hops = 0
	t.range_finder = f
	spell.targeting = t
	var plan := _plan(atk, spell)
	var cap := plan.capacity()
	assert_ne(cap, plan.base_capacity(), "guard: an overqualified caster is eligible")
	plan.set_socket(0, &"poison")
	assert_eq(plan.infusion.total_points(), cap, "guard: the socket filled to the cap in force")
	var curse: AspectWheelEntry = _by_id(InfusionChoices.entries(plan, 1))[&"curse"]
	assert_false(curse.is_pickable())
	assert_string_contains(curse.disabled_reason, "(%d points)" % cap)


func test_next_threshold_walks_the_infusion_slots_ladder() -> void:
	for row in [[5.0, 10.0], [10.0, 100.0], [99.0, 100.0], [100.0, 1000.0]]:
		var board := _caster({}, row[0]).stat_board as EntityStatBoard
		assert_eq(board.next_threshold(&"infusion_slots"), row[1], "INT %d" % row[0])
	var top := _caster({}, 1000.0).stat_board as EntityStatBoard
	assert_eq(top.next_threshold(&"infusion_slots"), INF, "the cap: no ghost")
	assert_eq(top.next_threshold(&"strength"), INF, "no threshold formula derives it")


func test_next_breakpoint_is_the_first_unreached_rung() -> void:
	var f := ThresholdFormula.new()
	f.breakpoints = [10.0, 100.0]
	assert_eq(f.next_breakpoint(0.0), 10.0)
	assert_eq(f.next_breakpoint(10.0), 100.0, "reached at equality, as compute counts")
	assert_eq(f.next_breakpoint(100.0), INF)


func test_element_counts_show_after_aspects_tinted_and_unpickable() -> void:
	var plan := _plan(_caster({&"poison": 2, &"fire": 4, &"ice": 0}), _spell())
	var entries := InfusionChoices.entries(plan, 0)
	var by := _by_id(entries)
	assert_true(by.has(&"fire"), "held Fire attunement is offered")
	assert_eq(by[&"ice"].value, 0, "a zero count still shows, unlike aspects")
	assert_eq(by[&"ice"].hub_text, "Ice attunement: 0")
	var fire: AspectWheelEntry = by[&"fire"]
	assert_eq(fire.value, 4)
	assert_eq(fire.hub_text, "Fire attunement: 4")
	assert_eq(fire.identity, ElementRoster.shared().by_id(&"fire").identity)
	assert_false(fire.is_pickable())
	assert_eq(entries.back().id, &"lightning", "elements follow the aspects")


func test_default_entity_shows_all_three_element_counts() -> void:
	var caster := _caster({})
	var entries := InfusionChoices.entries(_plan(caster, _spell()), 0)
	var by := _by_id(entries)
	for id in [&"fire", &"ice", &"lightning"]:
		assert_true(by.has(id), "%s shown on a default entity" % id)
	# default_value is 0 today; #1809 raises it to 1.
	assert_eq(by[&"fire"].value, AspectCurrency.cap_of(caster, &"fire_element"))


## A 6-hop test spell; [param refusing]: its Ice concentrate row has gain 0.
func _walk_spell(refusing: bool) -> SpellDef:
	var spell := _spell()
	var prop := PropagationConfig.new()
	prop.max_hops = 6
	spell.propagation = prop
	if refusing:
		var row := AspectIntake.new()
		row.identity = ElementRoster.shared().by_id(&"ice").identity
		row.affinity_gain = 0
		row.use = ConcentrateUse.new()
		spell.intakes = [row] as Array[AspectIntake]
	return spell


func test_the_shape_socket_greys_a_refused_ice_and_the_ride_socket_offers_it() -> void:
	var held := {&"fire": 2, &"lightning": 2, &"ice": 2}
	var spell := _walk_spell(true)
	var plan := _plan(_caster(held), spell)
	var shape := _by_id(InfusionChoices.entries(plan, InfusionChoices.SHAPE_SOCKET))
	assert_true(shape.has(&"ice"), "the shape socket offers Ice")
	if shape.has(&"ice"):
		assert_string_contains((shape[&"ice"] as AspectWheelEntry).disabled_reason, spell.name,
				"greyed with a reason naming the spell")
	for id in [&"fire", &"lightning"]:
		assert_eq((shape[id] as AspectWheelEntry).disabled_reason, "", "%s is never greyed for a refusal" % id)
	var before := plan.infusion.shape_of(spell)
	assert_false(InfusionChoices.pick_element(plan, InfusionChoices.SHAPE_SOCKET, &"ice"), "the pick is a no-op")
	assert_eq(plan.infusion.shape_of(spell), before, "shape_of unchanged")
	var ride := _by_id(InfusionChoices.entries(plan, InfusionChoices.RIDE_SOCKET))
	assert_eq((ride[&"ice"] as AspectWheelEntry).disabled_reason, "", "the ride socket offers Ice")
	assert_true(InfusionChoices.pick_element(plan, InfusionChoices.RIDE_SOCKET, &"ice"))
	assert_eq(plan.infusion.ride_of(spell), &"ice", "the ride takes Ice")


func test_with_no_ice_row_the_shape_socket_offers_ice() -> void:
	var plan := _plan(_caster({&"fire": 2, &"lightning": 2, &"ice": 2}), _walk_spell(false))
	var shape := _by_id(InfusionChoices.entries(plan, InfusionChoices.SHAPE_SOCKET))
	for id in [&"fire", &"lightning", &"ice"]:
		assert_eq((shape[id] as AspectWheelEntry).disabled_reason, "", "%s not greyed" % id)


## The points element socket [param field] forges after a pick of [param id] and
## each of the steps up that follow it, [param edits] in all.
func _climb(plan: MagicAttackPlan, field: int, id: StringName, edits: int) -> Array[int]:
	var out: Array[int] = []
	for i in edits:
		if i == 0:
			InfusionChoices.pick_element(plan, field, id)
		else:
			InfusionChoices.step_element(plan, field, 1)
		out.append(plan.infusion.shape_points if field == InfusionChoices.SHAPE_SOCKET
				else plan.infusion.ride_points)
	return out


func _shape_entry(plan: MagicAttackPlan, id: StringName) -> AspectWheelEntry:
	return _by_id(InfusionChoices.entries(plan, InfusionChoices.SHAPE_SOCKET))[id]


func test_a_lightning_shape_steps_level_by_level() -> void:
	var plan := _plan(_caster({&"lightning": 10}), _walk_spell(false))
	assert_eq(_climb(plan, InfusionChoices.SHAPE_SOCKET, &"lightning", 4), [1, 3, 6, 10] as Array[int])


func test_a_level_the_pool_cannot_pay_is_not_taken_and_the_entry_says_what_is_missing() -> void:
	var plan := _plan(_caster({&"lightning": 5}), _walk_spell(false))
	assert_false(_shape_entry(plan, &"lightning").hub_text.contains("more for"), "nothing forged yet")
	InfusionChoices.pick_element(plan, InfusionChoices.SHAPE_SOCKET, &"lightning")
	assert_false(_shape_entry(plan, &"lightning").hub_text.contains("more for"), "level 2 is payable")
	assert_true(InfusionChoices.step_element(plan, InfusionChoices.SHAPE_SOCKET, 1))
	assert_eq(plan.infusion.shape_points, 3, "sanity: level 2")
	assert_false(InfusionChoices.step_element(plan, InfusionChoices.SHAPE_SOCKET, 1))
	assert_eq(plan.infusion.shape_points, 3, "5 held cannot pay the 6 of level 3")
	var entry := _shape_entry(plan, &"lightning")
	assert_string_contains(entry.hub_text, "3 more for level 3")
	assert_true(entry.checked and entry.is_pickable(), "still lit and checked")


## "N more" is a promise the pool can keep: a level that costs more than the
## pool's cap is never named.
func test_a_level_past_the_pools_cap_is_not_offered() -> void:
	var caster := _caster({&"lightning": 28})
	assert_lt(ElementPool.cap(caster, &"lightning"), EdgeGoOff.points_for_level(8),
			"fixture: level 8 costs more than the pool banks")
	var plan := _plan(caster, _walk_spell(false))
	assert_eq(_climb(plan, InfusionChoices.SHAPE_SOCKET, &"lightning", 7)[6], 28, "fixture: level 7")
	assert_eq(_shape_entry(plan, &"lightning").hub_text, "Lightning 28 · all 28 in",
			"level 8 costs 36, which no banking reaches")
	var saving := _plan(_caster({&"lightning": 10}), _walk_spell(false))
	assert_eq(_climb(saving, InfusionChoices.SHAPE_SOCKET, &"lightning", 4)[3], 10, "fixture: level 4")
	assert_eq(_shape_entry(saving, &"lightning").hub_text, "5 more for level 5",
			"level 5 costs 15, which the pool can bank")


func test_the_cap_alone_says_which_loads_are_reachable() -> void:
	var field := InfusionChoices.field_of(_plan(_caster({}), _walk_spell(false)), InfusionChoices.SHAPE_SOCKET)
	assert_true(field.reachable(&"lightning", 15), "level 5")
	assert_true(field.reachable(&"lightning", 28), "level 7")
	assert_false(field.reachable(&"lightning", 36), "level 8")


## A full bank is the only top of a load: 28 is the last level 30 points pay.
func test_a_full_bank_climbs_a_lightning_shape_to_level_seven() -> void:
	var plan := _plan(_caster({&"lightning": 30}), _walk_spell(false))
	assert_eq(_climb(plan, InfusionChoices.SHAPE_SOCKET, &"lightning", 8),
			[1, 3, 6, 10, 15, 21, 28, 28] as Array[int])


## A Lightning ride on the same pool counts against what the next level can take.
func test_a_ride_on_the_same_pool_holds_the_next_level_back() -> void:
	var plan := _plan(_caster({&"lightning": 6}), _walk_spell(false))
	InfusionChoices.pick_element(plan, InfusionChoices.RIDE_SOCKET, &"lightning")
	assert_eq(_climb(plan, InfusionChoices.SHAPE_SOCKET, &"lightning", 3), [1, 3, 3] as Array[int])


func test_fire_and_ice_shapes_and_every_ride_step_by_one() -> void:
	var held := {&"fire": 10, &"ice": 10, &"lightning": 10}
	for id in [&"fire", &"ice"]:
		var plan := _plan(_caster(held), _walk_spell(false))
		assert_eq(_climb(plan, InfusionChoices.SHAPE_SOCKET, id, 3), [1, 2, 3] as Array[int], "%s shape" % id)
	for id in [&"fire", &"ice", &"lightning"]:
		var plan := _plan(_caster(held), _walk_spell(false))
		assert_eq(_climb(plan, InfusionChoices.RIDE_SOCKET, id, 3), [1, 2, 3] as Array[int], "%s ride" % id)


# ── The step a pick or a scroll would take, and the hub line ─────────────────

## A cast holding [param payable] of [param id], [param forged] of them in
## element socket [param field].
func _forged(field: int, id: StringName, payable: int, forged: int) -> MagicAttackPlan:
	var plan := _plan(_caster({id: payable}), _walk_spell(false))
	if field == InfusionChoices.SHAPE_SOCKET:
		plan.set_shape(id, forged)
	else:
		plan.set_ride(id, forged)
	return plan


func _points_in(plan: MagicAttackPlan, field: int) -> int:
	return plan.infusion.shape_points if field == InfusionChoices.SHAPE_SOCKET \
			else plan.infusion.ride_points


## `[field, id, payable, forged, the points after one step up]`; an empty
## socket's step up is its first pick.
func _step_rows() -> Array:
	var shape := InfusionChoices.SHAPE_SOCKET
	var ride := InfusionChoices.RIDE_SOCKET
	var rows := [
		[shape, &"lightning", 10, 0, 1],
		[shape, &"lightning", 10, 1, 3],
		[shape, &"lightning", 10, 3, 6],
		[shape, &"lightning", 10, 6, 10],
		[shape, &"lightning", 10, 10, 10],
		[shape, &"lightning", 5, 3, 3],
	]
	for id in [&"fire", &"ice"]:
		rows.append_array([[shape, id, 3, 0, 1], [shape, id, 3, 2, 3], [shape, id, 3, 3, 3]])
	for id in [&"fire", &"ice", &"lightning"]:
		rows.append_array([[ride, id, 3, 0, 1], [ride, id, 3, 2, 3], [ride, id, 3, 3, 3]])
	return rows


func test_step_of_answers_the_points_a_pick_would_leave() -> void:
	for row in _step_rows():
		var plan := _forged(row[0], row[1], row[2], row[3])
		var points: int = InfusionChoices.step_of(plan, row[0], row[1]) if row[3] == 0 \
				else InfusionChoices.stepped_after(plan, row[0], 1)[1]
		assert_eq(points, row[4],
				"socket %d, %s: %d of %d payable" % [row[0], row[1], row[3], row[2]])
		assert_eq(_points_in(plan, row[0]), row[3], "asking writes nothing")
	var plan := _forged(InfusionChoices.SHAPE_SOCKET, &"fire", 3, 2)
	assert_eq(InfusionChoices.step_of(plan, InfusionChoices.SHAPE_SOCKET, InfusionChoices.CLEAR), 0,
			"the clear wedge empties the socket")


func test_a_pick_leaves_the_socket_at_step_ofs_answer() -> void:
	for row in _step_rows():
		var plan := _forged(row[0], row[1], row[2], row[3])
		var first: bool = row[3] == 0
		var step: int = InfusionChoices.step_of(plan, row[0], row[1]) if first \
				else InfusionChoices.stepped_after(plan, row[0], 1)[1]
		var taken := InfusionChoices.pick_element(plan, row[0], row[1]) if first \
				else InfusionChoices.step_element(plan, row[0], 1)
		var label := "socket %d, %s: %d of %d payable" % [row[0], row[1], row[3], row[2]]
		assert_eq(_points_in(plan, row[0]), step, label)
		assert_eq(taken, step != row[3], label + ": answers whether the plan changed")
	var plan := _forged(InfusionChoices.RIDE_SOCKET, &"fire", 3, 2)
	var step := InfusionChoices.step_of(plan, InfusionChoices.RIDE_SOCKET, InfusionChoices.CLEAR)
	InfusionChoices.pick_element(plan, InfusionChoices.RIDE_SOCKET, InfusionChoices.CLEAR)
	assert_eq(_points_in(plan, InfusionChoices.RIDE_SOCKET), step, "the clear wedge")


## `[field, id, payable, forged, after a step up, after a step down]`.
func _scroll_rows() -> Array:
	return [
		[_SHAPE, &"fire", 7, 3, 4, 2],
		[_RIDE, &"fire", 7, 1, 2, 0],
		[_SHAPE, &"lightning", 10, 6, 10, 3],
		[_SHAPE, &"lightning", 9, 6, 6, 3],
		[_SHAPE, &"lightning", 10, 1, 3, 0],
	]


func test_a_step_moves_the_socket_one_up_or_one_down() -> void:
	for row in _scroll_rows():
		var label := "socket %d, %s: %d of %d payable" % [row[0], row[1], row[3], row[2]]
		for direction: int in [1, -1]:
			var want: int = row[4] if direction > 0 else row[5]
			var held := [row[1], want] if want > 0 else [&"", 0]
			var plan := _forged(row[0], row[1], row[2], row[3])
			assert_eq(InfusionChoices.stepped_after(plan, row[0], direction), held, label)
			assert_eq(_points_in(plan, row[0]), row[3], "asking writes nothing")
			assert_eq(InfusionChoices.step_element(plan, row[0], direction), want != row[3], label)
			assert_eq(InfusionChoices.field_of(plan, row[0]).forged(), held, label)


func test_an_empty_socket_takes_no_step() -> void:
	var plan := _forged(_RIDE, &"fire", 7, 1)
	assert_true(InfusionChoices.step_element(plan, _RIDE, -1), "control: the last point steps out")
	for direction: int in [1, -1]:
		assert_eq(InfusionChoices.stepped_after(plan, _RIDE, direction), [&"", 0])
		assert_false(InfusionChoices.step_element(plan, _RIDE, direction), "nothing forged, no step")
	assert_eq(plan.infusion.ride_points, 0)


func test_a_pick_of_the_element_in_the_socket_changes_nothing() -> void:
	for row in _scroll_rows():
		var label := "socket %d, %s: %d of %d payable" % [row[0], row[1], row[3], row[2]]
		var plan := _forged(row[0], row[1], row[2], row[3])
		var direction := 1 if row[4] != row[3] else -1
		assert_true(InfusionChoices.step_element(plan, row[0], direction), label + ": control, a step moves it")
		var standing := InfusionChoices.field_of(plan, row[0]).forged()
		assert_eq(InfusionChoices.held_after(plan, row[0], row[1]), standing, label)
		assert_false(InfusionChoices.pick_element(plan, row[0], row[1]), label)
		assert_eq(InfusionChoices.field_of(plan, row[0]).forged(), standing, label)
		var entry: AspectWheelEntry = _by_id(InfusionChoices.entries(plan, row[0]))[row[1]]
		assert_true(entry.checked and entry.is_pickable(), label + ": still lit and checked")


## A greyed wedge and a fresh element both answer "1" over a socket holding one
## point of another element: [method InfusionChoices.held_after] tells them apart.
func test_held_after_names_the_element_the_socket_would_hold() -> void:
	var plan := _plan(_caster({&"lightning": 3, &"fire": 2}), _walk_spell(false))
	plan.set_shape(&"lightning", 1)
	var shape := InfusionChoices.SHAPE_SOCKET
	assert_eq(InfusionChoices.held_after(plan, shape, &"fire"), [&"fire", 1], "a fresh element takes the socket")
	assert_eq(InfusionChoices.held_after(plan, shape, &"ice"), [&"lightning", 1],
			"a wedge with nothing in its pool leaves the socket as it is")
	assert_eq(InfusionChoices.step_of(plan, shape, &"ice"), 1, "and its step is the present points")
	assert_eq(InfusionChoices.held_after(plan, shape, InfusionChoices.CLEAR), [&"", 0])


func _hub(plan: MagicAttackPlan, field: int, id: StringName) -> String:
	return (_by_id(InfusionChoices.entries(plan, field))[id] as AspectWheelEntry).hub_text


func test_the_hub_line_says_the_step_and_what_the_pool_keeps() -> void:
	var shape := InfusionChoices.SHAPE_SOCKET
	var ride := InfusionChoices.RIDE_SOCKET
	assert_eq(_hub(_forged(shape, &"lightning", 10, 3), shape, &"lightning"), "Lightning 3 · 7 left",
			"the element in the socket: a pick of it takes no step")
	assert_eq(_hub(_forged(ride, &"fire", 7, 0), ride, &"fire"), "Fire 0 → 1 · 6 left",
			"an empty socket steps from 0")
	assert_eq(_hub(_forged(ride, &"fire", 7, 7), ride, &"fire"), "Fire 7 · all 7 in",
			"at the top of what it may hold")
	var swap := _plan(_caster({&"lightning": 3, &"fire": 2}), _walk_spell(false))
	swap.set_shape(&"lightning", 1)
	assert_eq(_hub(swap, shape, &"fire"), "Fire 0 → 1 · 1 left", "another element's points are not this one's")


func test_the_hub_line_of_a_level_out_of_reach_says_what_is_missing_or_what_is_left() -> void:
	var shape := InfusionChoices.SHAPE_SOCKET
	var caster := _caster({&"lightning": 10})
	TestPools.hold(self, caster, &"lightning", 8)
	var plan := _plan(caster, _walk_spell(false))
	plan.set_shape(&"lightning", 6)
	assert_eq(_hub(plan, shape, &"lightning"), "4 more for level 4", "8 of a pool that can bank the 10")
	var small := _caster({})
	small.stat_board.facet(&"lightning", StatDef.Role.POOL).base_value = 8.0
	TestPools.hold(self, small, &"lightning", 8)
	var capped := _plan(small, _walk_spell(false))
	capped.set_shape(&"lightning", 6)
	assert_eq(ElementPool.cap(small, &"lightning"), 8, "fixture: the pool never banks level 4's 10")
	assert_eq(_hub(capped, shape, &"lightning"), "Lightning 6 · 2 left",
			"no step and no promise: the points in, and what the pool keeps")


## The mark is the wedge's; the hub line carries the step alone.
func test_the_adds_and_replaces_mark_stays_off_the_hub_line() -> void:
	var bolt: SpellDef = load("res://attack/spell/defs/lightning_bolt.tres")
	var plan := _plan(_caster({&"fire": 3, &"lightning": 3}), bolt)
	var ride := _by_id(InfusionChoices.entries(plan, InfusionChoices.RIDE_SOCKET))
	assert_eq((ride[&"fire"] as AspectWheelEntry).mark, AspectWheelEntry.MARK_REPLACES, "fixture: marked")
	assert_eq((ride[&"fire"] as AspectWheelEntry).hub_text, "Fire 0 → 1 · 2 left")
	assert_eq((ride[&"lightning"] as AspectWheelEntry).hub_text, "Lightning 0 → 1 · 2 left")


# ── A plan that is not a cast: a volley's stacks ─────────────────────────────

const _SHAPE := InfusionChoices.SHAPE_SOCKET
const _RIDE := InfusionChoices.RIDE_SOCKET


## A volley that is always a scout shot.
class ScoutVolley extends RangedAttackPlan:
	func is_scout_shot() -> bool:
		return true


func _volley(caster: Entity) -> RangedAttackPlan:
	var plan := RangedAttackPlan.new()
	plan.attacker = caster
	return plan


func _ids(entries: Array[AspectWheelEntry]) -> Array:
	return entries.map(func(e: AspectWheelEntry) -> StringName: return e.id)


## The stacks [param plan] carries after a pick of [param id] and each of the
## steps up that follow it, [param edits] in all.
func _volley_climb(plan: RangedAttackPlan, id: StringName, edits: int) -> Array[int]:
	var out: Array[int] = []
	for i in edits:
		if i == 0:
			InfusionChoices.pick_element(plan, _RIDE, id)
		else:
			InfusionChoices.step_element(plan, _RIDE, 1)
		out.append(plan.effective_elements().ride_points)
	return out


func test_a_volley_offers_all_three_elements_as_stacks_and_none_as_a_reach() -> void:
	var plan := _volley(_caster({&"fire": 5, &"ice": 5, &"lightning": 5}))
	assert_true(InfusionChoices.entries(plan, _SHAPE).is_empty(), "a volley has no reach to pick")
	assert_eq(_ids(InfusionChoices.entries(plan, _RIDE)), [&"fire", &"ice", &"lightning"], "the stacks")
	plan.set_stacks(&"ice", 1)
	assert_eq(_ids(InfusionChoices.entries(plan, _RIDE)),
			[&"fire", &"ice", &"lightning", InfusionChoices.CLEAR], "set stacks offer their clear")
	assert_true(InfusionChoices.entries(plan, _SHAPE).is_empty(), "and a loaded volley still no reach")


func test_a_volleys_stacks_step_a_point_at_a_time() -> void:
	var held := {&"fire": 10, &"ice": 10, &"lightning": 10}
	for id in [&"fire", &"ice", &"lightning"]:
		assert_eq(_volley_climb(_volley(_caster(held)), id, 3), [1, 2, 3] as Array[int],
				"%s stacks, a point a step" % id)
	assert_eq(_volley_climb(_volley(_caster(held)), &"lightning", 4), [1, 2, 3, 4] as Array[int],
			"Lightning stacks never climb by level")


func test_a_full_bank_steps_a_volleys_stacks_to_all_it_holds() -> void:
	var steps := _volley_climb(_volley(_caster({&"fire": 30})), &"fire", 31)
	assert_eq(steps[10], 11, "past 10")
	assert_eq(steps[29], 30, "to the whole bank")
	assert_eq(steps[30], 30, "and no further")


func test_a_volleys_stacks_step_down_to_empty() -> void:
	var plan := _volley(_caster({&"fire": 5}))
	plan.set_stacks(&"fire", 2)
	var seen: Array[int] = []
	for direction: int in [1, -1, -1, -1]:
		assert_true(InfusionChoices.step_element(plan, _RIDE, direction))
		seen.append(plan.elements.ride_points)
	assert_eq(seen, [3, 2, 1, 0] as Array[int])
	assert_eq(plan.elements.ride_element, &"", "emptied as a clear empties it")


## A swing that spends [member beside] on its addons.
class LadenSwing extends MeleeAttackPlan:
	var beside: Dictionary[StringName, int] = {}

	func element_bill_beside_reach() -> Dictionary[StringName, int]:
		return beside


func test_a_swings_step_up_reads_what_the_addons_leave() -> void:
	var plan := LadenSwing.new()
	plan.attacker = _caster({&"fire": 4})
	plan.beside = {&"fire": 1}
	plan.set_reach(&"fire", 2)
	assert_true(InfusionChoices.step_element(plan, _SHAPE, 1), "the addons leave 3")
	assert_eq(plan.elements.shape_points, 3)
	assert_false(InfusionChoices.step_element(plan, _SHAPE, 1), "the fourth is the addon's")
	assert_eq(plan.elements.shape_points, 3)


## A swing's reach is not trimmed when its pool falls, so it may stand past the offer.
func test_a_step_up_never_lowers_a_reach_past_the_offer() -> void:
	var plan := LadenSwing.new()
	plan.attacker = _caster({&"fire": 3})
	plan.set_reach(&"fire", 2)
	assert_true(InfusionChoices.step_element(plan, _SHAPE, 1), "control: payable")
	TestPools.hold(self, plan.attacker, &"fire", 1)
	assert_eq(InfusionChoices.stepped_after(plan, _SHAPE, 1), [&"fire", 3], "past the offer: as it stands")
	assert_false(InfusionChoices.step_element(plan, _SHAPE, 1))
	assert_true(InfusionChoices.step_element(plan, _SHAPE, -1), "a step down is never refused")
	assert_eq(plan.elements.shape_points, 2)


func test_a_volley_pick_the_pool_cannot_pay_is_refused() -> void:
	var plan := _volley(_caster({&"fire": 2}))
	plan.set_stacks(&"fire", 2)
	watch_signals(plan)
	assert_false(InfusionChoices.step_element(plan, _RIDE, 1), "no third Fire point to take")
	assert_eq(plan.elements.ride_points, 2, "the stacks stand")
	assert_signal_not_emitted(plan, "state_changed")
	var bolt: AspectWheelEntry = _by_id(InfusionChoices.entries(plan, _RIDE)).get(&"lightning")
	assert_not_null(bolt, "the Lightning wedge")
	if bolt != null:
		assert_eq(bolt.disabled_reason,
				"no %s left" % ElementRoster.shared().by_id(&"lightning").identity.noun)
	assert_false(InfusionChoices.pick_element(plan, _RIDE, &"lightning"), "an empty pool gives no stacks")
	assert_eq(plan.elements.ride_element, &"fire", "the stacks are as they were")


func test_a_volleys_clear_goes_through_its_verb() -> void:
	var plan := _volley(_caster({&"fire": 5}))
	plan.set_stacks(&"fire", 1)
	assert_true(InfusionChoices.pick_element(plan, _RIDE, InfusionChoices.CLEAR), "the stacks' clear")
	assert_eq(plan.elements.ride_points, 0, "the stacks are gone")
	assert_false(InfusionChoices.pick_element(plan, _RIDE, InfusionChoices.CLEAR), "nothing left to clear")


func test_a_volley_has_a_stacks_field_and_no_reach_field() -> void:
	var caster := _caster({&"fire": 5, &"lightning": 5})
	var volley := _volley(caster)
	volley.set_stacks(&"fire", 1)
	assert_null(InfusionChoices.field_of(volley, _SHAPE), "a volley has no reach field")
	var stacks := InfusionChoices.field_of(volley, _RIDE)
	assert_not_null(stacks, "a volley has a stacks field")
	if stacks == null:
		return
	assert_eq(stacks.socket, _RIDE, "on the ride socket")
	assert_eq(stacks.title(), "Stacks")
	assert_eq(stacks.forged(), [&"fire", 1])
	assert_eq(stacks.over(&"fire"), 5, "nothing else of the volley draws on the pool")
	assert_false(stacks.climbs(&"lightning"), "stacks never climb by level")
	for id in [&"fire", &"lightning"]:
		assert_false(InfusionChoices.pick_element(volley, _SHAPE, id), "a reach pick of %s is not taken" % id)
	assert_eq(volley.elements.shape_points, 0, "and writes nothing")
	var cast := _plan(caster, _walk_spell(false))
	cast.set_shape(&"fire", 2)
	cast.set_ride(&"fire", 1)
	var shape := InfusionChoices.field_of(cast, _SHAPE)
	assert_eq(shape.over(&"fire"), 5, "a cast's socket reads over the pool")
	assert_eq(shape.budget(&"fire"), 4, "and offers what the ride leaves")


func test_a_scout_shot_offers_nothing_and_takes_no_pick() -> void:
	var plan := ScoutVolley.new()
	plan.attacker = _caster({&"fire": 5})
	plan.elements.set_ride(&"fire", 2)
	assert_true(InfusionChoices.entries(plan, _RIDE).is_empty(), "no stacks on a scout shot")
	assert_true(InfusionChoices.entries(plan, _SHAPE).is_empty(), "and no reach, as on any volley")
	assert_false(InfusionChoices.pick_element(plan, _RIDE, &"fire"))
	assert_false(InfusionChoices.pick_element(plan, _RIDE, InfusionChoices.CLEAR))
	assert_eq(plan.elements.ride_points, 2, "what the volley was set to is kept")


func test_no_plan_has_no_field() -> void:
	assert_null(InfusionChoices.field_of(null, _SHAPE))
	assert_true(InfusionChoices.entries(null, _SHAPE).is_empty())
	assert_false(InfusionChoices.pick_element(null, _SHAPE, &"fire"))


func test_a_cast_pick_answers_whether_the_plan_changed() -> void:
	var plan := _plan(_caster({&"fire": 2}), _walk_spell(false))
	assert_false(InfusionChoices.pick_element(plan, _SHAPE, InfusionChoices.CLEAR), "nothing to clear")
	assert_true(InfusionChoices.pick_element(plan, _SHAPE, &"fire"), "the first point")
	assert_true(InfusionChoices.step_element(plan, _SHAPE, 1), "the second")
	assert_false(InfusionChoices.step_element(plan, _SHAPE, 1), "the pool holds no third")
	assert_eq(plan.infusion.shape_points, 2, "the shape stands")
