extends GutTest

## The element pools (`fire_pool`, `ice_pool`, `lightning_pool`): each element
## count is an income its pool banks at turn start, the first turn included,
## up to the pool's own cap and never clamped to the count. [ElementPool] is
## the one reader and writer.
##
## Counts are raised through `grant_core_modifier`, the door a level's setup
## grant uses; a cap is always read back from the stat, never written here.

const _BOARD := preload("res://entity/default_entity_board.tres")
const _ELEMENTS: Array[StringName] = [&"fire", &"ice", &"lightning"]

var _entity: Entity


func before_each() -> void:
	_entity = Entity.new()
	autofree(_entity)
	_entity.display_name = "Freshling"
	_entity.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	add_child(_entity)
	await get_tree().process_frame


func _pool(element: StringName) -> PoolStat:
	return _entity.stat_board.get_stat(StringName("%s_pool" % element)) as PoolStat


func _count(element: StringName) -> ScalarStat:
	return _entity.stat_board.facet(element, StatDef.Role.COUNT)


func _cap(element: StringName) -> float:
	return float(_pool(element).get_value())


## Bring [param element]'s count to [param n] the way a grant does.
func _set_count(element: StringName, n: int) -> void:
	var count := _count(element)
	var m := StatModifier.new()
	m.stat_id = count.definition.id
	m.operation = StatModifier.Operation.ADD_BASE
	m.value = float(n - int(count.get_value()))
	_entity.grant_core_modifier(m)
	assert_eq(int(count.get_value()), n, "precondition: %s count is %d" % [element, n])


# --- 1. The pools exist, empty, at their authored cap -----------------------

func test_fresh_board_holds_three_empty_pools_at_their_authored_cap() -> void:
	for element in _ELEMENTS:
		var id := StringName("%s_pool" % element)
		var def := StatRegistry.get_def(id) as PoolStatDef
		var pool := _pool(element)
		assert_not_null(def, "%s is a rostered pool def" % id)
		assert_not_null(pool, "a fresh entity board holds %s" % id)
		if def == null or pool == null:
			continue
		assert_eq(pool.current, 0.0, "%s starts empty" % id)
		assert_eq(float(pool.get_value()), def.default_value, "%s's cap is its def's" % id)
		assert_eq(ElementPool.cap(_entity, element), 30, "%s banks up to 30" % id)


func test_each_roster_element_names_its_pool_def() -> void:
	var elements := ElementRoster.shared().elements
	assert_eq(elements.size(), _ELEMENTS.size(), "the roster holds the three elements")
	for element in elements:
		assert_not_null(element.pool, "%s names a pool" % element.id())
		if element.pool == null:
			continue
		assert_eq(element.pool.id, StringName("%s_pool" % element.id()))
		assert_eq(element.pool, StatRegistry.facet_def(element.id(), StatDef.Role.POOL),
				"%s's pool is its identity's POOL facet" % element.id())


# --- 2. A turn start banks the count, up to the cap -------------------------

func test_turn_start_adds_the_count_to_what_is_held() -> void:
	_entity.begin_turn()
	assert_gt(_cap(&"fire"), 4.0, "precondition: the cap leaves room for 3 + 2")
	_set_count(&"fire", 2)
	TestPools.hold(self, _entity, &"fire", 3)
	_entity.begin_turn()
	assert_eq(_pool(&"fire").current, 5.0, "count 2 onto 3 held is 5")


func test_turn_start_fills_to_the_cap_and_no_further() -> void:
	_entity.begin_turn()
	var cap := _cap(&"ice")
	_set_count(&"ice", 3)
	TestPools.hold(self, _entity, &"ice", int(cap) - 1)
	_entity.begin_turn()
	assert_eq(_pool(&"ice").current, cap, "1 short of the cap with count 3 stops at the cap")


func test_a_pool_one_short_of_thirty_banks_one_of_its_income() -> void:
	_entity.begin_turn()
	for element in _ELEMENTS:
		_set_count(element, 3)
		TestPools.hold(self, _entity, element, 29)
	_entity.begin_turn()
	for element in _ELEMENTS:
		assert_eq(ElementPool.held(_entity, element), 30, "29 held with count 3 is 30, not 32")


# --- 3. Unspent points are held over ----------------------------------------

func test_unspent_points_are_held_over() -> void:
	_set_count(&"lightning", 1)
	_entity.begin_turn()
	var pool := _pool(&"lightning")
	var before: float = pool.current
	assert_gt(_cap(&"lightning"), before + 2.0, "precondition: the cap leaves room for three turns")
	for i in 3:
		_entity.begin_turn()
	assert_eq(pool.current, before + 3.0, "count 1 over three later turn starts adds 3")


# --- 4. The pool is not clamped to the count --------------------------------

func test_pool_is_not_clamped_to_the_count() -> void:
	_entity.begin_turn()
	assert_gt(_cap(&"fire"), 3.0, "precondition: the cap leaves room for 1 + 3")
	_set_count(&"fire", 3)
	TestPools.hold(self, _entity, &"fire", 1)
	_entity.begin_turn()
	assert_eq(_pool(&"fire").current, 4.0, "1 held with count 3 is 4, past the count")


# --- 5. The first turn banks one turn's income ------------------------------

func test_first_turn_banks_each_count_as_raised_before_it() -> void:
	_set_count(&"fire", 3)
	_set_count(&"ice", 1)
	_set_count(&"lightning", 2)
	_entity.begin_turn()
	assert_eq(_pool(&"fire").current, 3.0, "a count raised before the first turn is what is banked")
	assert_eq(_pool(&"ice").current, 1.0)
	assert_eq(_pool(&"lightning").current, 2.0)


# --- 6. An adopted turn banks nothing ---------------------------------------

func test_adopting_a_turn_banks_nothing() -> void:
	_set_count(&"fire", 2)
	_entity.mark_turn_adopted()
	assert_eq(_pool(&"fire").current, 0.0, "adoption runs no upkeep: its snapshot carries the pool")


func test_an_adopted_first_turn_does_not_bank_a_second_time() -> void:
	_set_count(&"fire", 2)
	_entity.begin_turn()
	assert_eq(_pool(&"fire").current, 2.0, "the first turn banked the count")
	_entity.mark_turn_adopted()
	assert_eq(_pool(&"fire").current, 2.0, "adopting the same turn banks nothing more")


# --- 7. ElementPool ----------------------------------------------------------

func test_held_is_zero_without_a_board_or_a_pool() -> void:
	var bare := Entity.new()
	autofree(bare)
	assert_eq(ElementPool.held(bare, &"fire"), 0, "no board holds nothing")
	assert_eq(ElementPool.held(_entity, &"no_such_element"), 0, "no pool holds nothing")


func test_held_reads_the_pool_in_whole_points() -> void:
	TestPools.hold(self, _entity, &"fire", 3)
	assert_eq(ElementPool.held(_entity, &"fire"), 3)
	assert_eq(ElementPool.held(_entity, &"ice"), 0, "the other pools are their own")


func test_can_pay_checks_every_line_of_the_bill() -> void:
	TestPools.hold(self, _entity, &"fire", 3)
	TestPools.hold(self, _entity, &"ice", 1)
	var nothing: Dictionary[StringName, int] = {}
	var within: Dictionary[StringName, int] = {&"fire": 3, &"ice": 1}
	var one_over: Dictionary[StringName, int] = {&"fire": 3, &"ice": 2}
	assert_true(ElementPool.can_pay(_entity, nothing), "an empty bill is payable")
	assert_true(ElementPool.can_pay(_entity, within), "every line within what is held")
	assert_false(ElementPool.can_pay(_entity, one_over), "one line past what is held refuses the bill")


func test_pay_depletes_only_the_pools_the_bill_names() -> void:
	TestPools.hold(self, _entity, &"fire", 3)
	TestPools.hold(self, _entity, &"ice", 2)
	TestPools.hold(self, _entity, &"lightning", 2)
	var bill: Dictionary[StringName, int] = {&"fire": 2}
	ElementPool.pay(_entity, bill)
	assert_eq(_pool(&"fire").current, 1.0, "fire_pool is 2 lower")
	assert_eq(_pool(&"ice").current, 2.0, "ice_pool is left alone")
	assert_eq(_pool(&"lightning").current, 2.0, "lightning_pool is left alone")


# --- The sweep and the snapshot reach a minted pool -------------------------

func test_sweep_lists_minted_pools_after_the_typed_ones_in_ascending_id_order() -> void:
	var board := _BOARD.duplicate(true) as EntityStatBoard
	var typed := board.get_pool_stats().size()
	assert_gt(typed, 0, "precondition: the board has typed pools")
	for id: StringName in [&"lightning_pool", &"ice_pool", &"fire_pool"]:
		board.ensure_facet(id)
	var ids: Array[String] = []
	for pool in board.get_pool_stats():
		ids.append(String(pool.definition.id))
	assert_eq(ids.size(), typed + 3, "the sweep reaches the three minted pools")
	var minted: Array[String] = ids.slice(typed)
	var ascending: Array[String] = ["fire_pool", "ice_pool", "lightning_pool"]
	assert_eq(minted, ascending, "minted pools follow the typed ones, ascending by id")


func test_a_banked_pool_crosses_the_board_dictionary() -> void:
	TestPools.hold(self, _entity, &"fire", 3)
	var other := _BOARD.duplicate(true) as EntityStatBoard
	other.mint_facets()
	other.read_dict(_entity.stat_board.to_dict())
	var crossed := other.get_stat(&"fire_pool") as PoolStat
	assert_not_null(crossed, "the second board holds fire_pool")
	if crossed != null:
		assert_eq(crossed.current, 3.0, "what was banked survives to_dict / read_dict")


func test_fill_fills_every_element_pool_to_its_cap() -> void:
	ElementPool.fill(_entity)
	for element in _ELEMENTS:
		assert_gt(ElementPool.held(_entity, element), 0, "%s filled" % element)
		assert_eq(ElementPool.held(_entity, element), int(_pool(element).get_value()), "%s at its cap" % element)
	ElementPool.fill(null)


func test_the_reader_answers_the_cap_a_pool_banks_up_to() -> void:
	for element in _ELEMENTS:
		assert_eq(ElementPool.held(_entity, element), 0, "fixture: nothing banked")
		assert_eq(ElementPool.cap(_entity, element), int(_cap(element)), "%s" % element)
	assert_eq(ElementPool.cap(null, &"fire"), 0, "no entity, no cap")
	assert_eq(ElementPool.cap(_entity, &"no_such_element"), 0, "no pool, no cap")
