extends GutTest

## #309 — the LIVE fan bench driver (`fan_live_sandbox.gd`): hosts the real
## `fan.tscn`, binds a real SkillNode + Entity fixture exactly like TooltipFan,
## and drives the fan's actual inputs (presets, fixture knobs, participation
## overrides, driver knobs, drive modes, scrub, drag). The old mock sandbox
## had no tests at all — that drift is what this issue exists to retire, so the
## replacement bench gets coverage of every gate and knob it exposes.

const _SANDROB_SCRIPT := preload("res://ui/tooltip_fan/fan_live_sandbox.gd")
const _SANDBOX_SCENE := preload("res://ui/tooltip_fan/fan_live_sandbox.tscn")

var _sandbox: Node


func before_each() -> void:
	_sandbox = _SANDBOX_SCENE.instantiate()
	add_child(_sandbox)
	autofree(_sandbox)


func _unit(unit_name: String) -> FanUnit:
	return _sandbox.find_child(unit_name, true, false) as FanUnit


## Staggered play-ins and fade-outs run on real timers; a test that asserts on
## a unit's state must wait it out rather than read a mid-flight frame.
func _wait_until_state(unit_name: String, state: FanUnit.State, max_frames := 180) -> void:
	var frames := 0
	while _unit(unit_name).state != state and frames < max_frames:
		await get_tree().process_frame
		frames += 1


## How many mounted units have content of their own, whatever an override forces.
func _units_with_content() -> int:
	var n := 0
	for unit_name: String in _participation():
		if (_unit(unit_name).get_node("%Panel") as FanPanel).has_content():
			n += 1
	return n


func _participation() -> Dictionary:
	return _sandbox.get_participation()


func _fan() -> FanAnchorDriver:
	return _sandbox.get_node("Fan") as FanAnchorDriver


# --- presets: whole-situation fixtures -----------------------------------------

func test_unallocated_preset_gates_every_conditional_unit() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_UNALLOCATED)
	var part := _participation()
	assert_true(part["IdChip"], "IdChip never gates")
	assert_false(part["NodeStats"], "unowned node with no local stats shows no NodeStats")
	assert_false(part["Addons"], "bare node has no addons")
	assert_false(part["Owner"], "no owning entity")
	assert_false(part["Core"], "not a core")
	assert_false(part["ProcgenDebug"], "no procgen footprint meta")


func test_friendly_preset_gates_in_owner_but_not_core() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_FRIENDLY)
	var part := _participation()
	assert_true(part["IdChip"])
	assert_true(part["NodeStats"], "an allocated node always shows its HP/armor rows")
	assert_true(part["Addons"], "the friendly preset carries 2 addons")
	assert_true(part["Owner"], "an owned node discloses its owner")
	assert_false(part["Core"], "an owned non-core node has no core manifest")
	assert_false(part["ProcgenDebug"])


func test_enemy_preset_marks_the_owner_hostile() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_ENEMY)
	var panel := _unit("Owner").get_node("%Panel") as OwnerPanel
	var tag: Label = panel.get_node("%HostileTag")
	assert_true(tag.visible, "an npc-faction owner must show the HOSTILE OWNER tag")
	assert_eq(tag.text, "HOSTILE OWNER")


func test_core_preset_gates_in_every_unit() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_CORE)
	var part := _participation()
	for unit_name in ["IdChip", "NodeStats", "Addons", "Owner", "Core", "ProcgenDebug"]:
		assert_true(part[unit_name], "%s should participate on the full fan" % unit_name)


# --- participation overrides ----------------------------------------------------

func test_participation_override_redistributes_the_clock_pins() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_UNALLOCATED)
	var pins := _units_with_content()
	assert_false(_participation()["Owner"], "precondition: a bare node has no owner to show")
	assert_eq(_fan().units_in_fan_order().size(), pins, "precondition: one pin per unit with content")
	_sandbox.set_participating("Owner", true)
	assert_true(_participation()["Owner"])
	assert_eq(_fan().units_in_fan_order().size(), pins + 1,
		"a forced-in unit takes a clock pin — the spread re-shares among participants")


func test_a_forced_out_unit_gives_up_its_pin() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_CORE)
	# Seven since the CORE preset gained its `effects` axis (#621): the readout
	# panel participates on that preset like every other one.
	assert_eq(_fan().units_in_fan_order().size(), 7)
	_sandbox.set_participating("Core", false)
	assert_eq(_fan().units_in_fan_order().size(), 6,
		"gating one unit out must drop exactly one pin")


# --- driver knobs ---------------------------------------------------------------

func test_knob_writes_land_on_the_mounted_driver() -> void:
	_sandbox.set_pin_step_degrees(45.0)
	_sandbox.set_max_arc_degrees(90.0)
	_sandbox.set_pin_factor(1.2)
	_sandbox.set_pin_slide_rate(20.0)
	var driver := _fan()
	assert_eq(driver.pin_step_degrees, 45.0)
	assert_eq(driver.max_arc_degrees, 90.0)
	assert_almost_eq(driver.pin_factor, 1.2, 0.001)
	assert_eq(driver.pin_slide_rate, 20.0)


func test_the_layout_knobs_reach_the_driver() -> void:
	_sandbox.set_settle_seconds(0.3)
	_sandbox.set_padding(12.0)
	_sandbox.set_trunk_length(75.0)
	_sandbox.set_keep_in_override(true)
	_sandbox.set_keep_in_rect(Rect2(-200, -300, 400, 350))
	var driver := _fan()
	assert_almost_eq(driver.settle_seconds, 0.3, 0.001)
	assert_eq(driver.padding, 12.0)
	assert_eq(driver.trunk_length, 75.0)
	assert_eq(driver.keep_in, Rect2(-200, -300, 400, 350),
		"with the override on, the bench's rect IS the driver's keep_in")


func test_turning_the_keep_in_override_off_restores_the_unbounded_rect() -> void:
	var unbounded := _fan().keep_in
	_sandbox.set_keep_in_rect(Rect2(-200, -300, 400, 350))
	_sandbox.set_keep_in_override(true)
	_sandbox.set_keep_in_override(false)
	assert_eq(_fan().keep_in, unbounded)


func test_the_shoulder_knob_reaches_the_router_params() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_CORE)
	var trace: FanTrace = _unit("Owner").get_node("%Trace")
	assert_false(trace.route_params().has("shoulder"),
		"at 0 the router keeps its trunk-length default")
	_sandbox.set_shoulder(25.0)
	_fan().refresh()
	assert_eq(trace.route_params().get("shoulder"), 25.0)


## The panel script wires the knob rows, so the only honest check that a row
## reaches the driver is to move the row.
func test_the_panel_layout_rows_reach_the_driver() -> void:
	var panel: Control = load("res://ui/tooltip_fan/fan_live_panel.tscn").instantiate()
	add_child_autofree(panel)
	var driver: FanAnchorDriver = panel.find_child("Fan", true, false)
	(panel.find_child("SettleSlider", true, false) as Range).value = 0.4
	(panel.find_child("PaddingSlider", true, false) as Range).value = 10.0
	(panel.find_child("TrunkSlider", true, false) as Range).value = 90.0
	(panel.find_child("ShoulderSlider", true, false) as Range).value = 30.0
	(panel.find_child("KeepInCheck", true, false) as BaseButton).button_pressed = true
	(panel.find_child("KeepInW", true, false) as Range).value = 500.0
	assert_almost_eq(driver.settle_seconds, 0.4, 0.001)
	assert_eq(driver.padding, 10.0)
	assert_eq(driver.trunk_length, 90.0)
	assert_eq(driver.shoulder, 30.0)
	assert_eq(driver.keep_in.size.x, 500.0)


func test_replay_bloom_restarts_every_panel_at_its_trunk_top() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_CORE)
	var driver := _fan()
	driver.refresh()
	var unit := _unit("Owner")
	_sandbox.replay_bloom()
	var panel: FanPanel = unit.get_node("%Panel")
	var shown := FanAnchor.panel_rect_of(panel)
	shown.position += unit.position
	assert_almost_eq(shown.get_center().distance_to(driver.trunk_top_in_fan(unit)), 0.0, 1.0,
		"a replayed panel starts centred on its trunk top")


func test_zoom_feeds_node_radius_scaled_by_the_fixture_radius() -> void:
	var node: SkillNode = _sandbox.get_node("Graph/Nodes/SkillNode") as SkillNode
	_sandbox.set_zoom(2.0)
	assert_almost_eq(_fan().node_radius, node.radius * 2.0, 0.001,
		"the zoom knob must be the camera stand-in: node.radius × zoom")


# --- drive modes ----------------------------------------------------------------

func test_preset_application_fans_in_the_participating_units() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_FRIENDLY)
	var frames := 0
	while _unit("IdChip").state == FanUnit.State.HIDDEN and frames < 120:
		await get_tree().process_frame
		frames += 1
	assert_ne(_unit("IdChip").state, FanUnit.State.HIDDEN,
		"a participating unit must actually play in after a preset, not merely be flagged")
	assert_eq(_unit("ProcgenDebug").state, FanUnit.State.HIDDEN,
		"a gated-out unit must stay hidden on a preset that excludes it")


func test_scrub_writes_component_progress_on_participating_units_only() -> void:
	# Gated unit first — before any scrub has dirtied the fixture.
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_UNALLOCATED)
	await _wait_until_state("Owner", FanUnit.State.HIDDEN)
	_sandbox.set_scrub(0.3)
	var owner_trace: FanTrace = _unit("Owner").get_node("%Trace")
	assert_almost_eq(owner_trace.progress, 0.0, 0.01,
		"a gated-out unit is outside the fan — scrub must leave its components alone")

	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_CORE)
	_sandbox.set_scrub(0.5)
	var trace: FanTrace = _unit("IdChip").get_node("%Trace")
	var panel: FanPanel = _unit("IdChip").get_node("%Panel")
	assert_almost_eq(trace.progress, 0.5, 0.01, "scrub drives the trace reveal")
	assert_almost_eq(panel.progress, 0.5, 0.01, "scrub drives the panel reveal")


# --- fixture knobs --------------------------------------------------------------

## The effect knob changes the readout's rows, never whether it shows: at zero
## effects its threshold row stands alone. Past
## `EffectReadoutPanel.max_rows_per_page` the knob is also what puts the cap +
## page carousel on screen.
func test_effect_count_change_reconciles_the_effect_readout_panel() -> void:
	_sandbox.apply_preset(_sandbox.PRESET_FRIENDLY)
	assert_true(_participation()["EffectReadout"], "the friendly preset carries 2 aura rows")
	_sandbox.set_effect_count(0)
	assert_true(_participation()["EffectReadout"], "the threshold row keeps the readout up")
	var panel := _unit("EffectReadout").get_node("%Panel") as EffectReadoutPanel
	var node := panel._bound_node
	assert_eq(panel._rows.get_children().map(func(r: Node) -> String: return (r as SlabRow)._label.text),
		[EffectReadoutPanel.THRESHOLD_ROW % node.get_combat().terrain_threshold()])
	assert_eq(_sandbox.get_fixture_state()["effects"], 0)
	_sandbox.set_effect_count(7)
	assert_true(panel.is_paging(), "seven effects and the threshold row page")
	assert_eq(_sandbox.get_fixture_state()["effects"], 7)


func test_a_unit_whose_content_goes_away_is_gated_back_out() -> void:
	_sandbox.apply_preset(_sandbox.PRESET_FRIENDLY)
	assert_true(_participation()["Addons"], "the friendly preset carries 2 addons")
	_sandbox.set_addon_count(0)
	assert_false(_participation()["Addons"], "no addons gates the unit back out")


func test_effect_knob_pushes_the_readout_past_its_cap() -> void:
	_sandbox.set_effect_count(7)
	var panel := _unit("EffectReadout").get_node("%Panel") as EffectReadoutPanel
	assert_true(panel.is_paging(), "seven rows past a cap of four must page")
	_sandbox.set_effect_count(3)
	assert_false(panel.is_paging(), "and drop back to a single static page under the cap")


func test_addon_count_change_reconciles_the_addons_panel() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_UNALLOCATED)
	assert_false(_participation()["Addons"], "precondition: bare node gates Addons out")
	_sandbox.set_addon_count(8)
	assert_true(_participation()["Addons"], "eight real addon scenes make Addons eligible")
	assert_eq(_sandbox.get_fixture_state()["addons"], 8)
	_sandbox.set_addon_count(0)
	assert_false(_participation()["Addons"], "removing the addons gates the panel back out")
	assert_false(_sandbox.get_fixture_state()["preset"] == _SANDROB_SCRIPT.PRESET_CORE,
		"a knob drift must clear the preset label")


func test_footprint_meta_gates_the_procgen_panel() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_UNALLOCATED)
	assert_false(_participation()["ProcgenDebug"])
	_sandbox.set_footprint(true)
	assert_true(_participation()["ProcgenDebug"], "a stamped procgen_footprint must light the debug panel")
	_sandbox.set_footprint(false)
	assert_false(_participation()["ProcgenDebug"])


func test_fixture_knobs_clear_the_preset_label() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_ENEMY)
	assert_eq(_sandbox.get_fixture_state()["preset"], _SANDROB_SCRIPT.PRESET_ENEMY)
	_sandbox.set_owned(false)
	assert_eq(_sandbox.get_fixture_state()["preset"], "",
		"drifting from a preset with a fixture knob must stop reporting the preset")


# --- drag ------------------------------------------------------------------------

func test_hit_test_finds_the_unit_under_a_point() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_CORE)
	await _wait_until_state("IdChip", FanUnit.State.LOOP)
	var unit := _unit("IdChip")
	var panel: FanPanel = unit.get_node("%Panel")
	var rect := FanAnchor.panel_rect_of(panel)
	rect.position += unit.position
	assert_eq(_sandbox.hit_test(rect.get_center()), unit,
		"the point inside a unit's panel rect must resolve to that unit")


func test_dragging_a_unit_reroutes_its_trace() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_CORE)
	var unit := _unit("Owner")
	var trace: FanTrace = unit.get_node("%Trace")
	var before: Vector2 = trace.to_point
	unit.position += Vector2(60, 40)
	await get_tree().process_frame
	assert_ne(trace.to_point, before,
		"FanAnchorDriver must re-derive the terminus from the moved panel — that is the drag payoff")


func test_drag_moves_the_rest_not_the_solved_position() -> void:
	_sandbox.apply_preset(_SANDROB_SCRIPT.PRESET_CORE)
	var driver := _fan()
	driver.refresh()
	var unit := _unit("Owner")
	var body := driver.body_of(unit)
	var rest_before := body.rest
	var solved_before := body.position
	_sandbox.drag_unit_to(unit, unit.position + Vector2(60, 40))
	assert_eq(body.position, solved_before, "a drag never writes the solved spot")
	driver.refresh()
	assert_eq(body.rest, rest_before + Vector2(60, 40), "the drag moved the rest")


# --- on-screen liveness ------------------------------------------------------------

func test_a_bench_inside_a_hidden_control_is_not_on_screen() -> void:
	# The regression this guards: `is_visible_in_tree()` stops walking at the
	# first non-CanvasItem ancestor, and the bench's is the SubViewport it is
	# mounted in — so it answered `true` with the whole sandbox host hidden and
	# every visibility gate written on it did nothing. A held mouse button
	# anywhere in the editor then dragged the bench's panels sight-unseen.
	var frame := Control.new()
	add_child_autofree(frame)
	var viewport := SubViewport.new()
	frame.add_child(viewport)
	var bench := Node2D.new()
	viewport.add_child(bench)

	assert_true(_SANDROB_SCRIPT.is_on_screen(bench),
		"a bench under a visible frame is on screen")
	assert_true(bench.is_visible_in_tree(),
		"...and is_visible_in_tree agrees, while the frame is visible")

	frame.hide()
	assert_false(_SANDROB_SCRIPT.is_on_screen(bench),
		"hiding the framing Control must take the bench off screen")
	assert_true(bench.is_visible_in_tree(),
		"...which is exactly what is_visible_in_tree cannot see across the SubViewport")


func test_the_mounted_bench_reports_itself_on_screen() -> void:
	assert_true(_SANDROB_SCRIPT.is_on_screen(_sandbox),
		"the bench as actually mounted (test parent is visible) is on screen")
