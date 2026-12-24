extends GutTest

## The turn panel's element gauges: one [PoolGauge] per [ElementRoster]
## element, lit cells = the points banked in its pool, "+N" = its count, the
## income a turn start adds. The two numbers do not bound each other. How the
## gauges look is judged in a running level, not here.

const _PANEL := preload("res://ui/hud/turn_resources_panel/turn_resources_panel.tscn")
## The cap every test sets on the pools; the shipped def's value is a knob.
const _CAP := 10

var _panel: TurnResourcesPanel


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


## The gauge at roster place [param i], asserted present.
func _gauge(i: int) -> PoolGauge:
	var pools := _pools()
	assert_not_null(pools, "the panel has its element rows")
	if pools == null:
		return null
	return pools.get_child(i).get_node(^"Gauge") as PoolGauge


func _income(i: int) -> String:
	return (_pools().get_child(i).get_node(^"Income") as Label).text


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


func _arrange(entity: Entity, id: StringName, held: int, count: int) -> void:
	_pool(entity, id).base_value = float(_CAP)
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


func test_each_roster_element_has_one_gauge_of_its_own() -> void:
	var pools := _pools()
	assert_not_null(pools, "the panel has its element rows")
	if pools == null:
		return
	assert_eq(pools.get_child_count(), _elements().size(), "one row per roster element")
	var materials := {}
	for i in _elements().size():
		materials[_gauge(i).material] = true
		assert_eq(_gauge(i).fill_color, _elements()[i].identity.tint, "tinted, in roster order")
	assert_eq(materials.size(), _elements().size(), "no two gauges share a material")


func test_a_gauge_shows_what_is_banked_and_what_a_turn_adds() -> void:
	var hero := await _hero(4, 3)
	_panel.bind(hero.stat_board)
	await get_tree().process_frame
	for i in _elements().size():
		var gauge := _gauge(i)
		if gauge == null:
			return
		assert_eq(gauge.current, 4.0, "4 lit")
		assert_eq(gauge.max_value, float(_CAP), "of the cap")
		assert_eq(gauge.cell_count, float(_CAP), "as cells, not a smooth bar")
		assert_eq(_income(i), "+3")


func test_a_row_says_what_is_banked_and_previews_the_next_income() -> void:
	var hero := await _hero(4, 3)
	_panel.bind(hero.stat_board)
	for i in _elements().size():
		assert_eq(_label(i, "Banked").text, "4")
		_assert_lit(i, "Banked", Emissive.VALUE, "points to spend are lit")
		assert_eq(_gauge(i).preview_gain, 3.0, "the band is the next income")
		assert_eq(_gauge(i).preview_color,
				Color(_elements()[i].identity.tint, _panel.element_income_preview_alpha))
		assert_eq(_income(i), "+3")
		_assert_lit(i, "Income", Emissive.LABEL, "an income that will bank is lit")
	hero.stat_board.facet(&"ice", StatDef.Role.COUNT).base_value = 5.0
	assert_eq(_gauge(_index_of(&"ice")).preview_gain, 5.0, "the band follows the count")


func test_an_income_the_cap_swallows_is_inert() -> void:
	var hero := await _hero(_CAP, 3)
	_panel.bind(hero.stat_board)
	for i in _elements().size():
		assert_eq(_income(i), "+3", "the count is still said")
		_assert_inert(i, "Income", "a full pool banks none of it")
		_pool(hero, _elements()[i].id()).deplete(1.0)
		assert_eq(_label(i, "Banked").text, "9")
		assert_eq(_income(i), "+3")
		_assert_lit(i, "Income", Emissive.LABEL, "room for one lights it again")


func test_an_element_the_hero_does_not_have_is_idle() -> void:
	var hero := await _hero(0, 0)
	_panel.bind(hero.stat_board)
	for i in _elements().size():
		assert_eq(_label(i, "Banked").text, "0")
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
	assert_eq(_tooltip(fire), "Fire: 4 banked of 10, +3 at each turn start")
	_pool(hero, &"fire").replenish(6.0)
	assert_eq(_tooltip(fire),
			"Fire: 10 banked of 10, full. +3 a turn is lost until some is spent")
	hero.stat_board.facet(&"fire", StatDef.Role.COUNT).base_value = 0.0
	assert_eq(_tooltip(fire), "Fire: 10 banked of 10, full.", "no income, nothing lost")


## The cells are the pool's cap, not the ten the scene authors.
func test_the_cells_follow_the_cap() -> void:
	var hero := await _hero(4, 3)
	_panel.bind(hero.stat_board)
	await get_tree().process_frame
	_pool(hero, &"fire").base_value = 6.0
	var gauge := _gauge(_index_of(&"fire"))
	assert_eq(gauge.max_value, 6.0, "the cap is the pool's value")
	assert_eq(gauge.cell_count, 6.0, "six cells")
	assert_eq(gauge.current, 4.0, "what is banked stands")


func test_a_turn_start_adds_the_count_past_the_count() -> void:
	var hero := await _hero(1, 3)
	_panel.bind(hero.stat_board)
	for i in _elements().size():
		var gauge := _gauge(i)
		if gauge == null:
			return
		assert_eq(gauge.current, 1.0)
		assert_eq(_income(i), "+3")
	hero.stat_board.apply_per_turn_upkeep()
	for i in _elements().size():
		assert_eq(_gauge(i).current, 4.0, "1 banked, +3: not clamped to 3")


func test_the_income_follows_its_own_count() -> void:
	var hero := await _hero(4, 3)
	_panel.bind(hero.stat_board)
	if _pools() == null:
		assert_not_null(_pools(), "the panel has its element rows")
		return
	hero.stat_board.facet(&"ice", StatDef.Role.COUNT).base_value = 5.0
	assert_eq(_income(_index_of(&"ice")), "+5")
	assert_eq(_income(_index_of(&"fire")), "+3")
	assert_eq(_gauge(_index_of(&"ice")).current, 4.0, "a count banks nothing by itself")


func test_a_rebind_shows_the_other_heros_pools_snapped() -> void:
	var rich := await _hero(9, 3)
	var poor := await _hero(2, 1)
	_panel.bind(rich.stat_board)
	_panel.bind(poor.stat_board)
	for i in _elements().size():
		var gauge := _gauge(i)
		if gauge == null:
			return
		assert_eq(gauge.current, 2.0)
		assert_eq(gauge.shown_current, 2.0, "snapped, not swept")
		var spark: Variant = (gauge.material as ShaderMaterial).get_shader_parameter(&"spark_energy")
		assert_eq(float(spark), 0.0, "no spark for the difference")
		assert_eq(_income(i), "+1")
		assert_eq(_label(i, "Banked").text, "2")
		assert_eq(gauge.preview_gain, 1.0, "the band is the new hero's")
	_pool(rich, &"fire").deplete(5.0)
	rich.stat_board.facet(&"fire", StatDef.Role.COUNT).base_value = 7.0
	assert_eq(_gauge(_index_of(&"fire")).current, 2.0, "the first hero's pool is let go")
	assert_eq(_income(_index_of(&"fire")), "+1", "and its count")
	assert_eq(_label(_index_of(&"fire"), "Banked").text, "2")
	assert_eq(_gauge(_index_of(&"fire")).preview_gain, 1.0)


## The card's width is what the rest of it asks for, however large a count.
func test_the_gauges_do_not_widen_the_card() -> void:
	var hero := await _hero(_CAP, 88)
	_panel.bind(hero.stat_board)
	await get_tree().process_frame
	var pools := _pools()
	assert_not_null(pools, "the panel has its element rows")
	if pools == null:
		return
	for i in _elements().size():
		assert_eq(_gauge(i).cell_count, float(_CAP), "cells beside the widest numbers")
	var margin := _panel.get_node(^"%Margin") as MarginContainer
	var with_pools := margin.get_combined_minimum_size().x
	pools.visible = false
	await get_tree().process_frame
	assert_eq(with_pools, margin.get_combined_minimum_size().x)


func test_a_cast_drops_the_gauge_at_its_launch_and_not_before() -> void:
	var world := TestWorld.create(self)
	var nodes: Array[SkillNode] = []
	for i in 3:
		nodes.append(world.add_node(StringName("N%d" % i)))
	world.link(nodes[0], nodes[1])
	world.link(nodes[1], nodes[2])
	var alloc := TestWorld.around(world.graph).allocator()
	var tm := TurnManager.new()
	add_child_autofree(tm)
	var bs := BattleSystem.new()
	FastPresentation.on_battle_system(bs)
	bs.spell_catalog = TestSpells.CATALOG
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
	var caster := _fighter(world, "Caster")
	var hostile := _fighter(world, "Hostile")
	hostile.faction = preload("res://entity/factions/player.tres")
	await get_tree().process_frame
	alloc.force_allocate(caster, nodes[0])
	caster.core_location = nodes[0]
	alloc.force_allocate(caster, nodes[1])
	alloc.force_allocate(hostile, nodes[2])
	hostile.core_location = nodes[2]
	for i in 3:
		nodes[i].global_position = Vector2(100.0 * i, 0.0)
	tm.start_turn(caster)
	_arrange(caster, &"fire", 5, 1)
	_panel.bind(caster.stat_board)
	var gauge := _gauge(_index_of(&"fire"))
	if gauge == null:
		return
	var plan := bs.new_plan(BattleSystem.AttackMode.MAGIC, caster) as MagicAttackPlan
	plan.set_spell(TestSpells.SPARK)
	plan.set_target(nodes[2])
	plan.set_shape(&"fire", 1)
	plan.set_shape(&"fire", 3)
	assert_true(plan.is_valid(), "fixture: the cast is valid: %s" % str(plan.validate()))
	assert_eq(gauge.current, 5.0, "arming and editing leave the gauge alone")
	await bs.launch_attack(plan)
	assert_eq(gauge.current, 2.0, "the launch spends 3")


func _fighter(world: TestWorld, ent_name: String) -> Entity:
	var e := Entity.new()
	e.name = ent_name
	e.display_name = ent_name
	e.stat_board = TestBoards.flat_entity_board()
	world.graph.entities_container.add_child(e)
	return e
