extends GutTest

## Concept stats are def-declared and minted at init (ADR 0054): a [StatDef]'s
## [member StatDef.role] makes it one concept's facet, [StatRegistry] indexes
## (concept, role), a non-sparse [EntityStatBoard] mints every facet at
## [method StatBoard.apply_intrinsics], and [method StatBoard.facet] is the typed read.

const _BOARD := preload("res://entity/default_entity_board.tres")
const _SPARSE := preload("res://entity/blocker/blocker_small_board.tres")


func _fresh(src: EntityStatBoard) -> EntityStatBoard:
	var board: EntityStatBoard = src.duplicate(true)
	board.apply_intrinsics()
	return board


func test_every_facet_def_has_an_identity_and_indexes_to_itself() -> void:
	var seen: Dictionary = {}
	var checked := 0
	for def in StatRegistry.get_all_defs():
		if def.role == StatDef.Role.NONE:
			continue
		assert_not_null(def.identity, "%s has a role but no identity" % def.id)
		if def.identity == null:
			continue
		var key := "%s:%d" % [def.identity.id, def.role]
		assert_false(seen.has(key), "%s and %s share %s" % [def.id, seen.get(key, &""), key])
		seen[key] = def.id
		assert_eq(StatRegistry.facet_def(def.identity.id, def.role), def, "facet_def for %s" % def.id)
		checked += 1
	assert_eq(checked, 41, "the 40 concept stats and the XP gain carry a role")
	assert_eq(StatRegistry.facet_defs().size(), checked, "facet_defs() is every role-bearing def")


func test_parents_carry_no_role() -> void:
	for id in [&"aspects", &"dot_stacks_per_hit", &"status_resistance"]:
		assert_eq(StatRegistry.get_def(id).role, StatDef.Role.NONE, "%s stays a typed parent" % id)


func test_default_board_mints_every_facet_at_init() -> void:
	var board := _fresh(_BOARD)
	assert_gt(StatRegistry.facet_defs().size(), 0, "expected facet defs")
	for def in StatRegistry.facet_defs():
		var s := board.get_stat(def.id)
		assert_not_null(s, "%s live after apply_intrinsics" % def.id)
		if s != null:
			assert_eq(s.base_value, def.default_value, "%s base" % def.id)
	var poison := board.facet(&"poison", StatDef.Role.COUNT)
	assert_not_null(poison, "poison aspect facet")
	assert_same(poison, board.get_stat(&"poison_aspect"), "facet() is the board's own stat")
	assert_null(board.facet(&"scout", StatDef.Role.RESISTANCE), "scout has no resistance facet")


func test_sparse_board_stays_sparse() -> void:
	var board := _fresh(_SPARSE)
	assert_gt(StatRegistry.facet_defs().size(), 0, "expected facet defs")
	for def in StatRegistry.facet_defs():
		if def.id == &"xp_per_turn":
			# Declared, not minted: the one facet that is a typed field.
			assert_not_null(board.xp_per_turn, "the sparse board declares xp_per_turn")
			assert_same(board.get_stat(def.id), board.xp_per_turn,
				"xp_per_turn is the sparse board's own typed field")
			continue
		assert_null(board.get_stat(def.id), "%s not minted on a sparse board" % def.id)


func test_xp_is_tied_to_its_gain_by_its_concept() -> void:
	var gain_def := StatRegistry.facet_def(&"xp", StatDef.Role.GAIN)
	assert_not_null(gain_def, "the xp concept has a GAIN facet")
	if gain_def == null:
		return
	assert_eq(gain_def.id, &"xp_per_turn", "xp's GAIN facet")
	var xp_def := StatRegistry.get_def(&"xp") as PoolStatDef
	assert_eq(xp_def.per_turn_stat_id, &"", "xp writes no rate id")
	assert_eq(xp_def.resolved_per_turn_stat_id(), &"xp_per_turn", "xp's pool resolves its gain")
	var board := _fresh(_BOARD)
	var gain := board.facet(&"xp", StatDef.Role.GAIN)
	assert_not_null(gain, "xp gain facet on a default board")
	if gain == null:
		return
	assert_same(gain, board.xp_per_turn, "facet() reads the typed field, nothing minted beside it")
	assert_same(board.get_stat(&"xp_per_turn"), board.xp_per_turn, "get_stat answers the same object")


func test_each_element_pool_finds_its_count_through_its_concept() -> void:
	var elements := ElementRoster.shared().elements
	assert_gt(elements.size(), 0, "expected roster elements")
	for element in elements:
		var pool_def := element.pool as PoolStatDef
		assert_not_null(pool_def, "%s names a pool def" % element.id())
		if pool_def == null:
			continue
		assert_eq(pool_def.per_turn_stat_id, &"", "%s writes no rate id" % pool_def.id)
		assert_eq(pool_def.resolved_per_turn_stat_id(), element.stat.id,
			"%s resolves to its element's count" % pool_def.id)


func test_every_adding_pool_resolves_a_registered_gain() -> void:
	var checked := 0
	for def in StatRegistry.get_all_defs():
		var pool_def := def as PoolStatDef
		if pool_def == null:
			continue
		if pool_def.per_turn_mode != PoolStatDef.PerTurnMode.ADD \
				and pool_def.per_turn_mode != PoolStatDef.PerTurnMode.HOST_ADD:
			continue
		var gain_id := pool_def.resolved_per_turn_stat_id()
		assert_ne(gain_id, &"", "%s adds at turn start but resolves no gain" % pool_def.id)
		assert_not_null(StatRegistry.get_def(gain_id),
			"%s resolves '%s', which is not a registered stat" % [pool_def.id, gain_id])
		checked += 1
	assert_gt(checked, 0, "expected ADD / HOST_ADD pools")


func test_non_facet_ids_still_refused() -> void:
	for src in [_BOARD, _SPARSE]:
		var board := _fresh(src as EntityStatBoard)
		assert_null(board.ensure_facet(&"not_a_stat"), "unknown id refused")
		assert_null(board.ensure_facet(&"stake_level"), "node-only id refused")
	assert_push_warning_count(4, "each refusal warns")


func test_family_parent_folds_into_a_minted_facet() -> void:
	var board := _fresh(_BOARD)
	var curse := board.facet(&"curse", StatDef.Role.COUNT)
	assert_not_null(curse, "curse aspect facet")
	if curse == null:
		return
	var before: float = curse.value
	var m := StatModifier.new()
	m.stat_id = &"aspects"
	m.operation = StatModifier.Operation.ADD_BASE
	m.value = 1.0
	board.add_modifier(m)
	assert_eq(curse.value, before + 1.0, "+1 aspects reads +1 on the curse aspect")


func test_each_element_resolves_its_count_and_member_resistance_facets() -> void:
	var board := _fresh(_BOARD)
	var checked := 0
	for element in ElementRoster.shared().elements:
		var count := StatRegistry.facet_def(element.id(), StatDef.Role.COUNT)
		assert_not_null(count, "%s COUNT facet" % element.id())
		if count != null:
			assert_eq(count, element.stat, "%s: the roster's count stat" % element.id())
			assert_not_null(board.get_stat(count.id), "%s minted on a default board" % count.id)
			checked += 1
		var members: Array[StatusDef] = [element.terrain]
		members.append_array(element.movers)
		for member in members:
			var res := StatRegistry.facet_def(member.identity.id, StatDef.Role.RESISTANCE)
			assert_not_null(res, "%s RESISTANCE facet" % member.id)
			if res != null:
				assert_eq(res.id, member.resistance_stat_id(), "%s keys its own resistance" % member.id)
				assert_not_null(board.get_stat(res.id), "%s minted on a default board" % res.id)
				checked += 1
	assert_eq(checked, 6, "a default board mints all six element stats")
