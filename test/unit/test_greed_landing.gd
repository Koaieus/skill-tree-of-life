extends GutTest

## Greed's defender-side reaction: a hit's riders land as one payload per
## landing entry ([method OutcomeApplier.drain]), and a host holding a whole
## Greed stack before the payload answers it ([method GreedStatus._on_payload_taken]):
## slices — G Greed before the hit gives each landed debuff t min(G, sₜ) more
## (Greed included) and spends min(G, max sₜ). The entry is the
## [HitLanding]'s [member HitLanding.hit_key] on its target (a go-off copy is
## its own). A status on a cracked core falls through to the entity, so the
## entity's Greed is asked only then.

const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const _BOARD := preload("res://entity/default_entity_board.tres")
const _GREED := preload("res://effects/status/greed.tres")
const _POISON := preload("res://effects/status/poison.tres")
const _CURSE := preload("res://effects/status/curse.tres")
const _SCOUTED := preload("res://effects/status/scouted.tres")
const _HEAT := preload("res://effects/status/heat.tres")
const _COLD := preload("res://effects/status/cold.tres")
const _CHARGE := preload("res://effects/status/charge.tres")

var _graph: Graph
var _alloc: AllocationSystem
var _entity: Entity
var _core: SkillNode
var _node: SkillNode


func before_each() -> void:
	_graph = TestWorld.create(self).graph
	_alloc = TestWorld.around(_graph).allocator()

	_entity = autofree(Entity.new())
	_entity.display_name = "Defender"
	_entity.stat_board = _BOARD.duplicate(true) as EntityStatBoard
	_graph.add_child(_entity)

	_core = _SKILL_NODE_SCENE.instantiate() as SkillNode
	_graph.skill_nodes_container.add_child(_core)
	_node = _SKILL_NODE_SCENE.instantiate() as SkillNode
	_graph.skill_nodes_container.add_child(_node)
	await get_tree().process_frame

	_alloc.force_allocate(_entity, _core)
	_alloc.force_allocate(_entity, _node)
	_entity.core_location = _core


## One landing on [param target] carrying [param riders] (`[def, power]`
## pairs) — each rider an [ApplyStatusEffect], no attacker (authored power).
func _landing(target: SkillNode, riders: Array) -> Array[StatusInstance]:
	var landing := HitLanding.new()
	landing.target = target
	for r in riders:
		var effect := ApplyStatusEffect.new()
		effect.def = r[0]
		effect.power = r[1]
		effect.apply(landing)
	var out: Array[StatusInstance] = []
	for h in landing.hits:
		out.append(h as StatusInstance)
	return out


## Land [param hits] as one beat through the drain, so held riders release as
## payloads ([method OutcomeApplier.drain]).
func _land(hits: Array[StatusInstance]) -> void:
	var queue: Array[HitInstance] = []
	for h in hits:
		queue.append(h)
	await OutcomeApplier.drain(HitQueue.over(queue), CombatWorld.live(), BeatClock.instant_clock())


func _hit(target: SkillNode, riders: Array) -> void:
	await _land(_landing(target, riders))


func _greed_on(n: SkillNode, stacks: float) -> void:
	n.get_combat().apply_status(_GREED, stacks)


func _power(n: SkillNode, id: StringName) -> float:
	return n.get_combat().get_status_power(id)


func test_each_landing_gets_its_own_key() -> void:
	var a := HitLanding.new()
	var b := HitLanding.new()
	assert_ne(a.hit_key, 0, "a landing is keyed")
	assert_ne(a.hit_key, b.hit_key, "two landings never share a key")


func test_the_rider_carries_its_landings_key() -> void:
	var hits := _landing(_node, [[_POISON, 1.0], [_CURSE, 1.0]])
	assert_eq(hits.size(), 2)
	assert_ne(hits[0].hit_key, 0)
	assert_eq(hits[0].hit_key, hits[1].hit_key, "riders of one hit share its key")


# 1
func test_one_greed_doubles_one_poison_hit_and_is_spent() -> void:
	_greed_on(_node, 1.0)
	await _hit(_node, [[_POISON, 1.0]])
	assert_almost_eq(_power(_node, &"poison"), 2.0, 0.001, "poison doubled")
	assert_almost_eq(_power(_node, &"greed"), 0.0, 0.001, "greed spent")


# 2
func test_three_greed_over_four_hits_lands_2_2_2_1() -> void:
	_greed_on(_node, 3.0)
	var gains: Array[float] = []
	for i in 4:
		var before := _power(_node, &"poison")
		await _hit(_node, [[_POISON, 1.0]])
		gains.append(_power(_node, &"poison") - before)
	assert_eq(gains, [2.0, 2.0, 2.0, 1.0] as Array[float], "owner's example")
	assert_almost_eq(_power(_node, &"greed"), 0.0, 0.001)


# 3
func test_two_riders_on_one_hit_both_double_for_one_spend() -> void:
	_greed_on(_node, 1.0)
	await _hit(_node, [[_POISON, 1.0], [_CURSE, 1.0]])
	assert_almost_eq(_power(_node, &"poison"), 2.0, 0.001)
	assert_almost_eq(_power(_node, &"curse"), 2.0, 0.001)
	assert_almost_eq(_power(_node, &"greed"), 0.0, 0.001, "one spend per hit")


# Two landings whose riders interleave (A1, B1, A2) each spend once.
func test_interleaved_riders_spend_once_per_landing() -> void:
	_greed_on(_node, 1.0)
	var a := _landing(_node, [[_POISON, 1.0], [_CURSE, 1.0]])
	var b := _landing(_node, [[_POISON, 1.0]])
	await _land([a[0], b[0], a[1]] as Array[StatusInstance])
	assert_almost_eq(_power(_node, &"poison"), 3.0, 0.001, "A doubled, B did not")
	assert_almost_eq(_power(_node, &"curse"), 2.0, 0.001, "A's second rider rides A's spend")
	assert_almost_eq(_power(_node, &"greed"), 0.0, 0.001)


# Acceptance 1: a Greed rider never primes its siblings, in either order.
func test_greed_and_poison_on_one_hit_land_plain_in_both_orders() -> void:
	for riders: Array in [[[_GREED, 1.0], [_POISON, 1.0]], [[_POISON, 1.0], [_GREED, 1.0]]]:
		_node.get_combat().remove_status(&"greed")
		_node.get_combat().remove_status(&"poison")
		await _hit(_node, riders)
		assert_almost_eq(_power(_node, &"greed"), 1.0, 0.001, "greed lands plain (%s first)" % riders[0][0].id)
		assert_almost_eq(_power(_node, &"poison"), 1.0, 0.001, "poison lands plain (%s first)" % riders[0][0].id)


# Acceptance 4: a go-off copy shares its head's key but is its own landing
# entry, so the head's rider and the copy's rider each react and each spend.
func test_a_head_rider_and_a_copy_rider_are_two_payloads() -> void:
	_greed_on(_node, 2.0)
	var head := _landing(_node, [[_POISON, 1.0]])
	var copy := _landing(_node, [[_POISON, 1.0]])
	copy[0].hit_key = head[0].hit_key
	copy[0].blast_mark = BlastMark.new()
	await _land([head[0], copy[0]] as Array[StatusInstance])
	assert_almost_eq(_power(_node, &"poison"), 4.0, 0.001, "both doubled")
	assert_almost_eq(_power(_node, &"greed"), 0.0, 0.001, "two payloads, two spends")


# 4
func test_greed_on_a_clean_node_lands_plain() -> void:
	await _hit(_node, [[_GREED, 2.0]])
	assert_almost_eq(_power(_node, &"greed"), 2.0, 0.001)


func test_greed_on_a_greedy_node_nets_what_it_lands() -> void:
	for n: float in [1.0, 3.0, 10.0]:
		_node.get_combat().remove_status(&"greed")
		_greed_on(_node, 5.0)
		await _hit(_node, [[_GREED, n]])
		assert_almost_eq(_power(_node, &"greed"), 5.0 + n, 0.001,
				"G=5, n=%d: 5 + n + min(5, n) − min(5, n)" % n)


# 5
func test_a_non_debuff_is_never_doubled_and_spends_nothing() -> void:
	_greed_on(_node, 1.0)
	await _hit(_node, [[_SCOUTED, 1.0]])
	assert_almost_eq(_node.get_combat().get_status_power(&"scout", &""), 1.0, 0.001,
			"scouted lands plain")
	assert_almost_eq(_power(_node, &"greed"), 1.0, 0.001, "greed unspent")


# Slices, the pure rule: the hook's deltas for a payload onto G.
func test_the_owners_example_pure_rule() -> void:
	var out: Array = _GREED._on_payload_taken(null, 5.0, {_GREED: 10, _POISON: 3, _CURSE: 1})
	assert_eq(out.size(), 4, "three bonuses, one spend")
	assert_eq(out[0][0], _GREED)
	assert_almost_eq(float(out[0][1]), 5.0, 0.001, "Greed bonus min(5, 10)")
	assert_eq(out[1][0], _POISON)
	assert_almost_eq(float(out[1][1]), 3.0, 0.001, "Poison bonus min(5, 3)")
	assert_eq(out[2][0], _CURSE)
	assert_almost_eq(float(out[2][1]), 1.0, 0.001, "Curse bonus min(5, 1)")
	assert_eq(out[3][0], _GREED)
	assert_almost_eq(float(out[3][1]), -5.0, 0.001, "spend min(5, max 10)")


func test_no_debuff_landed_reacts_with_nothing() -> void:
	assert_eq(_GREED._on_payload_taken(null, 5.0, {_POISON: 0}), [], "blocked: no bonus, no spend")
	assert_eq(_GREED._on_payload_taken(null, 5.0, {_SCOUTED: 2}), [], "non-debuff: no bonus, no spend")
	assert_eq(_GREED._on_payload_taken(null, 0.0, {_POISON: 3}), [], "no Greed held")


func test_the_owners_example_through_a_landing() -> void:
	_greed_on(_node, 5.0)
	await _hit(_node, [[_GREED, 10.0], [_POISON, 3.0], [_CURSE, 1.0]])
	assert_almost_eq(_power(_node, &"greed"), 15.0, 0.001, "5 − 5 + 10 + 5")
	assert_almost_eq(_power(_node, &"poison"), 6.0, 0.001, "3 + 3")
	assert_almost_eq(_power(_node, &"curse"), 2.0, 0.001, "1 + 1")


func test_a_crit_sized_hit_takes_only_g_slices() -> void:
	_greed_on(_node, 5.0)
	await _hit(_node, [[_POISON, 10.0]])
	assert_almost_eq(_power(_node, &"poison"), 15.0, 0.001, "10 + min(5, 10)")
	assert_almost_eq(_power(_node, &"greed"), 0.0, 0.001, "spent min(5, 10)")


# A stream of one-stack hits and one big hit buy the same bonus, against a
# Greedless control landing the same stacks.
func test_many_small_hits_and_one_big_hit_buy_the_same_slices() -> void:
	for greed: float in [0.0, 5.0]:
		for big: bool in [false, true]:
			_node.get_combat().remove_status(&"greed")
			_node.get_combat().remove_status(&"poison")
			_node.get_combat().remove_status(&"curse")
			if greed > 0.0:
				_greed_on(_node, greed)
			if big:
				await _hit(_node, [[_POISON, 15.0], [_CURSE, 15.0]])
			else:
				for i in 15:
					await _hit(_node, [[_POISON, 1.0], [_CURSE, 1.0]])
			assert_almost_eq(_power(_node, &"greed"), 0.0, 0.001, "G=%d big=%s: spent out" % [greed, big])
			assert_almost_eq(_power(_node, &"poison"), 15.0 + greed, 0.001,
					"G=%d big=%s: +%d Poison over the plain landing" % [greed, big, greed])
			assert_almost_eq(_power(_node, &"curse"), 15.0 + greed, 0.001,
					"G=%d big=%s: +%d Curse over the plain landing" % [greed, big, greed])


## Land [param hits] as one outcome on the live world and return its record,
## wired through bytes as a peer receives it.
func _record(hits: Array[StatusInstance]) -> Dictionary:
	var outcome := AttackOutcome.new()
	for h in hits:
		outcome.hits.append(h)
	await OutcomeApplier.apply(outcome, CombatWorld.live())
	return bytes_to_var(var_to_bytes(AttackRecord.capture(outcome, _graph)))


# Acceptance 6: a rebuilt payload lands its recorded powers and applies its
# recorded deltas — never asking the hook, whatever Greed the host holds now.
func test_a_rebuilt_payload_applies_its_recorded_deltas_onto_a_greedless_host() -> void:
	_greed_on(_node, 1.0)
	var wired: Dictionary = await _record(_landing(_node, [[_POISON, 1.0]]))
	assert_almost_eq(_power(_node, &"greed"), 0.0, 0.001, "fixture: the authority spent")
	_node.get_combat().remove_status(&"poison")
	await OutcomeApplier.apply(AttackRecord.rebuild(wired, _graph), CombatWorld.live())
	assert_almost_eq(_power(_node, &"poison"), 2.0, 0.001,
			"recorded power 1 + recorded bonus 1, though this host holds no Greed")
	assert_almost_eq(_power(_node, &"greed"), 0.0, 0.001, "a spend on an absent row moves nothing")


func test_a_rebuilt_payload_with_no_deltas_never_reacts_to_the_hosts_greed() -> void:
	var wired: Dictionary = await _record(_landing(_node, [[_POISON, 1.0]]))
	_node.get_combat().remove_status(&"poison")
	_greed_on(_node, 3.0)
	await OutcomeApplier.apply(AttackRecord.rebuild(wired, _graph), CombatWorld.live())
	assert_almost_eq(_power(_node, &"poison"), 1.0, 0.001, "recorded power, never doubled")
	assert_almost_eq(_power(_node, &"greed"), 3.0, 0.001, "nothing recorded, nothing spent")


func test_the_record_round_trip_keeps_the_hit_key() -> void:
	var outcome := AttackOutcome.new()
	for h in _landing(_node, [[_POISON, 1.0]]):
		outcome.hits.append(h)
	var key: int = (outcome.hits[0] as StatusInstance).hit_key
	OutcomeApplier.apply(outcome, CombatWorld.live())
	var wired: Dictionary = bytes_to_var(var_to_bytes(AttackRecord.capture(outcome, _graph)))
	var rebuilt := AttackRecord.rebuild(wired, _graph)
	assert_eq((rebuilt.hits[0] as StatusInstance).hit_key, key, "the key rides the record")


# Acceptance 7: the payload's row deltas survive encode and decode, on its
# first rider only.
func test_the_record_round_trip_keeps_the_payload_deltas() -> void:
	_greed_on(_node, 1.0)
	var wired: Dictionary = await _record(_landing(_node, [[_POISON, 1.0], [_CURSE, 1.0]]))
	var rebuilt := AttackRecord.rebuild(wired, _graph)
	var first := rebuilt.hits[0] as StatusInstance
	var deltas := first.payload_deltas
	assert_eq(deltas.size(), 3, "poison bonus, curse bonus, greed spend")
	assert_eq(deltas[0][0], _POISON)
	assert_almost_eq(float(deltas[0][1]), 1.0, 0.001)
	assert_eq(deltas[1][0], _CURSE)
	assert_eq(deltas[2][0], _GREED)
	assert_almost_eq(float(deltas[2][1]), -1.0, 0.001)
	assert_eq(deltas[2][2], true, "greed's shared row key")
	assert_true((rebuilt.hits[1] as StatusInstance).payload_deltas.is_empty(), "first rider only")


func test_a_record_with_no_reaction_carries_no_payload_field() -> void:
	var wired: Dictionary = await _record(_landing(_node, [[_POISON, 1.0]]))
	assert_false(wired.has(AttackRecord.KEY_PAYLOAD_COUNT), "omitted at default")


# Acceptance 4b: a row-reading rider (Gloomflux: add, then double) reads the row
# its predecessors left, before the payload's Greed bonus lands.
func test_a_row_multiply_reads_the_row_before_the_greed_bonus() -> void:
	for greed: float in [0.0, 1.0]:
		_node.get_combat().remove_status(&"poison")
		if greed > 0.0:
			_greed_on(_node, greed)
		var landing := HitLanding.new()
		landing.target = _node
		var add := ApplyStatusEffect.new()
		add.def = _POISON
		add.power = 1.0
		add.apply(landing)
		var mul := MultiplyRowEffect.new()
		mul.def = _POISON
		mul.apply(landing)
		var hits: Array[StatusInstance] = []
		for h in landing.hits:
			hits.append(h as StatusInstance)
		await _land(hits)
		assert_almost_eq(hits[1].power, 1.0, 0.001, "G=%d: the multiply read the row at 1" % greed)
		assert_almost_eq(_power(_node, &"poison"), 2.0 + minf(greed, 2.0), 0.001,
				"G=%d: add 1, double to 2, then Greed's bonus min(G, 2)" % greed)


# Acceptance 5: a payload on a node its beat depleted lands nothing and reacts
# with nothing.
func test_a_payload_on_a_depleted_node_is_a_dud_and_spends_nothing() -> void:
	_greed_on(_node, 1.0)
	var kill := DamageInstance.new()
	kill.type = DamageInstance.Type.TRUE
	kill.amount = _node.get_combat().get_max_hp()
	kill.target = _node
	var outcome := AttackOutcome.new()
	outcome.hits.append(kill)
	var effect := ApplyStatusEffect.new()
	effect.def = _POISON
	effect.power = 1.0
	effect.apply(HitLanding.riding(kill, outcome.hits))
	var world := CombatWorld.shadow()
	await OutcomeApplier.apply(outcome, world)
	var poison := outcome.hits[1] as StatusInstance
	assert_true(poison.gated, "fixture: the depleted node's rider is a dud")
	assert_true(poison.payload_deltas.is_empty(), "no reaction")
	assert_eq(world.combat_for(_node).get_status_power(&"poison"), 0.0, "no poison")
	world.free_shadow()


# 7
func _crack_core() -> void:
	var crack := DamageInstance.new()
	crack.type = DamageInstance.Type.TRUE
	crack.amount = _core.get_combat().get_max_hp()
	_core.get_combat().take_damage(crack.amount, crack)
	assert_almost_eq(_core.get_current_hp(), 0.0, 0.001, "cracked shell")


func test_entity_greed_doubles_a_fallen_through_rider() -> void:
	_entity.get_combat().apply_status(_GREED, 1.0)
	_crack_core()
	var hits := _landing(_core, [[_POISON, 1.0]])
	await _land(hits)
	assert_eq(hits[0].host_kind, StatusInstance.HostKind.ENTITY, "fell through")
	assert_almost_eq(_entity.get_combat().get_status_power(&"poison"), 2.0, 0.001, "doubled")
	assert_almost_eq(_entity.get_combat().get_status_power(&"greed"), 0.0, 0.001, "entity greed spent")


func test_entity_greed_is_dormant_for_a_hit_on_its_nodes() -> void:
	_entity.get_combat().apply_status(_GREED, 1.0)
	await _hit(_node, [[_POISON, 1.0]])
	assert_almost_eq(_power(_node, &"poison"), 1.0, 0.001, "not doubled")
	assert_almost_eq(_entity.get_combat().get_status_power(&"greed"), 1.0, 0.001, "dormant")


# #1798 item 12: an element rider (Heat, Cold, Charge) lands as node terrain and
# never passes through Greed, neither doubled nor spending it: it is no aspect
# rider, so it never forms a payload (and carries no `debuff` tag besides).
func test_a_terrain_rider_is_never_doubled_by_greed_and_spends_none() -> void:
	# Heat and Cold net on one axis: Cold lands on the core, the others on the node.
	for pair: Array in [[_HEAT, _node], [_COLD, _core], [_CHARGE, _node]]:
		var def: StatusDef = pair[0]
		var n: SkillNode = pair[1]
		var e := ElementRoster.shared().for_status(def)
		assert_not_null(e, "%s is an element's terrain rider" % def.id)
		_greed_on(n, 2.0)
		var greed := _power(n, &"greed")
		var before: int = n.get_combat().terrain_count(e)
		await _hit(n, [[def, 3.0]])
		assert_eq(n.get_combat().terrain_count(e) - before, 3, "%s lands r stacks, never 2r" % def.id)
		assert_almost_eq(_power(n, &"greed"), greed, 0.001, "%s leaves the Greed row unchanged" % def.id)
