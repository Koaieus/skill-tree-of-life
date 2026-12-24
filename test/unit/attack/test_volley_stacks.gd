extends GutTest

## A volley's stacks at the resolve: one more rider on every arrow, planting the
## stack element's terrain at the points' power. A volley has no reach of its
## own: an arrow's head carries no shape, so its only copies are the ones a
## node's own go-off makes, and a shape entry sent on the wire is dropped.
##
## Fixture: [VolleyBoardFixture] (three leaves on a hostile target with two
## hostile neighbours), armed with 30 arrows, 10 poison arrows and 5 points in
## every pool, plus `near`, a hostile node 64 px from the target, inside the
## disc the target's own Fire go-off draws.
## The Fire band's own damage is zeroed, so a copy is its arrow's amount × share.

const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _POISON_DEF := preload("res://effects/status/poison.tres")
const _POISON_AMMO := preload("res://attack/ammo/types/poison.tres")

const _ELEMENTS: Array[StringName] = [&"fire", &"ice", &"lightning"]
const _ARROW := &"arrow"
const _POISON := &"poison"
const _FIRE_POINTS := 2
const _STURDY := 1000.0
## A leaf's shot: damage lands in whole hit points, rounded up, so an amount
## whose half and quarter are whole keeps a copy at a go-off's share whole.
const _DAMAGE := 4.0

## A fog stub: a node in [member hidden] is unseen, and sensed when its value
## is true.
class _Fog extends VisionSystem:
	var hidden: Dictionary[SkillNode, bool] = {}

	func is_visible(node: SkillNode) -> bool:
		return not hidden.has(node)

	func is_sensed(node: SkillNode) -> bool:
		return hidden.get(node, true)


var _f: VolleyBoardFixture
var _near: SkillNode
var _fire: Element
var _disc: DiscGoOff
var _was_damage_per_power: float
var _poison_rider: ApplyStatusEffect


func before_each() -> void:
	CombatWorld.reset_live()
	_f = await VolleyBoardFixture.build(self, true)
	_near = _f.add_node(&"near", _f.target.position + Vector2(50, 40), _f.hostile, [_f.target])
	for leaf in _f.leaves:
		VolleyBoardFixture.set_stat(leaf, &"ranged_damage", _DAMAGE)
		VolleyBoardFixture.set_stat(leaf, &"max_shots_per_leaf", 10.0)
	var board := _f.attacker.stat_board
	board.arrows.add(_ARROW, 30)
	board.arrows.add(_POISON, 10)
	board.action_points.base_value = 2.0
	board.action_points.current = 2.0
	await get_tree().process_frame
	TestPools.hold_all(self, _f.attacker, 5, 5, 5)
	_fire = ElementRoster.shared().by_id(&"fire")
	_disc = _fire.bands[0].go_off as DiscGoOff
	_was_damage_per_power = _disc.damage_per_power
	_disc.damage_per_power = 0.0
	_poison_rider = _POISON_AMMO.on_hit_effects[0] as ApplyStatusEffect
	assert_eq(_poison_rider.def, _POISON_DEF, "fixture: the poison arrow's first rider plants poison")


func after_each() -> void:
	_disc.damage_per_power = _was_damage_per_power
	CombatWorld.reset_live()


# ── Fixture ─────────────────────────────────────────────────────────────────

func _held() -> Array[int]:
	var out: Array[int] = []
	for element in _ELEMENTS:
		out.append(ElementPool.held(_f.attacker, element))
	return out


func _sturdy(nodes: Array) -> void:
	for n: SkillNode in nodes:
		VolleyBoardFixture.set_stat(n, &"node_health", _STURDY)


func _plan(arrows: int, type: StringName = _ARROW) -> RangedAttackPlan:
	var p := RangedAttackPlan.new()
	autofree(p)
	p.attacker = _f.attacker
	p.set_target(_f.target)
	p.ammo = [{"type": type, "count": arrows}]
	return p


## [param plan] resolved on a shadow of the live world, asserted valid first:
## a plan that is not valid resolves to nothing, and nothing has no copies.
func _resolved(plan: RangedAttackPlan) -> Array[HitInstance]:
	assert_true(plan.is_valid(), "fixture: the volley is valid: %s" % str(plan.validate()))
	return plan.resolve().hits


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


## A plan minted by [param bs], aimed, firing [param arrows] base arrows with
## [param stacks] points of Fire stacks, launched: the hits of the outcome the
## launch committed.
func _launched(bs: BattleSystem, arrows: int, stacks: int) -> Array[HitInstance]:
	var committed: Array[AttackOutcome] = []
	bs.attack_committed.connect(func(o: AttackOutcome, _by: Entity) -> void: committed.append(o))
	var plan := bs.new_plan(BattleSystem.AttackMode.RANGED, _f.attacker) as RangedAttackPlan
	plan.set_target(_f.target)
	plan.ammo = [{"type": _ARROW, "count": arrows}]
	assert_true(plan.set_stacks(&"fire", stacks), "fixture: the stacks are set")
	assert_true(plan.is_valid(), "fixture: the volley is valid: %s" % str(plan.validate()))
	await bs.launch_attack(plan)
	await get_tree().process_frame
	assert_eq(committed.size(), 1, "fixture: the volley launched")
	var none: Array[HitInstance] = []
	return committed[0].hits if committed.size() == 1 else none


func _c(n: SkillNode) -> NodeCombat:
	return CombatWorld.live().combat_for(n) as NodeCombat


func _is_hostile(n: SkillNode) -> bool:
	return n.ownership_bit(_f.attacker) == SkillNode.Ownership.HOSTILE


## The volley's arrows in [param hits]: flown at the target, neither a rider
## nor a go-off's copy. Reads no [member HitInstance.paired], so it also
## answers for a launched outcome, rebuilt from its record.
func _arrows(hits: Array[HitInstance]) -> Array[HitInstance]:
	var out: Array[HitInstance] = []
	for h in hits:
		if h is DamageInstance and h.origin != null and h.target == _f.target \
				and h.blast_mark == null and not HitGather.is_burst(h):
			out.append(h)
	return out


## Every damage copy a go-off made in [param hits].
func _copies(hits: Array[HitInstance]) -> Array[HitInstance]:
	var out: Array[HitInstance] = []
	for h in hits:
		if h is DamageInstance and h.blast_mark != null and not HitGather.is_burst(h):
			out.append(h)
	return out


## [param arrow]'s damage copies on [param node].
func _copies_on(hits: Array[HitInstance], arrow: HitInstance, node: SkillNode) -> Array[HitInstance]:
	var out: Array[HitInstance] = []
	for h in _copies(hits):
		if h.target == node and h.paired == arrow:
			out.append(h)
	return out


## [param arrow]'s poison rows on [param node]: its own rider on the target, a
## copy's row anywhere else.
func _poison_on(hits: Array[HitInstance], arrow: HitInstance, node: SkillNode) -> Array[StatusInstance]:
	var out: Array[StatusInstance] = []
	for h in hits:
		var s := h as StatusInstance
		if s != null and s.def == _POISON_DEF and s.target == node and s.paired == arrow:
			out.append(s)
	return out


## The rows in [param hits] planting [param e]'s terrain.
func _terrain_rows(hits: Array[HitInstance], e: Element) -> Array[StatusInstance]:
	var out: Array[StatusInstance] = []
	for h in hits:
		var s := h as StatusInstance
		if s != null and s.def == e.terrain:
			out.append(s)
	return out


## The rows of [param rows] paired to [param arrow].
func _paired_to(rows: Array[StatusInstance], arrow: HitInstance) -> Array[StatusInstance]:
	return rows.filter(func(s: StatusInstance) -> bool: return s.paired == arrow)


## [param plan] rebuilt from its wire form with a Fire reach added to it, as a
## modified peer could send one.
func _sent_with_a_reach(plan: RangedAttackPlan) -> RangedAttackPlan:
	var d := plan.to_dict(_f.graph)
	d["shape"] = {"id": "fire", "points": _FIRE_POINTS}
	var back := RangedAttackPlan.from_dict(d, _f.graph)
	autofree(back)
	return back


# ── A volley has no reach ───────────────────────────────────────────────────

## Sized under the target's threshold: stacks that prime it set it off, and
## the copies of that go-off are the node's, not the volley's.
func test_an_arrow_carries_no_shape_and_lands_on_its_target_alone_when_nothing_goes_off() -> void:
	_sturdy([_f.target])
	var slice := _c(_f.target)
	var arrows := mini(3, slice.terrain_threshold() - slice.terrain_t() - 1)
	assert_gt(arrows, 0, "fixture: the target takes a stack an arrow and stays unprimed")
	var set_here := _plan(arrows)
	assert_true(set_here.set_stacks(&"fire", 1))
	var plans: Dictionary[String, RangedAttackPlan] = {
		"stacks alone": set_here,
		"a reach sent on the wire": _sent_with_a_reach(set_here),
	}
	for label in plans:
		var hits := _resolved(plans[label])
		var flown := _arrows(hits)
		assert_eq(flown.size(), arrows, "%s: the volley's arrows" % label)
		for arrow in flown:
			assert_true(arrow.landed(), "%s: the arrow lands on the target" % label)
			assert_null(arrow.cast_shape, "%s: its head carries no shape" % label)
			assert_eq(arrow.cast_shape_points, 0, "%s: nor a shape's points" % label)
			assert_eq(arrow.cast_shape_share, 1.0, "%s: nor a share of one" % label)
		assert_eq(_copies(hits).size(), 0, "%s: nothing went off, so no copy" % label)
		for h in hits:
			if h.target != null and _is_hostile(h.target):
				assert_eq(h.target, _f.target, "%s: every landing is on the target" % label)


func test_a_ranged_plan_never_answers_the_propagation_role() -> void:
	var set_here := _plan(3)
	assert_true(set_here.set_stacks(&"fire", 1))
	var plans: Dictionary[String, RangedAttackPlan] = {
		"stacks alone": set_here,
		"a reach sent on the wire": _sent_with_a_reach(set_here),
	}
	for label in plans:
		var plan := plans[label]
		assert_eq(plan.get_node_role(_f.target), HighlightProvider.HighlightRole.HOSTILE_TARGET,
				"%s, fixture: the target reads as the target" % label)
		assert_eq(plan.get_node_role(_near), HighlightProvider.HighlightRole.IN_RANGE,
				"%s: the hostile node beside the target is in range and no more" % label)
		for n: SkillNode in _f.nodes.values():
			assert_ne(plan.get_node_role(n), HighlightProvider.HighlightRole.PROPAGATION,
					"%s: %s is no node a reach would cover" % [label, n.name])
		assert_null(plan.get_range_visual(), "%s: and no reach ring is drawn" % label)


## The fog gate on a hostile's role, which the reach's drawing shared: a
## hostile node the viewer cannot see reads no role, sensed or not.
func test_a_fogged_hostile_reads_no_role() -> void:
	var plan := _plan(3)
	var fog := _Fog.new()
	autofree(fog)
	fog.hidden = {_near: false, _f.cluster[1]: true}
	plan.viewer_vision = fog
	assert_eq(plan.get_node_role(_f.cluster[0]), HighlightProvider.HighlightRole.IN_RANGE,
			"a seen hostile is in range")
	assert_eq(plan.get_node_role(_near), HighlightProvider.HighlightRole.NONE, "a fogged one reads nothing")
	assert_eq(plan.get_node_role(_f.cluster[1]), HighlightProvider.HighlightRole.NONE,
			"nor does one that is only sensed")


# ── The riders spread with their arrow, through a node's own go-off ─────────

## The copies are the burning target's own go-off's: the volley sets no reach.
func test_a_poison_arrows_copies_carry_its_poison() -> void:
	_sturdy([_f.target])
	var slice := _c(_f.target)
	slice.add_terrain(_fire, slice.terrain_threshold() + 2 - slice.terrain_t())
	var hits := _resolved(_plan(1, _POISON))
	var arrows := _arrows(hits)
	assert_eq(arrows.size(), 1, "the volley's one poison arrow")
	if arrows.size() != 1:
		return
	var arrow := arrows[0]
	assert_null(arrow.cast_shape, "fixture: the arrow carries no shape")
	# The burning target takes a centre copy of its own go-off, poison included:
	# the arrow's own row is the one no go-off marked.
	var own := _poison_on(hits, arrow, _f.target).filter(
			func(s: StatusInstance) -> bool: return s.blast_mark == null)
	assert_eq(own.size(), 1, "fixture: the arrow plants its own poison")
	assert_eq(_copies_on(hits, arrow, _near).size(), 1,
			"fixture: the burning target goes off onto the hostile node beside it")
	var rows := _poison_on(hits, arrow, _near)
	assert_eq(rows.size(), 1, "the copy on %s carries the poison rider" % _near.name)
	if rows.size() == 1 and own.size() == 1:
		assert_eq(rows[0].power, ceilf(own[0].power * _disc.share), "at the go-off's share")


## Only the arrow's own landing plants its stacks (ADR 0105): the node a go-off
## copies it onto takes the copy's damage, the arrow's poison at the copy's
## share and the go-off's own effect, and none of the arrow's Heat.
func test_a_go_offs_copy_carries_the_poison_and_none_of_the_arrows_stacks() -> void:
	_sturdy([_f.target, _near])
	var points := 3
	var slice := _c(_f.target)
	slice.add_terrain(_fire, slice.terrain_threshold() + 2 - slice.terrain_t())
	# The target's go-off as it fires in the hit, the arrow's stacks landed first.
	slice.add_terrain(_fire, points)
	var none: Array[GoOffSource] = []
	var effect := int(_disc.fire_with(CombatWorld.live(), _f.target,
			TerrainRead.of(slice, _f.target), none).effect.get(_near, 0))
	slice.add_terrain(_fire, -points)
	assert_gt(effect, 0, "fixture: the go-off has a stack of its own for %s" % _near.name)
	var plan := _plan(1, _POISON)
	assert_true(plan.set_stacks(&"fire", points), "fixture: the stacks are set")
	assert_true(plan.is_valid(), "fixture: the volley is valid: %s" % str(plan.validate()))
	var world := CombatWorld.shadow()
	assert_eq(world.combat_for(_near).terrain_t(), 0, "fixture: %s starts with no Heat" % _near.name)
	var hits := plan.resolve_against(world).hits
	var heat := world.combat_for(_near).terrain_t()
	world.free_shadow()
	var arrows := _arrows(hits)
	assert_eq(arrows.size(), 1, "the volley's one poison arrow")
	if arrows.size() != 1:
		return
	var arrow := arrows[0]
	assert_eq(_copies_on(hits, arrow, _near).size(), 1, "the copy lands its damage on %s" % _near.name)
	var own := _poison_on(hits, arrow, _f.target).filter(
			func(s: StatusInstance) -> bool: return s.blast_mark == null)
	var rows := _poison_on(hits, arrow, _near)
	assert_eq(rows.size(), 1, "and the arrow's poison")
	if rows.size() == 1 and own.size() == 1:
		assert_eq(rows[0].power, ceilf(own[0].power * _disc.share), "at the copy's share")
	assert_eq(heat, effect, "its Heat is the go-off's own effect: none of the arrow's %d stacks" % points)


## The copies are the burning target's own go-off's; the arrow's HOSTILE mask
## still decides who takes one.
func test_a_go_offs_copies_land_on_no_node_of_the_attacker_or_an_ally() -> void:
	_sturdy([_f.target])
	var ally := _f.world.add_entity("Ally", TestBoards.flat_entity_board(), _PLAYER_FACTION)
	await get_tree().process_frame
	var allied := _f.add_node(&"allied", _f.target.position + Vector2(0, 60), ally)
	var mine := _f.leaves[0]
	assert_eq(mine.ownership_bit(_f.attacker), SkillNode.Ownership.MINE, "fixture: a node of the attacker's")
	assert_eq(allied.ownership_bit(_f.attacker), SkillNode.Ownership.ALLY, "fixture: a node of an ally's")
	var reached := _near.position.distance_to(_f.target.position)
	for n: SkillNode in [mine, allied]:
		assert_lte(n.position.distance_to(_f.target.position), reached,
				"fixture: %s is nearer the target than %s" % [n.name, _near.name])
	var slice := _c(_f.target)
	slice.add_terrain(_fire, slice.terrain_threshold() + 2 - slice.terrain_t())
	var hits := _resolved(_plan(1))
	var arrows := _arrows(hits)
	assert_eq(arrows.size(), 1, "the volley's one arrow")
	if arrows.size() != 1:
		return
	assert_eq(_copies_on(hits, arrows[0], _near).size(), 1,
			"fixture: the burning target goes off onto the hostile node beside it")
	for h in _copies(hits):
		assert_true(_is_hostile(h.target), "no copy lands on %s" % h.target.name)


# ── The stacks ride every arrow ─────────────────────────────────────────────

func test_a_point_of_stacks_plants_one_stack_with_every_arrow() -> void:
	_sturdy([_f.target])
	for points: int in [1, 3]:
		var plan := _plan(10)
		assert_true(plan.set_stacks(&"fire", points))
		var hits := _resolved(plan)
		var arrows := _arrows(hits)
		var rows := _terrain_rows(hits, _fire)
		assert_eq(arrows.size(), 10, "the volley's 10 arrows")
		assert_eq(rows.size(), 10, "%d points: one Heat row an arrow" % points)
		for arrow in arrows:
			var own := _paired_to(rows, arrow)
			assert_eq(own.size(), 1, "one Heat row paired to each arrow")
			if own.size() == 1:
				assert_eq(own[0].power, float(points), "a stack a point")
				assert_ne(arrow.hit_key, 0, "an arrow with stacks keeps its key")
				assert_eq(own[0].hit_key, arrow.hit_key, "and its row shares it")


func test_a_poison_arrow_with_stacks_plants_its_poison_and_the_stacks() -> void:
	_sturdy([_f.target])
	var authored := _POISON_AMMO.on_hit_effects.size()
	var plan := _plan(3, _POISON)
	assert_true(plan.set_stacks(&"fire", 1))
	var hits := _resolved(plan)
	var arrows := _arrows(hits)
	assert_eq(arrows.size(), 3, "the volley's 3 poison arrows")
	for arrow in arrows:
		assert_eq(_poison_on(hits, arrow, _f.target).size(), 1, "the arrow plants its poison")
		assert_eq(_paired_to(_terrain_rows(hits, _fire), arrow).size(), 1, "and its Heat")
	assert_eq(_POISON_AMMO.on_hit_effects.size(), authored, "the ammo type's own riders are untouched")


func test_ice_stacks_plant_cold() -> void:
	_sturdy([_f.target])
	var ice := ElementRoster.shared().by_id(&"ice")
	var plan := _plan(2)
	assert_true(plan.set_stacks(&"ice", 1))
	var rows := _terrain_rows(_resolved(plan), ice)
	assert_eq(rows.size(), 2, "one Cold row an arrow")


func test_an_arrows_stacks_land_as_heat_on_its_target_alone_when_nothing_goes_off() -> void:
	_sturdy([_f.target])
	var plan := _plan(1)
	assert_true(plan.set_stacks(&"fire", 1))
	assert_true(plan.is_valid(), "fixture: the volley is valid: %s" % str(plan.validate()))
	var world := CombatWorld.shadow()
	assert_gt(world.combat_for(_f.target).terrain_threshold(), 1, "fixture: one stack primes nothing")
	for n: SkillNode in [_f.target, _near]:
		assert_eq(world.combat_for(n).terrain_t(), 0, "fixture: %s starts with no Heat" % n.name)
	var hits := plan.resolve_against(world).hits
	assert_eq(world.combat_for(_f.target).terrain_t(), 1, "one stack's Heat on the target")
	assert_eq(world.combat_for(_near).terrain_t(), 0, "and none on the node beside it")
	world.free_shadow()
	assert_eq(_copies(hits).size(), 0, "fixture: nothing went off")


# ── A cast keeps its shape ──────────────────────────────────────────────────

func test_a_casts_shape_copies_land_at_the_go_offs_share() -> void:
	_sturdy([_f.target])
	_f.attacker.stat_board.get_stat(&"crit_chance").base_value = 0.0
	# Beside the target and in the attacker's territory, so a real cast reaches.
	_f.add_node(&"caster", Vector2(300, -100), _f.attacker, [_f.target, _f.hub])
	await get_tree().process_frame
	var plan := MagicAttackPlan.new()
	autofree(plan)
	plan.attacker = _f.attacker
	plan.set_spell(TestSpells.SPARK)
	assert_true(plan.set_target(_f.target), "fixture: the cast takes the target")
	plan.set_shape(&"fire", _FIRE_POINTS)
	assert_true(plan.is_valid(), "fixture: the cast is valid: %s" % str(plan.validate()))
	var hits: Array[HitInstance] = plan.resolve().hits
	var heads: Array[HitInstance] = hits.filter(func(h: HitInstance) -> bool:
		return h is DamageInstance and h.cast_shape == _fire)
	assert_eq(heads.size(), 1, "fixture: the cast's one seed carries the shape")
	if heads.size() != 1:
		return
	var head := heads[0]
	assert_eq(head.target, _f.target, "fixture: and lands on the target")
	assert_gt(head.amount, 0.0, "fixture: with an amount a share can cut")
	var copies := _copies_on(hits, head, _near)
	assert_eq(copies.size(), 1, "the cast's shape copies onto the node in its disc")
	if copies.size() == 1:
		assert_almost_eq(copies[0].amount, head.amount * _disc.share, 0.0001,
				"at the go-off's share alone")


# ── Nothing after the kill ──────────────────────────────────────────────────

func test_no_arrow_after_the_kill_plants_a_stack() -> void:
	VolleyBoardFixture.set_stat(_f.target, &"node_health", 2.0)
	var plan := _plan(7)
	assert_true(plan.set_stacks(&"fire", 1))
	var hits := _resolved(plan)
	var rows := _terrain_rows(hits, _fire)
	assert_eq(rows.size(), 7, "every arrow was loosed with its stacks")
	var arrows := _arrows(hits)
	var vetoed := arrows.filter(func(h: HitInstance) -> bool: return not h.landed())
	assert_gt(vetoed.size(), 0, "fixture: the arrows after the kill were vetoed")
	assert_lt(vetoed.size(), 7, "fixture: and an arrow landed")
	for arrow in arrows:
		var paired := _paired_to(rows, arrow)
		assert_eq(paired.size(), 1, "every arrow pairs its own stack row")
		for row in paired:
			assert_eq(row.landed(), arrow.landed(), "a stack lands iff its arrow does")


func test_the_stacks_are_paid_whole_when_an_arrow_kills() -> void:
	VolleyBoardFixture.set_stat(_f.target, &"node_health", 2.0)
	var bs := _battle_system()
	var held := _held()
	var hits := await _launched(bs, 7, 1)
	assert_false(_is_hostile(_f.target), "fixture: the target died")
	assert_eq(_terrain_rows(hits, _fire).size(), 7, "every arrow was loosed with its stacks")
	assert_eq(_held(), [held[0] - 1, held[1], held[2]], "the stacks paid whole, once")
