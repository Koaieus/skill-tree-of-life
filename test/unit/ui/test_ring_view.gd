extends GutTest
## RingView: per-cell state follows RingTable.can_buy, the selected cell is
## marked, and a click on a cell reports its node name (empty = none).

const _SCENE := preload("res://ui/ring/ring_view.tscn")

var _view: RingView
var _table: RingTable


func before_each() -> void:
	_view = _SCENE.instantiate()
	_view.size = Vector2(800, 600)
	add_child_autofree(_view)
	await get_tree().process_frame
	await get_tree().process_frame
	_table = RingTable.sample(_view.display_graph())


func _first_buyable() -> StringName:
	return _table.buyable([] as Array[StringName])[0]


func test_states_follow_can_buy() -> void:
	var spent: Array[StringName] = [_first_buyable()]
	_view.show_state(_table, spent, &"")
	assert_gt(_table.cells().size(), 0)
	for c in _table.cells():
		var want := RingView.State.LOCKED
		if spent.has(c):
			want = RingView.State.BOUGHT
		elif _table.can_buy(spent, c):
			want = RingView.State.BUYABLE
		assert_eq(_view.state_of(c), want, "state of %s" % c)
	assert_ne(_table.buyable(spent).size(), 0, "fixture should leave buyable cells")


func test_selected_cell_is_marked() -> void:
	var cell := _first_buyable()
	_view.show_state(_table, [] as Array[StringName], cell)
	assert_eq(_view.selected_cell(), cell)
	_view.show_state(_table, [] as Array[StringName], &"")
	assert_eq(_view.selected_cell(), &"")


func test_click_reports_cell_name() -> void:
	_view.show_state(_table, [] as Array[StringName], &"")
	var cell := _first_buyable()
	var at := _view.cell_local_position(cell)
	assert_eq(_view.cell_at(at), cell, "hit-test maps the cell's own position back to it")
	assert_eq(_view.cell_at(Vector2(-10000, -10000)), &"", "a miss is the empty name")
	assert_eq(_view.cell_at(_view.cell_local_position(_table.centre())), &"",
		"the core is inert, never a cell")
	watch_signals(_view)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = at
	_view._gui_input(ev)
	assert_signal_emitted_with_parameters(_view, "cell_clicked", [cell])


func test_edge_width_follows_the_rings_own_camera_not_the_board() -> void:
	# The edge shader divides `width` by the GLOBAL `edge_camera_zoom` the board
	# camera pushes; the ring has its own fitted camera in its own viewport, so
	# its edge material carries a per-material override of that zoom instead —
	# on a copy, never on the shared material every board graph draws with.
	var mesh := _view.display_graph().edge_mesh
	var shared := load("res://graph/edge_mesh_material.tres") as ShaderMaterial
	var mat := mesh.material as ShaderMaterial
	assert_ne(mat, shared, "the ring draws with its own copy of the edge material")
	var cam := _view.get_node("%Camera") as Camera2D
	assert_almost_eq(float(mat.get_shader_parameter(&"zoom_override")), cam.zoom.x, 0.0001,
		"the override is the ring camera's zoom")
	assert_eq(shared.get_shader_parameter(&"zoom_override"), null,
		"the shared material is never overridden")
	var fitted := cam.zoom.x
	_view.size = Vector2(400, 300)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_ne(cam.zoom.x, fitted, "the resize refit the camera")
	assert_almost_eq(float(mat.get_shader_parameter(&"zoom_override")), cam.zoom.x, 0.0001,
		"a refit re-pushes the override")


func test_the_core_reports_hover_and_stays_inert() -> void:
	var at := _view.cell_local_position(_table.centre())
	assert_true(_view.core_at(at), "the core's own position is on the core")
	assert_false(_view.core_at(_view.cell_local_position(_first_buyable())), "a cell is not the core")
	watch_signals(_view)
	var move := InputEventMouseMotion.new()
	move.position = at
	_view._gui_input(move)
	assert_signal_emitted_with_parameters(_view, "core_hovered", [true])
	assert_true((_view.get_node("%CoreSigil") as RingCore).hovered)
	move.position = Vector2(-10000, -10000)
	_view._gui_input(move)
	assert_signal_emitted_with_parameters(_view, "core_hovered", [false])


func test_show_core_dresses_the_centre_as_the_hero() -> void:
	var sigil := load("res://entity/core/sigil/triangle_sigil.tres") as Sigil
	_view.show_core(Color.RED, sigil, true)
	var core := _view.get_node("%CoreSigil") as RingCore
	assert_eq(core.tint, Color.RED)
	assert_eq(core.sigil, sigil)
	assert_true(core.active, "points to spend light the core")
	_view.show_core(Color.RED, sigil, false)
	assert_false(core.active)
