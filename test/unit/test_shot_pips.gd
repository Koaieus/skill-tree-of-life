extends GutTest

## #959 (C8): the per-leaf shots-left pip row. A leaf shows `shots_left()` lit
## pips of `max_shots_per_leaf` while the LOCAL attacker's plan is RANGED and
## the node is one of that attacker's leaves; hidden otherwise. Refreshed off
## `shots_fired_this_turn` writes (mark_shot_fired, the firer's turn-end
## reset) and off BattleSystem's plan signals — never per frame.

const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const _ArmingCtl := preload("res://test/support/arming_ctl.gd")
const _BOARD := preload("res://entity/default_entity_board.tres")
const _PLAYER_FACTION := preload("res://entity/factions/player.tres")

var _graph: Graph
var _alloc: AllocationSystem
var _battle: BattleSystem
var _ctl: PlayerInputController
var _attacker: Entity
var _leaf: SkillNode
var _other: SkillNode


func before_each() -> void:
	_graph = TestWorld.create(self).graph
	_leaf = _SKILL_NODE_SCENE.instantiate() as SkillNode
	_other = _SKILL_NODE_SCENE.instantiate() as SkillNode
	_graph.add_skill_node(_leaf)
	_graph.add_skill_node(_other)
	_graph.add_edge(_leaf, _other)

	_attacker = autofree(Entity.new())
	_attacker.faction = _PLAYER_FACTION
	_attacker.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	_graph.add_child(_attacker)
	await get_tree().process_frame

	_alloc = TestWorld.around(_graph).allocator()
	_alloc.force_allocate(_attacker, _leaf)
	_alloc.force_allocate(_attacker, _other)

	var tm := TurnManager.new()
	add_child_autofree(tm)
	tm.start_turn(_attacker)

	_battle = BattleSystem.new()
	_battle.turn_manager = tm
	_battle.allocation_system = _alloc
	_battle.graph = _graph
	add_child_autofree(_battle)

	# The node discovers BattleSystem the way PlayerInputController does — via
	# the HighlightController group — so one must be in the tree.
	_ctl = _ArmingCtl.make(self, _graph, _alloc, _battle, tm, _attacker)
	var ctl := HighlightController.new()
	ctl.battle_system = _battle
	ctl.armed_stack = _ctl.armed_stack
	add_child_autofree(ctl)


func _pips(n: SkillNode) -> Node:
	return n.shot_pips


func test_ranged_leaf_shows_shots_left_of_max() -> void:
	_ctl.arm_attack(BattleSystem.AttackMode.RANGED)
	_leaf.mark_shot_fired(2)
	var p := _pips(_leaf)
	assert_true(p.is_shown(), "ranged + my leaf: pips shown")
	assert_eq(p.lit, 3, "shots_left() == 5 - 2")
	assert_eq(p.total, 5, "max_shots_per_leaf at level 1")


func test_melee_mode_hides_pips() -> void:
	_ctl.arm_attack(BattleSystem.AttackMode.RANGED)
	_leaf.mark_shot_fired(2)
	_ctl.arm_attack(BattleSystem.AttackMode.MELEE)
	assert_false(_pips(_leaf).is_shown(), "melee: no pips")


func test_no_plan_hides_pips() -> void:
	_leaf.mark_shot_fired(1)
	assert_false(_pips(_leaf).is_shown(), "no attack plan armed: no pips")
	assert_almost_eq(_pips(_leaf).modulate.a, 0.0, 0.001,
		"a hidden row is alpha 0, which the canvas cull draws in 0 calls (render budget)")


func test_firer_turn_end_reset_relights_all() -> void:
	_ctl.arm_attack(BattleSystem.AttackMode.RANGED)
	_leaf.mark_shot_fired(5)
	assert_eq(_pips(_leaf).lit, 0, "fixture: spent")
	# The exact write Entity.finish_turn performs over its fired set.
	_leaf.shots_fired_this_turn = 0
	assert_eq(_pips(_leaf).lit, 5, "turn-end reset relights every pip")
	assert_true(_pips(_leaf).is_shown())


func test_non_leaf_hides_pips() -> void:
	var third := _SKILL_NODE_SCENE.instantiate() as SkillNode
	_graph.add_skill_node(third)
	_graph.add_edge(_leaf, third)
	_alloc.force_allocate(_attacker, third)
	_ctl.arm_attack(BattleSystem.AttackMode.RANGED)
	assert_false(_pips(_leaf).is_shown(), "degree 2 inside my territory: not a leaf")
	assert_true(_pips(third).is_shown(), "the new degree-1 node is")


func test_other_entitys_leaf_hides_pips() -> void:
	var foe: Entity = autofree(Entity.new())
	foe.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	_graph.add_child(foe)
	await get_tree().process_frame
	var theirs := _SKILL_NODE_SCENE.instantiate() as SkillNode
	_graph.add_skill_node(theirs)
	_alloc.force_allocate(foe, theirs)
	_ctl.arm_attack(BattleSystem.AttackMode.RANGED)
	assert_false(_pips(theirs).is_shown(), "not the attacker's node")


# ── The show-gate ([ReadoutGate], id SHOT_PIPS; hover never counts) ────────

func _set_mode(mode: ReadoutPolicy.Mode) -> void:
	_graph.get_readout_policy().set_mode(ReadoutPolicy.SHOT_PIPS, mode)


func test_off_hides_an_armed_leafs_pips() -> void:
	_ctl.arm_attack(BattleSystem.AttackMode.RANGED)
	_leaf.mark_shot_fired(1)
	assert_true(_pips(_leaf).is_shown(), "fixture: AUTO shows an armed leaf's pips")
	_set_mode(ReadoutPolicy.Mode.OFF)
	assert_false(_pips(_leaf).is_shown(), "OFF hides pips AUTO would show")


func test_on_with_no_plan_shows_the_unlit_row() -> void:
	_set_mode(ReadoutPolicy.Mode.ON)
	var p := _pips(_leaf)
	assert_true(p.is_shown(), "ON: a node with max_shots_per_leaf > 0 shows its row")
	assert_eq(p.total, 5, "the full row")
	assert_eq(p.lit, 0, "unlit: no ranged plan armed")


func test_hover_alone_never_shows_pips() -> void:
	_leaf.hover_changed.emit(true)
	assert_false(_pips(_leaf).is_shown(), "hover does not count for the pips")


func test_fog_hides_pips_in_every_mode() -> void:
	_ctl.arm_attack(BattleSystem.AttackMode.RANGED)
	_leaf.mark_shot_fired(1)
	assert_true(_pips(_leaf).is_shown(), "fixture: AUTO shows an armed leaf's pips")
	for mode in [ReadoutPolicy.Mode.OFF, ReadoutPolicy.Mode.AUTO, ReadoutPolicy.Mode.ON]:
		_set_mode(mode)
		_leaf.revealed = false
		assert_false(_pips(_leaf).is_shown(), "fog hides the pips in mode %d" % mode)
		_leaf.revealed = true
