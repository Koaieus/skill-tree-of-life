extends GutTest

## Declarative start-of-turn pool replenishment: PoolStatDef.per_turn_mode
## drives StatBoard.apply_per_turn_upkeep() in one sweep (no per-pool wiring in
## Entity.begin_turn). REFILL pools go to cap; ADD pools gain the stat their
## def resolves (a written id, else the concept's gain facet); NONE pools
## (initiative) are untouched.

const _BOARD := preload("res://entity/default_entity_board.tres")

var _board: EntityStatBoard


func before_each() -> void:
	_board = _BOARD.duplicate(true) as EntityStatBoard


func _refill_pools() -> Array:
	return [_board.action_points, _board.deallocation_points, _board.movement_points, _board.tempo]


func test_refill_pools_restore_to_cap() -> void:
	for pool in _refill_pools():
		pool.deplete(pool.current)
		assert_eq(pool.current, 0.0, "%s should drain to floor first" % pool.definition.id)
	_board.apply_per_turn_upkeep()
	for pool in _refill_pools():
		assert_eq(pool.current, float(pool.get_value()),
			"%s (REFILL) should return to cap on upkeep" % pool.definition.id)


func test_add_pool_gains_companion_value() -> void:
	# xp is ADD — it gains the value of its xp_per_turn companion (3 stays
	# under the level-1 cap, so no growth muddies the reading).
	_board.xp_per_turn.base_value = 3.0
	_board.xp.deplete(_board.xp.current)
	_board.apply_per_turn_upkeep()
	assert_eq(_board.xp.current, 3.0, "xp should gain xp_per_turn (3) on upkeep")


func test_add_pool_clamps_to_cap() -> void:
	# The clamp is the pool's invariant, not xp's growth: a fixed-cap ADD pool
	# built here, its companion borrowed from the board's xp_per_turn.
	var def := StandardPoolStatDef.new()
	def.id = &"test_add_pool"
	def.per_turn_mode = PoolStatDef.PerTurnMode.ADD
	def.per_turn_stat_id = &"xp_per_turn"
	var pool := PoolStat.new()
	pool.definition = def
	pool.base_value = 10.0
	pool.current = 0.0
	_board.xp_per_turn.base_value = 9999.0
	pool.run_turn_upkeep(_board)
	assert_eq(pool.current, float(pool.get_value()),
		"ADD should clamp at the cap, not overflow")


func test_add_pool_with_zero_rate_is_noop() -> void:
	_board.xp_per_turn.base_value = 0.0
	_board.xp.deplete(_board.xp.current)
	_board.apply_per_turn_upkeep()
	assert_eq(_board.xp.current, 0.0, "ADD with a 0 companion should add nothing")


func test_custom_pool_heals_wounds() -> void:
	# skill_points is CUSTOM: SkillPointStat._custom_turn_upkeep heals
	# wound_heal_per_turn worth of wounds (wounded -> current). wound() draws
	# from the `used` bin, so claim some allocated SP first.
	var sp := _board.skill_points
	_board.wound_heal_per_turn.base_value = 2.0
	sp.claim(3)        # max +3, lands in `used` (current unchanged)
	sp.wound(2)        # 2 of `used` -> `wounded`
	var current_before := sp.current
	assert_eq(sp.wounded, 2, "precondition: 2 wounded")

	_board.apply_per_turn_upkeep()

	assert_eq(sp.wounded, 0, "CUSTOM upkeep should heal 2 wounds (wounded -> 0)")
	assert_eq(sp.current, current_before + 2.0, "healed wounds should land back in current")


func test_none_pool_is_untouched() -> void:
	# xp is ADD, skill_points is CUSTOM — initiative is the NONE
	# pool: it's tick-driven by TurnManager, never by the turn-start sweep.
	_board.initiative.deplete(_board.initiative.current)
	var initiative_current := _board.initiative.current
	_board.apply_per_turn_upkeep()
	assert_eq(_board.initiative.current, initiative_current,
		"initiative (NONE) must not be touched by the upkeep sweep")


func test_add_pool_can_name_its_companion_stat() -> void:
	# health names its rate by a written per_turn_stat_id (`core_healing`,
	# D-25); xp writes none and finds its gain through its concept.
	assert_eq(_board.health.pool_definition.resolved_per_turn_stat_id(), &"core_healing")
	assert_eq(_board.xp.pool_definition.resolved_per_turn_stat_id(), &"xp_per_turn",
		"xp found its gain through its concept (the xp identity's GAIN facet)")


func _hand_built_add_def() -> StandardPoolStatDef:
	var def := StandardPoolStatDef.new()
	def.id = &"test_add_pool"
	def.per_turn_mode = PoolStatDef.PerTurnMode.ADD
	return def


func test_no_name_convention_ties_a_pool_to_its_gain() -> void:
	var def := _hand_built_add_def()
	assert_eq(def.resolved_per_turn_stat_id(), &"",
		"a def with neither a written id nor a role resolves to nothing")
	def.per_turn_role = StatDef.Role.GAIN
	assert_eq(def.resolved_per_turn_stat_id(), &"",
		"a role with no identity to ask resolves to nothing")


func test_role_finds_the_gain_facet_of_the_pools_own_concept() -> void:
	var def := _hand_built_add_def()
	def.identity = _board.xp.definition.identity
	def.per_turn_role = StatDef.Role.GAIN
	assert_eq(def.resolved_per_turn_stat_id(), &"xp_per_turn",
		"the xp concept's GAIN facet")
	def.per_turn_role = StatDef.Role.RESISTANCE
	assert_eq(def.resolved_per_turn_stat_id(), &"",
		"a facet the concept lacks resolves to nothing")


func test_a_written_id_wins_over_the_role() -> void:
	var def := _hand_built_add_def()
	def.identity = _board.xp.definition.identity
	def.per_turn_role = StatDef.Role.GAIN
	def.per_turn_stat_id = &"core_healing"
	assert_eq(def.resolved_per_turn_stat_id(), &"core_healing",
		"a written per_turn_stat_id outranks per_turn_role")
