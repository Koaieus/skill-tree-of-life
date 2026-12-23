extends GutTest

## #957 — a volley is N typed arrows: `max_n()` = min(stock, Σ shots_left over
## reaching leaves); the schedule is WAVE-MAJOR (every reaching leaf with a
## shot left fires once per wave, nearest-first, until N); ammo types are
## assigned along that schedule in roster `AmmoType.order` (armour-breaking /
## poison first, the base arrow last); and a mirror rebuilding the plan from
## its wire dict produces the identical schedule.
##
## Fixture: hub `_mid`(200,0) with three reaching leaves around the target
## (450,0) — near (400,0) d=50, mid_leaf (450,150) d=150, far (450,-300) d=300.
## Shots left 5/5, 5/5, 4/5 (the far leaf already fired once this turn);
## quiver 15 arrow + 5 poison = 20.

const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _NPC_FACTION := preload("res://entity/factions/npc.tres")

const _POISON := &"poison"
const _ARROW := &"arrow"

var _graph: Graph
var _alloc: AllocationSystem
var _attacker: Entity
var _hostile: Entity
var _mid: SkillNode
var _near: SkillNode
var _mid_leaf: SkillNode
var _far: SkillNode
var _target: SkillNode


func _set_stat(node: SkillNode, id: StringName, value: float) -> void:
	var m := StatModifier.new()
	m.stat_id = id
	m.operation = StatModifier.Operation.SET
	m.value = value
	node.add_local_modifier(m)


func _leaf(pos: Vector2) -> SkillNode:
	var leaf := _SKILL_NODE_SCENE.instantiate() as SkillNode
	leaf.position = pos
	_graph.add_skill_node(leaf)
	_graph.add_edge(leaf, _mid)
	return leaf


func before_each() -> void:
	_graph = TestWorld.create(self).graph
	_mid = _SKILL_NODE_SCENE.instantiate() as SkillNode
	_mid.position = Vector2(200, 0)
	_graph.add_skill_node(_mid)
	_near = _leaf(Vector2(400, 0))
	_mid_leaf = _leaf(Vector2(450, 150))
	_far = _leaf(Vector2(450, -300))
	_target = _SKILL_NODE_SCENE.instantiate() as SkillNode
	_target.position = Vector2(450, 0)
	_graph.add_skill_node(_target)

	_attacker = Entity.new()
	_attacker.faction = _PLAYER_FACTION
	# Flat board: kill-sized-volley fixture, tuned CON must not ride in on the target's HP.
	_attacker.stat_board = TestBoards.flat_entity_board()
	_graph.entities_container.add_child(_attacker)
	_hostile = Entity.new()
	_hostile.faction = _NPC_FACTION
	_hostile.stat_board = _worked_board()
	_graph.entities_container.add_child(_hostile)
	await get_tree().process_frame

	_alloc = TestWorld.allocator_for(_graph)
	for n in [_mid, _near, _mid_leaf, _far]:
		_alloc.force_allocate(_attacker, n)
	_alloc.force_allocate(_hostile, _target)
	autofree(_attacker)
	autofree(_hostile)

	for n in [_near, _mid_leaf, _far]:
		_set_stat(n, &"range", 1000.0)
		_set_stat(n, &"ranged_damage", 3.0)
	_far.mark_shot_fired(1)
	_attacker.stat_board.arrows.add(_ARROW, 15)
	_attacker.stat_board.arrows.add(_POISON, 5)


func _plan() -> RangedAttackPlan:
	var p := RangedAttackPlan.new()
	autofree(p)
	p.attacker = _attacker
	p.set_target(_target)
	return p


func _leaf_counts(schedule: Array) -> Dictionary:
	var counts := {}
	for shot in schedule:
		counts[shot.firing_node] = counts.get(shot.firing_node, 0) + 1
	return counts


func test_fixture_shots_left_and_stock() -> void:
	assert_eq(_near.shots_left(), 5)
	assert_eq(_far.shots_left(), 4)
	assert_eq(_attacker.stat_board.arrows.total_stock(), 20)


func test_max_n_is_min_of_stock_and_shots_left_over_reaching_leaves() -> void:
	var p := _plan()
	assert_eq(p.max_n(), 14, "5 + 5 + 4 shots left < 20 stock")
	_attacker.stat_board.arrows.take(_ARROW, 10)
	assert_eq(p.max_n(), 10, "stock 10 caps the volley below the shot budget")


func test_default_composition_is_all_base_at_max_n() -> void:
	var p := _plan()
	assert_eq(p.n(), 14, "bare input: N = max")
	assert_eq(p.effective_ammo(), [{"type": _ARROW, "count": 14}] as Array[Dictionary])


func test_composition_yields_wave_major_schedule_with_types_in_roster_order() -> void:
	var p := _plan()
	p.ammo = [{"type": _POISON, "count": 2}, {"type": _ARROW, "count": 5}]
	assert_eq(p.n(), 7)
	var schedule := p.get_firing_schedule()
	assert_eq(schedule.size(), 7)
	# Wave-major, nearest-first inside each wave: near, mid_leaf, far | near,
	# mid_leaf, far | near.
	var expected: Array[SkillNode] = [_near, _mid_leaf, _far, _near, _mid_leaf, _far, _near]
	for i in schedule.size():
		assert_eq(schedule[i].firing_node, expected[i], "shot %d fires from the wave-major leaf" % i)
		@warning_ignore("integer_division")  # intended truncation: index/count/offset
		assert_eq(schedule[i].wave, i / 3, "shot %d sits in wave %d" % [i, i / 3])
	var counts := _leaf_counts(schedule)
	assert_eq(counts[_near], 3)
	assert_eq(counts[_mid_leaf], 2)
	assert_eq(counts[_far], 2)
	assert_eq(schedule[0].ammo_type.id, _POISON, "poison (order 80) is assigned first")
	assert_eq(schedule[1].ammo_type.id, _POISON)
	for i in range(2, 7):
		assert_eq(schedule[i].ammo_type.id, _ARROW, "the base arrow fills the rest")


func test_resolve_lands_poison_first_in_structural_key_order_and_costs_no_ap() -> void:
	var p := _plan()
	p.ammo = [{"type": _POISON, "count": 2}, {"type": _ARROW, "count": 5}]
	var outcome := p.resolve()
	# One DAMAGE hit per arrow; a poison arrow also emits its status hit (#495).
	var arrows: Array = _combat_hits(outcome).filter(func(h: HitInstance) -> bool:
		return h.kind == HitInstance.Kind.DAMAGE)
	assert_eq(arrows.size(), 7)
	assert_eq(_combat_hits(outcome).size(), 9, "2 poison arrows carry 2 status hits alongside")
	assert_eq(outcome.ap_cost, 0, "firing costs 0 AP")
	var ordered: Array = arrows.duplicate()
	ordered.sort_custom(func(a: HitInstance, b: HitInstance) -> bool:
		return a.structural_key < b.structural_key)
	assert_eq(ordered[0].ammo_type.id, _POISON)
	assert_eq(ordered[1].ammo_type.id, _POISON)
	assert_eq(ordered[0].origin, _near, "wave 0's nearest leaf lands first")
	assert_eq(ordered[6].origin, _near, "wave 2's lone shot lands last")
	for h in _combat_hits(outcome):
		assert_between(h.structural_key, 0.0, 1.0, "RAMP keys stay in [0, 1]")
	# Same key across a wave boundary is broken by original index, so a later
	# wave never lands BEFORE an earlier one.
	for i in range(1, 7):
		assert_true(ordered[i].structural_key >= ordered[i - 1].structural_key)


func test_mirror_plan_from_wire_dict_produces_the_identical_schedule() -> void:
	var p := _plan()
	p.ammo = [{"type": _POISON, "count": 2}, {"type": _ARROW, "count": 5}]
	var d := p.to_dict(_graph)
	assert_eq(d.get("ammo"), [{"type": "poison", "count": 2}, {"type": "arrow", "count": 5}])
	var mirror := RangedAttackPlan.from_dict(d, _graph)
	autofree(mirror)
	var a := p.get_firing_schedule()
	var b := mirror.get_firing_schedule()
	assert_eq(b.size(), a.size())
	for i in a.size():
		assert_eq(b[i].firing_node, a[i].firing_node)
		assert_eq(b[i].wave, a[i].wave)
		assert_eq(b[i].ammo_type.id, a[i].ammo_type.id)


func test_validate_third_state() -> void:
	var p := _plan()
	p.ammo = [{"type": _POISON, "count": 6}]
	assert_false(p.validate().is_empty(), "a count above its bin is refused")
	p.ammo = [{"type": _ARROW, "count": 15}]
	assert_false(p.validate().is_empty(), "N above the shot budget is refused")
	p.ammo = []
	_attacker.stat_board.arrows.take(_ARROW, 15)
	_attacker.stat_board.arrows.take(_POISON, 5)
	assert_has(p.validate(), RangedAttackPlan.ERR_NO_AMMO)
	_attacker.stat_board.arrows.add(_ARROW, 5)
	for n in [_near, _mid_leaf, _far]:
		n.mark_shot_fired(5)
	assert_has(p.validate(), RangedAttackPlan.ERR_NO_SHOTS)
	_near.shots_fired_this_turn = 0
	assert_true(p.validate().is_empty())
	var target_cap := int(_attacker.stat_board.volleys_per_target.value)
	assert_gt(target_cap, 0, "precondition: the board grants volleys at a target")
	var at_cap: Dictionary[SkillNode, int] = {_target: target_cap}
	_attacker.restore_volleys_by_target(at_cap)
	assert_has(p.validate(), RangedAttackPlan.ERR_TARGET_VOLLEY_LIMIT)


# ── Consumption at commit (#957 acceptance 2) ────────────────────────────

func _battle_system() -> BattleSystem:
	var tm := TurnManager.new()
	add_child_autofree(tm)
	tm.start_turn(_attacker)
	var vfx := AttackVFX.new()
	add_child_autofree(vfx)
	var bs := BattleSystem.new()
	bs.turn_manager = tm
	bs.allocation_system = _alloc
	bs.graph = _graph
	AttackPresenter.ensure_on(bs).attack_vfx = vfx
	# Every test here asserts the ledger (volleys, bins, shots, AP), never
	# playback: land each launch synchronously.
	bs.instant_mutation = true
	add_child_autofree(bs)
	return bs


func test_launch_consumes_bins_leaf_shots_and_a_volley_slot_but_no_ap() -> void:
	_attacker.stat_board.action_points.base_value = 2.0
	_attacker.stat_board.action_points.current = 2.0
	var bs := _battle_system()
	var plan := bs.new_plan(BattleSystem.AttackMode.RANGED, bs.turn_manager.current_entity) as RangedAttackPlan
	plan.set_target(_target)
	plan.ammo = [{"type": _POISON, "count": 2}, {"type": _ARROW, "count": 5}]
	assert_true(plan.is_valid(), str(plan.validate()))

	await bs.launch_attack(plan)

	var quiver: Quiver = _attacker.stat_board.arrows
	assert_eq(quiver.stock_of(_POISON), 3, "2 poison spent")
	assert_eq(quiver.stock_of(_ARROW), 10, "5 arrows spent")
	assert_eq(quiver.total_stock(), 13)
	assert_eq(_near.shots_fired_this_turn, 3)
	assert_eq(_mid_leaf.shots_fired_this_turn, 2)
	assert_eq(_far.shots_fired_this_turn, 3, "1 before the volley + 2 fired")
	assert_eq(_attacker.volleys_launched_this_turn, 1)
	assert_eq(_attacker.volleys_at(_target), 1, "one volley, counted at the node it was aimed at")
	assert_eq(_attacker.stat_board.action_points.available(), 2, "firing costs no AP")
	for leaf in [_near, _mid_leaf, _far]:
		assert_true(_attacker._fired_nodes_this_turn.has(leaf), "%s is in the firer's reset set" % leaf.name)


func test_volley_limit_reached_fails_validate_with_the_volleys_reason() -> void:
	# A sturdy target: five 1-arrow volleys must not kill it on the way.
	_set_stat(_target, &"node_health", 1000.0)
	var bs := _battle_system()
	var limit := int(_attacker.stat_board.volleys_per_turn.value)
	assert_gt(limit, 0, "precondition: the board grants volleys")
	for i in limit:
		var plan := bs.new_plan(BattleSystem.AttackMode.RANGED, bs.turn_manager.current_entity) as RangedAttackPlan
		plan.set_target(_target)
		plan.ammo = [{"type": _ARROW, "count": 1}]
		assert_true(plan.is_valid(), "volley %d: %s" % [i, str(plan.validate())])
		await bs.launch_attack(plan)
	assert_eq(_attacker.volleys_launched_this_turn, limit)
	var extra := bs.new_plan(BattleSystem.AttackMode.RANGED, bs.turn_manager.current_entity) as RangedAttackPlan
	extra.set_target(_target)
	extra.ammo = [{"type": _ARROW, "count": 1}]
	assert_has(extra.validate(), RangedAttackPlan.ERR_VOLLEY_LIMIT)


func test_a_target_that_dies_mid_volley_still_consumes_every_arrow() -> void:
	# 3 dmg/leaf into the default 10 node_health: the 4th shot kills, shots
	# 5..7 are vetoed duds — and still paid for.
	var bs := _battle_system()
	var plan := bs.new_plan(BattleSystem.AttackMode.RANGED, bs.turn_manager.current_entity) as RangedAttackPlan
	plan.set_target(_target)
	plan.ammo = [{"type": _ARROW, "count": 7}]
	assert_true(plan.is_valid(), str(plan.validate()))
	var stock_before := roundi(_attacker.stat_board.arrows.current)
	await bs.launch_attack(plan)
	assert_ne(_target.owned_by, _hostile, "precondition: the target died")
	assert_eq(roundi(_attacker.stat_board.arrows.current), stock_before - 7,
			"duds consume — a shot fired is a shot fired")
	assert_eq(_near.shots_fired_this_turn + _mid_leaf.shots_fired_this_turn
			+ (_far.shots_fired_this_turn - 1), 7)


## The attack's combat landings — every hit but the origin set's exertions.
func _combat_hits(outcome: AttackOutcome) -> Array[HitInstance]:
	var out: Array[HitInstance] = []
	for hit in outcome.hits:
		if not hit is ExertInstance:
			out.append(hit)
	return out


func _seq_ids(p: RangedAttackPlan) -> Array[StringName]:
	var out: Array[StringName] = []
	for t in p._ammo_sequence():
		out.append(t.id)
	return out


func test_the_ammo_list_order_is_the_firing_order() -> void:
	var p := _plan()
	p.ammo = [{"type": _POISON, "count": 2}, {"type": _ARROW, "count": 3}]
	assert_eq(_seq_ids(p), [_POISON, _POISON, _ARROW, _ARROW, _ARROW] as Array[StringName])
	p.ammo = [{"type": _ARROW, "count": 3}, {"type": _POISON, "count": 2}]
	assert_eq(_seq_ids(p), [_ARROW, _ARROW, _ARROW, _POISON, _POISON] as Array[StringName],
			"reversed, arrows fly first: the list wins over the roster's order")


func test_the_wire_round_trip_keeps_the_list_order() -> void:
	var p := _plan()
	p.ammo = [{"type": _ARROW, "count": 3}, {"type": _POISON, "count": 2}]
	var mirror := RangedAttackPlan.from_dict(p.to_dict(_graph), _graph)
	autofree(mirror)
	assert_eq(mirror.types(), [_ARROW, _POISON] as Array[StringName])
	assert_eq(_seq_ids(mirror), _seq_ids(p))


func test_validate_refuses_a_duplicate_type() -> void:
	var p := _plan()
	p.ammo = [{"type": _ARROW, "count": 1}]
	assert_eq(p.validate(), [] as Array[String], "control: one arrow is a valid volley")
	p.ammo = [{"type": _ARROW, "count": 1}, {"type": _ARROW, "count": 1}]
	assert_false(p.validate().is_empty(), "one position per type")


## The defender's world every worked number in this file assumes: a 10-HP
## node behind a floor of 3. Pinned here, not inherited from the shipped scale.
func _worked_board() -> EntityStatBoard:
	var b := TestBoards.flat_entity_board()
	b.node_health.base_value = 10.0
	b.min_damage_taken.base_value = 3.0
	return b


# ── Element arrows (#1810) ───────────────────────────────────────────────

const _HEAT := &"fire"
const _CHARGE := &"lightning"
const _COLD := &"ice"
const _AMMO_ROSTER: AmmoTypeRoster = preload("res://attack/ammo/ammo_type_roster.tres")


## The authored stacks one arrow of [param id] plants: its one rider's power.
func _rider_stacks(id: StringName) -> int:
	var t := _AMMO_ROSTER.by_id(id)
	assert_not_null(t, "%s arrow registered" % id)
	if t == null:
		return -1
	return int((t.on_hit_effects[0] as ApplyStatusEffect).power)


## An element-arrow volley onto [_target], landed synchronously. Crit pinned
## to 0: an arrow's crit is drawn at land, and a crit must not move the stacks.
func _fire_elements(ammo: Array[Dictionary]) -> void:
	_attacker.stat_board.crit_chance.base_value = 0.0
	# The fixture's target is degree 0, so T = 0 and any stack is past the cap
	# and goes off; three unowned neighbours lift T above a volley's stacks.
	for i in 3:
		var n := _SKILL_NODE_SCENE.instantiate() as SkillNode
		n.position = _target.position + Vector2(0, 40 * (i + 1))
		_graph.add_skill_node(n)
		_graph.add_edge(n, _target)
	assert_gt(_target.get_combat().terrain_threshold(), 3, "fixture: the volley stays below T")
	for entry in ammo:
		_attacker.stat_board.arrows.add(entry.type, entry.count)
	var bs := _battle_system()
	var plan := bs.new_plan(BattleSystem.AttackMode.RANGED, bs.turn_manager.current_entity) as RangedAttackPlan
	plan.set_target(_target)
	plan.ammo = ammo
	assert_eq(plan.validate(), [] as Array[String], "no per-volley element cap")
	await bs.launch_attack(plan)


func test_a_mixed_element_volley_fires_in_list_order() -> void:
	for id in [_HEAT, _CHARGE, _COLD]:
		_attacker.stat_board.arrows.add(id, 1)
	var p := _plan()
	p.ammo = [{"type": _HEAT, "count": 1}, {"type": _CHARGE, "count": 1}, {"type": _COLD, "count": 1}]
	assert_eq(p.validate(), [] as Array[String], "one of each element passes, no cap")
	assert_eq(_seq_ids(p), [_HEAT, _CHARGE, _COLD] as Array[StringName])


func test_a_mixed_element_volley_nets_heat_against_cold_and_adds_charge() -> void:
	var combat := _target.get_combat()
	var t0 := combat.terrain_t()
	var c0 := combat.charge()
	await _fire_elements([{"type": _HEAT, "count": 1}, {"type": _CHARGE, "count": 1},
			{"type": _COLD, "count": 1}] as Array[Dictionary])
	assert_eq(combat.charge() - c0, _rider_stacks(_CHARGE), "Charge rises by its rider's stacks")
	assert_eq(combat.terrain_t() - t0, _rider_stacks(_HEAT) - _rider_stacks(_COLD),
			"t moves by Heat − Cold")


func test_a_lone_heat_arrow_raises_t_by_its_stacks() -> void:
	var combat := _target.get_combat()
	var t0 := combat.terrain_t()
	await _fire_elements([{"type": _HEAT, "count": 1}] as Array[Dictionary])
	assert_eq(combat.terrain_t() - t0, _rider_stacks(_HEAT))

