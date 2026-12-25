extends GutTest

## [ElementGainPips]: an entity's element gains as pips, on its core under the
## show-gate ([ReadoutGate], id ELEMENT_GAIN; hover never counts) and bare, with
## no node, for the hero card. The gain is shown and the bank never is.
##
## The fixture's entity gains fire 3, ice 0, lightning 1, set by modifiers over
## whatever the board starts with; its core is node 0.

const _SCENE := preload("res://skill_node/readouts/element_gain_pips.tscn")
const _FIRE_AND_LIGHTNING: Dictionary[StringName, int] = {&"fire": 3, &"lightning": 1}

var _world: TestWorld
var _alloc: AllocationSystem
var _entity: Entity
var _nodes: Array[SkillNode] = []


func before_each() -> void:
	_world = TestWorld.create(self)
	_alloc = _world.allocator()
	_entity = _world.add_entity("", TestBoards.flat_entity_board())
	_nodes = _world.build([[0, 1], [1, 2]])
	await get_tree().process_frame
	_alloc.force_allocate(_entity, _nodes[0])
	_alloc.force_allocate(_entity, _nodes[1])
	_entity.core_location = _nodes[0]
	_set_gains(_entity.stat_board, 3, 0, 1)
	await get_tree().process_frame


func _add_gain(board: StatBoard, element: StringName, delta: int) -> StatModifier:
	var m := StatModifier.new()
	m.stat_id = StatRegistry.facet_def(element, StatDef.Role.COUNT).id
	m.operation = StatModifier.Operation.ADD_BASE
	m.value = float(delta)
	board.add_modifier(m)
	return m


func _set_gains(board: StatBoard, fire: int, ice: int, lightning: int) -> void:
	var wanted: Dictionary[StringName, int] = {&"fire": fire, &"ice": ice, &"lightning": lightning}
	for element: StringName in wanted:
		var stat := board.facet(element, StatDef.Role.COUNT)
		_add_gain(board, element, wanted[element] - int(stat.get_value()))
		assert_eq(int(stat.get_value()), wanted[element], "fixture: the %s gain" % element)


func _set_mode(mode: ReadoutPolicy.Mode) -> void:
	_nodes[0].get_graph().get_readout_policy().set_mode(ReadoutPolicy.ELEMENT_GAIN, mode)


## A node that was never a core carries no mark at all, which shows nothing.
func _shown(node: SkillNode) -> bool:
	return node.element_gain_pips != null and node.element_gain_pips.is_shown()


func _counts(node: SkillNode) -> Dictionary:
	return node.element_gain_pips.shown_counts() if node.element_gain_pips != null else {}


func _bare(board: StatBoard) -> ElementGainPips:
	var pips := _SCENE.instantiate() as ElementGainPips
	add_child_autofree(pips)
	pips.bind_board(board)
	return pips


# ── On a core ───────────────────────────────────────────────────────────────

func test_a_core_wears_its_owners_gains_and_a_plain_node_nothing() -> void:
	assert_true(_shown(_nodes[0]), "the core's mark is up")
	assert_eq(_counts(_nodes[0]), _FIRE_AND_LIGHTNING)
	assert_eq(_counts(_nodes[0]).keys(), [&"fire", &"lightning"], "in roster order, no ice")
	assert_null(_nodes[1].element_gain_pips, "a non-core node carries no mark")


func test_no_gain_at_all_hides_the_mark_in_every_mode() -> void:
	_set_gains(_entity.stat_board, 1, 0, 0)
	for mode in [ReadoutPolicy.Mode.AUTO, ReadoutPolicy.Mode.ON]:
		_set_mode(mode)
		assert_true(_shown(_nodes[0]), "one point of fire shows in mode %d" % mode)
		var down := _add_gain(_entity.stat_board, &"fire", -1)
		assert_false(_shown(_nodes[0]), "every gain at 0 hides it in mode %d" % mode)
		_entity.stat_board.remove_modifier(down)


func test_the_mark_follows_the_revealed_look() -> void:
	var core := _nodes[0]
	assert_true(_shown(core))
	assert_false(_counts(core).is_empty())
	core.revealed = false
	core.lantern_lit = false
	for mode in [ReadoutPolicy.Mode.AUTO, ReadoutPolicy.Mode.ON]:
		_set_mode(mode)
		assert_false(_shown(core), "fog hides the mark in mode %d" % mode)
	_set_mode(ReadoutPolicy.Mode.AUTO)
	core.lantern_lit = true
	assert_true(_shown(core), "a lantern gives the revealed look")
	core.lantern_lit = false
	assert_false(_shown(core))
	core.revealed = true
	assert_true(_shown(core), "seen again")


func test_the_boards_policy_switches_it_and_hover_does_not() -> void:
	var core := _nodes[0]
	for mode in [ReadoutPolicy.Mode.OFF, ReadoutPolicy.Mode.AUTO, ReadoutPolicy.Mode.ON]:
		_set_mode(mode)
		var expected: bool = mode != ReadoutPolicy.Mode.OFF
		assert_eq(_shown(core), expected, "mode %d" % mode)
		core.hover_changed.emit(true)
		assert_eq(_shown(core), expected, "mode %d, hovered" % mode)
		core.hover_changed.emit(false)
		assert_eq(_shown(core), expected, "mode %d, unhovered" % mode)


func test_a_changed_gain_moves_the_pips_without_a_rebind() -> void:
	var board := _entity.stat_board
	var up := _add_gain(board, &"fire", 1)
	assert_eq(_counts(_nodes[0]), {&"fire": 4, &"lightning": 1})
	board.remove_modifier(up)
	assert_eq(_counts(_nodes[0]), _FIRE_AND_LIGHTNING)
	_add_gain(board, &"ice", 2)
	assert_eq(_counts(_nodes[0]), {&"fire": 3, &"ice": 2, &"lightning": 1})
	assert_eq(_counts(_nodes[0]).keys(), [&"fire", &"ice", &"lightning"],
			"ice stands between fire and lightning")


func test_a_gain_past_the_most_pips_draws_the_most() -> void:
	var pips := _nodes[0].element_gain_pips
	assert_not_null(pips)
	if pips == null:
		return
	_add_gain(_entity.stat_board, &"fire", pips.max_pips_per_element)
	assert_eq(pips.shown_counts(), {&"fire": pips.max_pips_per_element, &"lightning": 1})


func test_the_bank_is_never_shown() -> void:
	var core := _nodes[0]
	assert_true(_shown(core), "control: the mark is up")
	assert_eq(_counts(core), _FIRE_AND_LIGHTNING, "control: and reads the gains")
	var all: Dictionary[StringName, int] = {}
	for element in ElementRoster.shared().elements:
		all[element.id()] = ElementPool.held(_entity, element.id())
	ElementPool.pay(_entity, all)
	assert_eq(ElementPool.held(_entity, &"fire"), 0, "fixture: the bank is empty")
	ElementPool.fill(_entity)
	var full := ElementPool.held(_entity, &"fire")
	assert_gt(full, 0, "fixture: the bank rose")
	assert_true(_shown(core))
	assert_eq(_counts(core), _FIRE_AND_LIGHTNING, "a filled bank changes nothing")
	var bill: Dictionary[StringName, int] = {&"fire": 1}
	ElementPool.pay(_entity, bill)
	assert_eq(ElementPool.held(_entity, &"fire"), full - 1, "fixture: the bank fell")
	assert_true(_shown(core))
	assert_eq(_counts(core), _FIRE_AND_LIGHTNING, "nor does a spent one")


func test_the_mark_follows_the_core_and_its_owner() -> void:
	_entity.core_location = _nodes[1]
	assert_true(_shown(_nodes[1]), "the mark is on the new core")
	assert_eq(_counts(_nodes[1]), _FIRE_AND_LIGHTNING)
	assert_false(_shown(_nodes[0]), "and off the old one")

	var rival := _world.add_entity("Rival", TestBoards.flat_entity_board())
	await get_tree().process_frame
	_set_gains(rival.stat_board, 0, 2, 0)
	_alloc.force_deallocate(_nodes[1])
	_alloc.force_allocate(rival, _nodes[1])
	assert_false(_shown(_nodes[1]), "the rival's node, but not its core")
	rival.core_location = _nodes[1]
	assert_true(_shown(_nodes[1]))
	assert_eq(_counts(_nodes[1]), {&"ice": 2}, "the new owner's gains")
	_add_gain(_entity.stat_board, &"fire", 1)
	assert_eq(_counts(_nodes[1]), {&"ice": 2}, "the old owner's board is let go")


func test_the_block_keeps_clear_of_a_growing_node() -> void:
	var core := _nodes[0]
	assert_not_null(core.element_gain_pips)
	if core.element_gain_pips == null:
		return
	assert_gt(core.element_gain_pips.position.x, core.radius, "it stands beside the node")
	core.base_radius *= 3.0
	assert_gt(core.element_gain_pips.position.x, core.radius, "and still does once the node grew")


# ── With no node (the hero card) ────────────────────────────────────────────

func test_without_a_node_the_pips_are_up_while_a_board_is_bound() -> void:
	var pips := _bare(_entity.stat_board)
	assert_true(pips.is_shown())
	assert_eq(pips.shown_counts(), _FIRE_AND_LIGHTNING)
	_add_gain(_entity.stat_board, &"fire", 1)
	assert_eq(pips.shown_counts(), {&"fire": 4, &"lightning": 1}, "live, with no rebind")
	pips.bind_board(null)
	assert_false(pips.is_shown(), "bound to nothing")
	assert_eq(pips.shown_counts(), {}, "bound to nothing: no pips")


func test_a_rebind_drops_every_subscription_on_the_old_board() -> void:
	var stats: Array[ScalarStat] = []
	for element in ElementRoster.shared().elements:
		stats.append(_entity.stat_board.facet(element.id(), StatDef.Role.COUNT))
	var before: Array = stats.map(func(s: ScalarStat) -> int: return s.value_changed.get_connections().size())
	var pips := _bare(_entity.stat_board)
	assert_eq(stats.map(func(s: ScalarStat) -> int: return s.value_changed.get_connections().size()),
			before.map(func(n: int) -> int: return n + 1), "one connection a gain")
	pips.bind_board(null)
	assert_eq(stats.map(func(s: ScalarStat) -> int: return s.value_changed.get_connections().size()),
			before, "all let go")


func test_a_gain_minted_after_the_bind_is_heard() -> void:
	var board := TestBoards.DEFAULT_ENTITY_BOARD.duplicate(true) as EntityStatBoard
	assert_null(board.facet(&"fire", StatDef.Role.COUNT), "fixture: not minted yet")
	var pips := _bare(board)
	assert_eq(pips.shown_counts(), {})
	board.mint_facets()
	_set_gains(board, 3, 0, 1)
	assert_eq(pips.shown_counts(), _FIRE_AND_LIGHTNING)


func test_groups_per_line_lays_the_groups_side_by_side() -> void:
	_add_gain(_entity.stat_board, &"ice", 2)
	var pips := _bare(_entity.stat_board)
	assert_eq(pips.groups_per_line, 1, "a core's instance stacks one line an element")
	var stacked := pips.get_combined_minimum_size()
	pips.groups_per_line = 3
	var one_line := pips.get_combined_minimum_size()
	assert_gt(one_line.x, stacked.x, "every group on one line is wider")
	assert_lt(one_line.y, stacked.y, "and lower")
	pips.groups_per_line = 2
	var two_lines := pips.get_combined_minimum_size()
	assert_gt(two_lines.y, one_line.y, "the third group wraps to a second line")
	assert_lt(two_lines.y, stacked.y)


func test_a_gain_past_the_most_can_be_one_pip_and_its_number() -> void:
	var pips := _bare(_entity.stat_board)
	assert_false(pips.number_past_max, "a core's instance keeps its line of pips")
	pips.number_past_max = true
	_add_gain(_entity.stat_board, &"fire", pips.max_pips_per_element - 3)
	var full := pips.get_combined_minimum_size()
	assert_eq(pips.shown_counts(), {&"fire": pips.max_pips_per_element, &"lightning": 1})
	_add_gain(_entity.stat_board, &"fire", 1)
	var numbered := pips.get_combined_minimum_size()
	assert_eq(pips.shown_counts(), {&"fire": pips.max_pips_per_element + 1, &"lightning": 1},
			"the number tells the whole gain")
	assert_lt(numbered.x, full.x, "and stands on less room than the full line")
	assert_eq(numbered.y, full.y, "at the same height")
