extends GutTest
## ArmedStack's push/pop contract, on bare levels with no controller.


class Probe extends ArmedMode:
	var tag: String
	var log: Array
	var present_in_own_pop: bool = true

	func _init(p_tag: String, p_log: Array) -> void:
		tag = p_tag
		log = p_log

	func on_popped() -> void:
		log.append(tag)
		present_in_own_pop = stack != null and self in stack.branch()


var _stack: ArmedStack
var _log: Array
var _root: Probe
var _changes: int


func before_each() -> void:
	_log = []
	_changes = 0
	_stack = ArmedStack.new()
	add_child_autofree(_stack)
	_root = _probe("root")
	_stack.set_root(_root)
	_stack.changed.connect(func() -> void: _changes += 1)


func _probe(tag: String) -> Probe:
	var p := Probe.new(tag, _log)
	return p


func test_pop_top_at_root_returns_false() -> void:
	assert_false(_stack.pop_top(), "the root is unpoppable")
	assert_eq(_stack.branch(), [_root] as Array[ArmedMode])
	assert_eq(_changes, 0, "a refused pop is no operation")


func test_pop_mode_removes_it_and_everything_above_top_down() -> void:
	var a := _probe("a")
	var b := _probe("b")
	var c := _probe("c")
	_stack.push(a)
	_stack.push(b)
	_stack.push(c)
	_changes = 0
	assert_true(_stack.pop(b))
	assert_eq(_stack.branch(), [_root, a] as Array[ArmedMode])
	assert_eq(_log, ["c", "b"], "on_popped runs top-down")
	assert_eq(_changes, 1, "one pop(mode) is one change")


func test_on_popped_runs_after_the_mode_left_the_stack() -> void:
	var a := _probe("a")
	_stack.push(a)
	_stack.pop_top()
	assert_false(a.present_in_own_pop, "a mode is off the branch inside its own on_popped")


func test_switch_to_pops_to_root_then_pushes() -> void:
	var stake := _probe("stake")
	var core_move := _probe("core_move")
	_stack.push(stake)
	_changes = 0
	_stack.switch_to(core_move)
	assert_eq(_stack.branch(), [_root, core_move] as Array[ArmedMode])
	assert_eq(_log, ["stake"])
	assert_eq(_changes, 1, "a switch is one change, not a pop plus a push")


func test_changed_fires_once_per_operation() -> void:
	_stack.push(_probe("a"))
	assert_eq(_changes, 1, "push")
	_stack.push(_probe("b"))
	_stack.push(_probe("c"))
	_changes = 0
	_stack.clear_to_root()
	assert_eq(_changes, 1, "clear_to_root of three levels")
	assert_eq(_stack.branch(), [_root] as Array[ArmedMode])
	_stack.clear_to_root()
	assert_eq(_changes, 1, "clearing an empty stack changes nothing")


func test_top_is_the_last_pushed_and_root_when_empty() -> void:
	assert_eq(_stack.top(), _root)
	var a := _probe("a")
	_stack.push(a)
	assert_eq(_stack.top(), a)


# ── The attack level owns the plan ───────────────────────────────────────────

const _BOARD := preload("res://entity/default_entity_board.tres")
const _HEALING_BEAM: SpellDef = preload("res://attack/spell/defs/healing_beam.tres")


func _melee_fixture() -> Dictionary:
	var graph: Graph = TestWorld.create(self).graph
	var tm: TurnManager = autofree(TurnManager.new())
	add_child(tm)
	var bs: BattleSystem = autofree(BattleSystem.new())
	bs.graph = graph
	bs.turn_manager = tm
	bs.instant_mutation = true
	add_child(bs)
	var player: Entity = autofree(Entity.new())
	player.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	graph.entities_container.add_child(player)
	var alloc := TestWorld.around(graph).allocator()
	var ctl := PlayerInputController.new()
	ctl.graph = graph
	ctl.battle_system = bs
	ctl.turn_manager = tm
	ctl.allocation_system = alloc
	add_child_autofree(ctl)
	ctl.player = player
	tm.start_turn(player)
	return {bs = bs, ctl = ctl, player = player}


func test_pushing_melee_makes_its_plan_the_stacks_and_popping_drops_it() -> void:
	var f := _melee_fixture()
	var ctl: PlayerInputController = f.ctl
	var stack := ctl.armed_stack
	var seen: Array = []
	stack.attack_plan_changed.connect(func(p: AttackPlan) -> void: seen.append(p))

	var melee := MeleeMode.new(ctl)
	assert_true(stack.push(melee), "fixture: melee arms on the player's turn")
	var plan := stack.attack_plan()
	assert_true(plan is MeleeAttackPlan, "pushing MeleeMode arms a melee plan")
	assert_eq(plan.attacker, f.player, "the plan is this player's")
	assert_eq(seen.size(), 1, "attack_plan_changed fires once for the push")
	assert_same(seen[0], plan, "it carries the plan itself")

	stack.pop(melee)
	assert_null(stack.attack_plan(), "popping the level drops its plan")
	assert_eq(seen.size(), 2, "attack_plan_changed fires once for the pop")
	assert_null(seen[1])


func test_each_attack_level_arms_its_own_mode_plan_for_this_player() -> void:
	var cases := {
		BattleSystem.AttackMode.MELEE: MeleeAttackPlan,
		BattleSystem.AttackMode.RANGED: RangedAttackPlan,
		BattleSystem.AttackMode.MAGIC: MagicAttackPlan,
	}
	var f := _melee_fixture()
	var ctl: PlayerInputController = f.ctl
	for mode in cases:
		assert_true(ctl.arm_attack(mode), "mode %d arms" % mode)
		var plan := ctl.armed_stack.attack_plan()
		assert_eq(plan.get_script(), cases[mode])
		assert_eq(plan.mode, mode)
		assert_eq(plan.attacker, f.player, "the plan's attacker is the turn's entity")
	ctl.arm_attack(BattleSystem.AttackMode.NONE)
	assert_null(ctl.armed_stack.attack_plan(), "NONE pops the attack level and its plan")


# ── What the seat keeps besides the plan ─────────────────────────────────────

func test_next_melee_cw_is_sticky_across_reset_and_a_fresh_arm() -> void:
	var f := _melee_fixture()
	var ctl: PlayerInputController = f.ctl
	var stack := ctl.armed_stack
	stack.memory_for(ctl.player).melee.next_swing_cw = true
	ctl.arm_attack(BattleSystem.AttackMode.MELEE)
	var plan := stack.attack_plan() as MeleeAttackPlan
	assert_true(plan.swing_cw, "the new melee plan takes the sticky direction")
	stack.reset_plan()
	assert_same(stack.attack_plan(), plan, "reset_plan keeps the plan itself")
	assert_true(stack.memory_for(ctl.player).melee.next_swing_cw, "reset_plan keeps the sticky direction")
	stack.cancel_attack()
	ctl.arm_attack(BattleSystem.AttackMode.MELEE)
	assert_true((stack.attack_plan() as MeleeAttackPlan).swing_cw,
			"a fresh melee plan still takes it")


func test_selected_spell_is_sticky_and_re_equips_the_armed_plan() -> void:
	var f := _melee_fixture()
	var ctl: PlayerInputController = f.ctl
	var stack := ctl.armed_stack
	watch_signals(stack)
	stack.select_spell(ctl.player, TestSpells.SPARK)
	assert_signal_emitted(stack, "selected_spell_changed")
	ctl.arm_attack(BattleSystem.AttackMode.MAGIC)
	assert_eq((stack.attack_plan() as MagicAttackPlan).spell, TestSpells.SPARK,
			"the new magic plan takes the sticky spell")
	stack.reset_plan()
	assert_eq(stack.memory_for(ctl.player).magic.selected_spell, TestSpells.SPARK, "reset_plan keeps the spell")
	assert_eq((stack.attack_plan() as MagicAttackPlan).spell, TestSpells.SPARK)
	stack.select_spell(ctl.player, _HEALING_BEAM)
	assert_eq((stack.attack_plan() as MagicAttackPlan).spell, _HEALING_BEAM,
			"picking a spell re-equips the armed magic plan")


func test_an_attack_level_refuses_to_push_mid_swing() -> void:
	var f := _melee_fixture()
	var ctl: PlayerInputController = f.ctl
	var bs: BattleSystem = f.bs
	bs.is_launching = true
	assert_false(ctl.arm_attack(BattleSystem.AttackMode.MELEE), "no arm while launching")
	assert_null(ctl.armed_stack.attack_plan())


func test_popping_the_attack_level_frees_the_plans_temp_upgrade_addons() -> void:
	var f := _melee_fixture()
	var ctl: PlayerInputController = f.ctl
	var player: Entity = f.player
	var graph: Graph = ctl.graph
	player.stat_board.blade_size.base_value = 3.0
	var nodes: Array[SkillNode] = []
	for nm in ["Source", "Joint"]:
		var sn := preload("res://skill_node/skill_node.tscn").instantiate() as SkillNode
		sn.name = nm
		graph.add_skill_node(sn)
		nodes.append(sn)
	graph.add_edge(nodes[0], nodes[1])
	await get_tree().process_frame
	for sn in nodes:
		ctl.allocation_system.force_allocate(player, sn)

	var melee := MeleeMode.new(ctl)
	assert_true(ctl.armed_stack.push(melee), "fixture: melee arms")
	var plan := ctl.armed_stack.attack_plan() as MeleeAttackPlan
	plan.set_pivot(nodes[0])
	plan.toggle_member(nodes[1])
	var before := nodes[1].get_addons().size()
	assert_true(plan.apply_temp_upgrade(nodes[1],
			preload("res://skill_node/addons/defs/clamp_addon.tscn")), "fixture: upgrade staged")
	assert_eq(nodes[1].get_addons().size(), before + 1)

	ctl.armed_stack.pop(melee)
	assert_eq(nodes[1].get_addons().size(), before, "popping the level frees the temp addon")
	assert_true(plan.blade_nodes.is_empty(), "and resets the plan")


# ── the wish: the remembered shape and ride, trimmed to what the pools hold ──

## A caster whose element pools hold exactly these points.
func _caster(fire: int, ice: int, lightning: int = 0) -> Entity:
	var graph: Graph = TestWorld.create(self).graph
	var e: Entity = autofree(Entity.new())
	e.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	graph.entities_container.add_child(e)
	TestPools.hold(self, e, &"fire", fire)
	TestPools.hold(self, e, &"ice", ice)
	TestPools.hold(self, e, &"lightning", lightning)
	e.stat_board.facet(&"poison", StatDef.Role.COUNT).base_value = 5.0
	e.stat_board.intelligence.base_value = 1000.0
	return e


func _magic(caster: Entity) -> MagicAttackPlan:
	var p := MagicAttackPlan.new()
	p.attacker = caster
	p.set_spell(TestSpells.SPARK)
	return p


## Forge a shape and a ride, each `[element, points]`, as the player's edit.
func _forge(caster: Entity, shape: Array, ride: Array) -> void:
	var p := _magic(caster)
	var before := p.infusion.fields_to_dict()
	p.set_shape(shape[0], shape[1])
	p.set_ride(ride[0], ride[1])
	_stack.remember_fields(p, before)


func _wish(caster: Entity) -> Dictionary:
	return _stack.memory_for(caster).magic.last_fields.get(TestSpells.SPARK.id, {})


## A fresh plan with the wish put back, as an arming does.
func _rearmed(caster: Entity) -> MagicAttackPlan:
	var p := _magic(caster)
	_stack.restore_infusion(p)
	return p


func _fields(p: MagicAttackPlan) -> Array:
	return [p.infusion.shape_element, p.infusion.shape_points,
			p.infusion.ride_element, p.infusion.ride_points]


func test_a_remembered_shape_and_ride_come_back_as_remembered() -> void:
	var caster := _caster(5, 5)
	_forge(caster, [&"fire", 2], [&"ice", 3])
	var back := _rearmed(caster)
	assert_eq(_fields(back), [&"fire", 2, &"ice", 3])
	assert_true(ElementPool.can_pay(caster, back.element_bill()))


func test_two_elements_each_clamp_to_their_own_pool() -> void:
	var caster := _caster(5, 5)
	_forge(caster, [&"fire", 4], [&"ice", 4])
	TestPools.hold(self, caster, &"fire", 2)
	TestPools.hold(self, caster, &"ice", 1)
	var back := _rearmed(caster)
	assert_eq(_fields(back), [&"fire", 2, &"ice", 1])
	assert_true(ElementPool.can_pay(caster, back.element_bill()))


func test_one_element_the_ride_gives_way_first() -> void:
	var caster := _caster(6, 0)
	_forge(caster, [&"fire", 3], [&"fire", 3])
	TestPools.hold(self, caster, &"fire", 4)
	var back := _rearmed(caster)
	assert_eq(back.infusion.shape_points, 3, "the shape keeps its points")
	assert_eq(back.infusion.ride_points, 1, "the ride is cut to what the shape leaves")
	assert_true(ElementPool.can_pay(caster, back.element_bill()))


func test_a_trimmed_load_comes_back_whole_as_the_pool_recovers() -> void:
	var caster := _caster(3, 0)
	_forge(caster, [&"fire", 1], [&"fire", 2])
	var wish := _wish(caster).duplicate(true)
	assert_false(wish.is_empty(), "the forged load is remembered")
	for row: Array in [[2, 1, 1], [1, 1, 0], [0, 0, 0], [3, 1, 2]]:
		TestPools.hold(self, caster, &"fire", row[0])
		var back := _rearmed(caster)
		assert_eq([back.infusion.shape_points, back.infusion.ride_points], [row[1], row[2]],
				"with %d held" % row[0])
		_stack.remember_infusion(back)
		assert_eq(_wish(caster), wish, "the plan leaving its spell keeps the wish (%d held)" % row[0])


func test_a_standing_plan_takes_the_wish_again_from_a_refilled_pool() -> void:
	var caster := _caster(0, 0, 6)
	_forge(caster, [&"lightning", 6], [&"", 0])
	TestPools.hold(self, caster, &"lightning", 4)
	var plan := _rearmed(caster)
	assert_eq(plan.infusion.shape_points, 3, "precondition: armed trimmed")
	TestPools.hold(self, caster, &"lightning", 6)
	_stack.restore_fields(plan)
	assert_eq(plan.infusion.shape_points, 6)


func test_a_short_pool_cuts_a_lightning_shape_to_a_whole_level() -> void:
	var caster := _caster(0, 0, 6)
	_forge(caster, [&"lightning", 6], [&"", 0])
	for row: Array in [[5, 3], [2, 1], [0, 0], [6, 6]]:
		TestPools.hold(self, caster, &"lightning", row[0])
		assert_eq(_rearmed(caster).infusion.shape_points, row[1], "with %d held" % row[0])


func test_a_lightning_shape_cut_to_a_level_leaves_its_rest_to_the_ride() -> void:
	var caster := _caster(0, 0, 9)
	_forge(caster, [&"lightning", 6], [&"lightning", 3])
	TestPools.hold(self, caster, &"lightning", 5)
	assert_eq(_fields(_rearmed(caster)), [&"lightning", 3, &"lightning", 2])


func test_an_edit_of_one_field_keeps_the_others_wish() -> void:
	var caster := _caster(0, 5, 6)
	_forge(caster, [&"lightning", 6], [&"ice", 1])
	TestPools.hold(self, caster, &"lightning", 3)
	var trimmed := _rearmed(caster)
	var before := trimmed.infusion.fields_to_dict()
	_stack.remember_fields(trimmed, before)
	assert_eq(int(_wish(caster).get("shape", {}).get("points", 0)), 6, "no edit writes nothing")
	trimmed.set_ride(&"ice", 2)
	_stack.remember_fields(trimmed, before)
	TestPools.hold(self, caster, &"lightning", 6)
	assert_eq(_fields(_rearmed(caster)), [&"lightning", 6, &"ice", 2])


func _pair(f: ElementFields) -> Array:
	return [f.shape_element, f.shape_points, f.ride_element, f.ride_points]


func test_the_wish_reads_what_was_forged_whatever_the_plan_carries() -> void:
	var caster := _caster(0, 5, 6)
	assert_eq(_pair(_stack.wish_of(_magic(caster))), [&"", 0, &"", 0], "a spell never forged has no wish")
	_forge(caster, [&"lightning", 6], [&"ice", 2])
	TestPools.hold(self, caster, &"lightning", 4)
	var plan := _rearmed(caster)
	assert_eq(plan.infusion.shape_points, 3, "fixture: armed trimmed")
	assert_eq(_pair(_stack.wish_of(plan)), [&"lightning", 6, &"ice", 2])
	_stack.wish_of(plan).set_shape(&"", 0)
	assert_eq(_stack.wish_of(plan).shape_points, 6, "a reader holds a copy")


func test_forgetting_one_field_leaves_the_others_larger_wish() -> void:
	var caster := _caster(3, 0, 6)
	_forge(caster, [&"lightning", 6], [&"fire", 3])
	TestPools.hold(self, caster, &"lightning", 4)
	TestPools.hold(self, caster, &"fire", 0)
	var plan := _rearmed(caster)
	_stack.forget_field(plan, true)
	assert_eq(_pair(_stack.wish_of(plan)), [&"lightning", 6, &"", 0])
	_stack.forget_field(plan, false)
	assert_eq(_pair(_stack.wish_of(plan)), [&"", 0, &"", 0])


## Paid in clamp_fields' order: a pool holding exactly the shortfall more
## leaves the field whole, and one point less does not.
func test_the_shortfall_is_what_makes_the_field_whole() -> void:
	var caster := _caster(0, 0, 4)
	var wanted := ElementFields.new()
	wanted.set_shape(&"lightning", 6)
	wanted.set_ride(&"lightning", 3)
	assert_eq(ArmedStack.short_of(caster, wanted, false), 2, "the shape's own price")
	assert_eq(ArmedStack.short_of(caster, wanted, true), 5, "the ride waits for the shape on its element")
	TestPools.hold(self, caster, &"lightning", 9)
	assert_eq(ArmedStack.clamp_fields(caster, wanted).ride_points, 3)
	assert_lt(ArmedStack.short_of(caster, wanted, true), 1, "nothing is short")
	TestPools.hold(self, caster, &"lightning", 8)
	assert_eq(ArmedStack.clamp_fields(caster, wanted).ride_points, 2)


func test_a_ride_the_spell_refuses_does_not_come_back() -> void:
	var caster := _caster(3, 3)
	_forge(caster, [&"ice", 1], [&"fire", 2])
	var row := AspectIntake.new()
	row.identity = ElementRoster.shared().by_id(&"fire").identity
	row.affinity_gain = 0
	var refusing := TestSpells.SPARK.duplicate() as SpellDef
	refusing.intakes = [row] as Array[AspectIntake]
	var p := _magic(caster)
	p.set_spell(refusing)
	_stack.restore_infusion(p)
	assert_eq(_fields(p), [&"ice", 1, &"", 0])


func test_the_aspects_give_way_last_socketed_first() -> void:
	var caster := _caster(1, 1)
	caster.stat_board.facet(&"curse", StatDef.Role.COUNT).base_value = 5.0
	var spell := TestSpells.SPARK.duplicate() as SpellDef
	spell.infusion_capacity = 7.0
	var kept := ArmedStack.clamp_infusion(spell, caster, {&"poison": 5, &"curse": 5})
	assert_eq(kept, {&"poison": 5, &"curse": 2} as Dictionary[StringName, int],
			"the first socket fills, the last gives way")


# ── the trim is no spell's: the level question, and a volley's settings ──────

func test_only_a_shape_that_goes_off_along_edges_climbs_by_level() -> void:
	assert_true(ArmedStack.climbs_by_level(&"lightning"), "Lightning walks edges: level by level")
	for id in [&"fire", &"ice", &"", &"nope"]:
		assert_false(ArmedStack.climbs_by_level(id), "'%s' steps a point at a time" % id)


## The one rule a cast's wish and a volley's remembered settings are kept by.
func test_an_edit_folds_only_the_field_that_moved_into_a_wish() -> void:
	var wish := {"shape": {"id": "fire", "points": 4}, "ride": {"id": "ice", "points": 3}}
	var trimmed := {"shape": {"id": "fire", "points": 2}, "ride": {"id": "ice", "points": 1}}
	var stepped := {"shape": {"id": "fire", "points": 3}, "ride": {"id": "ice", "points": 1}}
	ArmedStack.write_wish(wish, trimmed, stepped)
	assert_eq(wish, {"shape": {"id": "fire", "points": 3}, "ride": {"id": "ice", "points": 3}},
			"the shape moved: it alone is written, the ride's larger wish stands")
	ArmedStack.write_wish(wish, stepped, stepped)
	assert_eq(wish.size(), 2, "an edit that changed nothing writes nothing")
	ArmedStack.write_wish(wish, stepped, {"shape": {"id": "fire", "points": 3}})
	assert_eq(wish, {"shape": {"id": "fire", "points": 3}}, "an emptied field is forgotten")


func test_a_volleys_wanted_stacks_trim_to_what_the_pool_holds() -> void:
	var caster := _caster(0, 0, 5)
	var wanted := ElementFields.new()
	wanted.set_ride(&"lightning", 7)
	var kept := ArmedStack.clamp_fields(caster, wanted)
	var volley := RangedAttackPlan.new()
	volley.attacker = caster
	volley.set_stacks(kept.ride_element, kept.ride_points)
	assert_eq([volley.elements.shape_points, volley.elements.ride_points], [0, 5],
			"the stacks fall to the points the pool holds, never to a level")
	assert_true(ElementPool.can_pay(caster, volley.element_bill()), "the trimmed volley is payable")
	assert_eq(wanted.ride_points, 7, "what was wanted is not rewritten")


## A swing's addons hold points beside its reach: the shortfall counts them, as
## the clamp does, and a climbing shape is still priced at its level.
func test_the_shortfall_counts_what_is_spent_beside_the_fields() -> void:
	var caster := _caster(2, 0, 6)
	var beside: Dictionary[StringName, int] = {&"fire": 1, &"lightning": 1}
	var wanted := ElementFields.new()
	wanted.set_shape(&"fire", 2)
	assert_lt(ArmedStack.short_of(caster, wanted, false), 1, "control: payable alone")
	assert_eq(ArmedStack.short_of(caster, wanted, false, beside), 1)
	wanted.set_shape(&"lightning", 6)
	assert_eq(ArmedStack.short_of(caster, wanted, false, beside), 1)
	TestPools.hold(self, caster, &"lightning", 7)
	assert_eq(ArmedStack.clamp_fields(caster, wanted, beside).shape_points, 6, "one more point pays it")
	TestPools.hold(self, caster, &"fire", 0)
	wanted.set_shape(&"fire", 2)
	assert_eq(ArmedStack.short_of(caster, wanted, false, beside), 3, "and the addon's own unpaid point")


## A cast's shape is no spend beside its ride: the shortfall already prices it.
func test_a_trimmed_ride_counts_its_own_shape_once() -> void:
	var plan := _magic(_caster(4, 0, 0))
	plan.set_shape(&"fire", 2)
	plan.set_ride(&"fire", 2)
	var wish := ElementFields.new()
	wish.set_shape(&"fire", 2)
	wish.set_ride(&"fire", 3)
	var trim := InfusionSocket.trim_of(
			InfusionChoices.field_of(plan, InfusionChoices.RIDE_SOCKET), wish)
	assert_not_null(trim, "fixture: the ride is trimmed")
	if trim != null:
		assert_eq(trim.short, 1, "5 for both, 4 banked")
