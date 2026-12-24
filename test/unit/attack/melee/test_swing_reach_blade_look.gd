extends GutTest

## A swing's reach on the blade: every edge wears the reach element's tint, a
## primed vertex keeps its own look, and both hold from the build through the
## ghost's loop, the wind-up and the swing.
##
## Board: a Pivot - Mid - Tip spine of the attacker's, nothing in its way.

const _ArmingCtl := preload("res://test/support/arming_ctl.gd")
const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
## Mid's particle index: a blade is built `[source] + blade_nodes`.
const _MID := 1

var _world: TestWorld
var _preview: MeleePreview
var _attacker: Entity
var _ctl: PlayerInputController
var _pivot: SkillNode
var _mid: SkillNode
var _tip: SkillNode


func before_each() -> void:
	CombatWorld.reset_live()
	_world = TestWorld.create(self)
	_pivot = _world.add_node(&"Pivot", Vector2.ZERO)
	_mid = _world.add_node(&"Mid", Vector2(150, 0))
	_tip = _world.add_node(&"Tip", Vector2(300, 0))
	_world.link(_pivot, _mid)
	_world.link(_mid, _tip)
	var alloc := _world.allocator()
	var tm: TurnManager = autofree(TurnManager.new())
	add_child(tm)
	var bs: BattleSystem = autofree(BattleSystem.new())
	bs.turn_manager = tm
	bs.allocation_system = alloc
	bs.graph = _world.graph
	_preview = MeleePreview.new()
	add_child_autofree(_preview)
	AttackPresenter.ensure_on(bs).melee_preview = _preview
	_preview.battle_system = bs
	add_child(bs)
	var board := TestBoards.flat_entity_board()
	board.blade_size.base_value = 10.0
	_attacker = _world.add_entity("Attacker", board, _PLAYER_FACTION)
	await get_tree().process_frame
	for n: SkillNode in [_pivot, _mid, _tip]:
		alloc.force_allocate(_attacker, n)
	_attacker.core_location = _pivot
	tm.start_turn(_attacker)
	TestPools.hold_all(self, _attacker, 9, 0, 9)
	_ctl = _ArmingCtl.make(self, _world.graph, alloc, bs, tm, _attacker)
	_preview.armed_stack = _ctl.armed_stack


func after_each() -> void:
	CombatWorld.reset_live()


func _element(id: StringName) -> Element:
	return ElementRoster.shared().by_id(id)


## Mid one past its T, so its copy is a Burning vertex.
func _burn_mid() -> void:
	var c := _mid.get_combat()
	c.add_terrain(_element(&"fire"), c.terrain_threshold() + 1 - c.terrain_t())


func _arm() -> MeleeAttackPlan:
	_ctl.arm_attack(BattleSystem.AttackMode.MELEE)
	var plan := _ctl.armed_stack.attack_plan() as MeleeAttackPlan
	plan.set_pivot(_pivot)
	plan.toggle_member(_mid)
	plan.toggle_member(_tip)
	assert_true(plan.is_valid(), "fixture: a valid swing")
	return plan


## A blade built and never played, wearing [param reach].
func _built(reach: Element) -> SkillBlade:
	var blade := SkillBlade.SCENE.instantiate() as SkillBlade
	add_child_autofree(blade)
	blade.reach_element = reach
	var nodes: Array[SkillNode] = [_pivot, _mid, _tip]
	blade.build_from_skill_nodes(nodes, _pivot, [[_pivot, _mid], [_mid, _tip]],
			_attacker, BladeVertexFill.new())
	return blade


func _reach_look(blade: SkillBlade, id: StringName) -> Color:
	return Emissive.at(_element(id).identity.tint, Emissive.stops(blade.reach_edge_tier))


func _burning_look(blade: SkillBlade) -> Color:
	return Emissive.at(blade.burning_vertex_hue, Emissive.stops(blade.burning_vertex_tier))


func _assert_look(got: Color, want: Color, what: String) -> void:
	assert_true(got.is_equal_approx(want), "%s: %s, wanted %s" % [what, got, want])


func _assert_edges(blade: SkillBlade, want: Color, when: String) -> void:
	assert_eq(blade._edge_visuals.size(), 2, "fixture: two edges, %s" % when)
	for be in blade._edge_visuals:
		_assert_look(be.modulate, want, "edge, %s" % when)


## Mid burning, the other two bare.
func _assert_vertices(blade: SkillBlade, when: String) -> void:
	for i in blade._node_visuals.size():
		var want := _burning_look(blade) if i == _MID else Color.WHITE
		_assert_look(blade._node_visuals[i].modulate, want, "vertex %d, %s" % [i, when])


func test_the_edges_wear_the_reach_and_the_vertices_do_not() -> void:
	_burn_mid()
	for id: StringName in [&"fire", &"lightning"]:
		var blade := _built(_element(id))
		_assert_edges(blade, _reach_look(blade, id), "%s reach" % id)
		_assert_vertices(blade, "%s reach" % id)
	var bare := _built(null)
	_assert_edges(bare, Color.WHITE, "no reach")
	_assert_vertices(bare, "no reach")


func test_the_ghost_follows_set_reach_and_clear_reach() -> void:
	_burn_mid()
	var plan := _arm()
	_assert_edges(_preview.current_blade(), Color.WHITE, "armed bare")
	for id: StringName in [&"fire", &"lightning"]:
		assert_true(plan.set_reach(id, 2), "fixture: %s taken" % id)
		var blade := _preview.current_blade()
		_assert_edges(blade, _reach_look(blade, id), "%s set" % id)
		_assert_vertices(blade, "%s set" % id)
	assert_true(plan.clear_reach(), "fixture: cleared")
	_assert_edges(_preview.current_blade(), Color.WHITE, "cleared")


func test_the_claimed_blade_forms_in_the_reachs_colour() -> void:
	var plan := _arm()
	plan.set_reach(&"fire", 2)
	assert_eq(_preview.begin_windup(plan, null), 0.0, "fixture: no tempo, no sequence")
	var blade := _preview.current_blade()
	_assert_edges(blade, _reach_look(blade, &"fire"), "claimed")


func test_the_form_in_dims_the_look_and_settles_on_it() -> void:
	_burn_mid()
	var blade := _built(_element(&"fire"))
	var look := _reach_look(blade, &"fire")
	var seconds := blade.form_in(0.0, 0.05, 0.0, 0.05, 0.0)
	var dim := look * SkillBlade._FORM_DIM
	dim.a = 0.0
	_assert_edges(blade, dim, "forming")
	await get_tree().create_timer(seconds + 0.1).timeout
	_assert_edges(blade, look, "formed")
	_assert_vertices(blade, "formed")
	blade.form_in(0.0, 0.05, 0.0, 0.05, 0.0)
	blade.stop()
	_assert_edges(blade, look, "stopped mid-form")
	_assert_vertices(blade, "stopped mid-form")
	blade.form_instantly()
	_assert_edges(blade, look, "formed instantly")
	_assert_vertices(blade, "formed instantly")
