extends GutTest

## A blocker owns a node like any entity, so the node's entity-scoped modifiers
## land on the blocker's board — a sparse board that carries only the stats a
## blocker uses. A modifier for a real stat it simply lacks (poison arrows on a
## rock) has nothing to do there and is dropped quietly; an id no StatDef
## declares is still a typo and still warns, on every board.

const _DEFAULT_BOARD := preload("res://entity/default_entity_board.tres")
const _SMALL_BOARD := preload("res://entity/blocker/blocker_small_board.tres")


func _modifier(stat_id: StringName) -> StatModifier:
	var m := StatModifier.new()
	m.stat_id = stat_id
	m.value = 1.0
	return m


func test_a_blocker_board_drops_a_known_stat_it_does_not_carry_silently() -> void:
	var board := _SMALL_BOARD.duplicate(true) as EntityStatBoard
	assert_null(board.get_stat(&"poison_aspect"), "precondition: the blocker lacks it")
	board.add_modifier(_modifier(&"poison_aspect"))
	assert_push_warning_count(0)


func test_a_blocker_board_still_warns_on_an_id_no_stat_declares() -> void:
	var board := _SMALL_BOARD.duplicate(true) as EntityStatBoard
	board.add_modifier(_modifier(&"no_such_stat"))
	assert_push_warning("no stat for id no_such_stat")


func test_a_full_board_still_warns_on_a_known_stat_it_does_not_carry() -> void:
	var board := _DEFAULT_BOARD.duplicate(true) as EntityStatBoard
	assert_null(board.get_stat(&"node_combat_health"), "precondition: a node-only stat")
	board.add_modifier(_modifier(&"node_combat_health"))
	assert_push_warning("no stat for id node_combat_health")


## The pop budget is gone: no def declares its stats and the default board
## carries none of them.
func test_the_pop_budget_stats_are_not_defined_and_not_on_the_default_board() -> void:
	for id: String in ["spikes", "node_spikes", "spike_regen", "blunting"]:
		assert_null(StatRegistry.get_def(StringName(id)), "no StatDef for %s" % id)
	var board := load("res://entity/default_entity_board.tres") as EntityStatBoard
	for id: String in ["spikes", "spike_regen", "blunting"]:
		assert_null(board.get_stat(StringName(id)), "the default board carries no %s" % id)
