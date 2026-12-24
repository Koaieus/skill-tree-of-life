extends GutTest

## What a resync leaves of the seat's armed stack. The cursor arrives through
## [method TurnManager.adopt_turn], which never emits
## [signal TurnManager.turn_ended]: a turn taken off the seat clears its armed
## levels all the same, one left with the seat keeps them, and a swing kept
## across a landed world predicts afresh.

const _ArmingCtl := preload("res://test/support/arming_ctl.gd")
const _CLAMP := preload("res://skill_node/addons/defs/clamp_addon.tscn")
const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _NPC_FACTION := preload("res://entity/factions/npc.tres")

var _world: TestWorld
var _tm: TurnManager
var _ctl: PlayerInputController
var _seat: Entity
var _npc: Entity
var _pivot: SkillNode
var _member: SkillNode


func _make_entity(ent_name: String, faction: Faction) -> Entity:
	var e := Entity.new()
	e.name = ent_name
	e.display_name = ent_name
	e.faction = faction
	e.stat_board = TestBoards.flat_entity_board()
	e.stat_board.blade_size.base_value = 5.0
	_world.graph.entities_container.add_child(e)
	return e


func before_each() -> void:
	_world = TestWorld.create(self)
	_pivot = _world.add_node(&"Pivot", Vector2.ZERO)
	_member = _world.add_node(&"Member", Vector2(100.0, 0.0))
	_world.link(_pivot, _member)
	var alloc := TestWorld.around(_world.graph).allocator()
	_tm = autofree(TurnManager.new())
	add_child(_tm)
	var bs: BattleSystem = autofree(BattleSystem.new())
	bs.graph = _world.graph
	bs.turn_manager = _tm
	bs.allocation_system = alloc
	bs.instant_mutation = true
	add_child(bs)
	_seat = _make_entity("Seat", _PLAYER_FACTION)
	_npc = _make_entity("Npc", _NPC_FACTION)
	await get_tree().process_frame
	alloc.force_allocate(_seat, _pivot)
	_seat.core_location = _pivot
	alloc.force_allocate(_seat, _member)
	_ctl = _ArmingCtl.make(self, _world.graph, alloc, bs, _tm, _seat)
	_tm.start_turn(_seat)


## A blade of one member with a Clamp staged on it.
func _arm_swing() -> MeleeAttackPlan:
	assert_true(_ctl.arm_attack(BattleSystem.AttackMode.MELEE), "fixture: melee arms")
	var plan := _ctl.armed_stack.attack_plan() as MeleeAttackPlan
	plan.set_pivot(_pivot)
	plan.toggle_member(_member)
	assert_true(plan.apply_temp_upgrade(_member, _CLAMP), "fixture: the Clamp is staged")
	assert_eq(_temps(), 1, "fixture: it is on the board")
	return plan


func _temps() -> int:
	var n := 0
	for addon in _member.get_addons():
		if addon.is_temporary:
			n += 1
	return n


func test_a_resync_that_takes_the_turn_clears_the_armed_swing() -> void:
	var plan := _arm_swing()
	_tm.adopt_turn(_npc, _tm.turns_taken + 1)
	assert_false(_ctl.has_armed_level(), "back at the Manage root")
	assert_null(_ctl.armed_stack.attack_plan(), "no plan stands")
	assert_null(plan.source, "the dropped plan is reset")
	assert_eq(_temps(), 0, "its temp upgrade left the board")
	_tm.adopt_turn(_seat, _tm.turns_taken + 1)
	assert_true(_ctl.arm_attack(BattleSystem.AttackMode.MELEE), "melee arms again")
	assert_ne(_ctl.armed_stack.attack_plan(), plan, "with a fresh plan")


func test_a_resync_that_takes_the_turn_clears_a_manage_verb() -> void:
	_ctl.arm_verb(PlayerInputController.ManageVerb.DEALLOCATE)
	assert_true(_ctl.has_armed_level(), "fixture: a verb is armed")
	_tm.adopt_turn(_npc, _tm.turns_taken + 1)
	assert_false(_ctl.has_armed_level(), "a verb is turn-local too")


func test_a_landed_world_that_leaves_the_turn_keeps_the_swing_and_drops_its_prediction() -> void:
	var plan := _arm_swing()
	plan.refresh_prediction()
	assert_not_null(plan.prediction(), "fixture: it predicted")
	_tm.adopt_turn(_seat, _tm.turns_taken)
	watch_signals(plan)
	_ctl.on_world_landed()
	assert_eq(_ctl.armed_stack.attack_plan(), plan, "the same plan stands")
	assert_eq(plan.blade_nodes, [_member] as Array[SkillNode], "with its blade")
	assert_eq(_temps(), 1, "and its temp upgrade")
	assert_null(plan.prediction(), "what it predicted is dropped")
	assert_signal_emit_count(plan, "state_changed", 1, "the preview is told once")


func test_a_landed_world_with_nothing_armed_is_a_no_op() -> void:
	watch_signals(_ctl.armed_stack)
	_ctl.on_world_landed()
	assert_signal_not_emitted(_ctl.armed_stack, "changed")


func test_a_turn_that_ended_is_not_cleared_again_when_the_next_one_starts() -> void:
	_arm_swing()
	_tm.abandon_turn(_seat)
	assert_false(_ctl.has_armed_level(), "the seat's turn end cleared it")
	# Armed in the gap before the next turn opens: a turn that ended is not a
	# turn taken away, so the start that follows leaves this alone.
	_ctl.arm_verb(PlayerInputController.ManageVerb.DEALLOCATE)
	assert_true(_ctl.has_armed_level(), "fixture: a verb is armed in the gap")
	_tm.start_turn(_npc)
	assert_true(_ctl.has_armed_level(), "the next turn's start clears nothing")


func test_a_level_armed_off_turn_stands_while_others_change_turns() -> void:
	var other := _make_entity("Other", _NPC_FACTION)
	_tm.abandon_turn(_seat)
	_tm.adopt_turn(_npc, _tm.turns_taken + 1)
	_ctl.arm_verb(PlayerInputController.ManageVerb.DEALLOCATE)
	assert_true(_ctl.has_armed_level(), "fixture: armed while the NPC holds the turn")
	_tm.adopt_turn(other, _tm.turns_taken + 1)
	assert_true(_ctl.has_armed_level(), "a resync between two others")
	_tm.abandon_turn(other)
	assert_true(_ctl.has_armed_level(), "another entity's turn end")
	_tm.start_turn(_npc)
	assert_true(_ctl.has_armed_level(), "another entity's turn start")


func test_a_spectating_seat_hears_a_displaced_turn_and_does_nothing() -> void:
	_ctl.player = null
	watch_signals(_ctl.armed_stack)
	_tm.adopt_turn(_npc, _tm.turns_taken + 1)
	assert_signal_not_emitted(_ctl.armed_stack, "changed")
