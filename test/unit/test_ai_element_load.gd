extends GutTest

## [AiElementLoad]'s table: what an attacker's pools afford on a volley, a
## swing and a cast. Pools are written held Fire / Ice / Lightning. Every pick
## is then put on its plan through the plan's own doors, where its bill has to
## be one the pools can pay.
##
## A "plain" spell has no built-in element, a `HOSTILE` filter and a 1:1 rate.

const _BOARD := preload("res://entity/default_entity_board.tres")
const _SPARK: SpellDef = preload("res://attack/spell/defs/spark.tres")
const _FIRECRACKER: SpellDef = preload("res://attack/spell/defs/firecracker.tres")
const _FIRE_IDENTITY: Identity = preload("res://identity/defs/fire.tres")
const _ICE_IDENTITY: Identity = preload("res://identity/defs/ice.tres")
const _LIGHTNING_IDENTITY: Identity = preload("res://identity/defs/lightning.tres")

const _ELEMENTS: Array[StringName] = [&"fire", &"ice", &"lightning"]
const _FIRE := &"fire"
const _ICE := &"ice"
const _LIGHTNING := &"lightning"
const _NONE := &""
## `Targeting.ownership_filter`'s "Allocated": mine, an ally's or a hostile's.
const _ALLOCATED := 14

var _attacker: Entity


func before_each() -> void:
	_attacker = Entity.new()
	autofree(_attacker)
	_attacker.display_name = "Spender"
	_attacker.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	add_child(_attacker)
	await get_tree().process_frame


# --- fixture ----------------------------------------------------------------

func _pool(element: StringName) -> PoolStat:
	var def := StatRegistry.facet_def(element, StatDef.Role.POOL)
	var pool := _attacker.stat_board.get_stat(def.id) as PoolStat if def != null else null
	assert_not_null(pool, "fixture: the attacker has a %s pool" % element)
	return pool


## Make the attacker's pools hold exactly these points.
func _hold(fire: int, ice: int, lightning: int) -> void:
	var points := {_FIRE: fire, _ICE: ice, _LIGHTNING: lightning}
	for element in _ELEMENTS:
		var pool := _pool(element)
		pool.deplete(pool.current)
		pool.replenish(float(points[element]))
		assert_eq(ElementPool.held(_attacker, element), int(points[element]),
				"fixture: the %s pool holds %d" % [element, points[element]])


func _held() -> Array[int]:
	var out: Array[int] = []
	for element in _ELEMENTS:
		out.append(ElementPool.held(_attacker, element))
	return out


func _volley() -> RangedAttackPlan:
	return BattleSystem.mint_plan(BattleSystem.AttackMode.RANGED, _attacker, null) as RangedAttackPlan


func _swing() -> MeleeAttackPlan:
	return BattleSystem.mint_plan(BattleSystem.AttackMode.MELEE, _attacker, null) as MeleeAttackPlan


func _cast(spell: SpellDef) -> MagicAttackPlan:
	var plan := BattleSystem.mint_plan(BattleSystem.AttackMode.MAGIC, _attacker, null) as MagicAttackPlan
	plan.spell = spell
	return plan


## A spell with no element row of its own, picking by [param filter].
func _plain(filter: int = SkillNode.Ownership.HOSTILE) -> SpellDef:
	var spell := SpellDef.new()
	spell.id = &"plain"
	spell.targeting = _SPARK.targeting.duplicate() as Targeting
	spell.targeting.ownership_filter = filter
	return spell


func _row(identity: Identity, gain: int, innate: int = 0, use: LoadUse = null) -> AspectIntake:
	var row := AspectIntake.new()
	row.identity = identity
	row.affinity_gain = gain
	row.innate = innate
	row.use = use
	return row


## Put [param fields] on [param plan] through the plan's own doors.
func _put(plan: AttackPlan, fields: ElementFields) -> void:
	if plan is MagicAttackPlan:
		(plan as MagicAttackPlan).set_shape(fields.shape_element, fields.shape_points)
		(plan as MagicAttackPlan).set_ride(fields.ride_element, fields.ride_points)
	elif plan is RangedAttackPlan:
		(plan as RangedAttackPlan).set_reach(fields.shape_element, fields.shape_points)
		(plan as RangedAttackPlan).set_stacks(fields.ride_element, fields.ride_points)
	elif plan is MeleeAttackPlan:
		(plan as MeleeAttackPlan).set_reach(fields.shape_element, fields.shape_points)


## Hold [param held], pick for [param plan] and pin the pick: its reach, its
## stacks, the bill the plan then carries, and that the pools pay it.
func _expect(label: String, plan: AttackPlan, held: Array[int],
		reach_element: StringName, reach_points: int,
		stack_element: StringName, stack_points: int) -> void:
	_hold(held[0], held[1], held[2])
	var got := AiElementLoad.pick(_attacker, plan)
	assert_eq("%s:%d" % [got.shape_element, got.shape_points],
			"%s:%d" % [reach_element, reach_points], "%s: the reach" % label)
	assert_eq("%s:%d" % [got.ride_element, got.ride_points],
			"%s:%d" % [stack_element, stack_points], "%s: the stacks" % label)
	var want := ElementFields.new()
	want.set_shape(reach_element, reach_points)
	want.set_ride(stack_element, stack_points)
	_put(plan, got)
	assert_eq(plan.element_bill(), want.bill(), "%s: the bill on the plan" % label)
	assert_true(ElementPool.can_pay(_attacker, plan.element_bill()),
			"%s: the pools pay the bill" % label)
	if got.shape_element == _LIGHTNING:
		assert_has([1, 3, 6, 10], got.shape_points, "%s: a Lightning reach sits on its ladder" % label)


# --- a volley ---------------------------------------------------------------

func test_a_volley_takes_the_larger_reach_then_stacks_from_what_is_left() -> void:
	_expect("4/2/3", _volley(), [4, 2, 3], _FIRE, 4, _LIGHTNING, 3)
	_expect("5/0/0", _volley(), [5, 0, 0], _FIRE, 5, _NONE, 0)
	_expect("2/0/3", _volley(), [2, 0, 3], _LIGHTNING, 3, _FIRE, 2)
	_expect("0/0/0", _volley(), [0, 0, 0], _NONE, 0, _NONE, 0)


func test_a_lightning_reach_sits_on_its_ladder_and_the_rest_buys_stacks() -> void:
	_expect("0/0/5", _volley(), [0, 0, 5], _LIGHTNING, 3, _LIGHTNING, 2)
	_expect("0/0/2", _volley(), [0, 0, 2], _LIGHTNING, 1, _LIGHTNING, 1)


func test_ice_is_never_a_reach_and_buys_cold_stacks() -> void:
	_expect("0/3/0", _volley(), [0, 3, 0], _NONE, 0, _ICE, 3)


func test_a_tie_goes_to_the_earlier_element_of_the_roster() -> void:
	_expect("1/1/1", _volley(), [1, 1, 1], _FIRE, 1, _ICE, 1)


# --- a swing ----------------------------------------------------------------

func test_a_swing_takes_a_reach_and_no_stacks() -> void:
	_expect("2/5/6", _swing(), [2, 5, 6], _LIGHTNING, 6, _NONE, 0)
	_expect("0/4/0", _swing(), [0, 4, 0], _NONE, 0, _NONE, 0)


# --- a cast -----------------------------------------------------------------

func test_a_plain_spell_loads_as_a_volley_does() -> void:
	_expect("plain 4/2/3", _cast(_plain()), [4, 2, 3], _FIRE, 4, _LIGHTNING, 3)


func test_a_built_in_ride_takes_stacks_in_its_own_element_only() -> void:
	assert_eq(Infusion.innate_ride_of(_FIRECRACKER), _FIRE, "fixture: firecracker rides Heat")
	var plan := _cast(_FIRECRACKER)
	var built_in: int = plan.infusion.load_of(_FIRECRACKER).get(_FIRE, 0)
	assert_gt(built_in, 0, "fixture: firecracker has a built-in Heat load")
	_expect("firecracker 3/0/6", plan, [3, 0, 6], _LIGHTNING, 6, _FIRE, 3)
	assert_eq(plan.infusion.load_of(_FIRECRACKER).get(_FIRE, 0), built_in + 3,
			"the stacks go on top of the built-in load")
	_expect("firecracker 3/4/0", _cast(_FIRECRACKER), [3, 4, 0], _FIRE, 3, _NONE, 0)
	assert_eq(_held()[1], 4, "Ice is not spent on a spell that rides Heat")


func test_a_cast_that_may_land_on_friends_takes_no_reach() -> void:
	_expect("filter 14", _cast(_plain(_ALLOCATED)), [4, 2, 3], _NONE, 0, _FIRE, 4)
	_expect("filter 0", _cast(_plain(0)), [4, 2, 3], _NONE, 0, _FIRE, 4)
	_expect("mine only", _cast(_plain(SkillNode.Ownership.MINE)), [4, 2, 3], _NONE, 0, _FIRE, 4)
	var aimless := _plain()
	aimless.targeting = null
	_expect("no targeting", _cast(aimless), [4, 2, 3], _NONE, 0, _FIRE, 4)


func test_a_built_in_shape_takes_no_reach() -> void:
	var spell := _plain()
	spell.intakes = [_row(_ICE_IDENTITY, 1, 2, ConcentrateUse.new())]
	assert_eq(Infusion.innate(spell).shape_of(spell), _ICE, "fixture: the spell is shaped by Ice")
	_expect("built-in Ice shape", _cast(spell), [4, 0, 0], _NONE, 0, _FIRE, 4)


func test_a_ride_the_spell_refuses_takes_no_points() -> void:
	var spell := _plain()
	spell.intakes = [_row(_LIGHTNING_IDENTITY, 0)]
	assert_lte(Infusion.rate_of(spell, _LIGHTNING), 0.0, "fixture: the spell refuses a Lightning ride")
	_expect("refusing Lightning", _cast(spell), [0, 0, 5], _LIGHTNING, 3, _NONE, 0)


## Points that buy no load are not spent: an element whose points exchange to
## nothing on this spell is skipped, and the next one that buys is taken.
func test_points_that_buy_no_load_are_not_spent() -> void:
	var spell := _plain(_ALLOCATED)
	spell.ingest_cost = 4
	assert_eq(Infusion.gained(spell, _LIGHTNING, 3), 0, "fixture: 3 points buy no load at 1 per 4")
	_expect("no gain 0/1/3", _cast(spell), [0, 1, 3], _NONE, 0, _NONE, 0)
	spell.ingest_cost = 3
	_expect("gain 0/1/3", _cast(spell), [0, 1, 3], _NONE, 0, _LIGHTNING, 3)


func test_stacks_on_a_cast_are_cut_to_the_fewest_points_for_the_same_load() -> void:
	var spell := _plain()
	spell.ingest_cost = 2
	var plan := _cast(spell)
	_expect("1 per 2, 3/0/6", plan, [3, 0, 6], _LIGHTNING, 6, _FIRE, 2)
	assert_eq(plan.infusion.load_of(spell).get(_FIRE, 0), 1, "2 points load what 3 would")
	ElementPool.pay(_attacker, plan.element_bill())
	assert_eq(_held(), [1, 0, 0] as Array[int], "the third Fire point stays in the pool")


# --- the pick is a read -----------------------------------------------------

func test_the_pick_spends_nothing_and_writes_no_plan() -> void:
	_hold(4, 2, 3)
	var plan := _volley()
	AiElementLoad.pick(_attacker, plan)
	assert_eq(_held(), [4, 2, 3] as Array[int], "the pools are as they were")
	assert_true(plan.element_bill().is_empty(), "the plan carries nothing until the caller writes it")


func test_no_attacker_or_plan_picks_nothing() -> void:
	assert_true(AiElementLoad.pick(null, _volley()).bill().is_empty())
	assert_true(AiElementLoad.pick(_attacker, null).bill().is_empty())
	assert_true(AiElementLoad.pick(_attacker, _cast(null)).bill().is_empty())
