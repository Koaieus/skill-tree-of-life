extends GutTest

## What [PlayerInputController] offers the Z–B quickbar and its swap picker:
## an element addon follows its element's POOL ([ElementPool]), the thing a
## swing pays from, never the element count; an aspect addon follows its count.

const _CATALOG := preload("res://attack/melee/temp_upgrade_catalog.tres")
const _HEAT := preload("res://skill_node/addons/defs/heat_addon.tscn")
const _TOXIN := preload("res://skill_node/addons/defs/toxin_addon.tscn")

var _player: Entity
var _ctl: PlayerInputController


## No turn is started, so nothing banks: every pool is empty and every element
## count 0 until a test says otherwise.
func before_each() -> void:
	var world := TestWorld.create(self)
	var tm: TurnManager = autofree(TurnManager.new())
	add_child(tm)
	var bs: BattleSystem = autofree(BattleSystem.new())
	bs.temp_upgrade_catalog = _CATALOG
	bs.spell_catalog = TestSpells.CATALOG
	bs.turn_manager = tm
	bs.allocation_system = world.allocator()
	bs.graph = world.graph
	add_child(bs)

	_player = world.add_entity("Player")
	for element in ElementRoster.shared().elements:
		_set_count(element.stat.id, 0)
	_drain()

	_ctl = PlayerInputController.new()
	_ctl.graph = world.graph
	_ctl.allocation_system = bs.allocation_system
	_ctl.battle_system = bs
	_ctl.turn_manager = tm
	_ctl.player = _player
	add_child_autofree(_ctl)


func _set_count(id: StringName, count: int) -> void:
	_player.stat_board.get_stat(id).base_value = float(count)


func _drain() -> void:
	for element in ElementRoster.shared().elements:
		var bill: Dictionary[StringName, int] = {
			element.id(): ElementPool.held(_player, element.id())}
		ElementPool.pay(_player, bill)
		assert_eq(ElementPool.held(_player, element.id()), 0, "fixture: the pool is empty")


func _bar() -> TempQuickbar:
	return _ctl.temp_quickbar()


## The run-start fill, with a slot left for a later gain to take.
func _autofill() -> void:
	_bar().autofill(_ctl.available_temp_kinds())
	assert_true(_bar().slots.has(null), "fixture: the bar has an open slot")


func test_banked_points_offer_the_element_kind_at_count_zero() -> void:
	ElementPool.fill(_player)
	assert_has(_ctl.available_temp_kinds(), _HEAT,
			"a swing can pay for Heat, so it is offered")


func test_a_count_with_an_empty_pool_does_not_offer_the_element_kind() -> void:
	_set_count(&"fire_element", 1)
	assert_does_not_have(_ctl.available_temp_kinds(), _HEAT,
			"every placement would be refused, so it is not offered")


func test_a_pool_filling_from_empty_puts_its_kind_in_an_open_slot() -> void:
	_autofill()
	assert_does_not_have(_bar().slots, _HEAT)
	ElementPool.fill(_player)
	assert_has(_bar().slots, _HEAT, "the pool went from 0 to above 0 at count 0")


func test_a_count_gained_puts_nothing_on_the_bar_until_the_pool_banks() -> void:
	_autofill()
	_set_count(&"fire_element", 1)
	assert_does_not_have(_bar().slots, _HEAT, "a count is not payable")
	ElementPool.fill(_player)
	assert_has(_bar().slots, _HEAT, "the banked point is")


## A kind the player swapped off the bar returns to an OPEN slot at the next
## empty-to-filled edge; the slot they pinned over it keeps their pick.
func test_a_swapped_out_kind_returns_to_an_open_slot_when_the_pool_refills() -> void:
	_autofill()
	ElementPool.fill(_player)
	var slot := _bar().slots.find(_HEAT)
	assert_gt(slot, 0, "fixture: Heat is on the bar, past the first slot")
	if slot <= 0:
		return
	var pick := _bar().scene_at(0)
	_bar().swap(slot, null)
	_bar().swap(slot, pick)
	assert_null(_bar().scene_at(0), "fixture: moving the pick opened its old slot")
	_drain()
	ElementPool.fill(_player)
	assert_eq(_bar().scene_at(slot), pick, "the pinned slot keeps the player's pick")
	assert_eq(_bar().scene_at(0), _HEAT, "the open slot takes Heat back")


func test_an_aspect_kind_still_follows_its_count() -> void:
	_set_count(&"poison_aspect", 0)
	assert_does_not_have(_ctl.available_temp_kinds(), _TOXIN)
	_autofill()
	_set_count(&"poison_aspect", 1)
	assert_has(_ctl.available_temp_kinds(), _TOXIN)
	assert_has(_bar().slots, _TOXIN, "0 to above 0 fills an open slot")
