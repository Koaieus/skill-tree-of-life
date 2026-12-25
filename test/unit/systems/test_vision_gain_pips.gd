extends GutTest

## The mark of an entity's element gains on its core ([ElementGainPips]) under a
## real [VisionSystem]: a camp shares its sight, so a camp-mate's gains are
## always readable, and a rival's only once the camp sees its core.
##
## Layout (y=0): viewer A's core x=0, camp-mate B's x=1000, hostile C's x=2000,
## every node's sight 50.

const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _NPC_FACTION := preload("res://entity/factions/npc.tres")

var _world: TestWorld
var _vision: VisionSystem
var _a: Entity
var _b: Entity
var _c: Entity
var _a_core: SkillNode
var _b_core: SkillNode
var _c_core: SkillNode


func before_each() -> void:
	_world = TestWorld.create(self)
	_a_core = _world.add_node(&"a", Vector2.ZERO)
	_b_core = _world.add_node(&"b", Vector2(1000.0, 0.0))
	_c_core = _world.add_node(&"c", Vector2(2000.0, 0.0))
	_a = _world.add_entity("A", null, _PLAYER_FACTION)
	_b = _world.add_entity("B", null, _PLAYER_FACTION)
	_c = _world.add_entity("C", null, _NPC_FACTION)
	await get_tree().process_frame
	_world.allocate(_a, [_a_core])
	_world.allocate(_b, [_b_core])
	_world.allocate(_c, [_c_core])
	for node: SkillNode in [_a_core, _b_core, _c_core]:
		_set_sight(node, 50.0)
	_set_gain(_b, &"fire", 2)
	_set_gain(_c, &"fire", 3)
	_set_gain(_c, &"ice", 0)
	_set_gain(_c, &"lightning", 1)

	_vision = VisionSystem.new()
	_vision.graph = _world.graph
	_vision.viewers = [_a]
	_vision.ease_rate = 0.0
	add_child_autofree(_vision)
	await get_tree().process_frame


## [param priority]: a later sight outranks the fixture's own SET.
func _set_sight(node: SkillNode, sight: float, priority: int = 0) -> void:
	var m := StatModifier.new()
	m.stat_id = &"vision_range"
	m.operation = StatModifier.Operation.SET
	m.value = sight
	m.priority = priority
	node.add_local_modifier(m)


func _set_gain(entity: Entity, element: StringName, wanted: int) -> void:
	var stat := entity.stat_board.facet(element, StatDef.Role.COUNT)
	var m := StatModifier.new()
	m.stat_id = stat.definition.id
	m.operation = StatModifier.Operation.ADD_BASE
	m.value = float(wanted) - stat.get_value()
	entity.stat_board.add_modifier(m)
	assert_eq(int(stat.get_value()), wanted, "fixture: the %s gain" % element)


func _shown(node: SkillNode) -> bool:
	return node.element_gain_pips != null and node.element_gain_pips.is_shown()


func _counts(node: SkillNode) -> Dictionary:
	return node.element_gain_pips.shown_counts() if node.element_gain_pips != null else {}


func test_a_camp_reads_its_own_and_a_rival_only_once_seen() -> void:
	var c_gains := {&"fire": 3, &"lightning": 1}
	_vision._recompute()
	assert_false(_shown(_b_core), "fixture: B's core is outside A's own vision")

	_vision.viewers = [_a, _b]
	_vision._recompute()
	assert_true(_shown(_a_core), "the viewer's own core")
	assert_true(_shown(_b_core), "the camp shares B's sight of B's core")
	assert_eq(_counts(_b_core).get(&"fire"), 2)
	assert_false(_shown(_c_core), "C's core is in the fog")
	assert_eq(_counts(_c_core), c_gains, "though the mark holds C's gains already")

	_set_sight(_b_core, 1500.0, 1)
	_vision._recompute()
	assert_true(_c_core.revealed, "fixture: the camp's vision reaches C's core")
	assert_true(_shown(_c_core))
	assert_eq(_counts(_c_core), c_gains)

	var bill: Dictionary[StringName, int] = {&"fire": ElementPool.held(_c, &"fire")}
	ElementPool.pay(_c, bill)
	ElementPool.fill(_c)
	assert_gt(ElementPool.held(_c, &"fire"), 0, "fixture: C's bank rose")
	assert_true(_shown(_c_core))
	assert_eq(_counts(_c_core), c_gains, "C's bank stays C's secret")
