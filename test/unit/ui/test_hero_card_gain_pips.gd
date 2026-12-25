extends GutTest

## The hero card wears its hero's element gains, on the same [ElementGainPips]
## a core does: live on the bound board, and blind to the bank.

const _CARD := preload("res://ui/hud/hero_sigil_card/hero_sigil_card.tscn")

var _entity: Entity
var _card: HeroSigilCard
var _pips: ElementGainPips


func before_each() -> void:
	_entity = TestWorld.create(self).add_entity("", TestBoards.flat_entity_board())
	_card = _CARD.instantiate() as HeroSigilCard
	add_child_autofree(_card)
	_pips = _card.get_node("%GainPips") as ElementGainPips
	await get_tree().process_frame
	var wanted: Dictionary[StringName, int] = {&"fire": 3, &"ice": 0, &"lightning": 1}
	for element: StringName in wanted:
		var stat := _entity.stat_board.facet(element, StatDef.Role.COUNT)
		_add_gain(element, wanted[element] - int(stat.get_value()))
		assert_eq(int(stat.get_value()), wanted[element], "fixture: the %s gain" % element)


func _add_gain(element: StringName, delta: int) -> void:
	var m := StatModifier.new()
	m.stat_id = StatRegistry.facet_def(element, StatDef.Role.COUNT).id
	m.operation = StatModifier.Operation.ADD_BASE
	m.value = float(delta)
	_entity.stat_board.add_modifier(m)


func _counts(fire: int, lightning: int) -> Dictionary[StringName, int]:
	return {&"fire": fire, &"lightning": lightning}


func test_the_card_wears_the_gains_and_never_the_bank() -> void:
	_card.bind(_entity)
	assert_true(_pips.is_shown())
	assert_eq(_pips.shown_counts(), _counts(3, 1))

	_add_gain(&"fire", 1)
	assert_eq(_pips.shown_counts(), _counts(4, 1), "a new gain, with no rebind")

	ElementPool.pay(_entity, {&"fire": ElementPool.held(_entity, &"fire")})
	assert_eq(ElementPool.held(_entity, &"fire"), 0, "fixture: an empty bank")
	ElementPool.fill(_entity)
	assert_gt(ElementPool.held(_entity, &"fire"), 0, "fixture: the bank rose")
	assert_eq(_pips.shown_counts(), _counts(4, 1), "the bank moves nothing")

	_card.bind(null)
	assert_false(_pips.is_shown(), "bound to nobody: no pips")
	assert_true(_pips.shown_counts().is_empty())


## Gains have no ceiling, so the card's size may not follow them. The least
## health caption is the tightest case: the row then has the least room.
func test_the_card_keeps_its_size_and_tells_the_truth_at_any_gain() -> void:
	_card.bind(_entity)
	_card.get_node("%HealthCaption").text = ""
	_set_gains(3, 3, 3)
	var authored := _card.get_combined_minimum_size()
	for gains: Array in [[7, 7, 7], [8, 8, 8], [12, 1, 1], [20, 20, 20], [1, 1, 58], [200, 200, 200]]:
		_set_gains(gains[0], gains[1], gains[2])
		assert_eq(_card.get_combined_minimum_size(), authored, "the card's size at %s" % [gains])
		assert_eq(_pips.shown_counts(), {&"fire": gains[0], &"ice": gains[1], &"lightning": gains[2]},
				"no count is cut off at %s" % [gains])


func _set_gains(fire: int, ice: int, lightning: int) -> void:
	var wanted: Dictionary[StringName, int] = {&"fire": fire, &"ice": ice, &"lightning": lightning}
	for element: StringName in wanted:
		_add_gain(element, wanted[element]
				- int(_entity.stat_board.facet(element, StatDef.Role.COUNT).get_value()))
