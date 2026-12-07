extends GutTest

## The Status tab's bench lands through the drain, so a defender hook (Greed)
## reacts as in a run (ADR 0099).

const _BENCH := preload("res://addons/status_sandbox/status_bench.tscn")
const _GREED := preload("res://effects/status/greed.tres")
const _POISON := preload("res://effects/status/poison.tres")

var _bench


func before_each() -> void:
	_bench = autofree(_BENCH.instantiate())
	add_child(_bench)
	await get_tree().process_frame
	_bench.arm()


func after_each() -> void:
	_bench.disarm()


func test_one_greed_doubles_a_bench_poison_and_is_spent() -> void:
	_bench.node.get_combat().apply_status(_GREED, 1.0)
	var si: StatusInstance = _bench.apply_status(_POISON, 1.0)
	assert_not_null(si)
	assert_almost_eq(_bench.node.get_combat().get_status_power(&"poison"), 2.0, 0.001, "poison doubled")
	assert_almost_eq(_bench.node.get_combat().get_status_power(&"greed"), 0.0, 0.001, "greed spent")


func test_plain_poison_lands_at_x1_without_greed() -> void:
	var si: StatusInstance = _bench.apply_status(_POISON, 3.0)
	assert_not_null(si)
	assert_null(si.attacker)
	assert_almost_eq(_bench.node.get_combat().get_status_power(&"poison"), 3.0, 0.001)


func test_unowned_node_returns_null() -> void:
	_bench.node.owned_by = null
	assert_null(_bench.apply_status(_POISON, 1.0))
