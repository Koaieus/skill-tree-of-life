extends GutTest

## ReadoutPolicy's vocabulary and the Graph's ownership of one per board.

const _GRAPH_SCENE := preload("res://graph/graph.tscn")


func test_unknown_id_reads_auto() -> void:
	var p := ReadoutPolicy.new()
	assert_eq(p.mode_of(&"never_declared"), ReadoutPolicy.Mode.AUTO)
	assert_eq(p.mode_of(ReadoutPolicy.HEALTH_BAR), ReadoutPolicy.Mode.AUTO)


func test_set_mode_emits_changed_once_and_never_when_unchanged() -> void:
	var p := ReadoutPolicy.new()
	var count := [0]
	p.changed.connect(func() -> void: count[0] += 1)
	p.set_mode(ReadoutPolicy.HEALTH_BAR, ReadoutPolicy.Mode.ON)
	assert_eq(count[0], 1, "a moved mode emits once")
	assert_eq(p.mode_of(ReadoutPolicy.HEALTH_BAR), ReadoutPolicy.Mode.ON)
	p.set_mode(ReadoutPolicy.HEALTH_BAR, ReadoutPolicy.Mode.ON)
	assert_eq(count[0], 1, "an unchanged mode does not emit")
	p.set_mode(ReadoutPolicy.TERRAIN_BARS, ReadoutPolicy.Mode.AUTO)
	assert_eq(count[0], 1, "an unknown id already reads AUTO: unchanged")


func test_on_node_ids_lists_the_declared_ids() -> void:
	for id in [ReadoutPolicy.HEALTH_BAR, ReadoutPolicy.STATUS_BLIPS, ReadoutPolicy.TERRAIN_BARS,
			ReadoutPolicy.CATALYST, ReadoutPolicy.CORE_HEALTH_BAR, ReadoutPolicy.SHOT_PIPS]:
		assert_has(ReadoutPolicy.ON_NODE_IDS, id)


func test_graph_fallback_is_stable_and_never_written_into_the_export() -> void:
	var graph: Graph = _GRAPH_SCENE.instantiate()
	add_child_autofree(graph)
	assert_null(graph.readout_policy)
	var first := graph.get_readout_policy()
	assert_not_null(first)
	assert_same(graph.get_readout_policy(), first, "same object on every call")
	assert_null(graph.readout_policy, "the fallback never lands in the export")


func test_graph_returns_and_announces_its_authored_policy() -> void:
	var graph: Graph = _GRAPH_SCENE.instantiate()
	add_child_autofree(graph)
	var count := [0]
	graph.readout_policy_changed.connect(func() -> void: count[0] += 1)
	var authored := ReadoutPolicy.new()
	graph.readout_policy = authored
	assert_eq(count[0], 1)
	assert_same(graph.get_readout_policy(), authored)
	graph.readout_policy = authored
	assert_eq(count[0], 1, "re-assigning the same policy is not a change")
