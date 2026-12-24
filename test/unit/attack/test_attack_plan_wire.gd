extends GutTest

## #511 — every [AttackPlan] survives a trip over the wire.
##
## The contract these pin, from `docs/domain/multiplayer-sync-model.md`:
## a plan's wire form carries INPUT ONLY, as ids, and rebuilds into a plan that
## names the same live objects. Resolution residue
## ([member MeleeAttackPlan.last_events] and friends) and the `_cached_*`
## target sets are rebuildable on any peer and must not ride along.

const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const _BOARD := preload("res://entity/default_entity_board.tres")
const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _NPC_FACTION := preload("res://entity/factions/npc.tres")

var _graph: Graph
var _attacker: Entity
var _hostile: Entity
var _nodes: Dictionary = {}


func before_each() -> void:
	_graph = TestWorld.create(self).graph
	# A(0,0) - B(200,0) - C(400,0); D(600,0) is the hostile's.
	for entry in [["A", 0], ["B", 200], ["C", 400], ["D", 600]]:
		var node := _SKILL_NODE_SCENE.instantiate() as SkillNode
		node.position = Vector2(entry[1], 0)
		_graph.add_skill_node(node)
		_nodes[entry[0]] = node
	_graph.add_edge(_nodes.A, _nodes.B)
	_graph.add_edge(_nodes.B, _nodes.C)
	_graph.add_edge(_nodes.C, _nodes.D)

	_attacker = Entity.new()
	_attacker.faction = _PLAYER_FACTION
	_attacker.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	# entities_container, NOT the Graph itself: entity_id is minted on entry to
	# that container (#509), and a plan naming an unminted id resolves to nothing.
	_graph.entities_container.add_child(_attacker)
	_hostile = Entity.new()
	_hostile.faction = _NPC_FACTION
	_hostile.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	_graph.entities_container.add_child(_hostile)
	await get_tree().process_frame

	var alloc := TestWorld.allocator_for(_graph)
	for key in ["A", "B", "C"]:
		alloc.force_allocate(_attacker, _nodes[key])
	_attacker.core_location = _nodes.A
	alloc.force_allocate(_hostile, _nodes.D)
	_hostile.core_location = _nodes.D


func _round_trip(plan: AttackPlan) -> AttackPlan:
	var d := plan.to_dict(_graph)
	_assert_no_live_references(d)
	return AttackPlanCodec.from_dict(d, _graph, null, TestSpells.CATALOG)


## The rule from `.claude/rules/multiplayer-sync.md`, asserted rather than
## trusted: no [SkillNode] and no [Entity] reference may survive `to_dict`.
## Walks nested containers, because a plan's blade list is one.
func _assert_no_live_references(value: Variant) -> void:
	if value is Dictionary:
		for key in value:
			_assert_no_live_references(value[key])
		return
	if value is Array:
		for item in value:
			_assert_no_live_references(item)
		return
	assert_false(value is SkillNode, "a SkillNode reference reached the wire")
	assert_false(value is Entity, "an Entity reference reached the wire")
	assert_false(value is Resource,
			"a Resource reference reached the wire — spells cross as an id")


# ── Base fields ─────────────────────────────────────────────────────────────

func test_the_base_fields_round_trip_on_every_mode() -> void:
	for plan_class in [RangedAttackPlan, MeleeAttackPlan, MagicAttackPlan]:
		var plan: AttackPlan = plan_class.new()
		plan.attacker = _attacker
		plan.resolve_seed = 987654
		var back := _round_trip(plan)
		assert_eq(back.mode, plan.mode, "mode must survive — it is the codec's dispatch key")
		assert_eq(back.attacker, _attacker, "the attacker resolves back by entity_id")
		assert_eq(back.resolve_seed, 987654,
				"the seed rides along, or the authority cannot re-resolve and compare")


# ── Ranged ──────────────────────────────────────────────────────────────────

func test_a_ranged_plan_round_trips_its_target() -> void:
	var plan := RangedAttackPlan.new()
	plan.attacker = _attacker
	plan.target = _nodes.D
	var back := RangedAttackPlan.from_dict(plan.to_dict(_graph), _graph)
	assert_eq(back.target, _nodes.D, "the target resolves back by stable_id")


## A volley has no reach of its own: its plan writes no `"shape"`, and one a
## peer sends is dropped, never held, wired on or billed.
func test_a_ranged_plan_writes_no_shape_and_drops_one_it_is_sent() -> void:
	var plan := RangedAttackPlan.new()
	plan.attacker = _attacker
	plan.target = _nodes.D
	assert_true(plan.set_stacks(&"fire", 2), "fixture: the stacks are set")
	var d := plan.to_dict(_graph)
	_assert_no_live_references(d)
	assert_false(d.has("shape"), "a volley writes no shape entry")
	assert_eq(d.get("ride"), {"id": "fire", "points": 2})
	d["shape"] = {"id": "lightning", "points": 3}
	var back := RangedAttackPlan.from_dict(d, _graph)
	var carried := back.effective_elements()
	assert_eq([carried.shape_element, carried.shape_points], [&"", 0], "the shape it was sent is dropped")
	assert_eq([carried.ride_element, carried.ride_points], [&"fire", 2], "the stacks are read")
	assert_eq(back.element_bill(), {&"fire": 2} as Dictionary[StringName, int], "and the stacks alone are billed")
	assert_false(back.to_dict(_graph).has("shape"), "nor does the rebuilt plan send it on")


## No verb writes a volley's shape; one written straight into the field is
## carried nowhere, and what the plan answers is a copy.
func test_a_shape_written_into_a_ranged_plans_field_is_neither_sent_nor_billed() -> void:
	var plan := RangedAttackPlan.new()
	plan.attacker = _attacker
	plan.target = _nodes.D
	plan.set_stacks(&"fire", 2)
	plan.elements.set_shape(&"lightning", 3)
	assert_eq(plan.element_bill(), {&"fire": 2} as Dictionary[StringName, int], "the stacks alone are billed")
	var d := plan.to_dict(_graph)
	assert_false(d.has("shape"), "the wire holds no shape")
	assert_eq(d.get("ride"), {"id": "fire", "points": 2}, "and holds the stacks")
	plan.effective_elements().set_ride(&"ice", 1)
	assert_eq([plan.elements.ride_element, plan.elements.ride_points], [&"fire", 2],
			"a write on the answer does not reach the plan")


# ── Magic ───────────────────────────────────────────────────────────────────

func test_a_magic_plan_round_trips_source_target_and_spell() -> void:
	var plan := MagicAttackPlan.new()
	plan.attacker = _attacker
	plan.spell = TestSpells.LIGHTNING_BOLT
	plan.source = _nodes.C
	plan.target = _nodes.D
	var back := MagicAttackPlan.from_dict(plan.to_dict(_graph), _graph, TestSpells.CATALOG)
	assert_eq(back.source, _nodes.C)
	assert_eq(back.target, _nodes.D)
	assert_eq(back.spell, TestSpells.LIGHTNING_BOLT,
			"the spell resolves back to the SAME authored resource, not a copy")


func test_a_magic_plan_does_not_wire_its_target_cache() -> void:
	var plan := MagicAttackPlan.new()
	plan.attacker = _attacker
	plan.source = _nodes.C
	plan.target = _nodes.D
	# Force the cache to populate, so a naive `to_dict` would have something
	# to accidentally include.
	plan._valid_targets()
	assert_false(plan._cached_valid_targets.is_empty(),
			"fixture must actually populate the cache for this to mean anything")
	var d := plan.to_dict(_graph)
	assert_eq(d.keys().size(), 6,
			"mode/attacker/seed/source/target/spell and nothing else: %s" % [d.keys()])


# ── Melee ───────────────────────────────────────────────────────────────────

func test_a_melee_plan_round_trips_its_blade() -> void:
	var plan := MeleeAttackPlan.new()
	plan.attacker = _attacker
	plan.set_pivot(_nodes.A)   # pivot
	plan.toggle_member(_nodes.B)   # member
	plan.blade_target = Vector2(123.0, -45.0)
	plan.swing_cw = true
	assert_eq(plan.blade_nodes, [_nodes.B] as Array[SkillNode],
			"fixture must have armed a blade for this to mean anything")

	var back := MeleeAttackPlan.from_dict(plan.to_dict(_graph), _graph)
	assert_eq(back.source, _nodes.A, "the pivot resolves back by stable_id")
	assert_eq(back.blade_nodes, [_nodes.B] as Array[SkillNode])
	assert_eq(back.blade_target, Vector2(123.0, -45.0))
	assert_true(back.swing_cw, "swing direction is an input to the sim, so it crosses")


func test_a_rebuilt_melee_plan_can_draw_its_own_blade() -> void:
	# The mirror is what `get_induced_edges` walks, and MeleePreview builds the
	# ghost blade off that. A rebuild that appended straight to `blade_nodes`
	# would round-trip every asserted field above and still draw an edgeless
	# blade — which is why this is a separate test rather than one more
	# assertion up there.
	var plan := MeleeAttackPlan.new()
	plan.attacker = _attacker
	plan.set_pivot(_nodes.A)
	plan.toggle_member(_nodes.B)
	var back := MeleeAttackPlan.from_dict(plan.to_dict(_graph), _graph)
	assert_eq(back.get_induced_edges().size(), plan.get_induced_edges().size(),
			"the rebuilt blade induces the same edges as the original")
	assert_gt(back.get_induced_edges().size(), 0, "…and that is not vacuously zero")


func test_a_melee_plan_does_not_wire_its_resolution_residue() -> void:
	var plan := MeleeAttackPlan.new()
	plan.attacker = _attacker
	plan.set_pivot(_nodes.A)
	plan.toggle_member(_nodes.B)
	plan.last_events.append(BladeHitEvent.new())
	plan.last_hits.append(HitInstance.new())
	plan.last_trajectory = BladeTrajectory.new()
	plan.last_pops = BladePopResolver.Result.new()
	plan.last_live_gate = BladePopResolver.LiveGate.new(null, null)
	var d := plan.to_dict(_graph)
	for key in ["last_events", "last_hits", "last_trajectory", "last_pops",
			"last_live_gate"]:
		assert_true(true if plan.get(key) else false, "fixture: the plan holds %s" % key)
		assert_false(d.has(key), "%s is resolution residue, not plan input" % key)


const _CATALOG: TempUpgradeCatalog = preload("res://attack/melee/temp_upgrade_catalog.tres")


## A temp upgrade is plan content (#1240), like the blade and the swing: it
## crosses as `[stable id, def id]` and lands back on the same node. The
## original's addons are freed before the rebuild — that is the OTHER machine,
## whose live node has never seen this seat's preview.
func test_a_melee_plan_round_trips_its_temp_upgrades() -> void:
	var clamp := preload("res://skill_node/addons/defs/clamp_addon.tscn")
	_attacker.stat_board.blade_size.base_value = 3.0
	var plan := MeleeAttackPlan.new()
	plan.attacker = _attacker
	plan.set_pivot(_nodes.A)
	plan.toggle_member(_nodes.B)
	plan.toggle_member(_nodes.C)
	assert_true(plan.toggle_temp_upgrade(_nodes.C, clamp),
			"fixture must have placed the upgrade for this to mean anything")
	var d := plan.to_dict(_graph)
	_assert_no_live_references(d)
	plan.reset()

	var back := AttackPlanCodec.from_dict(d, _graph, _CATALOG) as MeleeAttackPlan
	assert_eq(back.temp_upgrade_cost_for(clamp), SkillNodeAddon.temp_costs_of(clamp)[&"blade_size"],
			"the rebuilt plan carries the upgrade and its cost")
	assert_not_null(back._existing_temp_upgrade(_nodes.C, clamp),
			"…on the same node it was placed on")
	assert_null(back._existing_temp_upgrade(_nodes.B, clamp), "…and nowhere else")
	back.reset()


## The originating seat decodes its own confirmed launch while its preview
## addons are still mounted: the rebuild adopts them rather than stacking a
## second addon on the same node.
func test_a_rebuild_adopts_a_preview_addon_already_on_the_node() -> void:
	var clamp := preload("res://skill_node/addons/defs/clamp_addon.tscn")
	_attacker.stat_board.blade_size.base_value = 3.0
	var plan := MeleeAttackPlan.new()
	plan.attacker = _attacker
	plan.set_pivot(_nodes.A)
	plan.toggle_member(_nodes.B)
	plan.toggle_member(_nodes.C)
	plan.toggle_temp_upgrade(_nodes.C, clamp)
	var back := AttackPlanCodec.from_dict(plan.to_dict(_graph), _graph, _CATALOG) as MeleeAttackPlan
	var temps := 0
	for a in _nodes.C.get_addons():
		if a.is_temporary:
			temps += 1
	assert_eq(temps, 1, "one addon on the node, shared by preview and rebuild")
	assert_eq(back.temp_upgrade_cost_for(clamp), SkillNodeAddon.temp_costs_of(clamp)[&"blade_size"])
	back.reset()
	plan.reset()


## The reach crosses even when no catalog came to resolve the temps, and a
## stray `"ride"` is not read: a swing's stacks are its addons.
func test_a_melee_plan_round_trips_its_reach_and_no_ride() -> void:
	var plan := MeleeAttackPlan.new()
	plan.attacker = _attacker
	plan.set_pivot(_nodes.A)
	plan.toggle_member(_nodes.B)
	var bare := plan.to_dict(_graph)
	assert_false(bare.has("shape"), "no reach, no key")
	assert_true(plan.set_reach(&"lightning", 3))
	var d := plan.to_dict(_graph)
	_assert_no_live_references(d)
	assert_eq(d.get("shape"), {"id": "lightning", "points": 3})
	d["ride"] = {"id": "fire", "points": 2}
	var back := AttackPlanCodec.from_dict(d, _graph) as MeleeAttackPlan
	assert_eq([back.elements.shape_element, back.elements.shape_points], [&"lightning", 3])
	assert_eq(back.elements.ride_points, 0)
	plan.clear_reach()
	assert_eq(plan.to_dict(_graph), bare, "a cleared reach leaves today's dictionary")


# ── Codec ───────────────────────────────────────────────────────────────────

func test_the_codec_refuses_an_unknown_mode_rather_than_half_building() -> void:
	assert_null(AttackPlanCodec.from_dict({}, _graph), "an empty dict is not a plan")
	assert_null(AttackPlanCodec.from_dict({"mode": 99}, _graph))


# ── the shape and the ride on the wire ──────────────────────────────────────

func _bolt_plan() -> MagicAttackPlan:
	var plan := MagicAttackPlan.new()
	plan.attacker = _attacker
	plan.spell = TestSpells.LIGHTNING_BOLT
	plan.source = _nodes.C
	plan.target = _nodes.D
	return plan


func test_a_shape_and_a_ride_round_trip() -> void:
	var plan := _bolt_plan()
	plan.set_shape(&"fire", 2)
	plan.set_ride(&"ice", 3)
	var back := MagicAttackPlan.from_dict(plan.to_dict(_graph), _graph, TestSpells.CATALOG)
	assert_eq([back.infusion.shape_element, back.infusion.shape_points], [&"fire", 2])
	assert_eq([back.infusion.ride_element, back.infusion.ride_points], [&"ice", 3])


func test_a_plan_with_neither_field_writes_neither_key() -> void:
	var d := _bolt_plan().to_dict(_graph)
	assert_false(d.has("shape"))
	assert_false(d.has("ride"))


func test_a_plan_with_one_field_writes_only_that_key() -> void:
	var plan := _bolt_plan()
	plan.set_ride(&"ice", 1)
	var d := plan.to_dict(_graph)
	assert_true(d.has("ride"), "a ride-only plan ships its ride with no aspects spent")
	assert_false(d.has("shape"))
	assert_false(d.has("infusion"))
	plan.set_ride(&"ice", 0)
	plan.set_shape(&"lightning", 1)
	d = plan.to_dict(_graph)
	assert_true(d.has("shape"))
	assert_false(d.has("ride"))


# ── hostile points on the wire ──────────────────────────────────────────────

## What a modified client could send: a shape and a ride of Fire, so many
## points each.
func _with_fire_fields(plan: AttackPlan, shape: int, ride: int) -> AttackPlan:
	var d := plan.to_dict(_graph)
	d["shape"] = {"id": "fire", "points": shape}
	d["ride"] = {"id": "fire", "points": ride}
	return AttackPlanCodec.from_dict(d, _graph, null, TestSpells.CATALOG)


func _volley_plan() -> RangedAttackPlan:
	var plan := RangedAttackPlan.new()
	plan.attacker = _attacker
	plan.target = _nodes.D
	return plan


func test_two_huge_fields_of_one_element_stay_an_unpayable_bill() -> void:
	ElementPool.fill(_attacker)
	assert_gt(ElementPool.held(_attacker, &"fire"), 1, "fixture: the Fire pool holds points")
	for plan: AttackPlan in [_volley_plan(), _bolt_plan()]:
		var paid := _with_fire_fields(plan, 1, 1)
		assert_eq(paid._unpaid_lines().size(), 0, "fixture: a point each is payable")
		for huge: int in [1 << 62, 9223372036854775807]:
			var back := _with_fire_fields(plan, huge, huge)
			assert_gt(back.element_bill().get(&"fire", 0), 0, "the bill does not wrap: %d" % huge)
			assert_eq(back._unpaid_lines().size(), 1, "and the pools refuse it: %d" % huge)


func test_a_huge_reach_on_a_swing_leaves_its_bill_room_for_the_temps() -> void:
	var plan := MeleeAttackPlan.new()
	plan.attacker = _attacker
	plan.set_pivot(_nodes.A)
	var d := plan.to_dict(_graph)
	d["shape"] = {"id": "lightning", "points": 9223372036854775807}
	var back := AttackPlanCodec.from_dict(d, _graph, null, TestSpells.CATALOG) as MeleeAttackPlan
	var points := back.elements.shape_points
	assert_gt(points, 0, "the reach is kept, not dropped")
	assert_gt(points + points, 0, "and a temp's cost on top of it cannot wrap the line")


func test_negative_points_leave_a_field_clear_and_take_nothing_off_the_other() -> void:
	for plan: AttackPlan in [_volley_plan(), _bolt_plan()]:
		var back := _with_fire_fields(plan, -5, 3)
		assert_eq(back.element_bill(), {&"fire": 3} as Dictionary[StringName, int])
		assert_false(back.to_dict(_graph).has("shape"), "the negative field is unset")
