extends GutTest

## ReadoutGate: the one show rule every on-node readout composes —
## shown = look revealed AND (ON OR (AUTO AND ((hover_counts AND hovered) OR wants))).
## Hover is driven through the node's own `hover_changed` signal, fog through
## its `revealed` / `lantern_lit` setters.

const _GRAPH_SCENE := preload("res://graph/graph.tscn")
const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const ID := ReadoutPolicy.HEALTH_BAR
const MODES := [ReadoutPolicy.Mode.OFF, ReadoutPolicy.Mode.AUTO, ReadoutPolicy.Mode.ON]
## Past both fades.
const SETTLE := 1.0

var _graph: Graph
var _node: SkillNode
var _clock: TweenClock


func before_each() -> void:
	_graph = _GRAPH_SCENE.instantiate()
	add_child_autofree(_graph)
	_node = _SKILL_NODE_SCENE.instantiate()
	_graph.add_skill_node(_node)
	_clock = TweenClock.new()
	_clock.manual = true


func _layer_on(node: SkillNode) -> Node2D:
	var layer := Node2D.new()
	node.add_child(layer)
	return layer


func _flips(gate: ReadoutGate) -> Array:
	var log: Array = []
	gate.shown_changed.connect(func(shown: bool) -> void: log.append(shown))
	return log


static func _rule(mode: int, hovered: bool, wants: bool, revealed: bool, hover_counts: bool) -> bool:
	return revealed and (mode == ReadoutPolicy.Mode.ON \
			or (mode == ReadoutPolicy.Mode.AUTO and ((hover_counts and hovered) or wants)))


func test_full_truth_table() -> void:
	var layers := {true: _layer_on(_node), false: _layer_on(_node)}
	var gates := {}
	for hc in layers:
		gates[hc] = ReadoutGate.new(layers[hc], ID, _node, _clock, 0.12, 0.45, hc)
	var policy := _graph.get_readout_policy()
	for mode in MODES:
		policy.set_mode(ID, mode)
		for hovered in [false, true]:
			_node.hover_changed.emit(hovered)
			for wants in [false, true]:
				for hc in gates:
					gates[hc].set_wants(wants)
				for revealed in [false, true]:
					_node.revealed = revealed
					_clock.advance(SETTLE)
					for hc in gates:
						var want := _rule(mode, hovered, wants, revealed, hc)
						var label := "mode=%d hovered=%s wants=%s revealed=%s hover_counts=%s" \
								% [mode, hovered, wants, revealed, hc]
						assert_eq(gates[hc].is_shown(), want, label)
						assert_almost_eq(layers[hc].modulate.a, 1.0 if want else 0.0, 0.001, label)


func test_lantern_lit_counts_as_revealed() -> void:
	var gate := ReadoutGate.new(_layer_on(_node), ID, _node, _clock)
	_graph.get_readout_policy().set_mode(ID, ReadoutPolicy.Mode.ON)
	_node.revealed = false
	assert_false(gate.is_shown(), "fogged: hidden even under ON")
	_node.lantern_lit = true
	assert_true(_node.is_look_revealed())
	assert_true(gate.is_shown(), "a lantern-lit node wears its revealed look")


## No content vetoes even ON, like fog; losing it snaps to alpha 0 (no fade-out
## ghost), regaining it shows again.
func test_no_content_vetoes_on_and_snaps_hidden() -> void:
	_node.revealed = true
	_graph.get_readout_policy().set_mode(ID, ReadoutPolicy.Mode.ON)
	var layer := _layer_on(_node)
	var gate := ReadoutGate.new(layer, ID, _node, _clock)
	assert_true(gate.is_shown(), "fixture: ON + revealed shows")
	var log := _flips(gate)
	gate.set_has_content(false)
	assert_false(gate.is_shown(), "no content → not shown under ON")
	assert_almost_eq(layer.modulate.a, 0.0, 0.001, "no content → alpha 0 at once, no clock advance")
	gate.set_has_content(true)
	_clock.advance(SETTLE)
	assert_true(gate.is_shown(), "content back → shown")
	assert_almost_eq(layer.modulate.a, 1.0, 0.001, "content back → faded in")
	assert_eq(log, [false, true], "one flip each way")


func test_shown_changed_fires_once_per_flip() -> void:
	var gate := ReadoutGate.new(_layer_on(_node), ID, _node, _clock)
	var log := _flips(gate)
	var policy := _graph.get_readout_policy()
	policy.set_mode(ID, ReadoutPolicy.Mode.ON)
	assert_eq(log, [true], "a set_mode re-evaluates a live gate")
	gate.set_wants(true)
	policy.set_mode(ID, ReadoutPolicy.Mode.AUTO)
	_node.hover_changed.emit(true)
	assert_eq(log, [true], "no flip, no emit")
	_node.hover_changed.emit(false)
	gate.set_wants(false)
	assert_eq(log, [true, false])
	gate.set_wants(false)
	assert_eq(log, [true, false])


func test_fade_runs_through_the_clock() -> void:
	var layer := _layer_on(_node)
	var gate := ReadoutGate.new(layer, ID, _node, _clock)
	assert_almost_eq(layer.modulate.a, 0.0, 0.001, "starts snapped to hidden")
	gate.set_wants(true)
	assert_almost_eq(layer.modulate.a, 0.0, 0.001, "nothing moves until the clock does")
	_clock.advance(0.06)
	assert_between(layer.modulate.a, 0.01, 0.99, "mid fade-in")
	_clock.advance(0.1)
	assert_almost_eq(layer.modulate.a, 1.0, 0.001)


func test_policy_swap_rebinds_live_gates() -> void:
	var other: SkillNode = _SKILL_NODE_SCENE.instantiate()
	_graph.add_skill_node(other)
	var gates: Array[ReadoutGate] = [
		ReadoutGate.new(_layer_on(_node), ID, _node, _clock),
		ReadoutGate.new(_layer_on(other), ID, other, _clock),
	]
	var logs: Array = gates.map(func(g: ReadoutGate) -> Array: return _flips(g))
	var fallback := _graph.get_readout_policy()
	for g in gates:
		g.set_wants(true)
	_assert_logs(logs, [true], "AUTO + wants on the fallback")

	var first := ReadoutPolicy.new()
	first.set_mode(ID, ReadoutPolicy.Mode.OFF)
	_graph.readout_policy = first
	_assert_logs(logs, [true, false], "assigning a policy re-evaluates every gate")

	fallback.set_mode(ID, ReadoutPolicy.Mode.ON)
	for g in gates:
		assert_false(g.is_shown(), "the dropped fallback no longer reaches it")
	first.set_mode(ID, ReadoutPolicy.Mode.ON)
	_assert_logs(logs, [true, false, true], "the new policy does")

	var second := ReadoutPolicy.new()
	second.set_mode(ID, ReadoutPolicy.Mode.OFF)
	_graph.readout_policy = second
	_assert_logs(logs, [true, false, true, false], "a second swap")
	first.set_mode(ID, ReadoutPolicy.Mode.OFF)
	first.set_mode(ID, ReadoutPolicy.Mode.ON)
	_assert_logs(logs, [true, false, true, false], "the old authored policy is dropped too")


func _assert_logs(logs: Array, want: Array, why: String) -> void:
	for i in logs.size():
		assert_eq(logs[i], want, "gate %d: %s" % [i, why])


func test_node_outside_a_graph_reads_auto_and_rebinds_on_entering_one() -> void:
	var loose: SkillNode = _SKILL_NODE_SCENE.instantiate()
	add_child_autofree(loose)
	var layer := _layer_on(loose)
	var gate := ReadoutGate.new(layer, ID, loose, _clock)
	assert_false(gate.is_shown(), "AUTO, unhovered, not wanted")
	gate.set_wants(true)
	assert_true(gate.is_shown(), "AUTO honours wants")

	var off := ReadoutPolicy.new()
	off.set_mode(ID, ReadoutPolicy.Mode.OFF)
	_graph.readout_policy = off
	remove_child(loose)
	_graph.add_skill_node(loose)
	_clock.advance(SETTLE)
	assert_false(gate.is_shown(), "the graph's OFF reaches a node that joined later")
	assert_almost_eq(layer.modulate.a, 0.0, 0.001)
