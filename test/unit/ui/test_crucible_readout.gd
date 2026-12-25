extends GutTest

## [CrucibleReadout]: one line per [method ReadoutLines.lines] entry, anchors
## top to bottom in that order, a hovered socket expands its own line only, a
## wedge preview reads "if socketed here", and the full [SpellSections] sit
## behind `ui_more_info` ([member CrucibleReadout.force_more_info] here).

const _VENOM: SpellDef = preload("res://attack/spell/defs/venom_burst.tres")
const _SCENE := preload("res://ui/hud/command_tray/bodies/crucible_readout.tscn")

var h: SpellTestHelper


func before_each() -> void:
	h = SpellTestHelper.new()


## INT 1000 → 2 infusion slots; every aspect zeroed but poison 40 and curse 10.
func _caster() -> Entity:
	var graph := h.make_graph([[0, 1]], self)
	var atk := h.make_entity(graph, "ATK", Color.RED)
	var board := atk.stat_board
	board.intelligence.base_value = 1000.0
	for aspect in AspectRoster.shared().aspects:
		if aspect.stat != null and board.get_stat(aspect.stat.id) != null:
			board.get_stat(aspect.stat.id).base_value = 0.0
	board.facet(&"poison", StatDef.Role.COUNT).base_value = 40.0
	board.facet(&"curse", StatDef.Role.COUNT).base_value = 10.0
	return atk


func _plan() -> MagicAttackPlan:
	var plan := MagicAttackPlan.new()
	plan.attacker = _caster()
	# Uncapped: these pins read every point a held aspect fills, past any cap.
	var spell := _VENOM.duplicate() as SpellDef
	spell.infusion_capacity = INF
	plan.set_spell(spell)
	return plan


func _readout(plan: MagicAttackPlan) -> CrucibleReadout:
	var readout: CrucibleReadout = _SCENE.instantiate()
	readout.size = Vector2(320, 0)
	add_child_autofree(readout)
	readout.bind(plan)
	return readout


func test_one_line_per_readout_line_in_order() -> void:
	var plan := _plan()
	plan.set_socket(0, &"curse")
	plan.set_socket(1, &"poison")
	var readout := _readout(plan)
	var expected := ReadoutLines.lines(plan)
	assert_eq(expected.size(), 2, "guard: curse and poison in play")
	assert_eq(plan.infusion.points.keys(), [&"curse", &"poison"], "guard: both socketed")
	var nodes := readout.line_nodes()
	assert_eq(nodes.size(), expected.size())
	for i in mini(nodes.size(), expected.size()):
		assert_eq(nodes[i].main_text(), BadgeText.strip(expected[i].text()))
		assert_eq(nodes[i].socket(), expected[i].socket)
	assert_eq(readout.name_text(), _VENOM.name)


func test_lines_follow_the_plan() -> void:
	var plan := _plan()
	var readout := _readout(plan)
	assert_eq(readout.line_nodes().size(), 1, "venom's innate poison alone")
	plan.set_socket(0, &"curse")
	assert_eq(readout.line_nodes().size(), 2, "socketing curse adds its line")


func test_anchors_run_top_to_bottom_in_line_order() -> void:
	var plan := _plan()
	plan.set_socket(0, &"curse")
	plan.set_socket(1, &"poison")
	var readout := _readout(plan)
	await wait_physics_frames(2)
	var a0 := readout.line_anchor(0)
	var a1 := readout.line_anchor(1)
	assert_true(a0.is_finite() and a1.is_finite(), "both sockets have a line")
	assert_lt(a0.y, a1.y, "socket 0's line sits above socket 1's")
	assert_eq(readout.line_anchor(2), Vector2.INF, "no line, no anchor")


func test_hovering_a_socket_expands_only_its_line() -> void:
	var plan := _plan()
	plan.set_socket(0, &"curse")
	plan.set_socket(1, &"poison")
	var readout := _readout(plan)
	readout.set_hovered_socket(1)
	var nodes := readout.line_nodes()
	assert_eq(nodes.size(), 2)
	if nodes.size() != 2:
		return
	assert_false(nodes[0].is_expanded())
	assert_true(nodes[1].is_expanded())
	assert_true(nodes[1].is_highlighted())
	assert_string_contains(nodes[1].detail_text(), InfusionExchange.line(_VENOM, &"poison", 40))
	var intake := nodes[1].line().intake_of(_VENOM)
	assert_not_null(intake, "guard: venom lists poison")
	if intake != null:
		assert_string_contains(nodes[1].detail_text(),
				intake.get_description(plan.attacker.stat_board))
	var status := nodes[1].line().status
	assert_not_null(status, "guard: poison's line has its status")
	if status != null and not status.get_description().is_empty():
		assert_false(nodes[1].detail_text().contains(status.get_description()),
				"the hover card carries the status's description, not the detail")
	readout.set_hovered_socket(-1)
	assert_false(readout.line_nodes()[1].is_expanded(), "unhover collapses")


func test_a_wedge_preview_reads_the_line_as_if_socketed() -> void:
	var plan := _plan()
	var readout := _readout(plan)
	readout.preview_wedge(0, &"poison")
	var expected := ReadoutLines.preview(plan, 0, &"poison")
	var nodes := readout.line_nodes()
	assert_eq(nodes.size(), 1)
	if nodes.size() == 1:
		assert_eq(nodes[0].main_text(), BadgeText.strip(expected[0].text()), "the previewed line")
		assert_true(nodes[0].is_highlighted())
	assert_eq(plan.infusion.points.size(), 0, "a preview never writes the plan")
	readout.clear_preview()
	assert_eq(readout.line_nodes()[0].main_text(),
			BadgeText.strip(ReadoutLines.lines(plan)[0].text()))


# ── An element wedge's preview: the step, before the click ──────────────────

const _SPARK: SpellDef = preload("res://attack/spell/defs/spark.tres")
const _SHAPE := InfusionChoices.SHAPE_SOCKET
const _RIDE := InfusionChoices.RIDE_SOCKET


## A Spark cast whose caster's pools hold 10 Lightning and 7 Fire.
func _forge_plan() -> MagicAttackPlan:
	var plan := MagicAttackPlan.new()
	plan.attacker = _caster()
	TestPools.hold(self, plan.attacker, &"lightning", 10)
	TestPools.hold(self, plan.attacker, &"fire", 7)
	plan.set_spell(_SPARK)
	return plan


func _texts(lines: Array[ReadoutLines.ReadoutLine]) -> Array[String]:
	var out: Array[String] = []
	for line in lines:
		out.append(line.text())
	return out


func _shown(readout: CrucibleReadout, kind: ReadoutLines.Kind) -> CrucibleReadoutLine:
	for node in readout.line_nodes():
		if node.line().kind == kind:
			return node
	return null


func _line_of(lines: Array[ReadoutLines.ReadoutLine], kind: ReadoutLines.Kind) -> ReadoutLines.ReadoutLine:
	for line in lines:
		if line.kind == kind:
			return line
	return null


func test_preview_field_reads_the_lines_the_pick_would_leave_and_writes_nothing() -> void:
	var plan := _forge_plan()
	plan.set_shape(&"lightning", 3)
	plan.set_ride(&"fire", 2)
	var before := plan.infusion.fields_to_dict()
	assert_eq(_texts(ReadoutLines.preview_field(plan, _SHAPE, &"lightning")), _texts(ReadoutLines.lines(plan)),
			"the wedge of the element in the socket previews the standing lines")
	var previewed := _texts(ReadoutLines.preview_field(plan, _SHAPE, &"fire"))
	assert_eq(plan.infusion.fields_to_dict(), before, "a preview never writes the plan")
	assert_ne(previewed, _texts(ReadoutLines.lines(plan)), "the previewed lines are not the standing ones")
	assert_true(InfusionChoices.pick_element(plan, _SHAPE, &"fire"), "fixture: the pick is taken")
	assert_eq(plan.infusion.shape_points, 1, "fixture: one point of Fire")
	assert_eq(previewed, _texts(ReadoutLines.lines(plan)), "the lines the plan reads after the real pick")


func test_preview_field_of_a_wedge_that_takes_no_pick_is_the_standing_lines() -> void:
	var plan := _forge_plan()
	plan.set_shape(&"lightning", 1)
	assert_eq(_texts(ReadoutLines.preview_field(plan, _SHAPE, &"ice")), _texts(ReadoutLines.lines(plan)),
			"no Ice in the pool: the wedge changes nothing")
	assert_eq(_line_of(ReadoutLines.preview_field(plan, _SHAPE, InfusionChoices.CLEAR), ReadoutLines.Kind.SHAPE),
			null, "the clear wedge previews the emptied socket")


func test_a_shape_wedge_preview_shows_the_picked_shape_line_and_focuses_it() -> void:
	var plan := _forge_plan()
	plan.set_shape(&"fire", 3)
	var readout := _readout(plan)
	var standing := BadgeText.strip(_line_of(ReadoutLines.lines(plan), ReadoutLines.Kind.SHAPE).text())
	readout.preview_wedge(_SHAPE, &"lightning")
	var expected := _line_of(ReadoutLines.preview_field(plan, _SHAPE, &"lightning"), ReadoutLines.Kind.SHAPE)
	assert_eq(expected.shape_level if expected != null else 0, 1, "the level the click would give")
	var node := _shown(readout, ReadoutLines.Kind.SHAPE)
	assert_not_null(node, "the shape line is shown")
	if node != null and expected != null:
		assert_eq(node.main_text(), BadgeText.strip(expected.text()), "the previewed shape line")
		assert_ne(node.main_text(), standing, "not the standing line")
		assert_true(node.is_highlighted(), "the previewed line is the focused one")
	assert_eq(plan.infusion.shape_points, 3, "a preview never writes the plan")
	readout.clear_preview()
	node = _shown(readout, ReadoutLines.Kind.SHAPE)
	assert_eq(node.main_text() if node != null else "", standing, "leaving the wedge restores the standing line")
	assert_false(node != null and node.is_highlighted(), "and drops the focus")


func test_a_ride_wedge_preview_shows_the_stepped_ride_line_and_focuses_it() -> void:
	var plan := _forge_plan()
	var readout := _readout(plan)
	assert_null(_shown(readout, ReadoutLines.Kind.RIDE), "fixture: spark plants nothing by itself")
	readout.preview_wedge(_RIDE, &"fire")
	var expected := _line_of(ReadoutLines.preview_field(plan, _RIDE, &"fire"), ReadoutLines.Kind.RIDE)
	assert_not_null(expected, "fixture: a forged Fire ride has a line")
	var node := _shown(readout, ReadoutLines.Kind.RIDE)
	assert_not_null(node, "the ride line the click would write is shown")
	if node != null and expected != null:
		assert_eq(node.main_text(), BadgeText.strip(expected.text()))
		assert_true(node.is_highlighted(), "the previewed line is the focused one")
	assert_eq(plan.infusion.ride_points, 0, "a preview never writes the plan")
	readout.clear_preview()
	assert_null(_shown(readout, ReadoutLines.Kind.RIDE), "closing the chooser restores the standing lines")


func test_sections_sit_behind_more_info() -> void:
	var readout := _readout(_plan())
	assert_false(readout.is_more_info(), "at rest, no sections")
	readout.force_more_info = true
	assert_true(readout.is_more_info(), "more info shows the sections")
