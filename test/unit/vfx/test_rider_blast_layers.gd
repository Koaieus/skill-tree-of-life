extends GutTest

## A board blast lays one rider layer per [member BlastMark.riders] identity,
## in order: the rider's aspect's authored [member Aspect.blast_layer], else
## the identity-tinted generic [RiderBlastLayer]. Zero riders = the plain ring.

const _GENERIC := preload("res://ui/vfx/rider_blast_layer.tscn")
const _POISON := preload("res://identity/defs/poison.tres")
const _CURSE := preload("res://identity/defs/curse.tres")
const _NODE_SCENE := preload("res://skill_node/skill_node.tscn")

var _vfx: BlastVFX
var _centre: SkillNode


func before_each() -> void:
	_vfx = BlastVFX.new()
	_vfx.roster = AspectRoster.new()
	add_child_autofree(_vfx)
	_centre = _NODE_SCENE.instantiate() as SkillNode
	add_child_autofree(_centre)


func _mark(riders: Array[Identity]) -> BlastMark:
	var mark := BlastMark.new()
	mark.centre = _centre
	mark.reach = 100.0
	mark.riders = riders
	return mark


func _layers(visual: BlastVisual) -> Array[Node]:
	var out: Array[Node] = []
	if visual != null:
		for child in visual.get_children():
			out.append(child)
	return out


## A bespoke scene stand-in: a plain Node2D, told apart by its name.
func _bespoke() -> PackedScene:
	var root := Node2D.new()
	root.name = "Bespoke"
	var scene := PackedScene.new()
	scene.pack(root)
	root.free()
	return scene


func test_two_riders_lay_two_generic_layers_in_identity_order_each_tinted() -> void:
	var layers := _layers(_vfx.spawn(_mark([_POISON, _CURSE] as Array[Identity])))
	assert_eq(layers.size(), 2, "one layer per rider")
	if layers.size() != 2:
		return
	var expected: Array[Identity] = [_POISON, _CURSE]
	for i in 2:
		var layer := layers[i] as RiderBlastLayer
		assert_not_null(layer, "the generic layer")
		if layer == null:
			continue
		assert_true(is_same(layer.rider, expected[i]), "identity order")
		assert_eq(layer.color(), Emissive.tint(expected[i].tint, Emissive.stops(layer.emissive_tier)),
				"tinted from its identity")
		assert_eq(layer.layer, i, "stacked by index")
		assert_almost_eq(layer.radius, 100.0, 0.001, "the ring's reach")


func test_no_riders_is_the_plain_ring() -> void:
	var visual := _vfx.spawn(_mark([] as Array[Identity]))
	assert_not_null(visual, "the ring still plays")
	assert_eq(_layers(visual).size(), 0, "no layers")


func test_an_authored_blast_layer_replaces_the_generic() -> void:
	var bespoke := _bespoke()
	var aspect := Aspect.new()
	aspect.identity = _POISON
	aspect.blast_layer = bespoke
	_vfx.roster.aspects.append(aspect)
	var scenes := BlastVFX.layers_for([_POISON, _CURSE] as Array[Identity], _vfx.roster, _GENERIC)
	assert_eq(scenes, [bespoke, _GENERIC] as Array[PackedScene], "bespoke for poison, generic for curse")
	var layers := _layers(_vfx.spawn(_mark([_POISON, _CURSE] as Array[Identity])))
	assert_eq(layers.size(), 2, "one layer per rider")
	if layers.size() == 2:
		assert_eq(String(layers[0].name), "Bespoke", "the authored scene")
		assert_true(layers[1] is RiderBlastLayer, "the generic for the bare rider")


func test_eight_layers_have_strictly_increasing_delays_inside_the_duration() -> void:
	var riders: Array[Identity] = []
	for i in 8:
		riders.append(_POISON)
	var layers := _layers(_vfx.spawn(_mark(riders)))
	assert_eq(layers.size(), 8, "one layer per rider")
	var prev := 0.0
	for node in layers:
		var layer := node as RiderBlastLayer
		var d := layer.delay_seconds()
		assert_gt(d, prev, "strictly later than the layer before")
		assert_lt(d, layer.duration, "lands inside the sweep")
		prev = d


func test_few_layers_keep_the_plain_lag_stack() -> void:
	var layers := _layers(_vfx.spawn(_mark([_POISON, _CURSE] as Array[Identity])))
	assert_almost_eq((layers[1] as RiderBlastLayer).delay_seconds(), 0.12, 0.0001, "lag * (layer + 1)")


func test_blast_landed_on_the_bus_spawns_exactly_one_visual() -> void:
	Events.blast_landed.emit(_mark([] as Array[Identity]))
	var visuals := _vfx.get_children().filter(func(c: Node) -> bool: return c is BlastVisual)
	assert_eq(visuals.size(), 1, "one ring per blast")


func test_a_muted_vfx_ignores_the_bus() -> void:
	_vfx.muted = true
	Events.blast_landed.emit(_mark([] as Array[Identity]))
	var visuals := _vfx.get_children().filter(func(c: Node) -> bool: return c is BlastVisual)
	assert_eq(visuals.size(), 0, "muted = silent")


## The bus is global and each live sandbox tab mounts its own board: a ring
## under a [Graph] plays only for a mark centred on that board.
func test_a_board_vfx_plays_only_its_own_boards_marks() -> void:
	var board: Graph = preload("res://graph/graph.tscn").instantiate()
	add_child_autofree(board)
	var own := BlastVFX.new()
	board.add_child(own)
	var mine := _NODE_SCENE.instantiate() as SkillNode
	board.add_child(mine)
	var here := _mark([] as Array[Identity])
	here.centre = mine
	assert_true(own.plays_here(here), "a mark on its own board")
	assert_false(own.plays_here(_mark([] as Array[Identity])), "a mark on another board")


## The identity of the first roster band whose go-off is an edge one, or (with
## [param edge] false) a disc.
func _go_off(edge: bool) -> Identity:
	for element in ElementRoster.shared().elements:
		for band in element.bands:
			if band != null and band.identity != null and band.go_off != null \
					and (band.go_off is EdgeGoOff) == edge:
				return band.identity
	return null


## The live visuals of go-off kind [param edge]: arcs, or discs.
func _live(edge: bool) -> Array[Node]:
	return _vfx.get_children().filter(func(c: Node) -> bool:
		return c is ArcLayer if edge else c is BlastVisual)


func _cue(go_off: Identity, centre: SkillNode = _centre, attacker: Entity = null) -> void:
	var mark := _mark([] as Array[Identity])
	mark.centre = centre
	mark.go_off = go_off
	mark.attacker = attacker
	mark.power = 1
	Events.blast_landed.emit(mark)


## A volley cues one mark per arrow; same centre, go-off and attacker is one
## blast to the eye.
func test_repeat_go_offs_at_one_node_keep_one_live_visual() -> void:
	var other_node := _NODE_SCENE.instantiate() as SkillNode
	add_child_autofree(other_node)
	var other_entity := Entity.new()
	autofree(other_entity)
	for edge: bool in [false, true]:
		var kind := "arc" if edge else "disc"
		var go_off := _go_off(edge)
		assert_not_null(go_off, "%s: the roster has one" % kind)
		for sixth: String in ["centre", "go-off", "attacker"]:
			for child in _vfx.get_children():
				child.free()
			for i in 5:
				_cue(go_off)
			assert_eq(_live(edge).size(), 1, "%s: five repeats, one visual" % kind)
			match sixth:
				"centre":
					_cue(go_off, other_node)
				"go-off":
					_cue(_go_off(not edge))
				"attacker":
					_cue(go_off, _centre, other_entity)
			assert_eq(_live(false).size() + _live(true).size(), 2, "%s: another %s is another blast" % [kind, sixth])


func test_a_repeat_grows_the_live_disc_never_shrinks_it_and_adds_no_layer() -> void:
	var first := _vfx.spawn(_mark([_POISON] as Array[Identity]))
	var larger := _mark([_POISON, _CURSE] as Array[Identity])
	larger.reach = 250.0
	assert_same(_vfx.spawn(larger), first, "the repeat plays on the live visual")
	assert_eq(first.radius, 250.0, "grown to the larger reach")
	assert_same(_vfx.spawn(_mark([_CURSE] as Array[Identity])), first, "a smaller repeat too")
	assert_eq(first.radius, 250.0, "never lowered")
	assert_eq(_layers(first).size(), 1, "the first cue's layers only")


func test_a_repeat_grows_the_live_arc_to_the_larger_level() -> void:
	var mark := _mark([_POISON] as Array[Identity])
	mark.go_off = _go_off(true)
	mark.power = 1
	var arc := _vfx.spawn_arc(mark, ElementRoster.shared())
	mark.power = 3
	assert_same(_vfx.spawn_arc(mark, ElementRoster.shared()), arc, "the repeat plays on the live arc")
	assert_eq(arc.reach, 3, "grown to the larger level")
	mark.power = 2
	_vfx.spawn_arc(mark, ElementRoster.shared())
	assert_eq(arc.reach, 3, "never lowered")
	assert_eq(arc.get_child_count(), 1, "the first cue's layers only")


func test_coalesce_off_plays_one_visual_per_mark() -> void:
	_vfx.coalesce = false
	for edge: bool in [false, true]:
		for i in 5:
			_cue(_go_off(edge))
		assert_eq(_live(edge).size(), 5, "one per mark")


## A finished visual is freed at the frame's end: a cue before that must not
## land on it.
func test_a_cue_after_the_visual_is_done_plays_a_new_one() -> void:
	var first := _vfx.spawn(_mark([] as Array[Identity]))
	first.finished.emit()
	var second := _vfx.spawn(_mark([] as Array[Identity]))
	assert_not_same(second, first, "a done visual takes no repeat")
	assert_false(second.is_queued_for_deletion(), "the new one is live")


## The layer as [param visual] laid it, or null.
func _first_layer(visual: Node) -> RiderBlastLayer:
	return visual.get_child(0) as RiderBlastLayer if visual.get_child_count() > 0 else null


## A finished sweep draws nothing (a spent layer stops processing), and the
## arc's next cue is not a new sweep.
func test_a_rider_sweeps_once_under_an_arc_as_under_a_disc() -> void:
	var mark := _mark([_POISON] as Array[Identity])
	var disc := _first_layer(_vfx.spawn(mark))
	mark.go_off = _go_off(true)
	mark.power = 1
	var arc := _first_layer(_vfx.spawn_arc(mark, ElementRoster.shared()))
	for layer: RiderBlastLayer in [disc, arc]:
		var kind := "arc" if layer == arc else "disc"
		assert_not_null(layer, "%s: fixture: one generic layer" % kind)
		if layer == null:
			continue
		assert_true(layer.is_processing(), "%s: sweeping from the parent's play" % kind)
		assert_false(layer.is_spent(), "%s: not over at the start" % kind)
		layer._process(layer.duration)
		assert_true(layer.is_spent(), "%s: over after one duration" % kind)
		assert_false(layer.is_processing(), "%s: and at rest" % kind)
	mark.power = 3
	_vfx.spawn_arc(mark, ElementRoster.shared())
	assert_true(arc.is_spent(), "a re-pulse starts no second sweep")
	assert_false(arc.is_processing(), "still at rest")


func test_a_rider_layer_alone_rests_on_the_full_ring() -> void:
	var layer := _GENERIC.instantiate() as RiderBlastLayer
	add_child_autofree(layer)
	assert_false(layer.is_processing(), "no sweep")
	assert_false(layer.is_spent(), "the ring stays drawn")
