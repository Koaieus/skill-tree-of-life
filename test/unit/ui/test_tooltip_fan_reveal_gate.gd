extends GutTest

## #1036 — the hover leak. `input_pickable` widens to sensed-only nodes while a
## scout shot is armed, and a pickable node emits `Events.skill_node_hovered`.
## The tooltip fan gates on [member SkillNode.revealed]: a sensed-only node
## shows nothing (info_gating's "archetype only" law), a revealed one opens a fan.

const _TOOLTIP_FAN_SCENE := preload("res://ui/tooltip_fan/tooltip_fan.tscn")
const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")

var _fan: TooltipFan
var _node: SkillNode


func before_each() -> void:
	_node = _SKILL_NODE_SCENE.instantiate() as SkillNode
	add_child_autofree(_node)
	_fan = _TOOLTIP_FAN_SCENE.instantiate() as TooltipFan
	add_child_autofree(_fan)
	await get_tree().process_frame


func after_each() -> void:
	Events.skill_node_unhovered.emit()


func test_a_revealed_node_opens_a_fan() -> void:
	_node.revealed = true
	Events.skill_node_hovered.emit(_node)
	assert_not_null(_fan._current_fan, "a revealed node hover opens a fan")
	assert_true(_fan.visible)


func test_an_unrevealed_node_opens_no_fan() -> void:
	_node.revealed = false
	Events.skill_node_hovered.emit(_node)
	assert_null(_fan._current_fan, "a sensed-only (unrevealed) node shows nothing on hover")
	assert_false(_fan.visible)


## The core panel's element gains sit behind the same gate: a lantern lights a
## core's look, never its tooltip.
func test_a_cores_gains_open_only_with_the_node_revealed() -> void:
	var world := TestWorld.create(self)
	var entity := world.add_entity("", TestBoards.flat_entity_board())
	var core := world.build([[0, 1]])[0]
	await get_tree().process_frame
	entity.core_class = preload("res://entity/core/balanced_core.tres")
	world.allocator().force_allocate(entity, core)
	entity.core_location = core
	var gain := StatModifier.new()
	gain.stat_id = StatRegistry.facet_def(&"fire", StatDef.Role.COUNT).id
	gain.operation = StatModifier.Operation.ADD_BASE
	gain.value = 3.0
	entity.stat_board.add_modifier(gain)

	core.revealed = true
	Events.skill_node_hovered.emit(core)
	assert_not_null(_fan._current_fan, "the revealed core opens a fan")
	var panels := _fan._current_fan.find_children("*", "CorePanel", true, false)
	assert_eq(panels.size(), 1)
	assert_gt((panels[0] as CorePanel).gain_rows().size(), 0, "with the gains in it")
	Events.skill_node_unhovered.emit()

	core.revealed = false
	Events.skill_node_hovered.emit(core)
	assert_null(_fan._current_fan, "no fan in the fog")
	core.lantern_lit = true
	Events.skill_node_hovered.emit(core)
	assert_null(_fan._current_fan, "nor by a lantern's light")
