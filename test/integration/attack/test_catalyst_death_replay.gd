extends GutTest

## #1604: a death's Catalyst conversion rides the killing beat's recording hit
## as a row op and a terrain op, so a peer fed the authority's record lands the
## same element and counts, with the conversion cue once, on the live world
## only. Each test resolves on a shadow (the authority), then replays the
## rebuilt record on the untouched live world. The shipped def: its spread is
## the one that converts.

const _CATALYST: CatalystStatus = preload("res://effects/status/catalyst.tres")
const _KILL := 1.0e6

var _w: TestWorld
var _red: Entity
var _blue: Entity
var _fire: Element
var _shadow: CombatWorld
var _roster: StatusRoster
var _anchors: Array[SkillNode] = []
var _alloc: AllocationSystem


func before_each() -> void:
	CombatWorld.reset_live()
	_w = TestWorld.create(self)
	_red = _w.add_entity("Red")
	_blue = _w.add_entity("Blue")
	await get_tree().process_frame
	_fire = ElementRoster.shared().by_id(&"fire")
	_shadow = CombatWorld.shadow()
	_roster = StatusRoster.shared()
	_alloc = TestWorld.allocator_for(_w.graph)
	# The live replay's kill strips through the battle system, as in a run.
	var battle := BattleSystem.new()
	battle.allocation_system = _alloc
	battle.graph = _w.graph
	add_child_autofree(battle)


func after_each() -> void:
	_roster = null
	if _shadow != null:
		_shadow.free_shadow()
		_shadow = null
	CombatWorld.reset_live()


## N, Red's, on three far anchors (the first Red's core): degree 3.
func _alone() -> SkillNode:
	var n := _w.add_node(&"N", Vector2.ZERO)
	_anchors.clear()
	for i in 3:
		_anchors.append(_w.add_node(StringName("N_anchor%d" % i), Vector2(5000.0 * i, 20000.0)))
		_w.link(n, _anchors[i])
	_w.allocate(_red, [_anchors[0], n])
	_red.core_location = _anchors[0]
	await get_tree().process_frame
	return n


func _slice(n: SkillNode, world: CombatWorld) -> NodeCombat:
	return world.combat_for(n) as NodeCombat


## One killing beat: an elementless TRUE head from Blue on [param at].
func _kill(at: SkillNode) -> AttackOutcome:
	var d := DamageInstance.new()
	d.amount = _KILL
	d.type = DamageInstance.Type.TRUE
	d.is_head = true
	d.target = at
	d.attacker = _blue
	d.schedule_index = 0
	d.structural_key = 0.0
	var outcome := AttackOutcome.new()
	outcome.hits.append(d)
	return outcome


func _drain(outcome: AttackOutcome, world: CombatWorld) -> void:
	await OutcomeApplier.drain(HitQueue.over(outcome.hits), world, BeatClock.instant_clock(), _alloc,
			RandomNumberGenerator.new())


func _replay(outcome: AttackOutcome) -> void:
	await OutcomeApplier.apply(AttackRecord.rebuild(AttackRecord.capture(outcome, _w.graph), _w.graph),
			CombatWorld.live(), null, _alloc)


func _ints(n: SkillNode, world: CombatWorld) -> Array:
	var s := _slice(n, world)
	return [s.terrain_t(), s.charge(), int(s.get_status_power(_CATALYST.id))]


func test_a_replay_lands_the_authoritys_death_conversion_with_one_cue() -> void:
	var n: SkillNode = await _alone()
	var live := _slice(n, CombatWorld.live())
	live.add_terrain(_fire, 2)
	live.apply_status(_CATALYST, 3.0)
	var cues: Array = []
	n.catalyst_converted.connect(func(d: Dictionary) -> void: cues.append(d))
	var outcome := _kill(n)
	await _drain(outcome, _shadow)
	assert_eq(_ints(n, _shadow), [5, 0, 0], "the shadow converts the store into Heat")
	assert_eq(cues.size(), 0, "a shadow stays silent")
	assert_eq(_ints(n, CombatWorld.live()), [2, 0, 3], "fixture: the live world is untouched")
	await _replay(outcome)
	assert_null(n.owned_by, "fixture: the replay kills N")
	assert_eq(_ints(n, CombatWorld.live()), [5, 0, 0], "the replay lands the same conversion")
	assert_eq(cues, [{_fire.id(): 3}], "one cue, on the live world, tinted by Heat")


func test_a_replayed_death_conversion_books_its_terrain_once_on_the_live_world() -> void:
	var n: SkillNode = await _alone()
	var live := _slice(n, CombatWorld.live())
	live.add_terrain(_fire, 2)
	live.apply_status(_CATALYST, 3.0)
	var outcome := _kill(n)
	await _drain(outcome, _shadow)
	var booked := TerrainBook.new()
	CombatWorld.live().terrain_booked.connect(func(s: PackedInt32Array) -> void: booked.merge(s))
	await _replay(outcome)
	assert_eq(booked.at(TerrainBook.HEAT, TerrainBook.Field.PRODUCED), 3,
			"the 3 Heat the death made book as produced, once")


func test_a_replayed_death_past_t_leaves_the_corpse_primed_alike() -> void:
	var n: SkillNode = await _alone()
	var live := _slice(n, CombatWorld.live())
	var t := live.terrain_threshold()
	var lightning := ElementRoster.shared().by_id(&"lightning")
	var ice := ElementRoster.shared().by_id(&"ice")
	# Each axis at T: the bigger count takes the store and crosses it.
	var cases := [[_fire, [t + 1, 0, 0]], [ice, [-t - 1, 0, 0]], [lightning, [0, t + 1, 0]]]
	for case: Array in cases:
		var e: Element = case[0]
		if live.terrain_count(_fire) > 0 or live.terrain_count(ice) > 0:
			live.add_terrain(_fire, -live.terrain_t())
		live.add_terrain(lightning, -live.charge())
		live.add_terrain(e, t)
		if not n.is_allocated():
			_w.allocate(_red, [n])
			await get_tree().process_frame
		live.apply_status(_CATALYST, 1.0)
		var outcome := _kill(n)
		await _drain(outcome, _shadow)
		assert_eq(_ints(n, _shadow), case[1], "%s: the shadow primes the corpse" % e.id())
		await _replay(outcome)
		assert_false(n.is_allocated(), "%s: the replay still kills N" % e.id())
		assert_eq(_ints(n, CombatWorld.live()), case[1], "%s: the replay primes it alike" % e.id())
		assert_not_null(live.terrain_band(e), "%s: primed, and nothing went off" % e.id())
		_shadow.free_shadow()
		_shadow = CombatWorld.shadow()


func test_an_elemental_killing_hit_converts_at_land_and_the_death_adds_nothing() -> void:
	var n: SkillNode = await _alone()
	var live := _slice(n, CombatWorld.live())
	live.apply_status(_CATALYST, 3.0)
	var cues: Array = []
	n.catalyst_converted.connect(func(d: Dictionary) -> void: cues.append(d))
	var outcome := _kill(n)
	var heat := StatusInstance.new()
	heat.def = _fire.terrain
	heat.power = 2.0
	heat.raw = true
	heat.target = n
	heat.attacker = _blue
	heat.schedule_index = 0
	heat.structural_key = 0.0
	outcome.hits.append(heat)
	await _drain(outcome, _shadow)
	assert_eq(_ints(n, _shadow), [5, 0, 0], "2 Heat plus the 3 converted at land")
	var takes := []
	for hit in outcome.hits:
		takes.append_array(hit.row_ops.filter(func(op: Array) -> bool: return op[2] == _CATALYST))
	assert_eq(takes.size(), 1, "the land take only: the death found an empty row")
	await _replay(outcome)
	assert_false(n.is_allocated(), "fixture: the replay kills N")
	assert_eq(_ints(n, CombatWorld.live()), [5, 0, 0], "the replay matches")
	assert_eq(cues.size(), 1, "one cue")


func test_a_whole_entity_death_converts_every_catalyst_node_alike_on_replay() -> void:
	var n: SkillNode = await _alone()
	var live := _slice(n, CombatWorld.live())
	live.add_terrain(_fire, 1)
	live.apply_status(_CATALYST, 2.0)
	var cues: Array = []
	n.catalyst_converted.connect(func(d: Dictionary) -> void: cues.append(d))
	var outcome := _kill(_anchors[0])
	await _drain(outcome, _shadow)
	assert_eq(_ints(n, _shadow), [3, 0, 0], "the core's kill strips N, which converts")
	await _replay(outcome)
	assert_eq(cues, [{_fire.id(): 2}], "one cue, on the live world")
	assert_null(n.owned_by, "fixture: the replay strips N with its entity")
	assert_eq(_ints(n, CombatWorld.live()), [3, 0, 0], "the replay converts N alike")



## [param n]'s ints as the pure pick predicts for a bare node holding
## [param store] at its flush.
func _predicted(n: SkillNode, store: int) -> Array:
	var seed := CatalystStatus.death_seed(_w.graph.get_stable_id(n), store, 0, 0)
	match _CATALYST.death_pick(0, 0, seed):
		CatalystStatus.DeathPick.HEAT:
			return [store, 0, 0]
		CatalystStatus.DeathPick.COLD:
			return [-store, 0, 0]
	return [0, store, 0]


func test_a_cascade_converts_every_cut_off_catalyst_node_with_its_own_pick_alike_on_replay() -> void:
	var n: SkillNode = await _alone()
	var leaves: Array[SkillNode] = []
	for i in 2:
		var m := _w.add_node(StringName("M%d" % i), Vector2(-5000.0 * (i + 1), 0.0))
		_w.link(n, m)
		leaves.append(m)
	_w.allocate(_red, leaves)
	await get_tree().process_frame
	for x: SkillNode in [n, leaves[0], leaves[1]]:
		_slice(x, CombatWorld.live()).apply_status(_CATALYST, 2.0)
	var outcome := _kill(n)
	await _drain(outcome, _shadow)
	for x: SkillNode in [n, leaves[0], leaves[1]]:
		assert_eq(_ints(x, _shadow), _predicted(x, 2), "%s converts by its own pick" % x.name)
	await _replay(outcome)
	for x: SkillNode in [n, leaves[0], leaves[1]]:
		assert_false(x.is_allocated(), "fixture: the replay cuts %s off" % x.name)
		assert_eq(_ints(x, CombatWorld.live()), _ints(x, _shadow), "%s converts alike on replay" % x.name)


func test_a_turn_side_tick_kill_converts_by_the_pure_pick_with_no_record() -> void:
	var n: SkillNode = await _alone()
	var live := _slice(n, CombatWorld.live())
	live.apply_status(_CATALYST, 2.0)
	var want := _predicted(n, 2)
	DotTick.mint(live, _KILL, HitInstance.AmountBasis.FLAT)
	CombatWorld.live().flush_removals()
	assert_false(n.is_allocated(), "fixture: the tick kills N")
	assert_eq(_ints(n, CombatWorld.live()), want,
			"the same state gives the same pick on every peer: nothing to receive")
