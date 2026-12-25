extends GutTest

## A launch callout names the element points the attack paid: the pure
## [method AnnouncementLayer.bill_text], then real launches of every mode, on
## the authority and replayed from a decoded command.
##
## Fixture: hub `_mid` with three leaves, all the attacker's, and one hostile
## target in range of the leaves' arrows and one hop from the hub. The layer stands
## with its modal gate up, so a callout stays in its queue to be read.

const _LAYER_SCENE := preload("res://ui/announcement_layer/announcement_layer.tscn")
const _HEAT := preload("res://skill_node/addons/defs/heat_addon.tscn")
const _TEMPS := preload("res://attack/melee/temp_upgrade_catalog.tres")
const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _NPC_FACTION := preload("res://entity/factions/npc.tres")
const _ELEMENTS: Array[StringName] = [&"fire", &"ice", &"lightning"]
const _ARROW := &"arrow"
const _SCOUT := &"scout"

var _graph: Graph
var _bs: BattleSystem
var _layer: AnnouncementLayer
var _attacker: Entity
var _mid: SkillNode
var _leaves: Array[SkillNode] = []
var _target: SkillNode


func before_each() -> void:
	var world := TestWorld.create(self)
	_graph = world.graph
	_mid = world.add_node(&"Mid")
	_mid.position = Vector2(200, 0)
	_leaves = []
	for pos: Vector2 in [Vector2(400, 0), Vector2(450, 150), Vector2(450, -300)]:
		var leaf: SkillNode = world.add_node(StringName("Leaf%d" % _leaves.size()))
		leaf.position = pos
		world.link(_mid, leaf)
		_leaves.append(leaf)
	_target = world.add_node(&"Target")
	_target.position = Vector2(450, 0)
	world.link(_mid, _target)

	_attacker = _entity(_PLAYER_FACTION)
	var hostile := _entity(_NPC_FACTION)
	await get_tree().process_frame
	var alloc := TestWorld.allocator_for(_graph)
	alloc.force_allocate(_attacker, _mid)
	for leaf in _leaves:
		alloc.force_allocate(_attacker, leaf)
		_set_stat(leaf, &"range", 1000.0)
		_set_stat(leaf, &"max_shots_per_leaf", 10.0)
	alloc.force_allocate(hostile, _target)
	_attacker.stat_board.arrows.add(_ARROW, 30)
	_attacker.stat_board.blade_size.base_value = 10.0
	_attacker.stat_board.action_points.base_value = 2.0
	_attacker.stat_board.action_points.current = 2.0
	TestPools.hold_all(self, _attacker, 5, 5, 5)

	var tm := TurnManager.new()
	add_child_autofree(tm)
	tm.start_turn(_attacker)
	_bs = BattleSystem.new()
	FastPresentation.on_battle_system(_bs)
	_bs.turn_manager = tm
	_bs.allocation_system = alloc
	_bs.graph = _graph
	_bs.temp_upgrade_catalog = _TEMPS
	_bs.spell_catalog = TestSpells.CATALOG
	_bs.instant_mutation = true
	add_child_autofree(_bs)

	_layer = _LAYER_SCENE.instantiate() as AnnouncementLayer
	add_child_autofree(_layer)
	_layer.set_modal_open(true)
	_layer.bind(_bs)


func _entity(faction: Faction) -> Entity:
	var e := Entity.new()
	e.faction = faction
	e.stat_board = TestBoards.flat_entity_board()
	_graph.entities_container.add_child(e)
	return e


func _set_stat(node: SkillNode, id: StringName, value: float) -> void:
	var m := StatModifier.new()
	m.stat_id = id
	m.operation = StatModifier.Operation.SET
	m.value = value
	node.add_local_modifier(m)


func _volley() -> RangedAttackPlan:
	var plan := _bs.new_plan(BattleSystem.AttackMode.RANGED, _attacker) as RangedAttackPlan
	plan.set_target(_target)
	plan.ammo = [{"type": _ARROW, "count": 3}]
	return plan


## One Heat addon and a 3-point Lightning reach.
func _swing() -> MeleeAttackPlan:
	var plan := _bs.new_plan(BattleSystem.AttackMode.MELEE, _attacker) as MeleeAttackPlan
	plan.set_pivot(_mid)
	plan.toggle_member(_leaves[0])
	assert_true(plan.apply_temp_upgrade(_leaves[0], _HEAT), "fixture: Heat is placed")
	assert_true(plan.set_reach(&"lightning", 3), "fixture: the reach is set")
	return plan


## A 2-point Ice shape and a 3-point Fire ride.
func _cast() -> MagicAttackPlan:
	var plan := _bs.new_plan(BattleSystem.AttackMode.MAGIC, _attacker) as MagicAttackPlan
	plan.spell = TestSpells.LIGHTNING_BOLT
	plan.set_target(_target)
	plan.set_shape(&"ice", 2)
	plan.set_ride(&"fire", 3)
	return plan


## One scout arrow at the hostile target.
func _scout() -> ScoutShotPlan:
	_attacker.stat_board.arrows.add(_SCOUT, 2)
	var plan := BattleSystem.mint_scout_plan(_attacker, null) as ScoutShotPlan
	plan.set_target(_target)
	plan.ammo = [{"type": _SCOUT, "count": 1}]
	return plan


func _callouts() -> Array[String]:
	var out: Array[String] = []
	for req: AnnouncementRequest in _layer._queue_by_kind[AnnouncementRequest.Kind.CALLOUT]:
		out.append(req.main_text)
	return out


func _held() -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for id in _ELEMENTS:
		out[id] = ElementPool.held(_attacker, id)
	return out


func _paid(before: Dictionary[StringName, int]) -> Dictionary[StringName, int]:
	var after := _held()
	var out: Dictionary[StringName, int] = {}
	for id in _ELEMENTS:
		if before[id] != after[id]:
			out[id] = before[id] - after[id]
	return out


## Launch [param plan]; its one callout reads [param text].
func _assert_launch_reads(plan: AttackPlan, text: String) -> void:
	assert_eq(plan.validate(), [] as Array[String], "fixture: the plan is valid")
	await _bs.launch_attack(plan)
	await get_tree().process_frame
	assert_eq(_callouts(), [text] as Array[String])


## Launch [param plan] as a peer does, from the decoded command alone: its one
## callout reads [param text] and its pools drop by [param bill].
func _assert_replay_reads(plan: AttackPlan, text: String,
		bill: Dictionary[StringName, int]) -> void:
	var cmd := _bs.build_launch_command(plan)
	assert_not_null(cmd, "fixture: the plan builds a command")
	if cmd == null:
		return
	assert_true(_bs.prepare_launch_command(cmd), "fixture: the authority computes a record")
	plan.reset()
	var before := _held()
	var replay := LaunchAttackCommand.from_dict(cmd.to_dict())
	assert_false(replay.computed_here, "sanity: the wire copy is a replay")
	var applied: bool = await _bs.apply_launch_command(replay)
	await get_tree().process_frame
	assert_true(applied, "sanity: the replay applies")
	assert_eq(_callouts(), [text] as Array[String])
	assert_eq(_paid(before), bill, "and the peer's pools paid what it reads")


# The pure text -----------------------------------------------------------------

func test_the_bill_reads_in_roster_order_whatever_its_own() -> void:
	var roster := ElementRoster.shared()
	var forward: Dictionary[StringName, int] = {&"fire": 4, &"lightning": 3}
	var backward: Dictionary[StringName, int] = {&"lightning": 3, &"fire": 4}
	assert_eq(AnnouncementLayer.bill_text(forward, roster, " · "), "FIRE 4 · LIGHTNING 3")
	assert_eq(AnnouncementLayer.bill_text(backward, roster, " · "), "FIRE 4 · LIGHTNING 3")


func test_an_empty_bill_reads_empty() -> void:
	assert_eq(AnnouncementLayer.bill_text({}, ElementRoster.shared(), " · "), "")


func test_an_id_the_roster_does_not_know_is_skipped() -> void:
	var bill: Dictionary[StringName, int] = {&"nope": 2, &"ice": 1}
	assert_eq(AnnouncementLayer.bill_text(bill, ElementRoster.shared(), " · "), "ICE 1")


# Through BattleSystem ----------------------------------------------------------

func test_a_swing_names_its_addon_and_its_reach() -> void:
	await _assert_launch_reads(_swing(), "MELEE · FIRE 1 · LIGHTNING 3")


func test_a_cast_names_its_shape_and_its_ride_after_the_spell() -> void:
	await _assert_launch_reads(_cast(), "LIGHTNING BOLT · FIRE 3 · ICE 2")


func test_a_launch_with_no_element_reads_the_bare_word() -> void:
	await _assert_launch_reads(_volley(), "RANGED")


## A Scout launch shares the volley's mode and is not a volley.
func test_a_scout_launch_reads_scout() -> void:
	await _assert_launch_reads(_scout(), "SCOUT")


func test_a_replayed_scout_launch_reads_the_same() -> void:
	await _assert_replay_reads(_scout(), "SCOUT", {})


func test_the_knob_off_restores_the_bare_word() -> void:
	_layer.announce_element_bill = false
	var plan := _volley()
	plan.set_stacks(&"fire", 4)
	await _assert_launch_reads(plan, "RANGED")


func test_a_replayed_volley_reads_the_same() -> void:
	var plan := _volley()
	plan.set_stacks(&"fire", 4)
	await _assert_replay_reads(plan, "RANGED · FIRE 4", {&"fire": 4})


func test_a_replayed_swing_reads_the_same() -> void:
	await _assert_replay_reads(_swing(), "MELEE · FIRE 1 · LIGHTNING 3",
			{&"fire": 1, &"lightning": 3})


func test_a_replayed_cast_reads_the_same() -> void:
	await _assert_replay_reads(_cast(), "LIGHTNING BOLT · FIRE 3 · ICE 2",
			{&"fire": 3, &"ice": 2})


## A wish larger than the pool is trimmed to it; the callout names the trimmed
## points, the ones that left the pool, though it is empty by then.
func test_a_trimmed_volley_reads_what_the_pools_paid() -> void:
	TestPools.hold_all(self, _attacker, 4, 5, 2)
	var wish := ElementFields.new()
	wish.set_ride(&"lightning", 9)
	var fields := ArmedStack.clamp_fields(_attacker, wish)
	var plan := _volley()
	plan.set_stacks(fields.ride_element, fields.ride_points)
	var before := _held()
	await _assert_launch_reads(plan, "RANGED · LIGHTNING 2")
	assert_eq(_paid(before), {&"lightning": 2} as Dictionary[StringName, int])
