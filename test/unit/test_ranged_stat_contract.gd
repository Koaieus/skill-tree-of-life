extends GutTest

## Pre-step for #955 (C1) / #956 (C2): the four shared ranged StatDefs and the
## two intrinsic scalings they need to already work before either lands.
## Not the full C1/C2 acceptance (Quiver, shot counters, commands) — just the
## stat contract: the defs exist, the innate volleys_per_turn formula reads
## through, and arrows_per_reload / max_shots_per_leaf scale by allocation
## level the same way addon_slots does (MULTIPLY-by-stake_level).

const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const _BOARD := preload("res://entity/default_entity_board.tres")
const _ROSTER := preload("res://stats_system/stat_def_roster.tres")
const _WATCHTOWER_SCENE := preload("res://skill_node/addons/defs/watchtower_addon.tscn")

var _node: SkillNode


func before_each() -> void:
	var graph := TestWorld.create(self).graph
	var entity: Entity = autofree(Entity.new())
	entity.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	graph.add_child(entity)
	_node = _SKILL_NODE_SCENE.instantiate() as SkillNode
	_node.stake_level = 3
	_node.owned_by = entity
	add_child(_node)
	await get_tree().process_frame


func after_each() -> void:
	if is_instance_valid(_node):
		_node.free()


func test_volleys_per_turn_reads_max_shots_per_leaf_by_default() -> void:
	var board: EntityStatBoard = _BOARD.duplicate(true)
	board.apply_intrinsics()
	assert_eq(board.volleys_per_turn.value, 5.0,
			"base 0 + ADD_BONUS(LinearFormula(max_shots_per_leaf)) == 5")


func test_volleys_per_target_is_a_rostered_int_scalar_the_board_carries() -> void:
	var def: StatDef = null
	for d: StatDef in _ROSTER.defs:
		if d.id == &"volleys_per_target":
			def = d
	assert_not_null(def, "volleys_per_target is rostered")
	if def == null:
		return
	assert_eq(def.value_type, StatDef.ValueType.INT)
	assert_false(def is PoolStatDef, "a scalar, never a pool")
	var board: EntityStatBoard = _BOARD.duplicate(true)
	board.apply_intrinsics()
	assert_not_null(board.volleys_per_target, "the default board carries an instance of it")
	if board.volleys_per_target == null:
		return
	var before: float = board.volleys_per_target.value
	assert_gt(before, 0.0, "a default entity may launch a volley at a target")
	var shots_before: float = board.max_shots_per_leaf.value
	var more := StatModifier.new()
	more.stat_id = &"max_shots_per_leaf"
	more.operation = StatModifier.Operation.ADD_BASE
	more.value = 3.0
	board.add_modifier(more)
	assert_gt(board.max_shots_per_leaf.value, shots_before, "sanity: the shot budget moved")
	assert_eq(board.volleys_per_target.value, before, "nothing reads the shot budget into the cap per target")


func test_level_1_leaf_reads_base_max_shots_per_leaf() -> void:
	_node.allocation_level = 1
	assert_eq(int(_node.get_local_value(&"max_shots_per_leaf")), 5,
			"MULTIPLY by stake_level__current(1) leaves the base(5) unchanged")


func test_level_2_leaf_doubles_max_shots_per_leaf() -> void:
	_node.allocation_level = 2
	assert_eq(int(_node.get_local_value(&"max_shots_per_leaf")), 10,
			"MULTIPLY by stake_level__current(2)")


func test_level_2_leaf_doubles_arrows_per_reload() -> void:
	_node.allocation_level = 2
	assert_eq(int(_node.get_local_value(&"arrows_per_reload")), 4,
			"MULTIPLY by stake_level__current(2)")


func test_watchtower_adds_flat_bonus_on_top() -> void:
	_node.allocation_level = 1
	_node.add_child(_WATCHTOWER_SCENE.instantiate())
	await get_tree().process_frame
	assert_eq(int(_node.get_local_value(&"max_shots_per_leaf")), 7,
			"base(5) x stake(1) + watchtower ADD_BONUS(2)")
	assert_eq(int(_node.get_local_value(&"arrows_per_reload")), 3,
			"base(2) x stake(1) + watchtower ADD_BONUS(1)")
