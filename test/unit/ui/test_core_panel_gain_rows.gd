extends GutTest

## [CorePanel]'s element gain rows: one an element the core's entity gains
## points of, between the core HP row and the core class's modifier rows. The
## gain is shown and the bank never is.

const _PANEL := preload("res://ui/tooltip_fan/panels/core_panel.tscn")
const _PACIFIST := preload("res://entity/core/pacifist_core.tres")

var _world: TestWorld
var _entity: Entity
var _core: SkillNode
var _panel: CorePanel


func before_each() -> void:
	_world = TestWorld.create(self)
	_entity = _world.add_entity("", TestBoards.flat_entity_board())
	var nodes := _world.build([[0, 1]])
	await get_tree().process_frame
	_entity.core_class = _PACIFIST
	_world.allocator().force_allocate(_entity, nodes[0])
	_entity.core_location = nodes[0]
	_core = nodes[0]
	_panel = _PANEL.instantiate() as CorePanel
	add_child_autofree(_panel)
	await get_tree().process_frame


func _set_gains(fire: int, ice: int, lightning: int) -> void:
	var wanted: Dictionary[StringName, int] = {&"fire": fire, &"ice": ice, &"lightning": lightning}
	for element: StringName in wanted:
		var stat := _entity.stat_board.facet(element, StatDef.Role.COUNT)
		var m := StatModifier.new()
		m.stat_id = StatRegistry.facet_def(element, StatDef.Role.COUNT).id
		m.operation = StatModifier.Operation.ADD_BASE
		m.value = float(wanted[element] - int(stat.get_value()))
		_entity.stat_board.add_modifier(m)
		assert_eq(int(stat.get_value()), wanted[element], "fixture: the %s gain" % element)


func _rows() -> Array[Node]:
	return _panel.get_node("%Rows").get_children()


## The stat names and the values of the gain rows, top to bottom.
func _gain_text() -> Array[String]:
	var out: Array[String] = []
	for row in _panel.gain_rows():
		out.append("%s %s" % [row.get_node("%NameLabel").text, row.get_node("%ValueLabel").text])
	return out


func _expected(gains: Dictionary[StringName, int]) -> Array[String]:
	var out: Array[String] = []
	for id in gains:
		out.append("%s %d" % [StatRegistry.facet_def(id, StatDef.Role.COUNT).display_name, gains[id]])
	return out


func test_a_row_for_each_gain_and_none_for_the_bank() -> void:
	_set_gains(3, 0, 1)
	_panel.bind(_core, null)
	var expected := _expected({&"fire": 3, &"lightning": 1})
	assert_eq(_gain_text(), expected, "fire and lightning, no ice")
	var rows := _rows()
	assert_eq(rows.slice(1, 3), Array(_panel.gain_rows(), TYPE_OBJECT, &"Node", null),
			"right under the core HP row, over the modifier rows")

	ElementPool.pay(_entity, {&"fire": ElementPool.held(_entity, &"fire")})
	assert_eq(ElementPool.held(_entity, &"fire"), 0, "fixture: an empty bank")
	ElementPool.fill(_entity)
	assert_gt(ElementPool.held(_entity, &"fire"), 0, "fixture: the bank rose")
	_panel.bind(_core, null)
	assert_eq(_gain_text(), expected, "a full bank reads the same")
	assert_eq(_rows().size(), rows.size(), "and adds no row")


func test_the_viewers_own_core_reads_the_same() -> void:
	_entity.is_human_controlled = true
	_set_gains(3, 0, 1)
	_panel.bind(_core, null)
	assert_eq(_gain_text(), _expected({&"fire": 3, &"lightning": 1}))


func test_the_longest_panel_holds_twelve_rows_in_order() -> void:
	_set_gains(2, 1, 4)
	_panel.bind(_core, null)
	var leaves := StatModifier.flatten_all(_PACIFIST.modifiers).size()
	assert_eq(leaves, 8, "the class with the most leaves")
	var rows := _rows()
	assert_eq(rows.size(), 1 + 3 + leaves)
	assert_eq(rows[0].get_node("%NameLabel").text, StatRegistry.get_def(&"health").display_name,
			"core HP first")
	assert_eq(_gain_text(), _expected({&"fire": 2, &"ice": 1, &"lightning": 4}))
	assert_eq(rows.slice(1, 4), Array(_panel.gain_rows(), TYPE_OBJECT, &"Node", null))
	for row in rows.slice(4):
		assert_false(row is StatValueRow, "the modifier rows come last")


func test_a_rebind_to_a_plain_node_drops_the_rows() -> void:
	_set_gains(3, 0, 1)
	_panel.bind(_core, null)
	assert_eq(_panel.gain_rows().size(), 2)
	_panel.bind(null, null)
	assert_true(_panel.gain_rows().is_empty())
