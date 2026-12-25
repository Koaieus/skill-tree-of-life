extends GutTest

## The turn panel's element rows: one per [ElementRoster] element, its badge,
## the points banked in its pool, and "+N" = its count, the income a turn start
## adds. The two numbers do not bound each other. An armed attack's bill is
## marked on the number until its launch pays it. How the rows look is judged in
## a running level, not here.

const _PANEL := preload("res://ui/hud/turn_resources_panel/turn_resources_panel.tscn")
const _ArmingCtl := preload("res://test/support/arming_ctl.gd")
const _HEAT := preload("res://skill_node/addons/defs/heat_addon.tscn")
const _COLD := preload("res://skill_node/addons/defs/cold_addon.tscn")

var _panel: TurnResourcesPanel
var _caster: Entity
var _ctl: PlayerInputController
## N0 and N1 the caster's and N2 a hostile's, in a line; N3 the caster's, off N1.
var _nodes: Array[SkillNode] = []


func before_each() -> void:
	_panel = _PANEL.instantiate()
	add_child_autofree(_panel)
	await get_tree().process_frame


func _elements() -> Array[Element]:
	return ElementRoster.shared().elements


func _index_of(id: StringName) -> int:
	return _elements().find(ElementRoster.shared().by_id(id))


func _pools() -> Control:
	return _panel.get_node_or_null(^"%ElementPools") as Control


func _income(i: int) -> String:
	return (_pools().get_child(i).get_node(^"Income") as Label).text


## The points row [param i] says are banked, and any bill beside them.
func _banked(i: int) -> String:
	return _label(i, "Banked").text


func _label(i: int, label: String) -> Label:
	return _pools().get_child(i).get_node(NodePath(label)) as Label


func _badge_tier(i: int) -> Emissive.Tier:
	return (_pools().get_child(i).get_node(^"Badge") as IdentityBadge).emissive_tier


func _tooltip(i: int) -> String:
	return (_pools().get_child(i) as Control).tooltip_text


## [param label] of row [param i] burns its element's tint at [param stops].
func _assert_lit(i: int, label: String, stops: float, why: String) -> void:
	assert_eq(_label(i, label).modulate, Emissive.at(_elements()[i].identity.tint, stops), why)


func _assert_inert(i: int, label: String, why: String) -> void:
	assert_eq(_label(i, label).modulate, Emissive.neutral(Emissive.INERT), why)


func _pool(entity: Entity, id: StringName) -> PoolStat:
	return entity.stat_board.facet(id, StatDef.Role.POOL) as PoolStat


func _cap(entity: Entity, id: StringName) -> int:
	return ElementPool.cap(entity, id)


func _arrange(entity: Entity, id: StringName, held: int, count: int) -> void:
	TestPools.hold(self, entity, id, held)
	entity.stat_board.facet(id, StatDef.Role.COUNT).base_value = float(count)


## A hero with every pool at [param held] and count [param count].
func _hero(held: int, count: int) -> Entity:
	var entity := Entity.new()
	entity.display_name = "Hero"
	entity.stat_board = TestBoards.flat_entity_board()
	add_child_autofree(entity)
	await get_tree().process_frame
	for element in _elements():
		_arrange(entity, element.id(), held, count)
	return entity


func test_each_roster_element_has_one_row_of_a_badge_and_two_numbers() -> void:
	var pools := _pools()
	assert_not_null(pools, "the panel has its element rows")
	if pools == null:
		return
	assert_eq(pools.get_child_count(), _elements().size(), "one row per roster element")
	for i in _elements().size():
		var parts := pools.get_child(i).get_children().map(func(n: Node) -> String: return n.name)
		assert_eq(parts, ["Badge", "Banked", "Income"], "the row's parts, in order")
		assert_eq((pools.get_child(i).get_node(^"Badge") as IdentityBadge).identity,
				_elements()[i].identity, "in roster order")
	assert_eq(pools.find_children("*", "PoolGauge", true, false).size(), 0, "no gauge in the rows")


func test_a_row_says_what_is_banked_and_what_a_turn_adds() -> void:
	var hero := await _hero(4, 3)
	_panel.bind(hero.stat_board)
	for i in _elements().size():
		assert_eq(_banked(i), "4")
		_assert_lit(i, "Banked", Emissive.VALUE, "points to spend are lit")
		assert_eq(_income(i), "+3")
		_assert_lit(i, "Income", Emissive.LABEL, "an income that will bank is lit")


func test_an_income_the_cap_swallows_is_inert() -> void:
	var hero := await _hero(0, 3)
	ElementPool.fill(hero)
	_panel.bind(hero.stat_board)
	for i in _elements().size():
		assert_eq(_income(i), "+3", "the count is still said")
		_assert_inert(i, "Income", "a full pool banks none of it")
		_pool(hero, _elements()[i].id()).deplete(1.0)
		assert_eq(_banked(i), str(_cap(hero, _elements()[i].id()) - 1))
		assert_eq(_income(i), "+3")
		_assert_lit(i, "Income", Emissive.LABEL, "room for one lights it again")


func test_an_element_the_hero_does_not_have_is_idle() -> void:
	var hero := await _hero(0, 0)
	_panel.bind(hero.stat_board)
	for i in _elements().size():
		assert_eq(_banked(i), "0")
		assert_eq(_badge_tier(i), Emissive.Tier.INERT, "idle badge")
		_assert_inert(i, "Banked", "nothing banked")
		_assert_inert(i, "Income", "no income")
		hero.stat_board.facet(_elements()[i].id(), StatDef.Role.COUNT).base_value = 1.0
		_assert_lit(i, "Income", Emissive.LABEL, "an income alone lights its number")
		_assert_inert(i, "Banked", "and still nothing is banked")
		assert_eq(_badge_tier(i), Emissive.Tier.LABEL, "the row is live")


func test_a_rows_tooltip_spells_the_pool_out() -> void:
	var fire := _index_of(&"fire")
	var hero := await _hero(4, 3)
	_panel.bind(hero.stat_board)
	assert_eq(_tooltip(fire), "Fire: 4 banked of 30, +3 at each turn start")
	ElementPool.fill(hero)
	assert_eq(_tooltip(fire),
			"Fire: 30 banked of 30, full. +3 a turn is lost until some is spent")
	hero.stat_board.facet(&"fire", StatDef.Role.COUNT).base_value = 0.0
	assert_eq(_tooltip(fire), "Fire: 30 banked of 30, full.", "no income, nothing lost")


func test_the_tooltip_follows_a_cap_a_modifier_lowers() -> void:
	var hero := await _hero(4, 3)
	_panel.bind(hero.stat_board)
	var m := StatModifier.new()
	m.stat_id = _pool(hero, &"fire").definition.id
	m.operation = StatModifier.Operation.ADD_BASE
	m.value = float(6 - _cap(hero, &"fire"))
	hero.grant_core_modifier(m)
	assert_eq(_cap(hero, &"fire"), 6, "fixture: the cap is lowered")
	assert_eq(_tooltip(_index_of(&"fire")), "Fire: 4 banked of 6, +3 at each turn start")


func test_a_turn_start_adds_the_count_past_the_count() -> void:
	var hero := await _hero(1, 3)
	_panel.bind(hero.stat_board)
	for i in _elements().size():
		assert_eq(_banked(i), "1")
		assert_eq(_income(i), "+3")
	hero.stat_board.apply_per_turn_upkeep()
	for i in _elements().size():
		assert_eq(_banked(i), "4", "1 banked, +3: not clamped to 3")


func test_the_income_follows_its_own_count() -> void:
	var hero := await _hero(4, 3)
	_panel.bind(hero.stat_board)
	if _pools() == null:
		assert_not_null(_pools(), "the panel has its element rows")
		return
	hero.stat_board.facet(&"ice", StatDef.Role.COUNT).base_value = 5.0
	assert_eq(_income(_index_of(&"ice")), "+5")
	assert_eq(_income(_index_of(&"fire")), "+3")
	assert_eq(_banked(_index_of(&"ice")), "4", "a count banks nothing by itself")


func test_a_rebind_shows_the_other_heros_pools() -> void:
	var rich := await _hero(9, 3)
	var poor := await _hero(2, 1)
	_panel.bind(rich.stat_board)
	_panel.bind(poor.stat_board)
	for i in _elements().size():
		assert_eq(_income(i), "+1")
		assert_eq(_banked(i), "2")
	_pool(rich, &"fire").deplete(5.0)
	rich.stat_board.facet(&"fire", StatDef.Role.COUNT).base_value = 7.0
	assert_eq(_income(_index_of(&"fire")), "+1", "and its count")
	assert_eq(_banked(_index_of(&"fire")), "2", "the first hero's pool is let go")


# ── The armed attack's bill ──────────────────────────────────────────────────

func test_an_armed_cast_marks_what_its_launch_will_take() -> void:
	await _arena()
	_fund(5, 5, 9)
	_panel.bind_input_ctl(_ctl)
	_panel.bind(_caster.stat_board)
	var plan := _arm(BattleSystem.AttackMode.MAGIC) as MagicAttackPlan
	plan.set_shape(&"lightning", 6)
	_assert_bill(&"lightning", "9 → 3")
	_assert_lit(_index_of(&"lightning"), "Banked", Emissive.VALUE, "a payable bill keeps the hue")
	_assert_bill(&"fire", "5")
	_assert_bill(&"ice", "5")
	plan.set_shape(&"lightning", 3)
	_assert_bill(&"lightning", "9 → 6")
	assert_eq(ElementPool.held(_caster, &"lightning"), 9, "editing costs nothing")
	plan.set_shape(&"lightning", 0)
	_assert_bill(&"lightning", "9")
	plan.set_shape(&"lightning", 6)
	_assert_bill(&"lightning", "9 → 3")
	_ctl.armed_stack.cancel_attack()
	_assert_bill(&"lightning", "9")


func test_a_volley_marks_its_stacks_as_its_bill() -> void:
	await _arena()
	_fund(5, 5, 9)
	_panel.bind_input_ctl(_ctl)
	_panel.bind(_caster.stat_board)
	var plan := _arm(BattleSystem.AttackMode.RANGED) as RangedAttackPlan
	plan.set_stacks(&"lightning", 4)
	var points := plan.element_bill()[&"lightning"]
	assert_eq(points, 4, "fixture: the stacks are the whole bill")
	_assert_bill(&"lightning", "9 → %d" % (9 - points))


func test_a_swing_marks_each_element_of_its_bill() -> void:
	await _arena()
	_fund(5, 5, 9)
	_panel.bind_input_ctl(_ctl)
	_panel.bind(_caster.stat_board)
	_caster.stat_board.blade_size.base_value = 8.0
	var plan := _arm(BattleSystem.AttackMode.MELEE) as MeleeAttackPlan
	assert_true(plan.set_pivot(_nodes[0]), "fixture: the pivot is taken")
	assert_true(plan.toggle_member(_nodes[3]), "fixture: N1 and N3 are the blade")
	plan.set_reach(&"fire", 2)
	assert_true(plan.toggle_temp_upgrade(_nodes[1], _HEAT), "fixture: Heat is carried")
	assert_true(plan.toggle_temp_upgrade(_nodes[3], _COLD), "fixture: Cold is carried")
	var bill := plan.element_bill()
	assert_eq(bill.size(), 2, "fixture: two elements billed")
	for id: StringName in bill:
		_assert_bill(id, "5 → %d" % (5 - bill[id]))
	_assert_bill(&"lightning", "9")


func test_a_bill_the_pool_cannot_pay_reads_short() -> void:
	await _arena()
	_fund(5, 5, 2)
	_panel.bind_input_ctl(_ctl)
	_panel.bind(_caster.stat_board)
	var plan := _arm(BattleSystem.AttackMode.MAGIC) as MagicAttackPlan
	plan.set_shape(&"lightning", 6)
	var i := _index_of(&"lightning")
	_assert_bill(&"lightning", "4 short")
	assert_eq(_label(i, "Banked").modulate, Emissive.at(Emissive.HARMFUL, Emissive.VALUE))
	_pool(_caster, &"lightning").replenish(6.0)
	_assert_bill(&"lightning", "8 → 2")


func test_another_heros_armed_plan_marks_nothing_here() -> void:
	await _arena()
	_fund(5, 5, 9)
	var other := await _hero(7, 1)
	_panel.bind_input_ctl(_ctl)
	_panel.bind(other.stat_board)
	var plan := _arm(BattleSystem.AttackMode.MAGIC) as MagicAttackPlan
	plan.set_shape(&"lightning", 6)
	_assert_bill(&"lightning", "7")
	_panel.bind(_caster.stat_board)
	_assert_bill(&"lightning", "9 → 3")
	_panel.bind(other.stat_board)
	_assert_bill(&"lightning", "7")


## No number a row can say, up to a full bank's, moves the row or the card.
func test_a_row_and_the_card_are_as_wide_at_the_widest_numbers_as_at_zero() -> void:
	await _arena()
	for element in _elements():
		_arrange(_caster, element.id(), 0, 0)
	_panel.bind_input_ctl(_ctl)
	_panel.bind(_caster.stat_board)
	await get_tree().process_frame
	var empty := _panel.get_combined_minimum_size().x
	var row := _pools().get_child(_index_of(&"lightning")) as Control
	var row_empty := row.get_combined_minimum_size().x
	var cap := _cap(_caster, &"lightning")
	var plan := _arm(BattleSystem.AttackMode.MAGIC) as MagicAttackPlan
	plan.set_shape(&"lightning", cap)
	_assert_bill(&"lightning", "%d short" % cap)
	await get_tree().process_frame
	assert_eq(_panel.get_combined_minimum_size().x, empty, "beside a bill nothing pays")
	assert_eq(row.get_combined_minimum_size().x, row_empty, "the row, beside a bill nothing pays")
	ElementPool.fill(_caster)
	plan.set_shape(&"lightning", 1)
	_assert_bill(&"lightning", "%d → %d" % [cap, cap - 1])
	await get_tree().process_frame
	assert_eq(_panel.get_combined_minimum_size().x, empty, "beside a full bank's bill")
	assert_eq(row.get_combined_minimum_size().x, row_empty, "the row, beside a full bank's bill")
	# A bill of nothing is no bill, so no plan writes the cap on both sides.
	var number := _label(_index_of(&"lightning"), "Banked")
	var widest := number.get_theme_font(&"font").get_string_size("%d → %d" % [cap, cap],
			HORIZONTAL_ALIGNMENT_LEFT, -1, number.get_theme_font_size(&"font_size")).x
	assert_lte(widest, number.custom_minimum_size.x, "room for the cap on both sides")


func test_a_cast_drops_the_number_at_its_launch_and_not_before() -> void:
	await _arena()
	_arrange(_caster, &"fire", 5, 1)
	_panel.bind_input_ctl(_ctl)
	_panel.bind(_caster.stat_board)
	var row := _index_of(&"fire")
	var plan := _arm(BattleSystem.AttackMode.MAGIC) as MagicAttackPlan
	plan.set_spell(TestSpells.SPARK)
	plan.set_target(_nodes[2])
	plan.set_shape(&"fire", 1)
	plan.set_shape(&"fire", 3)
	assert_true(plan.is_valid(), "fixture: the cast is valid: %s" % str(plan.validate()))
	assert_eq(ElementPool.held(_caster, &"fire"), 5, "arming and editing spend nothing")
	_assert_bill(&"fire", "5 → 2")
	# Connected after the panel, so it reads the row as the payment left it,
	# with the paid plan still armed.
	var paid: Array = []
	_pool(_caster, &"fire").current_changed.connect(func(_current) -> void:
		paid.append([_ctl.armed_stack.attack_plan() == plan, _banked(row)]))
	await _ctl.battle_system.launch_attack(plan)
	assert_eq(paid, [[true, "2"]], "a paid bill is marked no longer")
	assert_eq(ElementPool.held(_caster, &"fire"), 2, "the launch spends 3")
	await get_tree().process_frame
	_assert_bill(&"fire", "2")


# ── A world to arm in ────────────────────────────────────────────────────────

func _arena() -> void:
	var world := TestWorld.create(self)
	_nodes = []
	for i in 4:
		_nodes.append(world.add_node(StringName("N%d" % i)))
	world.link(_nodes[0], _nodes[1])
	world.link(_nodes[1], _nodes[2])
	world.link(_nodes[1], _nodes[3])
	var alloc := TestWorld.around(world.graph).allocator()
	var tm := TurnManager.new()
	add_child_autofree(tm)
	var bs := BattleSystem.new()
	FastPresentation.on_battle_system(bs)
	bs.spell_catalog = TestSpells.CATALOG
	bs.temp_upgrade_catalog = preload("res://attack/melee/temp_upgrade_catalog.tres")
	bs.turn_manager = tm
	bs.allocation_system = alloc
	bs.graph = world.graph
	bs.instant_mutation = true
	add_child_autofree(bs)
	var applier := CommandApplier.new()
	applier.graph = world.graph
	applier.allocation_system = alloc
	applier.battle_system = bs
	applier.turn_manager = tm
	add_child_autofree(applier)
	bs.command_applier = applier
	_caster = _fighter(world, "Caster")
	var hostile := _fighter(world, "Hostile")
	hostile.faction = preload("res://entity/factions/player.tres")
	await get_tree().process_frame
	alloc.force_allocate(_caster, _nodes[0])
	_caster.core_location = _nodes[0]
	alloc.force_allocate(_caster, _nodes[1])
	alloc.force_allocate(_caster, _nodes[3])
	alloc.force_allocate(hostile, _nodes[2])
	hostile.core_location = _nodes[2]
	for i in 3:
		_nodes[i].global_position = Vector2(100.0 * i, 0.0)
	_nodes[3].global_position = Vector2(100.0, 100.0)
	tm.start_turn(_caster)
	_ctl = _ArmingCtl.make(self, world.graph, alloc, bs, tm, _caster)


func _fund(fire: int, ice: int, lightning: int) -> void:
	_arrange(_caster, &"fire", fire, 1)
	_arrange(_caster, &"ice", ice, 1)
	_arrange(_caster, &"lightning", lightning, 1)


func _arm(mode: BattleSystem.AttackMode) -> AttackPlan:
	assert_true(_ctl.arm_attack(mode), "fixture: the attack is armed")
	return _ctl.armed_stack.attack_plan()


## [param id]'s row reads [param text]: what is banked, and any bill beside it.
func _assert_bill(id: StringName, text: String) -> void:
	assert_eq(_banked(_index_of(id)), text, "%s's number" % id)


func _fighter(world: TestWorld, ent_name: String) -> Entity:
	var e := Entity.new()
	e.name = ent_name
	e.display_name = ent_name
	e.stat_board = TestBoards.flat_entity_board()
	world.graph.entities_container.add_child(e)
	return e
