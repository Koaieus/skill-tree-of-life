extends GutTest

## A volley's arrows are the shots its plan scheduled, never the hits its
## landing made. An arrow that lands on a primed node sets it off, and the
## landing appends copies of that arrow to the outcome: a Burning node's blast
## copies it onto every node the blast reaches, a Frozen node's break lands it
## again on the node itself. Each copy is a damage hit carrying the arrow's own
## [member HitInstance.origin], the leaf that fired it. None is a shot: a
## launch bills a leaf one [member SkillNode.shots_fired_this_turn] per arrow
## it loosed, and [method AiCombatScorer.arrows_to_kill] counts arrows,
## crediting a copy's damage on the beat of the arrow that set it off.
##
## Board: VolleyBoardFixture, flat boards, no crits. leaf_0 (400,0), leaf_1
## (450,150) and leaf_2 (450,-300) reach the hostile target (450,0), radius
## 40; hostile_a (600,0), the hostile core, and hostile_b (700,100) hang off
## the target and stay sturdy. Six arrows are two waves: every leaf fires
## twice.

const ARROWS := 6
const STURDY := 1000.0

var _f: VolleyBoardFixture
var _committed: Array[AttackOutcome] = []


func after_each() -> void:
	CombatWorld.reset_live()


## Every leaf deals [param damage] an arrow, the target holds [param hp], the
## quiver holds [param stock] base arrows.
func _board(damage: float, hp: float, stock := 15) -> void:
	CombatWorld.reset_live()
	_f = await VolleyBoardFixture.build(self, true)
	_f.target.base_radius = 40.0
	_f.attacker.stat_board.crit_chance.base_value = 0.0
	for leaf in _f.leaves:
		VolleyBoardFixture.set_stat(leaf, &"ranged_damage", damage)
	VolleyBoardFixture.set_stat(_f.target, &"node_health", hp)
	_f.target.refill()
	for node in _f.cluster:
		VolleyBoardFixture.set_stat(node, &"node_health", STURDY)
		node.refill()
	_f.attacker.stat_board.arrows.add(AmmoTypeRoster.BASE_ID, stock)


## The target's count of [param element] set to its T + [param excess]: primed.
func _prime(element: StringName, excess: int) -> void:
	var c := _f.target.get_combat()
	assert_gt(c.terrain_threshold(), 0, "fixture: the target has a T")
	c.add_terrain(ElementRoster.shared().by_id(element),
			c.terrain_threshold() + excess - c.terrain_t())


func _battle_system() -> BattleSystem:
	var tm := TurnManager.new()
	add_child_autofree(tm)
	tm.start_turn(_f.attacker)
	var vfx := AttackVFX.new()
	add_child_autofree(vfx)
	var bs := BattleSystem.new()
	bs.turn_manager = tm
	bs.allocation_system = _f.alloc
	bs.graph = _f.graph
	AttackPresenter.ensure_on(bs).attack_vfx = vfx
	bs.instant_mutation = true
	add_child_autofree(bs)
	return bs


func _on_committed(outcome: AttackOutcome, _by: Entity) -> void:
	_committed.append(outcome)


## Launches [param count] base arrows at the target through a real
## [BattleSystem] (0: the plan's default volley) and returns the outcome it
## committed: the rebuilt record, the one the launch bills from.
func _launch(count: int) -> AttackOutcome:
	var bs := _battle_system()
	_committed.clear()
	bs.attack_committed.connect(_on_committed)
	var plan := bs.new_plan(BattleSystem.AttackMode.RANGED,
			bs.turn_manager.current_entity) as RangedAttackPlan
	plan.set_target(_f.target)
	if count > 0:
		plan.ammo = [{"type": AmmoTypeRoster.BASE_ID, "count": count}]
	assert_true(plan.is_valid(), str(plan.validate()))
	await bs.launch_attack(plan)
	assert_eq(_committed.size(), 1, "fixture: the volley committed")
	return AttackOutcome.new() if _committed.is_empty() else _committed[0]


## A fresh resolve of [param count] base arrows at the target, as the AI reads
## one: nothing is committed.
func _resolve(count: int) -> AttackOutcome:
	var plan := RangedAttackPlan.new()
	autofree(plan)
	plan.attacker = _f.attacker
	plan.set_target(_f.target)
	plan.ammo = [{"type": AmmoTypeRoster.BASE_ID, "count": count}]
	assert_true(plan.is_valid(), str(plan.validate()))
	return plan.resolve()


## [param outcome]'s damage rows that carry a firing leaf as their origin: the
## arrows, plus every copy a landing made of one.
func _leaf_rows(outcome: AttackOutcome) -> int:
	var rows := 0
	for hit in outcome.hits:
		if hit.origin != null and not (hit is StatusInstance or hit is ExertInstance):
			rows += 1
	return rows


func _blast_marked(outcome: AttackOutcome) -> int:
	var rows := 0
	for hit in outcome.hits:
		if hit.blast_mark != null:
			rows += 1
	return rows


func _assert_billed(expected: Array[int]) -> void:
	for i in _f.leaves.size():
		assert_eq(_f.leaves[i].shots_fired_this_turn, expected[i],
				"leaf_%d is billed the arrows it fired" % i)


## [param outcome] is a fresh six-arrow resolve that killed the target with
## its copies' help: the arrows it took are the arrows that landed before the
## target died, the rest being duds.
func _assert_counts_the_arrows_that_landed(outcome: AttackOutcome, hp: float) -> void:
	var arrows := 0
	var landed := 0
	var own_damage := 0.0
	for hit in outcome.hits:
		# On a fresh resolve an arrow rides on nothing; a copy rides on its arrow.
		if not hit is RangedDamageFormula.RangedHitInstance or hit.paired != null:
			continue
		arrows += 1
		if not hit.gated:
			landed += 1
			own_damage += hit.effective_amount
	assert_eq(arrows, ARROWS, "fixture: the volley is six arrows")
	assert_between(landed, 1, ARROWS - 1,
			"fixture: the target dies before the last arrow, the rest are duds")
	assert_lt(own_damage, hp, "fixture: the arrows that landed do not kill on their own damage")
	assert_eq(AiCombatScorer.arrows_to_kill(outcome, _f.target, _f.attacker), landed,
			"the arrows it takes are the arrows that landed before the target died")


func test_a_volley_on_a_burning_target_bills_each_leaf_the_arrows_it_fired() -> void:
	await _board(3.0, STURDY)
	_prime(&"fire", 8)
	var outcome := await _launch(ARROWS)
	assert_gt(_leaf_rows(outcome), ARROWS,
			"fixture: the blast copied arrows, and each copy carries its arrow's leaf")
	_assert_billed([2, 2, 2])


func test_a_volley_that_breaks_a_frozen_target_bills_each_leaf_the_arrows_it_fired() -> void:
	await _board(200.0, STURDY)
	_prime(&"ice", 8)
	var outcome := await _launch(ARROWS)
	assert_gt(_leaf_rows(outcome), ARROWS,
			"fixture: the break landed an arrow again, and each extra landing carries its leaf")
	assert_eq(_blast_marked(outcome), 0, "fixture: a break's extra landings carry no blast mark")
	_assert_billed([2, 2, 2])


func test_a_volley_on_an_unprimed_target_bills_each_leaf_the_arrows_it_fired() -> void:
	await _board(3.0, STURDY)
	var outcome := await _launch(ARROWS)
	assert_eq(_leaf_rows(outcome), ARROWS, "fixture: nothing went off, the arrows are the only rows")
	_assert_billed([2, 2, 2])


func test_a_default_volley_short_of_stock_bills_the_arrows_the_quiver_held() -> void:
	# No composition set: the volley is every arrow held, four of them, under
	# the fifteen shots the leaves have left. Nearest-first, leaf_0 fires twice.
	await _board(3.0, STURDY, 4)
	await _launch(0)
	_assert_billed([2, 1, 1])
	assert_eq(_f.attacker.stat_board.arrows.total_stock(), 0, "and the quiver paid four arrows")


func test_arrows_to_kill_counts_the_arrow_whose_blast_finishes_the_target() -> void:
	await _board(3.0, 20.0)
	_prime(&"fire", 8)
	_assert_counts_the_arrows_that_landed(_resolve(ARROWS), 20.0)


func test_arrows_to_kill_counts_the_arrows_up_to_the_one_that_finishes_a_broken_target() -> void:
	await _board(200.0, STURDY)
	_prime(&"ice", 8)
	_assert_counts_the_arrows_that_landed(_resolve(ARROWS), STURDY)


## The hits of [param outcome] the coordinator draws as arrows.
func _drawn(outcome: AttackOutcome) -> int:
	return outcome.hits.filter(func(h: HitInstance) -> bool:
		return ArrowVolleyCoordinator.is_arrow(h)).size()


## [param outcome] broke the target and draws its own arrows only, as resolved
## and as a peer rebuilds it from the wire.
func _assert_draws_only_its_arrows(outcome: AttackOutcome) -> void:
	assert_gt(_leaf_rows(outcome), ARROWS, "fixture: the break landed an arrow again")
	assert_eq(_blast_marked(outcome), 0, "fixture: with no blast mark on the extra landings")
	assert_eq(_drawn(outcome), ARROWS, "the authority draws the arrows it fired")
	var wired: Dictionary = bytes_to_var(var_to_bytes(AttackRecord.capture(outcome, _f.graph)))
	var rebuilt := AttackRecord.rebuild(wired, _f.graph)
	assert_eq(_leaf_rows(rebuilt), _leaf_rows(outcome), "a peer lands every extra landing")
	assert_eq(_drawn(rebuilt), ARROWS, "a peer draws the arrows that were fired")


func test_a_break_by_bare_arrows_draws_only_the_arrows() -> void:
	await _board(200.0, STURDY)
	_prime(&"ice", 8)
	var outcome := _resolve(ARROWS)
	assert_true(outcome.hits.all(func(h: HitInstance) -> bool: return h.hit_key == 0),
			"fixture: no hit carries a landing key to tell a copy by")
	_assert_draws_only_its_arrows(outcome)


func test_a_break_by_arrows_carrying_stacks_draws_only_the_arrows() -> void:
	await _board(200.0, STURDY)
	TestPools.hold_all(self, _f.attacker, 5, 5, 5)
	_prime(&"ice", 8)
	var plan := RangedAttackPlan.new()
	autofree(plan)
	plan.attacker = _f.attacker
	plan.set_target(_f.target)
	plan.ammo = [{"type": AmmoTypeRoster.BASE_ID, "count": ARROWS}]
	assert_true(plan.set_stacks(&"ice", 1), "fixture: the stacks are set")
	assert_true(plan.is_valid(), str(plan.validate()))
	var outcome := plan.resolve()
	assert_true(outcome.hits.any(func(h: HitInstance) -> bool: return h.hit_key != 0),
			"fixture: the arrows carry a rider")
	_assert_draws_only_its_arrows(outcome)
