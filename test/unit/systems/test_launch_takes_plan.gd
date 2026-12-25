extends GutTest

## "Launch takes the plan": the AI launches a plan it built itself, a mirror
## replays a plan it decoded, and neither touches the local seat's
## [ArmedStack] unless the launch is that seat's own: its attack level holds
## the seated human's plan-in-progress and nobody else's, and a client's own
## launch, which comes back decoded, re-mints it as the host's does.
## See [method BattleSystem.launch_attack].

const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _CATALOG := preload("res://attack/melee/temp_upgrade_catalog.tres")
const _ArmingCtl := preload("res://test/support/arming_ctl.gd")

var _world: TestWorld
var _graph: Graph
var _alloc: AllocationSystem
var _tm: TurnManager
var _applier: CommandApplier
var _bs: BattleSystem
var _preview: MeleePreview
var _player: Entity
var _enemy: Entity
var _hostile: Entity
var _ai: AIController
## The seated human: [member _player]'s controller and its armed stack.
var _ctl: PlayerInputController
var _nodes: Array[SkillNode]
## Every plan the seat's stack announced while a test watched it.
var _slot_writes: Array = []


func _make_entity(ent_name: String, faction: Faction = null) -> Entity:
	var e := Entity.new()
	e.name = ent_name
	e.display_name = ent_name
	e.stat_board = TestBoards.flat_entity_board()
	e.stat_board.arrows.add(AmmoTypeRoster.BASE_ID, 40)
	e.stat_board.get_stat(&"crit_chance").base_value = 0.0
	e.stat_board.blade_size.base_value = 3.0
	if faction != null:
		e.faction = faction
	return e


func before_each() -> void:
	_slot_writes = []
	_world = TestWorld.create(self)
	_graph = _world.graph
	_nodes = []
	for i in 3:
		_nodes.append(_world.add_node(StringName("N%d" % i)))
	_world.link(_nodes[0], _nodes[1])

	_alloc = TestWorld.around(_graph).allocator()
	_tm = autofree(TurnManager.new())
	add_child(_tm)

	_preview = MeleePreview.new()
	add_child_autofree(_preview)

	_bs = autofree(BattleSystem.new())
	FastPresentation.on_battle_system(_bs)
	_bs.temp_upgrade_catalog = _CATALOG
	_bs.spell_catalog = TestSpells.CATALOG
	_bs.turn_manager = _tm
	_bs.allocation_system = _alloc
	_bs.graph = _graph
	AttackPresenter.ensure_on(_bs).melee_preview = _preview
	_preview.battle_system = _bs
	_bs.instant_mutation = true
	add_child(_bs)
	_preview._ready()

	_applier = CommandApplier.new()
	_applier.graph = _graph
	_applier.allocation_system = _alloc
	_applier.battle_system = _bs
	_applier.turn_manager = _tm
	add_child_autofree(_applier)
	_bs.command_applier = _applier

	_player = _make_entity("Player")
	_graph.entities_container.add_child(_player)
	_player.add_child(PlayerController.new())
	# The AI is driven by hand through `_execute_candidate`; it is not the
	# entity's child, so starting its turn races no `take_turn`.
	_enemy = _make_entity("Enemy")
	_graph.entities_container.add_child(_enemy)
	_ai = AIController.new()
	_ai.turn_delay = 0.0
	_ai.command_applier = _applier
	_ai.battle_system = _bs
	add_child_autofree(_ai)
	# Wired after `_ready`, so it never subscribes to `turn_began`.
	_ai.entity = _enemy
	_hostile = _make_entity("Hostile", _PLAYER_FACTION)
	_graph.entities_container.add_child(_hostile)

	await get_tree().process_frame
	_alloc.force_allocate(_enemy, _nodes[0])
	_enemy.core_location = _nodes[0]
	_alloc.force_allocate(_enemy, _nodes[1])
	_alloc.force_allocate(_hostile, _nodes[2])
	_hostile.core_location = _nodes[2]
	_nodes[0].global_position = Vector2.ZERO
	_nodes[1].global_position = Vector2(100.0, 0.0)
	_nodes[2].global_position = Vector2(300.0, 0.0)
	_ctl = _ArmingCtl.make(self, _graph, _alloc, _bs, _tm, _player)
	_tm.start_turn(_enemy)


func _melee_candidate(cw: bool) -> AiCombatScorer.ScoredCandidate:
	var c := AiCombatScorer.ScoredCandidate.new()
	c.mode = BattleSystem.AttackMode.MELEE
	c.source_node = _nodes[0]
	var members: Array[SkillNode] = [_nodes[1]]
	c.blade_nodes = members
	c.swing_cw = cw
	return c


## Drive one AI swing, then let the swing's own coroutine chain unwind — the
## test must not end (and autofree the fixture) inside the preview's emit.
func _launch(candidate: AiCombatScorer.ScoredCandidate) -> bool:
	var launched: bool = await _ai._execute_candidate(candidate)
	await get_tree().process_frame
	return launched


## Move the cursor with no listener hearing it: arrangement only. The seat's
## controller clears a plan the cursor leaves, and these tests need one standing
## that a launch by somebody else must not touch.
func _move_cursor_silently(entity: Entity) -> void:
	_tm.set_block_signals(true)
	_tm.adopt_turn(entity, _tm.turns_taken)
	_tm.set_block_signals(false)


## A plan the seated human has armed and is still building. The turn cursor is
## adopted (silently) for the arm only: a level mints no plan off its turn.
func _arm_human_plan() -> AttackPlan:
	var current := _tm.current_entity
	_move_cursor_silently(_player)
	_ctl.arm_attack(BattleSystem.AttackMode.RANGED)
	_move_cursor_silently(current)
	var plan := _ctl.armed_stack.attack_plan()
	assert_not_null(plan, "fixture: the human's ranged plan arms")
	return plan


func _watch_slot() -> void:
	_ctl.armed_stack.attack_plan_changed.connect(func(p: AttackPlan) -> void:
		_slot_writes.append(p))


# (a) ------------------------------------------------------------------------

func test_ai_launch_leaves_an_empty_slot_empty() -> void:
	_watch_slot()
	var launched: bool = await _launch(_melee_candidate(true))
	assert_true(launched, "sanity: the melee candidate launches")
	assert_null(_ctl.armed_stack.attack_plan(), "the AI never parks its plan on the seat")
	assert_eq(_slot_writes.size(), 0, "the seat was never written during the AI's swing")


func test_ai_launch_leaves_the_humans_armed_plan_armed() -> void:
	var human := _arm_human_plan()
	_watch_slot()
	var launched: bool = await _launch(_melee_candidate(true))
	assert_true(launched, "sanity: the melee candidate launches")
	assert_eq(_ctl.armed_stack.attack_plan(), human, "the human's armed plan survives the AI's swing")
	assert_eq(_slot_writes.size(), 0, "the seat was never written during the AI's swing")


# (b) ------------------------------------------------------------------------

func test_mirror_replay_leaves_the_slot_untouched() -> void:
	var authored := MeleeAttackPlan.new()
	authored.attacker = _enemy
	authored.source = _nodes[0]
	authored.blade_nodes = [_nodes[1]] as Array[SkillNode]
	var cmd := _bs.build_launch_command(authored)
	assert_not_null(cmd, "sanity: the authored plan builds a command")
	assert_true(_bs.prepare_launch_command(cmd), "sanity: the authority computes a record")
	var replay := LaunchAttackCommand.from_dict(cmd.to_dict())
	assert_false(replay.computed_here, "sanity: the wire copy is a replay")
	var human := _arm_human_plan()
	_watch_slot()
	var applied: bool = await _bs.apply_launch_command(replay)
	await get_tree().process_frame
	assert_true(applied, "sanity: the replay applies")
	assert_eq(_ctl.armed_stack.attack_plan(), human, "a replay never writes the seat")
	assert_eq(_slot_writes.size(), 0, "the seat was never written during the replay")


## A client's own swing flies as a copy rebuilt from the wire, which adopts the
## armed plan's temp addons: disarming mid-swing must leave both standing until
## the release.
func test_popping_the_level_mid_swing_leaves_the_flying_copy_its_addons() -> void:
	_alloc.force_allocate(_player, _nodes[2])
	var member := _world.add_node(&"N3")
	_world.link(_nodes[2], member)
	await get_tree().process_frame
	_alloc.force_allocate(_player, member)
	_tm.adopt_turn(_player, _tm.turns_taken)
	_ctl.arm_attack(BattleSystem.AttackMode.MELEE)
	var armed := _ctl.armed_stack.attack_plan() as MeleeAttackPlan
	armed.set_pivot(_nodes[2])
	armed.toggle_member(member)
	var before := member.get_addons().size()
	assert_true(armed.apply_temp_upgrade(member,
			preload("res://skill_node/addons/defs/clamp_addon.tscn")), "fixture: upgrade staged")
	var cmd := _bs.build_launch_command(armed)
	assert_not_null(cmd, "fixture: the armed plan builds a command")
	assert_true(_bs.prepare_launch_command(cmd), "fixture: the authority computes a record")
	var seen: Array = []
	_bs.attack_committed.connect(func(_o: AttackOutcome, _e: Entity) -> void:
		_ctl.armed_stack.cancel_attack()
		seen.append([_bs.in_flight_plan != armed, _ctl.armed_stack.attack_plan(),
				member.get_addons().size(), armed.source]))
	await _bs.apply_launch_command(LaunchAttackCommand.from_dict(cmd.to_dict()))
	await get_tree().process_frame
	assert_eq(seen.size(), 1, "fixture: one commit")
	if seen.is_empty():
		return
	assert_true(seen[0][0], "fixture: the flying plan is a rebuilt copy")
	assert_null(seen[0][1], "the level is popped")
	assert_eq(seen[0][2], before + 1, "the flying copy keeps the adopted addon")
	assert_eq(seen[0][3], _nodes[2], "the armed plan is not reset mid-swing")
	assert_null(armed.source, "the release resets it")
	assert_eq(member.get_addons().size(), before, "and the addon goes with it")


# (c) ------------------------------------------------------------------------

func _confirmed_swing_cw(candidate_cw: bool, sticky_cw: bool) -> Array:
	_ctl.armed_stack.memory_for(_ctl.player).melee.next_swing_cw = sticky_cw
	var seen: Array = []
	_applier.command_confirmed.connect(func(c: Command) -> void:
		if c is LaunchAttackCommand:
			seen.append(bool((c as LaunchAttackCommand).plan.get("swing_cw", not candidate_cw))))
	await _launch(_melee_candidate(candidate_cw))
	return seen


func test_ai_swings_the_candidates_direction_cw_against_a_ccw_sticky() -> void:
	var seen := await _confirmed_swing_cw(true, false)
	assert_eq(seen, [true], "the AI swings what was scored, not the human's toggle")


func test_ai_swings_the_candidates_direction_ccw_against_a_cw_sticky() -> void:
	var seen := await _confirmed_swing_cw(false, true)
	assert_eq(seen, [false], "the AI swings what was scored, not the human's toggle")


# (d) ------------------------------------------------------------------------

func test_presenter_is_live_during_an_ai_melee_launch() -> void:
	var presenters: Array = []
	_bs.attack_committed.connect(func(_o: AttackOutcome, _e: Entity) -> void:
		presenters.append(_bs.presenter()))
	await _launch(_melee_candidate(true))
	assert_eq(presenters.size(), 1, "sanity: one commit")
	assert_eq(presenters[0], _preview, "the melee presenter answers for the AI's in-flight plan")


# Replay-time readers ---------------------------------------------------------

## The attacker's highlights paint for the swing in flight — an AI's or a
## mirror's plan never sits in the slot — and hand back to the human's armed
## plan at release.
func test_highlights_follow_the_in_flight_plan_then_the_slot() -> void:
	var human := _arm_human_plan()
	var hc := HighlightController.new()
	hc.battle_system = _bs
	hc.armed_stack = autofree(preload("res://test/support/stub_arm.gd").stack_holding(human))
	add_child_autofree(hc)
	assert_eq(hc.provider, human, "sanity: the armed plan paints before the swing")
	var during: Array = []
	_bs.attack_committed.connect(func(_o: AttackOutcome, _e: Entity) -> void:
		during.append(hc.provider))
	await _launch(_melee_candidate(true))
	assert_eq(during.size(), 1, "sanity: one commit")
	assert_true(during[0] is MeleeAttackPlan and during[0] != human,
			"the AI's in-flight plan paints during its swing")
	assert_eq(hc.provider, human, "the human's armed plan paints again after release")


## Two more nodes of the hostile's, one volley taken by each: `seen` in the
## sight of a node the seated human now holds, `dark` far outside it. Both are
## in reach of a Scout shot from N1. Returns them with the seat's fog, and with
## a highlight controller reading that seat.
func _fogged_seat() -> Dictionary:
	var seen := _world.add_node(&"Seen", Vector2(300.0, 60.0))
	var dark := _world.add_node(&"Dark", Vector2(100.0, -600.0))
	var post := _world.add_node(&"Post", Vector2(300.0, 120.0))
	_alloc.force_allocate(_hostile, seen)
	_alloc.force_allocate(_hostile, dark)
	_alloc.force_allocate(_player, post)
	_player.core_location = post
	_player.stat_board.vision_range.base_value = 200.0
	var taken: Dictionary[SkillNode, int] = {seen: 1, dark: 1}
	_enemy.restore_volleys_by_target(taken)
	var vision := VisionSystem.new()
	vision.graph = _graph
	vision.allocation_system = _alloc
	vision.viewers = [_player]
	add_child_autofree(vision)
	await get_tree().physics_frame
	await get_tree().physics_frame
	vision._recompute()
	assert_true(vision.is_visible(seen), "fixture: the seat sees `seen`")
	assert_false(vision.is_visible(dark) or vision.is_sensed(dark), "fixture: `dark` is dark")
	_ctl.vision_system = vision
	var hc := HighlightController.new()
	hc.battle_system = _bs
	hc.armed_stack = _ctl.armed_stack
	hc.input_ctl = _ctl
	add_child_autofree(hc)
	return {"seen": seen, "dark": dark, "vision": vision, "hc": hc}


## Launch [param plan] and read what the highlights say of the two nodes while
## it flies: `[role of seen, marks on seen, role of dark, marks on dark, the plan's fog]`.
func _read_in_flight(seat: Dictionary, plan: AttackPlan) -> Array:
	var read: Array = []
	_bs.attack_committed.connect(func(_o: AttackOutcome, _e: Entity) -> void:
		var shown: HighlightProvider = seat.hc.provider
		assert_eq(shown, plan, "sanity: the launch in flight paints")
		read.append_array([shown.get_node_role(seat.seen), shown.get_node_marks(seat.seen),
				shown.get_node_role(seat.dark), shown.get_node_marks(seat.dark),
				(shown as AttackPlan).viewer_vision]), CONNECT_ONE_SHOT)
	await _launch_plan(plan)
	assert_eq(read.size(), 5, "sanity: the plan launched: %s" % str(plan.validate()))
	return read


func _volley_at_the_hostile(plan: RangedAttackPlan, type: StringName) -> RangedAttackPlan:
	plan.set_target(_nodes[2])
	plan.ammo.append({"type": type, "count": 1})
	return plan


## An AI's volley and one decoded off the wire carry no fog of their own.
func test_a_volley_in_flight_marks_nothing_the_seat_cannot_see() -> void:
	var seat: Dictionary = await _fogged_seat()
	var plan := _volley_at_the_hostile(
			_bs.new_plan(BattleSystem.AttackMode.RANGED, _enemy) as RangedAttackPlan, AmmoTypeRoster.BASE_ID)
	assert_null(plan.viewer_vision, "fixture: the AI's plan is minted without fog")
	var read: Array = await _read_in_flight(seat, plan)
	assert_ne(read[0], HighlightProvider.HighlightRole.NONE, "a seen hostile keeps its role")
	assert_ne(read[1], Vector2i.ZERO, "and its volley marks")
	assert_eq(read[2], HighlightProvider.HighlightRole.NONE, "a dark one has no role")
	assert_eq(read[3], Vector2i.ZERO, "and no marks")


func test_a_scout_action_in_flight_marks_nothing_the_seat_cannot_see() -> void:
	var seat: Dictionary = await _fogged_seat()
	_enemy.stat_board.arrows.add(&"scout", 2)
	var plan := _volley_at_the_hostile(BattleSystem.mint_scout_plan(_enemy, null), &"scout")
	var read: Array = await _read_in_flight(seat, plan)
	assert_eq(read[0], HighlightProvider.HighlightRole.IN_RANGE, "a seen node in reach keeps its role")
	assert_eq(read[2], HighlightProvider.HighlightRole.NONE, "a dark one in reach has none")


func test_a_plan_minted_under_a_fog_keeps_it_in_flight() -> void:
	var seat: Dictionary = await _fogged_seat()
	var own: VisionSystem = autofree(VisionSystem.new())
	var plan := _volley_at_the_hostile(
			_bs.new_plan(BattleSystem.AttackMode.RANGED, _enemy) as RangedAttackPlan, AmmoTypeRoster.BASE_ID)
	plan.viewer_vision = own
	var read: Array = await _read_in_flight(seat, plan)
	assert_eq(read[4], own)


# The element bill ------------------------------------------------------------

const _ELEMENTS: Array[StringName] = [&"fire", &"ice", &"lightning"]


func _held() -> Array[int]:
	var out: Array[int] = []
	for element in _ELEMENTS:
		out.append(ElementPool.held(_enemy, element))
	return out


func _set_count(element: StringName, count: float) -> void:
	_enemy.stat_board.facet(element, StatDef.Role.COUNT).base_value = count


## A Spark the AI caster throws at the hostile's node, which this links into
## reach: the swing tests above share the board and want it unlinked.
func _spark() -> MagicAttackPlan:
	_world.link(_nodes[1], _nodes[2])
	var plan := _bs.new_plan(BattleSystem.AttackMode.MAGIC, _enemy) as MagicAttackPlan
	plan.set_spell(TestSpells.SPARK)
	plan.set_target(_nodes[2])
	assert_true(plan.is_valid(), "fixture: the cast is valid: %s" % str(plan.validate()))
	return plan


## Launch [param plan] as the authority and return whether it went: a launch
## spends its AP, a refusal spends nothing.
func _launch_plan(plan: AttackPlan) -> bool:
	var ap := _enemy.stat_board.action_points
	var before := ap.available()
	await _bs.launch_attack(plan)
	await get_tree().process_frame
	return ap.available() == before - plan.ap_cost() and not _bs.is_launching


func test_a_cast_pays_its_forged_shape_from_the_pool_whatever_the_count() -> void:
	_set_count(&"lightning", 1.0)
	TestPools.hold_all(self, _enemy, 0, 0, 6)
	var plan := _spark()
	plan.set_shape(&"lightning", 6)
	assert_true(await _launch_plan(plan), "6 held pays a 6-point shape at count 1")
	assert_eq(_held(), [0, 0, 0], "and the launch empties the Lightning pool")


func test_a_cast_the_pool_cannot_pay_is_refused_and_spends_nothing() -> void:
	_set_count(&"lightning", 1.0)
	TestPools.hold_all(self, _enemy, 0, 0, 5)
	var plan := _spark()
	plan.set_shape(&"lightning", 6)
	assert_false(await _launch_plan(plan), "5 held cannot pay a 6-point shape")
	assert_eq(_held(), [0, 0, 5], "a refused launch takes nothing from the pool")


func test_a_shape_and_a_ride_of_one_element_are_paid_from_that_pool_alone() -> void:
	TestPools.hold_all(self, _enemy, 5, 4, 2)
	var plan := _spark()
	plan.set_shape(&"fire", 2)
	plan.set_ride(&"fire", 1)
	assert_true(await _launch_plan(plan), "sanity: the cast launches")
	assert_eq(_held(), [2, 4, 2], "3 from the Fire pool, the other two untouched")


## The replay half alone, on a plan rebuilt from the command's dictionary: a
## mirror's pools end where the authority's do (the test above).
func test_a_replayed_cast_pays_the_same_bill() -> void:
	TestPools.hold_all(self, _enemy, 5, 4, 2)
	var plan := _spark()
	plan.set_shape(&"fire", 2)
	plan.set_ride(&"fire", 1)
	var cmd := _bs.build_launch_command(plan)
	assert_not_null(cmd, "sanity: the cast builds a command")
	assert_true(_bs.prepare_launch_command(cmd), "sanity: the authority computes a record")
	assert_eq(_held(), [5, 4, 2], "computing the record spends nothing")
	var replay := LaunchAttackCommand.from_dict(cmd.to_dict())
	assert_false(replay.computed_here, "sanity: the wire copy is a replay")
	var applied: bool = await _bs.apply_launch_command(replay)
	await get_tree().process_frame
	assert_true(applied, "sanity: the replay applies")
	assert_eq(_held(), [2, 4, 2], "the replay pays what the authority's launch pays")


func test_arming_editing_and_cancelling_a_cast_never_touch_a_pool() -> void:
	TestPools.hold_all(self, _enemy, 5, 4, 2)
	var plan := _spark()
	plan.set_shape(&"fire", 2)
	plan.set_ride(&"ice", 3)
	plan.set_shape(&"lightning", 1)
	plan.set_ride(&"", 0)
	assert_eq(plan.element_bill(), {&"lightning": 1} as Dictionary[StringName, int],
			"sanity: the plan holds a bill")
	plan.reset()
	assert_eq(_held(), [5, 4, 2], "a plan that never launches spends nothing")


func test_a_melee_swing_without_elements_bills_no_pool() -> void:
	TestPools.hold_all(self, _enemy, 5, 4, 2)
	_ai.ai_tier = AIController.Tier.BRAWLER  # below the tier that loads a swing off the pools
	var launched: bool = await _launch(_melee_candidate(true))
	assert_true(launched, "the swing is affordable as before")
	assert_eq(_held(), [5, 4, 2], "and no pool pays for it")


func test_a_ranged_volley_without_elements_bills_no_pool() -> void:
	TestPools.hold_all(self, _enemy, 5, 4, 2)
	_world.link(_nodes[1], _nodes[2])
	var plan := _bs.new_plan(BattleSystem.AttackMode.RANGED, _enemy) as RangedAttackPlan
	plan.set_target(_nodes[2])
	assert_true(plan.is_valid(), "fixture: the volley is valid: %s" % str(plan.validate()))
	assert_eq(plan.element_bill().size(), 0, "a volley carries no bill")
	var before := _enemy.volleys_at(_nodes[2])
	await _bs.launch_attack(plan)
	await get_tree().process_frame
	assert_eq(_enemy.volleys_at(_nodes[2]), before + 1, "the volley is affordable as before")
	assert_eq(_held(), [5, 4, 2], "and no pool pays for it")


# A client's own launch -------------------------------------------------------

## A second seat, whose human plays the caster on turn: the client whose launch
## comes back from the host as a decoded command.
func _seat_the_caster() -> PlayerInputController:
	return _ArmingCtl.make(self, _graph, _alloc, _bs, _tm, _enemy)


## Arm [param ctl]'s magic level on a Spark at the hostile's node.
func _arm_spark(ctl: PlayerInputController) -> MagicAttackPlan:
	if _graph.edge_between(_nodes[1], _nodes[2]) == null:
		_world.link(_nodes[1], _nodes[2])
	ctl.armed_stack.select_spell(ctl.player, TestSpells.SPARK)
	assert_true(ctl.arm_attack(BattleSystem.AttackMode.MAGIC), "fixture: magic arms")
	var level := ctl.armed_stack.find(MagicMode) as MagicMode
	assert_true(level.handle_left_click(_nodes[2]), "fixture: the click is taken")
	var plan := level.plan() as MagicAttackPlan
	assert_eq(plan.target, _nodes[2], "fixture: the armed cast is aimed")
	return plan


## Launch [param plan] the way a client sees its own launch land: resolved
## elsewhere, applied here from the wire dictionary. Settles the deferred re-arm.
func _land_from_the_wire(plan: AttackPlan) -> void:
	var cmd := _bs.build_launch_command(plan)
	assert_not_null(cmd, "sanity: the plan builds a command: %s" % str(plan.validate()))
	assert_true(_bs.prepare_launch_command(cmd), "sanity: the authority computes a record")
	var replay := LaunchAttackCommand.from_dict(cmd.to_dict())
	assert_false(replay.computed_here, "sanity: the wire copy is a replay")
	var applied: bool = await _bs.apply_launch_command(replay)
	await get_tree().process_frame
	assert_true(applied, "sanity: the replay applies")


func test_a_clients_own_cast_re_mints_its_plan_and_re_fits_it_to_the_paid_pool() -> void:
	TestPools.hold_all(self, _enemy, 5, 0, 0)
	var ctl := _seat_the_caster()
	var plan := _arm_spark(ctl)
	var before := plan.infusion.fields_to_dict()
	plan.set_shape(&"fire", 3)
	ctl.armed_stack.remember_fields(plan, before)
	await _land_from_the_wire(plan)
	assert_eq(_held(), [2, 0, 0], "sanity: the replay paid the shape")
	var fresh := ctl.armed_stack.attack_plan() as MagicAttackPlan
	assert_not_null(fresh, "the arm stays up")
	assert_ne(fresh, plan, "with a freshly minted plan")
	assert_null(plan.target, "the launched plan is reset")
	assert_null(fresh.target, "the fresh plan is untargeted")
	assert_eq(fresh.infusion.fields.shape_element, &"fire", "the wished shape stays")
	assert_eq(fresh.infusion.fields.shape_points, 2, "cut to what the launch left in the pool")


func test_a_clients_own_swing_frees_its_temps_and_keeps_its_reform_slot() -> void:
	var ctl := _seat_the_caster()
	assert_true(ctl.arm_attack(BattleSystem.AttackMode.MELEE), "fixture: melee arms")
	var plan := ctl.armed_stack.attack_plan() as MeleeAttackPlan
	var level := ctl.armed_stack.find(MeleeMode) as MeleeMode
	level.handle_left_click(_nodes[0])
	ctl.armed_stack.top().handle_left_click(_nodes[1])
	assert_eq(plan.blade_nodes, [_nodes[1]] as Array[SkillNode], "fixture: the blade is picked")
	var kinds := plan.placeable_temp_kinds(_nodes[1], _CATALOG.offered())
	assert_gt(kinds.size(), 0, "fixture: a temp upgrade fits the blade")
	if kinds.is_empty():
		return
	assert_true(plan.apply_temp_upgrade(_nodes[1], kinds[0]), "fixture: the temp attaches")
	await _land_from_the_wire(plan)
	var fresh := ctl.armed_stack.attack_plan() as MeleeAttackPlan
	assert_not_null(fresh, "the arm stays up")
	assert_ne(fresh, plan, "with a freshly minted plan")
	assert_null(plan.source, "the launched plan is reset")
	for node in [_nodes[0], _nodes[1]] as Array[SkillNode]:
		for addon in node.get_addons():
			assert_false(addon.is_temporary, "no temp upgrade outlives the swing")
	assert_false(ctl.armed_stack.memory_for(_enemy).melee.reform_slot.is_empty(),
			"the swung blade was captured before the reset")


func test_another_seats_cast_leaves_this_seats_cast_armed() -> void:
	var ctl := _seat_the_caster()
	var mine := _arm_spark(ctl)
	# Same mode, another attacker: the caster's cast, seen from the seat that
	# plays the third entity.
	_move_cursor_silently(_player)
	_ctl.armed_stack.select_spell(_player, TestSpells.SPARK)
	assert_true(_ctl.arm_attack(BattleSystem.AttackMode.MAGIC), "fixture: magic arms")
	var theirs := _ctl.armed_stack.attack_plan()
	assert_true(theirs is MagicAttackPlan, "fixture: a second magic plan stands")
	await _land_from_the_wire(mine)
	assert_eq(_ctl.armed_stack.attack_plan(), theirs, "another seat's launch re-mints nothing here")


func test_a_cast_the_pool_cannot_pay_is_invalid() -> void:
	TestPools.hold_all(self, _enemy, 2, 0, 0)
	var plan := _spark()
	plan.set_shape(&"fire", 2)
	assert_true(plan.is_valid(), "2 held pays 2: %s" % str(plan.validate()))
	plan.set_ride(&"fire", 1)
	assert_eq(plan.element_bill(), {&"fire": 3} as Dictionary[StringName, int], "sanity: the bill")
	assert_eq(plan.validate().size(), 1, "one refusal for the one short pool")
	assert_string_contains(str(plan.validate()), "Not enough fire points (2 < 3)")
