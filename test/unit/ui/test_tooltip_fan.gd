extends GutTest

## Tooltip V2 (#226/#314) — the TooltipFan coordinator: anchoring, per-index
## stagger, teardown, and the live gating that replaced occupancy-class variant
## selection. Per the coordinator's own contract it owns no Tween and no
## fan-wide progress variable — see the source-inspection tests at the bottom,
## which assert that structurally rather than trusting it stays true after the
## next edit.
##
## Variant selection is gone: there is one `fan.tscn` and every unit gates
## itself through `has_content()`. The tests that used to pin `_pick_variant`'s
## three branches are replaced by the behaviour that mattered underneath them —
## allocating the node you are hovering makes Owner/Core appear WITHOUT
## re-fanning, which the variant design could not do at all.
##
## Two-tier gate (#415): since the gate, hover alone shows only the Roots; the
## [FanUnit] members also need the `ui_more_info` action (Shift) held. Tests
## that exercise FanUnit states press/release the action via `Input.action_press`
## / `Input.action_release` — the same state the real poll reads — and
## `after_each` always releases it so a test that forgot to is never the next
## one's problem. `participating` assertions need no action: that flag stays
## content-only by design.

const _FAN_SCENE := preload("res://ui/tooltip_fan/tooltip_fan.tscn")
const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const _BOARD := preload("res://entity/default_entity_board.tres")
const _SPIKE_RING_ADDON := preload("res://skill_node/addons/defs/spike_ring_addon.tscn")
const _BUNKER_ADDON := preload("res://skill_node/addons/defs/bunker_addon.tscn")
const _WATCHTOWER_ADDON := preload("res://skill_node/addons/defs/watchtower_addon.tscn")

const _MORE_INFO_ACTION := &"ui_more_info"

var _fan: TooltipFan
var _node: SkillNode
var _entity: Entity


func before_each() -> void:
	_fan = _FAN_SCENE.instantiate() as TooltipFan
	_fan.stagger_delay = 0.01
	add_child(_fan)
	autofree(_fan)

	_node = _SKILL_NODE_SCENE.instantiate() as SkillNode
	add_child(_node)
	autofree(_node)

	_entity = autofree(Entity.new())
	# A real board, not a bare Entity: the core-HP watch resolves through
	# `owned_by.stat_board.get_stat(&"health")`, so an entity without one
	# exercises only the null guard. Same `duplicate(true)` fixture pattern as
	# test_intent_dispatch / test_serpent_core.
	_entity.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	add_child(_entity)


func after_each() -> void:
	if is_instance_valid(_entity):
		_entity.core_location = null
	# Gate hygiene: a test that pressed the action must not leak it into the
	# next test, where an unannounced gate would silently change which units
	# play in (and fail state assertions for reasons unrelated to the test).
	Input.action_release(_MORE_INFO_ACTION)


# --- two-tier gate (#415) ------------------------------------------------------

func test_hover_without_more_info_shows_roots_only() -> void:
	Events.skill_node_hovered.emit(_node)
	# Long enough for every stagger slot to have elapsed (fixture delay 0.01).
	for _i in range(30):
		await get_tree().process_frame
	assert_true(_fan._current_fan.get_node("Roots").visible,
		"the mod-slab stack is the hover's primary readout and always shows")
	assert_eq(_unit("IdChip").state, FanUnit.State.HIDDEN,
		"a unit with content must stay down while the gate is closed")


func test_hovering_with_more_info_held_fans_in_from_the_first_frame() -> void:
	Input.action_press(_MORE_INFO_ACTION)
	Events.skill_node_hovered.emit(_node)
	assert_true(_fan._more_info_held,
		"the gate must be captured at hover time, not on the next poll frame")
	# ... and the units must come up on their own, no fresh input event needed.
	var frames := 0
	while _unit("IdChip").state == FanUnit.State.HIDDEN and frames < 120:
		await get_tree().process_frame
		frames += 1
	assert_ne(_unit("IdChip").state, FanUnit.State.HIDDEN,
		"a hover landing on an already-held action must fan the units in with no roots-only flash")


func test_holding_more_info_mid_hover_fans_the_units_in() -> void:
	Events.skill_node_hovered.emit(_node)
	for _i in range(30):
		await get_tree().process_frame
	assert_eq(_unit("IdChip").state, FanUnit.State.HIDDEN, "precondition: gate closed, chip down")

	Input.action_press(_MORE_INFO_ACTION)
	var frames := 0
	while _unit("IdChip").state == FanUnit.State.HIDDEN and frames < 120:
		await get_tree().process_frame
		frames += 1
	assert_ne(_unit("IdChip").state, FanUnit.State.HIDDEN,
		"pressing the action with the pointer parked must fan the units in")


func test_releasing_more_info_mid_hover_retracts_only_the_units() -> void:
	Input.action_press(_MORE_INFO_ACTION)
	Events.skill_node_hovered.emit(_node)
	var frames := 0
	while _unit("IdChip").state == FanUnit.State.HIDDEN and frames < 120:
		await get_tree().process_frame
		frames += 1
	assert_ne(_unit("IdChip").state, FanUnit.State.HIDDEN, "precondition: chip is up")
	# The chip's zero-delay IN can outrun Roots' stagger slot, so wait for the
	# roots precondition too before asserting it survives the gate flip.
	var roots := _fan._current_fan.get_node("Roots")
	frames = 0
	while not roots.visible and frames < 120:
		await get_tree().process_frame
		frames += 1
	assert_true(roots.visible, "precondition: roots up")

	Input.action_release(_MORE_INFO_ACTION)
	frames = 0
	while _unit("IdChip").state != FanUnit.State.HIDDEN and frames < 240:
		await get_tree().process_frame
		frames += 1
	assert_eq(_unit("IdChip").state, FanUnit.State.HIDDEN,
		"releasing the action must retract the units")
	assert_true(roots.visible, "the roots stay up — only the bonus units are gated")


# --- one fan scene, gated per unit --------------------------------------------

func test_bind_hands_the_allocation_system_to_the_roots() -> void:
	var alloc: AllocationSystem = autofree(AllocationSystem.new())
	_fan.bind(null, alloc)
	_fan.show_for(_node)
	var roots := _fan._current_fan.find_children("*", "GrantedModifiersRoot", true, false)
	assert_false(roots.is_empty(), "the fan carries a GrantedModifiersRoot")
	for r in roots:
		assert_eq((r as GrantedModifiersRoot).allocation_system, alloc,
				"K for the allocation slab's channel form comes from the bound AllocationSystem")


func test_hovering_mounts_the_one_fan_scene() -> void:
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	assert_not_null(_fan._current_fan)
	assert_true(_fan.visible)
	assert_eq(_fan._current_fan.scene_file_path, _fan.fan_scene.resource_path,
		"every hover mounts the same scene — there are no variants to pick between")


func test_an_unowned_node_gates_out_the_owner_and_core_units() -> void:
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	assert_false(_unit("Owner").participating, "no owning entity, so no Owner panel")
	assert_false(_unit("Core").participating, "not a core, so no Core panel")


func test_an_owned_non_core_node_gates_in_owner_but_not_core() -> void:
	_node.owned_by = _entity
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	assert_true(_unit("Owner").participating, "an owned node discloses its owner")
	assert_false(_unit("Core").participating, "an owned non-core node has no core manifest")


func test_an_owned_core_node_gates_in_both() -> void:
	_entity.core_location = _node
	_node.owned_by = _entity
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	assert_true(_unit("Owner").participating)
	assert_true(_unit("Core").participating)


func test_a_gated_out_unit_never_plays_in() -> void:
	Events.skill_node_hovered.emit(_node)
	# Long enough for every stagger slot to have elapsed.
	for _i in range(30):
		await get_tree().process_frame
	assert_eq(_unit("Owner").state, FanUnit.State.HIDDEN,
		"a suppressed unit must stay HIDDEN, not show an empty box")


# --- #314: live response to node state ----------------------------------------

func test_allocating_the_hovered_node_fans_the_owner_panel_in() -> void:
	# The case the occupancy-class variants could not serve at all: ownership
	# flips while the pointer never moves.
	# The gate is closed for the hover itself (Owner has no content yet); it
	# must be OPEN by the time ownership lands, or the reconcile that makes
	# Owner eligible would have nothing to play in.
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	assert_false(_unit("Owner").participating, "precondition: Owner starts gated out")

	Input.action_press(_MORE_INFO_ACTION)
	_node.owned_by = _entity
	_node.owner_changed.emit()
	await get_tree().process_frame

	assert_true(_unit("Owner").participating, "allocation must make the Owner panel eligible")
	var frames := 0
	while _unit("Owner").state == FanUnit.State.HIDDEN and frames < 120:
		await get_tree().process_frame
		frames += 1
	assert_ne(_unit("Owner").state, FanUnit.State.HIDDEN,
		"an eligible unit must actually play in, not merely be flagged")


func test_allocating_the_hovered_node_leaves_the_open_panels_alone() -> void:
	# "The panels already open stay open" — the whole reason this isn't a re-fan.
	# Gate open so the ID chip is actually up to begin with.
	Input.action_press(_MORE_INFO_ACTION)
	Events.skill_node_hovered.emit(_node)
	var frames := 0
	while _unit("IdChip").state == FanUnit.State.HIDDEN and frames < 120:
		await get_tree().process_frame
		frames += 1
	var chip := _unit("IdChip")
	assert_ne(chip.state, FanUnit.State.HIDDEN, "precondition: the ID chip is up")
	var fan_before := _fan._current_fan

	_node.owned_by = _entity
	_node.owner_changed.emit()
	await get_tree().process_frame

	assert_eq(_fan._current_fan, fan_before, "allocation must not remount the fan")
	assert_same(_unit("IdChip"), chip, "the ID chip unit must be the same instance")
	assert_ne(chip.state, FanUnit.State.HIDDEN, "and must not have been torn down")


func test_deallocating_the_hovered_node_fans_the_owner_panel_out() -> void:
	_node.owned_by = _entity
	# Gate open: the owner panel can only retract if it was up to begin with.
	Input.action_press(_MORE_INFO_ACTION)
	Events.skill_node_hovered.emit(_node)
	var frames := 0
	while _unit("Owner").state == FanUnit.State.HIDDEN and frames < 120:
		await get_tree().process_frame
		frames += 1
	assert_ne(_unit("Owner").state, FanUnit.State.HIDDEN, "precondition: Owner is up")

	_node.owned_by = null
	_node.owner_changed.emit()
	await get_tree().process_frame

	assert_false(_unit("Owner").participating, "losing the owner must gate the panel out")
	frames = 0
	while _unit("Owner").state != FanUnit.State.HIDDEN and frames < 240:
		await get_tree().process_frame
		frames += 1
	assert_eq(_unit("Owner").state, FanUnit.State.HIDDEN, "and it must animate away, not just stop")


func test_damage_on_the_hovered_node_rebinds_without_remounting() -> void:
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	var fan_before := _fan._current_fan
	_node.damaged.emit(5.0, null)
	await get_tree().process_frame
	assert_eq(_fan._current_fan, fan_before,
		"an HP update re-reads the node into the open panels; it does not re-fan")


func test_staking_the_hovered_node_across_a_gate_rebinds_the_addon_rows() -> void:
	# Watchtower carries a LevelGatedModifier (unlock 3): dormant at 1/X, so
	# its row is absent; crossing the gate while the pointer stays put must
	# surface it without a re-hover.
	_node.stake_level = 3  # the cap: the pool clamps fill to it
	_node.allocation_level = 1
	_node.add_child(_WATCHTOWER_ADDON.instantiate())
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	var before := _addon_mod_row_count()
	_node.allocation_level = 3
	assert_eq(_addon_mod_row_count(), before + 1,
		"the unlocked gate's row appears while the tooltip is open")
	_node.allocation_level = 1
	assert_eq(_addon_mod_row_count(), before,
		"and drops again when the level falls back below the gate")


func test_the_allocation_slab_follows_the_hovered_node_live() -> void:
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	_node.allocation_level = 1
	assert_eq(_allocation_slab_text(), "1/1", "a fill change re-reads the slab")
	_node.stake_level = 3
	assert_eq(_allocation_slab_text(), "1/3", "a cap change re-reads the slab")
	_node.channel_target = 4
	assert_eq(_allocation_slab_text(), "1/3 → 4", "opening a channel re-reads the slab")
	_node.channel_progress = 1
	assert_eq(_allocation_slab_text(), "1/3 → 4", "a channel step re-reads (no K unbound)")
	_node.channel_target = 0
	_node.channel_progress = 0
	assert_eq(_allocation_slab_text(), "1/3", "closing it does too")
	var lift := StatModifier.new()
	lift.stat_id = &"stake_level"
	lift.operation = StatModifier.Operation.ADD_BASE
	lift.value = 1.0
	_node.add_local_modifier(lift)
	assert_eq(_node.stake_level, 4, "the local grant lifts the cap (else the case is untested)")
	assert_eq(_allocation_slab_text(), "1/4", "a modifier-driven cap change re-reads the slab")


func _allocation_slab_text() -> String:
	var root := _fan._current_fan.find_children("*", "GrantedModifiersRoot", true, false)[0] as GrantedModifiersRoot
	return (root._rows.get_child(0) as SlabRow)._label.text


func test_unhovering_drops_the_stake_subscription() -> void:
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	Events.skill_node_unhovered.emit()
	assert_false(_node.allocation_level_changed.is_connected(_fan._on_stake_changed),
		"the stake watch must be released on unhover")


func _addon_mod_row_count() -> int:
	var item := _fan._current_fan.find_children("*", "AddonItem", true, false)[0] as AddonItem
	return item._modifier_rows.get_child_count()


func test_unhovering_drops_the_live_subscriptions() -> void:
	# The leak this ordering exists to prevent: retiring is asynchronous, so a
	# fan mid-fade is still alive and would re-ignite on the next damage tick if
	# it were still listening.
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	Events.skill_node_unhovered.emit()
	assert_false(_node.owner_changed.is_connected(_fan._on_owner_changed),
		"owner_changed must be disconnected on unhover")
	assert_false(_node.damaged.is_connected(_fan._on_node_damaged),
		"damaged must be disconnected on unhover")


func test_hovering_a_second_node_moves_the_subscriptions_to_it() -> void:
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	var node_b := _SKILL_NODE_SCENE.instantiate() as SkillNode
	add_child(node_b)
	autofree(node_b)

	Events.skill_node_hovered.emit(node_b)
	await get_tree().process_frame

	assert_false(_node.damaged.is_connected(_fan._on_node_damaged),
		"the old node must be released")
	assert_true(node_b.damaged.is_connected(_fan._on_node_damaged),
		"and the new one picked up")


func _status_def(display: String) -> StatusDef:
	var def := StatusDef.new()
	def.id = StringName(display.to_lower())
	def.display_name = display
	def.identity = IdentityFixture.of(Color.WHITE)
	def.power_max = 10.0
	return def


## The mounted Effects rows besides the threshold row a node holding no element
## ends on.
func _effect_row_texts() -> Array[String]:
	var panel := _unit("EffectReadout")._panel as EffectReadoutPanel
	var out: Array[String] = []
	for row in panel._rows.get_children():
		out.append((row as SlabRow)._label.text)
	out.erase(EffectReadoutPanel.THRESHOLD_ROW % _node.get_combat().terrain_threshold())
	return out


func test_a_status_landing_on_the_hovered_node_repaints_the_open_readout() -> void:
	_fan.bind(TestWorld.create(self).graph)
	_node.owned_by = _entity
	var def := _status_def("Poisoned")
	_node.get_combat().apply_status(def, 2.0)
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	var before := _effect_row_texts()
	assert_eq(before.size(), 1, "the status already on the node is shown on open")
	assert_string_contains(before[0], NumFmt.num(2.0))

	# More stacks, then a brand-new status, while the same fan stays open.
	_node.get_combat().apply_status(def, 4.0)
	assert_string_contains(_effect_row_texts()[0], NumFmt.num(4.0),
		"a stack landing repaints the status row")
	_node.get_combat().apply_status(_status_def("Blinded"), 1.0)
	assert_eq(_effect_row_texts().size(), 2, "a new status adds its row live")


func test_unhovering_drops_the_status_subscription() -> void:
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	assert_gt(_node.statuses_changed.get_connections().size(), 0,
		"hovering subscribes to statuses_changed")
	var fan_conns := 0
	for c in _node.statuses_changed.get_connections():
		if c["callable"].get_object() == _fan:
			fan_conns += 1
	assert_eq(fan_conns, 1)
	Events.skill_node_unhovered.emit()
	for c in _node.statuses_changed.get_connections():
		assert_ne(c["callable"].get_object(), _fan, "unhover must release it")


func test_a_core_nodes_owner_health_is_watched_and_released() -> void:
	_entity.core_location = _node
	_node.owned_by = _entity
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	assert_not_null(_fan._core_health_stat,
		"hovering a core node must watch its owner's health pool")
	Events.skill_node_unhovered.emit()
	assert_null(_fan._core_health_stat, "and release it on unhover")


func test_an_unowned_node_watches_no_health_pool() -> void:
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	assert_null(_fan._core_health_stat, "there is no owner, so there is nothing to watch")


# --- anchoring ---------------------------------------------------------------

func test_hovering_anchors_the_fan_to_the_nodes_canvas_position() -> void:
	_node.global_position = Vector2(240.0, 80.0)
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	var expected: Vector2 = _node.get_global_transform_with_canvas().origin
	assert_almost_eq(_fan.global_position.x, expected.x, 0.5)
	assert_almost_eq(_fan.global_position.y, expected.y, 0.5)


func test_fan_tracks_the_node_across_subsequent_frames() -> void:
	_node.global_position = Vector2(0.0, 0.0)
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	_node.global_position = Vector2(400.0, -120.0)
	await get_tree().process_frame
	var expected: Vector2 = _node.get_global_transform_with_canvas().origin
	assert_almost_eq(_fan.global_position.x, expected.x, 0.5)
	assert_almost_eq(_fan.global_position.y, expected.y, 0.5)


# --- viewport containment ----------------------------------------------------

func test_a_fan_around_a_corner_node_stays_inside_the_usable_rect() -> void:
	var usable := Rect2(0.0, 0.0, 1280.0, 720.0)
	_fan.usable_rect_source = func() -> Rect2: return usable
	_give_the_node_every_units_content()
	_node.global_position = Vector2(60.0, 60.0)
	Input.action_press(_MORE_INFO_ACTION)
	Events.skill_node_hovered.emit(_node)
	for _i in range(10):
		await get_tree().process_frame
	var driver := _fan._current_fan as FanAnchorDriver
	assert_not_null(driver, "the mounted fan is driven by a FanAnchorDriver")
	var units := _participating_units()
	assert_eq(units.size(), 7, "every unit has content: %s" % [units.map(func(u: Node) -> String: return u.name)])
	driver.refresh()
	var to_screen := driver.get_global_transform()
	for unit in units:
		var panel: FanPanel = unit.get_node("%Panel")
		var rect: Rect2 = to_screen * driver._panel_rect_in_fan(unit, panel)
		assert_true(rect.has_area(), "%s has a laid-out panel" % unit.name)
		assert_true(
			usable.grow(0.5).encloses(rect),
			"%s at %s must sit inside %s" % [unit.name, rect, usable]
		)


func test_unhovering_eventually_frees_the_fan() -> void:
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	Events.skill_node_unhovered.emit()
	# Retiring is async (each member's own play_out sequence); poll a bounded
	# number of frames rather than assuming a fixed frame count.
	var frames := 0
	while _fan._current_fan != null and frames < 240:
		await get_tree().process_frame
		frames += 1
	assert_null(_fan._current_fan, "the fan should be freed once every member settles to HIDDEN")


func test_hovering_a_second_node_retires_the_first_fan_frozen_in_place() -> void:
	# Regression guard for two bugs found in review:
	#  1. `_play_in_one` not checking the `retiring` meta -> a still-pending
	#     delayed play_in() fires on a member of a fan already being torn
	#     down, and `_all_settled` never turns true again (permanent leak).
	#  2. Freezing the outgoing fan's position using `global_position`
	#     AFTER it had already been reassigned to the NEW node -> the old
	#     fan teleports to the new node's spot instead of fading where it
	#     actually was.
	_node.global_position = Vector2(0.0, 0.0)
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame

	# Wait until the fan is ACTUALLY up before superseding it. Both bugs this
	# guards are about tearing down a fan mid-animation, so a fan with every
	# member still HIDDEN doesn't exercise either — and that is a reachable
	# state: `FanPanel.has_content()` suppresses panels with nothing to show,
	# and this fixture's bare SkillNode has no addons, no owner and no
	# node-local stats, so those panels legitimately never play in. Whichever
	# member is first in angular order, poll until something is animating.
	var fired := 0
	while not _any_member_active() and fired < 120:
		await get_tree().process_frame
		fired += 1
	assert_true(_any_member_active(), "A's fan should have at least one member animating")

	var node_b := _SKILL_NODE_SCENE.instantiate() as SkillNode
	add_child(node_b)
	autofree(node_b)
	node_b.global_position = Vector2(500.0, 500.0)

	var old_fan := _fan._current_fan
	assert_not_null(old_fan, "A's hover should have mounted a fan")
	var expected_a_pos: Vector2 = _node.get_global_transform_with_canvas().origin

	Events.skill_node_hovered.emit(node_b)
	await get_tree().process_frame

	assert_ne(_fan._current_fan, old_fan, "B's hover should mount its own instance")
	assert_true(is_instance_valid(old_fan), "A's fan should still be retiring, not yet freed")
	assert_almost_eq((old_fan as Node2D).global_position.x, expected_a_pos.x, 0.5,
		"A's outgoing fan must stay frozen at A's spot, not jump to B's")
	assert_almost_eq((old_fan as Node2D).global_position.y, expected_a_pos.y, 0.5)

	var frames := 0
	while is_instance_valid(old_fan) and frames < 240:
		await get_tree().process_frame
		frames += 1
	assert_false(is_instance_valid(old_fan),
		"A's fan must eventually be freed, not leak forever behind the retiring guard")


# --- per-index stagger --------------------------------------------------------

func test_members_are_fired_with_an_increasing_per_index_delay() -> void:
	# A generous delay, not the fixture's 0.01s default: a single
	# process_frame on a slow/headless run can exceed 10ms on its own, which
	# would flake this assertion for reasons unrelated to the stagger logic.
	_fan.stagger_delay = 5.0
	# An OWNED node, so several units participate. A bare unowned node leaves
	# little more than the ID chip eligible, a weak stagger assertion — and
	# the stagger indexes over the UP-EVER members only (#415), so those are
	# the only members whose delay slot is defined. Gate open, or the sweep
	# would have just the Roots.
	Input.action_press(_MORE_INFO_ACTION)
	_node.owned_by = _entity
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	var live := _participating_units()
	assert_gt(live.size(), 1, "an owned node should leave more than one unit eligible")
	# Immediately after hover, nothing should have started yet except the
	# zero-delay first member — later members must still be at HIDDEN until
	# their own delay elapses.
	var later_started := false
	for i in range(1, live.size()):
		if live[i].state != FanUnit.State.HIDDEN:
			later_started = true
	assert_false(later_started, "later members must not start on the same frame as the first")
	assert_ne(live[0].state, FanUnit.State.HIDDEN, "the zero-delay member should have started")


# --- structural: no Tween, no fan-wide progress -----------------------------

## The coordinator decides WHEN each member starts and nothing else — no
## fan-wide clock the members read off. Asserted against the real property
## list, not by grepping the script's source text: a source grep passes just as
## happily after a rename to `var _progress`, and would fail on a doc comment
## that merely mentions the name, so it checks neither direction of the thing
## it claims to check.
##
## (Its deleted sibling grepped for `create_tween(`. There is no public "which
## node bound this Tween" API to replace it with, and the invariant it named is
## covered behaviourally by the stagger test above — members must start on
## their own delays, which a shared tween would break.)
func test_coordinator_has_no_fan_wide_progress_variable() -> void:
	for prop in _fan.get_property_list():
		if prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			assert_ne(String(prop["name"]).lstrip("_"), "progress",
				"TooltipFan must not own a fan-wide progress clock (found `%s`)" % prop["name"])


# --- helpers -----------------------------------------------------------------

## Arranges, through the node's and entity's own public API, content for every
## [FanUnit]: an owned core (Owner, Core), a procgen footprint (ProcgenDebug),
## addons (Addons) and a granted effect row (EffectReadout — read through the
## bound [Graph]'s entities container, so the entity moves into a real one).
## The same fixture axes as [FanLiveSandbox]'s core preset.
func _give_the_node_every_units_content() -> void:
	var graph := TestWorld.create(self).graph
	_entity.reparent(graph.entities_container)
	_fan.bind(graph)
	_entity.core_location = _node
	_node.owned_by = _entity
	_node.set_meta(&"procgen_footprint", {
		"phase": "P4", "budget": 64, "slots": 8, "primary_slots": 4,
		"off_slots": 4, "peak_primary_cost": 12, "off_cap": 3, "role_tags": ["tank"],
	})
	_node.add_child(_SPIKE_RING_ADDON.instantiate())
	_node.add_child(_BUNKER_ADDON.instantiate())
	for i in 3:
		var effect := StatEffect.new()
		effect.display_name = "Aura %d" % (i + 1)
		var mod := StatModifier.new()
		mod.stat_id = &"armor"
		mod.operation = StatModifier.Operation.ADD_BASE
		mod.value = float(3 - i)
		_entity.grant_effect(effect).context.grant(mod, _node)


## The named [FanUnit] inside the currently-mounted fan. Re-resolved per call
## rather than cached, so a test that accidentally remounts sees the new
## instance instead of asserting against a stale one.
func _unit(unit_name: String) -> FanUnit:
	assert_not_null(_fan._current_fan, "no fan is mounted")
	return _fan._current_fan.find_child(unit_name, true, false) as FanUnit


## The eligible [FanUnit]s of the mounted fan, in the angular order the
## coordinator hands out stagger slots in. This — not the full member list — is
## what `_play_in_all` indexes over since #314, so it's the only sequence a
## stagger assertion can be written against.
func _participating_units() -> Array[FanUnit]:
	var out: Array[FanUnit] = []
	for m in _fan._collect_members(_fan._current_fan):
		if m is FanUnit and (m as FanUnit).participating:
			out.append(m as FanUnit)
	return out


## True once any member of the current fan has left HIDDEN — i.e. the fan
## is actually animating. Used instead of "wait one frame and assume", which
## only held while every panel unconditionally played in.
func _any_member_active() -> bool:
	var fan_instance: Node = _fan._current_fan
	if fan_instance == null or not is_instance_valid(fan_instance):
		return false
	for m in _fan._collect_members(fan_instance):
		if m is FanUnit:
			if (m as FanUnit).state != FanUnit.State.HIDDEN:
				return true
		elif m.visible:
			return true
	return false


# --- the readout policy (#1873) ------------------------------------------------

func test_on_fans_the_units_in_without_the_action() -> void:
	_bind_a_graph()
	_policy().set_mode(&"tooltip.IdChip", ReadoutPolicy.Mode.ON)
	Events.skill_node_hovered.emit(_node)
	await _wait_up("IdChip")
	assert_false(Input.is_action_pressed(_MORE_INFO_ACTION), "precondition: the action is not held")
	assert_ne(_unit("IdChip").state, FanUnit.State.HIDDEN,
		"ON opens the unit on hover with no Shift")


func test_off_keeps_other_units_out_across_a_rebind() -> void:
	_give_the_node_every_units_content()
	for id in TooltipFan.READOUT_IDS:
		if id != &"tooltip.NodeStats" and id != &"tooltip.Owner" and id != &"tooltip.Roots":
			_policy().set_mode(id, ReadoutPolicy.Mode.OFF)
	Input.action_press(_MORE_INFO_ACTION)
	Events.skill_node_hovered.emit(_node)
	assert_eq(_up_names(), ["NodeStats", "Owner"] as Array[String],
		"only the units not at OFF may show")

	_node.damaged.emit(1.0, null)
	assert_eq(_up_names(), ["NodeStats", "Owner"] as Array[String], "a live rebind keeps them out")


func test_a_unit_at_off_never_plays_in_with_the_action_held() -> void:
	_bind_a_graph()
	_policy().set_mode(&"tooltip.IdChip", ReadoutPolicy.Mode.OFF)
	Input.action_press(_MORE_INFO_ACTION)
	Events.skill_node_hovered.emit(_node)
	await _wait_up("NodeStats")
	assert_ne(_unit("NodeStats").state, FanUnit.State.HIDDEN, "precondition: Shift fans AUTO units in")
	for _i in range(30):
		await get_tree().process_frame
	assert_eq(_unit("IdChip").state, FanUnit.State.HIDDEN, "OFF never plays in, Shift or not")


func test_roots_at_off_never_play_in() -> void:
	_bind_a_graph()
	_policy().set_mode(&"tooltip.Roots", ReadoutPolicy.Mode.OFF)
	Events.skill_node_hovered.emit(_node)
	for _i in range(30):
		await get_tree().process_frame
	assert_false(_fan._current_fan.get_node("Roots").visible, "OFF roots stay down")


func test_unhover_keeps_an_on_unit_up_and_retracts_the_auto_ones() -> void:
	_bind_a_graph()
	_policy().set_mode(&"tooltip.NodeStats", ReadoutPolicy.Mode.ON)
	Input.action_press(_MORE_INFO_ACTION)
	Events.skill_node_hovered.emit(_node)
	await _wait_up("IdChip")
	await _wait_up("NodeStats")
	assert_ne(_unit("IdChip").state, FanUnit.State.HIDDEN, "precondition: Shift raised the AUTO chip")

	Events.skill_node_unhovered.emit()
	assert_not_null(_fan._current_fan, "a member at ON keeps the fan on its subject")
	var frames := 0
	while _unit("IdChip").state != FanUnit.State.HIDDEN and frames < 240:
		await get_tree().process_frame
		frames += 1
	assert_eq(_unit("IdChip").state, FanUnit.State.HIDDEN, "the AUTO unit plays out as today")
	assert_true(_is_up(_unit("NodeStats")), "the ON unit stays up on the subject")
	assert_eq(_fan._hovered_node, _node, "the subject sticks")


func test_show_for_another_node_moves_a_stuck_fan() -> void:
	_bind_a_graph()
	_policy().set_mode(&"tooltip.NodeStats", ReadoutPolicy.Mode.ON)
	_fan.show_for(_node)
	var first: Node = _fan._current_fan
	_fan.hide_fan()
	assert_same(_fan._current_fan, first, "precondition: stuck")
	var other := _SKILL_NODE_SCENE.instantiate() as SkillNode
	add_child_autofree(other)
	_fan.show_for(other)
	assert_eq(_fan._hovered_node, other, "a new subject replaces the old")
	assert_ne(_fan._current_fan, first, "the fan moved")


func test_a_freed_subject_retires_a_stuck_fan() -> void:
	_bind_a_graph()
	_policy().set_mode(&"tooltip.NodeStats", ReadoutPolicy.Mode.ON)
	var subject := _SKILL_NODE_SCENE.instantiate() as SkillNode
	add_child(subject)
	_fan.show_for(subject)
	_fan.hide_fan()
	assert_not_null(_fan._current_fan, "precondition: stuck")
	subject.free()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_null(_fan._current_fan, "a freed subject takes its stuck fan with it")
	await _settle_retiring()


func test_with_nothing_on_unhover_retires_the_fan() -> void:
	_bind_a_graph()
	_fan.show_for(_node)
	_fan.hide_fan()
	assert_null(_fan._current_fan, "no ON member: today's unhover")
	assert_null(_fan._hovered_node)
	await _settle_retiring()


func test_held_drops_a_stuck_fan() -> void:
	_bind_a_graph()
	_policy().set_mode(&"tooltip.NodeStats", ReadoutPolicy.Mode.ON)
	_fan.show_for(_node)
	_fan.hide_fan()
	assert_not_null(_fan._current_fan, "precondition: stuck")
	_fan.held = true
	assert_null(_fan._current_fan, "held wins over ON")
	_fan.held = false
	await _settle_retiring()


func test_an_unrevealed_node_opens_no_fan_under_on() -> void:
	_bind_a_graph()
	_policy().set_mode(&"tooltip.NodeStats", ReadoutPolicy.Mode.ON)
	_policy().set_mode(&"tooltip.Roots", ReadoutPolicy.Mode.ON)
	_node.revealed = false
	_fan.show_for(_node)
	assert_null(_fan._current_fan, "the reveal gate wins over ON")


func test_a_policy_change_while_up_reconciles_the_fan() -> void:
	_bind_a_graph()
	Events.skill_node_hovered.emit(_node)
	for _i in range(10):
		await get_tree().process_frame
	assert_eq(_unit("IdChip").state, FanUnit.State.HIDDEN, "precondition: AUTO without Shift")
	_policy().set_mode(&"tooltip.IdChip", ReadoutPolicy.Mode.ON)
	await _wait_up("IdChip")
	assert_ne(_unit("IdChip").state, FanUnit.State.HIDDEN, "a mode change re-reconciles")


func test_a_policy_swap_while_up_reconciles_the_fan() -> void:
	_bind_a_graph()
	Events.skill_node_hovered.emit(_node)
	await get_tree().process_frame
	var swapped := ReadoutPolicy.new()
	swapped.set_mode(&"tooltip.IdChip", ReadoutPolicy.Mode.ON)
	_fan.graph.readout_policy = swapped
	await _wait_up("IdChip")
	assert_ne(_unit("IdChip").state, FanUnit.State.HIDDEN, "the graph swapping its policy re-reconciles")


func test_readout_ids_are_the_roots_plus_the_fan_units() -> void:
	var fan: Node = autofree(load("res://ui/tooltip_fan/fan.tscn").instantiate())
	var expected: Array[String] = []
	for n in fan.find_children("*", "", true, false):
		if n.is_in_group(&"fan_unit"):
			expected.append("tooltip." + String(n.name))
	if not "tooltip.Roots" in expected:
		expected.append("tooltip.Roots")
	expected.sort()
	var actual: Array[String] = []
	for id in TooltipFan.READOUT_IDS:
		actual.append(String(id))
	actual.sort()
	assert_eq(actual, expected)


## Lets every retiring fan finish its play-out, so its coroutine does not
## resume into the next test after this fan is freed.
func _settle_retiring() -> void:
	var frames := 0
	while _fan.get_child_count() > 0 and frames < 240:
		await get_tree().process_frame
		frames += 1


func _bind_a_graph() -> void:
	var graph := TestWorld.create(self).graph
	_fan.bind(graph)


func _policy() -> ReadoutPolicy:
	return _fan.graph.get_readout_policy()


func _is_up(unit: FanUnit) -> bool:
	return unit.state == FanUnit.State.IN or unit.state == FanUnit.State.LOOP


func _wait_up(unit_name: String) -> void:
	var frames := 0
	while _unit(unit_name).state == FanUnit.State.HIDDEN and frames < 120:
		await get_tree().process_frame
		frames += 1


## Names (as Strings, sorted) of the units the coordinator would have UP now.
func _up_names() -> Array[String]:
	var out: Array[String] = []
	for m in _fan._collect_members(_fan._current_fan):
		if m is FanUnit and _fan._should_up(m as FanUnit):
			out.append(String(m.name))
	out.sort()
	return out
