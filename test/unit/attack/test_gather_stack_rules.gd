extends GutTest

## The gather's two stack rules (ADR 0105), on a volley.
## Rule A: a node that went off in a hit takes no stack of that element back
## from a go-off of the same hit, its first ring and its deeper ones alike; the
## firing node still pays for it. The set is the hit's own and per element.
## Rule B: only a hit's own landing plants its element stacks.
## And the knob beside them, [member HitGatherTunables.volley_stacks_per_point].
##
## Fixture: [VolleyBoardFixture], every arrow at its target A. What a go-off
## spends and what it lands on a node are read off the go-off itself
## ([method _disc_at], [method _arc_at]), never written as numbers. Every
## hostile node is sturdy, so nothing dies and the stacks are the whole story.

const _ARROW := &"arrow"
const _STURDY := 1000000.0
const _POINTS := 1
## Anchors stand this far off: no disc and no arrow comes near one.
const _FAR := Vector2(20000.0, 20000.0)

var _f: VolleyBoardFixture
var _a: SkillNode
var _all: Array[SkillNode] = []
var _fire: Element
var _light: Element
var _disc: DiscGoOff
var _edge: EdgeGoOff
var _was_tunables: HitGatherTunables


func before_each() -> void:
	CombatWorld.reset_live()
	_was_tunables = HitGather.tunables
	_f = await VolleyBoardFixture.build(self, true)
	_a = _f.target
	_all = [_f.hub, _a]
	_all.append_array(_f.leaves)
	_all.append_array(_f.cluster)
	for leaf in _f.leaves:
		VolleyBoardFixture.set_stat(leaf, &"ranged_damage", 4.0)
		VolleyBoardFixture.set_stat(leaf, &"max_shots_per_leaf", 10.0)
	var board := _f.attacker.stat_board
	board.arrows.add(_ARROW, 30)
	board.action_points.base_value = 2.0
	board.action_points.current = 2.0
	await get_tree().process_frame
	TestPools.hold_all(self, _f.attacker, 5, 5, 5)
	_fire = ElementRoster.shared().by_id(&"fire")
	_light = ElementRoster.shared().by_id(&"lightning")
	_disc = _fire.bands[0].go_off as DiscGoOff
	_edge = _light.bands[0].go_off as EdgeGoOff


func after_each() -> void:
	HitGather.tunables = _was_tunables
	CombatWorld.reset_live()


# ── Fixture ─────────────────────────────────────────────────────────────────

## A hostile node [param offset] from A and linked to it, with [param anchors]
## far unowned nodes of its own: each raises its degree, so its threshold.
func _beside(id: StringName, offset: Vector2, anchors := 0) -> SkillNode:
	var n := _f.add_node(id, _a.position + offset, _f.hostile, [_a])
	for i in anchors:
		_f.add_node(StringName("%s_anchor_%d" % [id, i]),
				_FAR + Vector2(1000.0 * _all.size(), 1000.0 * i), null, [n])
	_all.append(n)
	return n


## Every hostile node sturdy; called once the board is whole.
func _settle() -> void:
	await get_tree().process_frame
	for n in _all:
		if n.ownership_bit(_f.attacker) == SkillNode.Ownership.HOSTILE:
			VolleyBoardFixture.set_stat(n, &"node_health", _STURDY)


func _c(n: SkillNode) -> NodeCombat:
	return CombatWorld.live().combat_for(n) as NodeCombat


func _t(n: SkillNode) -> int:
	return _c(n).terrain_threshold()


func _set_heat(n: SkillNode, to: int) -> void:
	_c(n).add_terrain(_fire, to - _c(n).terrain_t())


func _set_charge(n: SkillNode, to: int) -> void:
	_c(n).add_terrain(_light, to - _c(n).charge())


## [param n]'s own disc as it fires holding [param heat], on the live board
## (left as it was).
func _disc_at(n: SkillNode, heat: int) -> GoOffResult:
	var was := _c(n).terrain_t()
	_set_heat(n, heat)
	var none: Array[GoOffSource] = []
	var result := _disc.fire_with(CombatWorld.live(), n, TerrainRead.of(_c(n), n), none)
	_set_heat(n, was)
	return result


## [param n]'s own arc as it fires holding [param charge], on the live board
## (left as it was).
func _arc_at(n: SkillNode, charge: int) -> GoOffResult:
	var was := _c(n).charge()
	_set_charge(n, charge)
	var none: Array[GoOffSource] = []
	var result := _edge.fire_with(CombatWorld.live(), n, TerrainRead.of(_c(n), n), none)
	_set_charge(n, was)
	return result


## The fewest Charge that arcs at level 2 from [param n].
func _level_two(n: SkillNode) -> int:
	return int(pow(2.0, _edge.ladder_exponent)) * _t(n) + 1


func _plan(arrows: int, points: int) -> RangedAttackPlan:
	var plan := RangedAttackPlan.new()
	autofree(plan)
	plan.attacker = _f.attacker
	plan.set_target(_a)
	plan.ammo = [{"type": _ARROW, "count": arrows}]
	if points > 0:
		assert_true(plan.set_stacks(&"fire", points), "fixture: the stacks are set")
	assert_true(plan.is_valid(), "fixture: the volley is valid: %s" % str(plan.validate()))
	return plan


## `SkillNode -> [t, charge]` over the board as [param world] holds it.
func _stacks(world: CombatWorld) -> Dictionary:
	var out := {}
	for n in _all:
		var c := world.combat_for(n)
		out[n] = [c.terrain_t(), c.charge()]
	return out


## A volley of [param arrows] at A carrying [param points] Fire stack points,
## resolved on a shadow of the live board: its `outcome`, its `hits`, the
## `stacks` it left ([method _stacks]) and its `bill` in Fire points.
func _shoot(arrows := 1, points := 0) -> Dictionary:
	var plan := _plan(arrows, points)
	var world := CombatWorld.shadow()
	var outcome := plan.resolve_against(world)
	var out := {
		"outcome": outcome,
		"hits": outcome.hits,
		"stacks": _stacks(world),
		"bill": int(plan.element_bill().get(&"fire", 0)),
	}
	world.free_shadow()
	return out


func _heat(shot: Dictionary, n: SkillNode) -> int:
	return int(shot.stacks[n][0])


func _charge(shot: Dictionary, n: SkillNode) -> int:
	return int(shot.stacks[n][1])


## The go-offs [param hits] carry that fired from [param n], by their marks;
## from any node when [param n] is null.
func _go_offs(hits: Array, n: SkillNode = null) -> int:
	var marks: Array = []
	for h: HitInstance in hits:
		if h.blast_mark == null or marks.has(h.blast_mark):
			continue
		if n == null or h.blast_mark.centre == n:
			marks.append(h.blast_mark)
	return marks.size()


## The name of the node each go-off in [param hits] fired from, sorted.
func _centres(hits: Array) -> Array:
	var marks: Array = []
	var out: Array = []
	for h: HitInstance in hits:
		if h.blast_mark != null and not marks.has(h.blast_mark):
			marks.append(h.blast_mark)
			out.append(String(h.blast_mark.centre.name))
	out.sort()
	return out


func _depth_of(result: GoOffResult, n: SkillNode) -> int:
	for reach in result.reached:
		if reach != null and reach.node == n:
			return reach.depth
	return 0


func _knob(value: float) -> void:
	var t := _was_tunables.duplicate() as HitGatherTunables
	t.volley_stacks_per_point = value
	HitGather.tunables = t


# ── Rule A: no stack back ───────────────────────────────────────────────────

## A and B burning, each inside the other's disc, set and ready to shoot:
## `[B, A's Heat, B's Heat, A's go-off, B's go-off]`, each go-off as it fires
## in the hit (A after the arrow's stacks, B after A's effect).
func _two_burning() -> Array:
	var b := _beside(&"B", Vector2(50, 40), 2)
	await _settle()
	var a0 := _t(_a) + 2
	var b0 := _t(b) + 2
	var from_a := _disc_at(_a, a0 + _POINTS)
	var onto_b := int(from_a.effect.get(b, 0))
	assert_gt(onto_b, 0, "fixture: B is inside A's disc")
	var from_b := _disc_at(b, b0 + onto_b)
	assert_gt(int(from_b.cost.get(_a, 0)), 0, "fixture: A is inside B's disc, at a cost to B")
	assert_gt(int(from_b.effect.get(_a, 0)), 0, "fixture: and B's go-off has a stack for it")
	assert_gt(b0 + onto_b - from_b.spend(), 0, "fixture: B's spend is not clamped")
	_set_heat(_a, a0)
	_set_heat(b, b0)
	return [b, a0, b0, from_a, from_b]


func test_a_node_that_went_off_takes_no_stack_back_a_generation_later() -> void:
	var s := await _two_burning()
	var b: SkillNode = s[0]
	var from_a: GoOffResult = s[3]
	var from_b: GoOffResult = s[4]
	var shot := _shoot(1, _POINTS)
	assert_eq(_go_offs(shot.hits, _a), 1, "fixture: A goes off in the hit")
	assert_eq(_go_offs(shot.hits, b), 1, "fixture: and B after it")
	assert_eq(_heat(shot, _a), int(s[1]) + _POINTS - from_a.spend(),
			"A: its Heat, what the arrow planted, less its own spend, and nothing from B")
	assert_eq(_heat(shot, b), int(s[2]) + int(from_a.effect.get(b, 0)) - from_b.spend(),
			"B: A's stack, less its whole spend: it still pays for A")


## B and C burning beside A, inside its disc and each other's, created in
## either order: neither holds the other's stack, whichever was read first.
func _three_burning(b_first: bool) -> void:
	var spots := {&"B": Vector2(50, 40), &"C": Vector2(50, -40)}
	var order: Array[StringName] = [&"B", &"C"]
	if not b_first:
		order.reverse()
	var made := {}
	for id in order:
		made[id] = _beside(id, spots[id], 2)
	await _settle()
	var b: SkillNode = made[&"B"]
	var c: SkillNode = made[&"C"]
	var a0 := _t(_a) + 2
	var from_a := _disc_at(_a, a0 + _POINTS)
	var before := {}
	var want := {}
	for pair: Array in [[b, c], [c, b]]:
		var n: SkillNode = pair[0]
		before[n] = _t(n) + 2
		var onto := int(from_a.effect.get(n, 0))
		assert_gt(onto, 0, "fixture: %s is inside A's disc" % n.name)
		var from_n := _disc_at(n, int(before[n]) + onto)
		assert_gt(int(from_n.effect.get(pair[1], 0)), 0,
				"fixture: %s's go-off has a stack for the other" % n.name)
		want[n] = int(before[n]) + onto - from_n.spend()
		assert_gt(int(want[n]), 0, "fixture: %s's spend is not clamped" % n.name)
	_set_heat(_a, a0)
	for n: SkillNode in [b, c]:
		_set_heat(n, int(before[n]))
	var shot := _shoot(1, _POINTS)
	for n: SkillNode in [_a, b, c]:
		assert_eq(_go_offs(shot.hits, n), 1, "fixture: %s goes off in the hit" % n.name)
	assert_eq(_heat(shot, _a), a0 + _POINTS - from_a.spend(), "A takes nothing back")
	for n: SkillNode in [b, c]:
		assert_eq(_heat(shot, n), int(want[n]),
				"%s: A's stack less its own spend, none of the other's" % n.name)


func test_two_nodes_going_off_in_one_generation_hand_each_other_nothing() -> void:
	await _three_burning(true)


func test_two_nodes_going_off_in_one_generation_created_in_the_other_order() -> void:
	await _three_burning(false)


## The line A - M - Y. A arcs at level 2 and reaches Y in its second ring; Y,
## at level 2 itself, arcs two generations later with A in its second ring.
func test_a_node_that_arced_takes_no_charge_from_a_later_arcs_second_ring() -> void:
	var mid := _f.cluster[0]
	var y := _f.add_node(&"Y", mid.position + Vector2(150, 0), _f.hostile, [mid])
	_all.append(y)
	await _settle()
	for n: SkillNode in [_a, y]:
		VolleyBoardFixture.set_stat(n, &"terrain_cap_k", 16.0)
	var a0 := _level_two(_a)
	var y0 := _level_two(y)
	var from_a := _arc_at(_a, a0)
	assert_eq(from_a.power, 2, "fixture: A arcs at level 2")
	assert_eq(_depth_of(from_a, y), 2, "fixture: with Y in its second ring")
	var onto_y := int(from_a.effect.get(y, 0))
	var from_y := _arc_at(y, y0 + onto_y)
	assert_eq(from_y.power, 2, "fixture: Y arcs at level 2")
	assert_eq(_depth_of(from_y, _a), 2, "fixture: with A in its second ring")
	assert_gt(int(from_y.effect.get(_a, 0)), 0, "fixture: and a stack for it")
	assert_gt(int(from_y.cost.get(_a, 0)), 0, "fixture: at a cost to Y")
	_set_charge(_a, a0)
	_set_charge(y, y0)
	var shot := _shoot(1)
	assert_eq(_go_offs(shot.hits, _a), 1, "fixture: A arcs in the hit")
	assert_eq(_go_offs(shot.hits, y), 1, "fixture: and Y after it")
	assert_eq(_charge(shot, _a), a0 - from_a.spend(),
			"A: its own spend, and nothing from Y's second ring")
	assert_eq(_charge(shot, y), y0 + onto_y - from_y.spend(),
			"Y: A's stack less its whole spend: it still pays for A")


func test_a_node_that_went_off_through_fire_still_takes_an_arcs_charge() -> void:
	var b := _beside(&"B", Vector2(50, 40))
	await _settle()
	var a0 := _t(_a) + 2
	var b0 := _t(b) + 1
	var arc := _arc_at(b, b0)
	var onto_a := int(arc.effect.get(_a, 0))
	assert_gt(onto_a, 0, "fixture: B's arc has a stack for A")
	assert_gt(int(_disc_at(_a, a0).cost.get(b, 0)), 0, "fixture: B is inside A's disc")
	_set_heat(_a, a0)
	_set_charge(b, b0)
	var shot := _shoot(1)
	assert_eq(_go_offs(shot.hits, _a), 1, "fixture: A goes off through Fire")
	assert_eq(_go_offs(shot.hits, b), 1, "fixture: and B arcs after it")
	assert_lt(_heat(shot, _a), a0, "fixture: A spent Heat")
	assert_eq(_charge(shot, _a), onto_a, "the arc's Charge lands on A: the rule is per element")


## A burns through both arrows, holding the least Heat that leaves it burning
## after one go-off (so its second disc is its smallest). Its stack primes B in
## the first hit, B goes off and falls under its threshold; the second hit's
## stack is B's to keep.
func test_the_next_arrows_hit_starts_clean() -> void:
	var b := _beside(&"B", Vector2(50, 40))
	await _settle()
	var a0 := _t(_a) + 1
	while a0 < _c(_a).terrain_cap() and a0 - _disc_at(_a, a0).spend() <= _t(_a):
		a0 += 1
	_set_heat(_a, a0)
	_set_heat(b, _t(b))
	var one := _shoot(1)
	assert_eq(_go_offs(one.hits, _a), 1, "fixture: A goes off in the first hit")
	assert_eq(_go_offs(one.hits, b), 1, "fixture: and B, primed by A's stack")
	var again := _disc_at(_a, _heat(one, _a))
	var onto_b := int(again.effect.get(b, 0))
	assert_gt(onto_b, 0, "fixture: A still burns after one arrow, B inside its disc")
	assert_false(_heat(one, b) + onto_b > _t(b), "fixture: and its stack does not prime B again")
	var two := _shoot(2)
	assert_eq(_go_offs(two.hits, _a), 2, "fixture: A goes off in both hits")
	assert_eq(_go_offs(two.hits, b), 1, "fixture: B in the first alone")
	assert_eq(_centres(two.hits), ["B", "target", "target"], "fixture: and no other node in either")
	assert_eq(_heat(two, b), _heat(one, b) + onto_b,
			"B went off in the first hit and takes the second hit's stack")


# ── A peer agrees ───────────────────────────────────────────────────────────

func test_a_peer_rebuilds_the_same_stacks_off_the_record() -> void:
	await _two_burning()
	var plan := _plan(1, _POINTS)
	var world := CombatWorld.shadow()
	var outcome := plan.resolve_against(world)
	var want := _stacks(world)
	world.free_shadow()
	var wired: Dictionary = bytes_to_var(var_to_bytes(AttackRecord.capture(outcome, _f.graph)))
	var rebuilt := AttackRecord.rebuild(wired, _f.graph)
	var peer := CombatWorld.shadow()
	OutcomeApplier.apply(rebuilt, peer)
	var got := _stacks(peer)
	peer.free_shadow()
	for n in _all:
		assert_eq(got[n], want[n], "%s: the replay lands the resolve's stacks" % n.name)


# ── The knob ────────────────────────────────────────────────────────────────

## `[knob, points, the stacks one arrow plants]`.
func test_stacks_per_point_scales_what_an_arrow_plants_and_never_the_bill() -> void:
	await _settle()
	assert_gt(_t(_a), 2, "fixture: two stacks prime nothing")
	for row: Array in [[1.0, 1, 1], [2.0, 1, 2], [0.5, 2, 1], [0.5, 1, 0]]:
		_knob(row[0])
		var said := "%s a point, %d points" % [row[0], row[1]]
		var shot := _shoot(1, row[1])
		var rows: Array = shot.hits.filter(func(h: HitInstance) -> bool:
			return h is StatusInstance and (h as StatusInstance).def == _fire.terrain)
		assert_eq(rows.size(), 1 if row[2] > 0 else 0, "%s: the arrow's Heat row" % said)
		for r: StatusInstance in rows:
			assert_eq(r.power, float(row[2]), "%s: its power" % said)
		assert_eq(_heat(shot, _a), int(row[2]), "%s: the Heat on the target" % said)
		assert_eq(shot.bill, int(row[1]), "%s: the bill is the points" % said)
