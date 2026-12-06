extends GutTest

## [CoreHealthBar] under the show-gate ([ReadoutGate], id CORE_HEALTH_BAR; hover
## never counts): AUTO shows the core node's bar while a pool is bound; OFF hides
## it; ON never invents one on a non-core node; fog hides it in every mode.

var _entity: Entity
var _nodes: Array[SkillNode] = []


func before_each() -> void:
	var world := TestWorld.create(self)
	var alloc := world.allocator()
	_entity = world.add_entity("", TestBoards.flat_entity_board())
	_nodes = world.build([[0, 1]])
	await get_tree().process_frame
	alloc.force_allocate(_entity, _nodes[0])
	alloc.force_allocate(_entity, _nodes[1])
	_entity.core_location = _nodes[0]
	await get_tree().process_frame


func _set_mode(mode: ReadoutPolicy.Mode) -> void:
	_nodes[0].get_graph().get_readout_policy().set_mode(ReadoutPolicy.CORE_HEALTH_BAR, mode)


func test_auto_shows_the_core_and_not_a_plain_node() -> void:
	assert_true(_nodes[0].core_health_bar.is_shown(), "AUTO: the core reads its entity's HP")
	assert_false(_nodes[1].core_health_bar.is_shown(), "a non-core node has no core bar")


func test_off_hides_the_core_bar() -> void:
	_set_mode(ReadoutPolicy.Mode.OFF)
	assert_false(_nodes[0].core_health_bar.is_shown(), "OFF hides the bar AUTO would show")


func test_on_never_invents_a_bar_on_a_non_core_node() -> void:
	_set_mode(ReadoutPolicy.Mode.ON)
	assert_true(_nodes[0].core_health_bar.is_shown())
	assert_false(_nodes[1].core_health_bar.is_shown(), "ON: still no bar on a non-core node")


func test_hover_alone_never_shows_it() -> void:
	_nodes[1].hover_changed.emit(true)
	assert_false(_nodes[1].core_health_bar.is_shown(), "hover does not count for the core bar")


func test_fog_hides_the_core_bar_in_every_mode() -> void:
	for mode in [ReadoutPolicy.Mode.OFF, ReadoutPolicy.Mode.AUTO, ReadoutPolicy.Mode.ON]:
		_set_mode(mode)
		_nodes[0].revealed = false
		assert_false(_nodes[0].core_health_bar.is_shown(), "fog hides the core bar in mode %d" % mode)
		_nodes[0].revealed = true
	_nodes[0].revealed = false
	_nodes[0].lantern_lit = true
	_set_mode(ReadoutPolicy.Mode.AUTO)
	assert_true(_nodes[0].core_health_bar.is_shown(), "a lantern gives the revealed look")
