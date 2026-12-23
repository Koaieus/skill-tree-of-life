extends GutTest

## The volley cap is per target: an entity may launch at most
## `volleys_per_target` volleys at ONE node in one of its turns. A volley
## counts once, against the node it was aimed at and against nothing else;
## the count is noted by the launch commit, on every machine, and cleared when
## the entity's next turn begins.
##
## Fixture: [VolleyBoardFixture] under a real [BattleSystem]. The target and
## its hostile cluster are sturdy, so no volley here kills what it lands on.
## No test names the authored cap: each reads it back and counts from it.

const _ARROW := AmmoTypeRoster.BASE_ID
const _BLINDNESS := &"blindness"
const _STOCK := 8

var _f: VolleyBoardFixture
var _bs: BattleSystem
var _attacker: Entity
var _target: SkillNode


func before_each() -> void:
	_f = await VolleyBoardFixture.build(self)
	_attacker = _f.attacker
	_target = _f.target
	for n in [_target, _f.cluster[0], _f.cluster[1]]:
		VolleyBoardFixture.set_stat(n, &"node_health", 1000.0)
	var quiver: Quiver = _attacker.stat_board.arrows
	assert_eq(quiver.add(_ARROW, _STOCK), _STOCK, "fixture: the quiver holds the arrows")

	var tm := TurnManager.new()
	add_child_autofree(tm)
	tm.start_turn(_attacker)
	_bs = BattleSystem.new()
	_bs.turn_manager = tm
	_bs.allocation_system = _f.alloc
	_bs.graph = _f.graph
	# The ledger is what is asserted, never playback: land each launch at once.
	_bs.instant_mutation = true
	add_child_autofree(_bs)


## The cap as the board reads now, with the two preconditions every test here
## counts from: it grants a volley, and the fixture stocks one past it.
func _limit() -> int:
	var limit := int(_attacker.stat_board.volleys_per_target.value)
	assert_gt(limit, 0, "precondition: the board grants volleys at a target")
	assert_lt(limit + 1, _STOCK, "fixture: arrows for every volley of the test")
	return limit


func _plan(target: SkillNode, type: StringName = _ARROW) -> RangedAttackPlan:
	var plan := _bs.new_plan(BattleSystem.AttackMode.RANGED, _attacker) as RangedAttackPlan
	plan.set_target(target)
	plan.ammo = [{"type": type, "count": 1}]
	return plan


## One one-arrow volley at [param target] through the real launch path.
func _launch(target: SkillNode, type: StringName = _ARROW) -> void:
	var plan := _plan(target, type)
	assert_true(plan.is_valid(), "the volley launches: %s" % str(plan.validate()))
	await _bs.launch_attack(plan)


# ── The cap ─────────────────────────────────────────────────────────────────

func test_a_spent_target_refuses_one_more_volley_while_another_target_validates() -> void:
	var limit := _limit()
	for i in limit:
		await _launch(_target)
	assert_eq(_attacker.volleys_at(_target), limit, "every volley counted at the node it was aimed at")
	assert_eq(_attacker.volleys_at(_f.cluster[0]), 0, "a node never aimed at has no count")
	assert_has(_plan(_target).validate(), RangedAttackPlan.ERR_TARGET_VOLLEY_LIMIT,
			"one more at the spent target is refused")
	assert_eq(_plan(_f.cluster[0]).validate(), [] as Array[String],
			"another hostile in reach, with shots and arrows left, still validates")


func test_a_replayed_volley_counts_once_at_its_target() -> void:
	var command := _bs.build_launch_command(_plan(_target))
	assert_not_null(command, "sanity: the plan builds a command")
	assert_true(_bs.prepare_launch_command(command), "sanity: the authority computes a record")
	assert_eq(_attacker.volleys_at(_target), 0, "resolving notes nothing: the count is the commit's")
	var replay := LaunchAttackCommand.from_dict(command.to_dict())
	assert_false(replay.computed_here, "sanity: the wire copy is a replay")
	var applied: bool = await _bs.apply_launch_command(replay)
	assert_true(applied, "sanity: the replay applies")
	assert_eq(_attacker.volleys_at(_target), 1, "a peer notes the volley from the record it replays")


func test_a_modifier_on_the_board_raises_the_cap() -> void:
	var limit := _limit()
	var more := StatModifier.new()
	more.stat_id = &"volleys_per_target"
	more.operation = StatModifier.Operation.ADD_BASE
	more.value = 1.0
	_attacker.stat_board.add_modifier(more)
	assert_eq(int(_attacker.stat_board.volleys_per_target.value), limit + 1, "sanity: the modifier lands")
	for i in limit + 1:
		await _launch(_target)
	assert_eq(_attacker.volleys_at(_target), limit + 1, "one more volley than the bare cap launched")
	assert_has(_plan(_target).validate(), RangedAttackPlan.ERR_TARGET_VOLLEY_LIMIT,
			"and the one after it is refused")


func test_a_new_turn_clears_the_record_and_the_target_validates_again() -> void:
	var limit := _limit()
	for i in limit:
		await _launch(_target)
	assert_has(_plan(_target).validate(), RangedAttackPlan.ERR_TARGET_VOLLEY_LIMIT,
			"sanity: the target is spent this turn")
	_attacker.begin_turn()
	assert_eq(_attacker.volleys_at(_target), 0, "the turn start empties the record")
	assert_eq(_plan(_target).validate(), [] as Array[String], "a target spent last turn validates again")


func test_one_entitys_volleys_never_spend_a_target_for_another() -> void:
	var limit := _limit()
	for i in limit:
		await _launch(_target)
	assert_eq(_f.hostile.volleys_at(_target), 0, "the record is the firing entity's own")


# ── The aimed node only ─────────────────────────────────────────────────────

func test_a_splashing_volley_counts_at_the_aimed_node_and_at_no_node_it_reached() -> void:
	var limit := _limit()
	var quiver: Quiver = _attacker.stat_board.arrows
	assert_eq(quiver.add(_BLINDNESS, limit), limit, "fixture: one splashing arrow per volley")
	# A splash that reaches nothing proves nothing: read the hostile nodes it
	# lands on off a resolve before launching.
	var splashed: Array[SkillNode] = []
	for hit in _plan(_target, _BLINDNESS).resolve().hits:
		var reached := hit.target
		if reached == null or reached == _target or reached.owned_by != _f.hostile:
			continue
		if not splashed.has(reached):
			splashed.append(reached)
	assert_gt(splashed.size(), 0, "fixture: the volley carries a row on a node other than its target")

	for i in limit:
		await _launch(_target, _BLINDNESS)

	assert_eq(_attacker.volleys_at(_target), limit, "each volley counted once, at the aimed node")
	for node in splashed:
		assert_eq(_attacker.volleys_at(node), 0, "%s was reached, never aimed at" % node.name)
		assert_eq(_plan(node).validate(), [] as Array[String],
				"%s still takes a volley of its own" % node.name)


# ── The authority ───────────────────────────────────────────────────────────

func test_a_command_built_below_the_cap_is_refused_once_the_target_is_spent() -> void:
	var limit := _limit()
	for i in limit - 1:
		await _launch(_target)
	var stale := _bs.build_launch_command(_plan(_target))
	assert_not_null(stale, "sanity: one volley short of the cap, the command builds")
	await _launch(_target)
	assert_eq(_attacker.volleys_at(_target), limit, "sanity: the target is spent before the prepare")
	var quiver: Quiver = _attacker.stat_board.arrows
	var stock_before := quiver.total_stock()

	assert_false(_bs.prepare_launch_command(stale), "the authority re-validates and refuses")

	assert_true(stale.record.is_empty(), "no record was computed")
	assert_eq(_attacker.volleys_at(_target), limit, "nothing was noted")
	assert_eq(quiver.total_stock(), stock_before, "and nothing was spent")
