extends GutTest

## A volley's reach at the resolve: every arrow's own hit carries the volley's
## reach, so each arrow lands on the target and once on every hostile node the
## shape reaches, riders included, at the go-off's share times
## [member HitGatherTunables.volley_shape_share]. And its stacks: one more rider
## on every arrow, planting the stack element's terrain at the points' power.
##
## Fixture: [VolleyBoardFixture] (three leaves on a hostile target with two
## hostile neighbours), armed with 30 arrows, 10 poison arrows and 5 points in
## every pool, plus `near`, a hostile node 64 px from the target, and `deep` /
## `deeper`, hostile nodes 2 and 3 hops out and far outside any disc here.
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
## whose half and quarter are whole is what shows a share of 0.5.
const _DAMAGE := 4.0

var _f: VolleyBoardFixture
var _near: SkillNode
var _deep: SkillNode
var _deeper: SkillNode
var _fire: Element
var _light: Element
var _disc: DiscGoOff
var _edge: EdgeGoOff
var _was_tunables: HitGatherTunables
var _was_damage_per_power: float
var _poison_rider: ApplyStatusEffect
var _was_poison_power: float


func before_each() -> void:
	CombatWorld.reset_live()
	_f = await VolleyBoardFixture.build(self, true)
	_near = _f.add_node(&"near", _f.target.position + Vector2(50, 40), _f.hostile, [_f.target])
	_deep = _f.add_node(&"deep", Vector2(3000, 0), _f.hostile, [_f.cluster[0]])
	_deeper = _f.add_node(&"deeper", Vector2(6000, 0), _f.hostile, [_deep])
	for leaf in _f.leaves:
		VolleyBoardFixture.set_stat(leaf, &"ranged_damage", _DAMAGE)
		VolleyBoardFixture.set_stat(leaf, &"max_shots_per_leaf", 10.0)
	var board := _f.attacker.stat_board
	board.arrows.add(_ARROW, 30)
	board.arrows.add(_POISON, 10)
	board.action_points.base_value = 2.0
	board.action_points.current = 2.0
	await get_tree().process_frame
	_hold(5, 5, 5)
	_fire = ElementRoster.shared().by_id(&"fire")
	_light = ElementRoster.shared().by_id(&"lightning")
	_disc = _fire.bands[0].go_off as DiscGoOff
	_edge = _light.bands[0].go_off as EdgeGoOff
	_was_damage_per_power = _disc.damage_per_power
	_disc.damage_per_power = 0.0
	_was_tunables = HitGather.tunables
	_poison_rider = _POISON_AMMO.on_hit_effects[0] as ApplyStatusEffect
	_was_poison_power = _poison_rider.power
	assert_eq(_poison_rider.def, _POISON_DEF, "fixture: the poison arrow's first rider plants poison")


func after_each() -> void:
	_poison_rider.power = _was_poison_power
	_disc.damage_per_power = _was_damage_per_power
	HitGather.tunables = _was_tunables
	CombatWorld.reset_live()


# ── Fixture ─────────────────────────────────────────────────────────────────

func _pool(element: StringName) -> PoolStat:
	var def := StatRegistry.facet_def(element, StatDef.Role.POOL)
	var pool := _f.attacker.stat_board.get_stat(def.id) as PoolStat if def != null else null
	assert_not_null(pool, "fixture: the attacker has a %s pool" % element)
	return pool


## Make the attacker's pools hold exactly these points.
func _hold(fire: int, ice: int, lightning: int) -> void:
	var points := {&"fire": fire, &"ice": ice, &"lightning": lightning}
	for element in _ELEMENTS:
		var pool := _pool(element)
		pool.deplete(pool.current)
		pool.replenish(float(points[element]))
		assert_eq(ElementPool.held(_f.attacker, element), int(points[element]),
				"fixture: the %s pool holds %d" % [element, points[element]])


func _held() -> Array[int]:
	var out: Array[int] = []
	for element in _ELEMENTS:
		out.append(ElementPool.held(_f.attacker, element))
	return out


## The gather's tunables swapped for a set whose volley share is [param share].
func _volley_share(share: float) -> void:
	var t := HitGatherTunables.new()
	t.dedupe_dual_reach = _was_tunables.dedupe_dual_reach
	t.volley_shape_share = share
	HitGather.tunables = t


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


## A plan minted by [param bs], aimed, firing [param arrows] base arrows with a
## Fire reach and [param stacks] points of Fire stacks, launched: the hits of
## the outcome the launch committed.
func _launched(bs: BattleSystem, arrows: int, stacks: int = 0) -> Array[HitInstance]:
	var committed: Array[AttackOutcome] = []
	bs.attack_committed.connect(func(o: AttackOutcome, _by: Entity) -> void: committed.append(o))
	var plan := bs.new_plan(BattleSystem.AttackMode.RANGED, _f.attacker) as RangedAttackPlan
	plan.set_target(_f.target)
	plan.ammo = [{"type": _ARROW, "count": arrows}]
	assert_true(plan.set_reach(&"fire", _FIRE_POINTS), "fixture: the reach is set")
	if stacks > 0:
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


## Whether [param n]'s hitbox touches the disc [param points] of Fire buy
## around the unprimed target.
func _in_disc(n: SkillNode, points: int) -> bool:
	var r := _disc.shape_disc_radius(_fire.shape_power(points), 0.0, _f.target.radius)
	return n.position.distance_to(_f.target.position) <= r + n.radius


## The hostile nodes a Fire reach of [param points] copies onto.
func _hostiles_in_disc(points: int) -> Array[SkillNode]:
	var out: Array[SkillNode] = []
	for n: SkillNode in _f.nodes.values():
		if n != _f.target and _is_hostile(n) and _in_disc(n, points):
			out.append(n)
	return out


## The hostile nodes within [param hops] of the target, the target excluded.
func _hostiles_within(hops: int) -> Array[SkillNode]:
	var mirror: GraphMirror = _f.graph.navigator
	var out: Array[SkillNode] = []
	for n: SkillNode in mirror.nodes_within(_f.target, hops).keys():
		if n != _f.target and _is_hostile(n):
			out.append(n)
	return out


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


## The Heat one arrow with a Fire reach and [param stacks] points of Fire
## stacks leaves on the target and on each node the reach copied onto, read off
## the shadow it landed in; asserts that no copy carries a Heat row.
func _heat_after_one_arrow(stacks: int) -> Dictionary[SkillNode, int]:
	var reached := _hostiles_in_disc(_FIRE_POINTS)
	assert_true(reached.has(_near), "fixture: a hostile node is inside the disc")
	_hold(_FIRE_POINTS + stacks, 5, 5)
	var plan := _plan(1)
	assert_true(plan.set_reach(&"fire", _FIRE_POINTS))
	assert_true(plan.set_stacks(&"fire", stacks))
	assert_true(plan.is_valid(), "fixture: the volley is valid: %s" % str(plan.validate()))
	var read: Array[SkillNode] = [_f.target]
	read.append_array(reached)
	var world := CombatWorld.shadow()
	for n in read:
		assert_eq(world.combat_for(n).terrain_t(), 0, "fixture: %s starts with no Heat" % n.name)
	var hits := plan.resolve_against(world).hits
	var out: Dictionary[SkillNode, int] = {}
	for n in read:
		out[n] = world.combat_for(n).terrain_t()
		assert_null(world.combat_for(n).terrain_band(_fire), "fixture: the stacks prime no node")
	world.free_shadow()
	for n in reached:
		assert_eq(_copies_on(hits, _arrows(hits)[0], n).size(), 1, "fixture: the arrow copies onto %s" % n.name)
	var rows := _terrain_rows(hits, _fire)
	assert_eq(rows.size(), 1, "one Heat row, the arrow's own: no copy carries one")
	for row in rows:
		assert_eq(row.target, _f.target, "and it lands on the target")
	return out


func _marks(hits: Array[HitInstance]) -> Array[BlastMark]:
	var out: Array[BlastMark] = []
	for h in _copies(hits):
		if not out.has(h.blast_mark):
			out.append(h.blast_mark)
	return out


## Asserts every arrow in [param hits] landed and left exactly one damage copy
## on each of [param reached], at its own amount × [param share], and that no
## other copy exists.
func _assert_each_arrow_copies_onto(hits: Array[HitInstance], arrows: int,
		reached: Array[SkillNode], share: float) -> void:
	var flown := _arrows(hits)
	assert_eq(flown.size(), arrows, "the volley's %d arrows" % arrows)
	for arrow in flown:
		assert_true(arrow.landed(), "the arrow lands on the target")
		for n in reached:
			var copies := _copies_on(hits, arrow, n)
			assert_eq(copies.size(), 1, "one copy of each arrow on %s, paired to it" % n.name)
			if copies.size() == 1:
				assert_almost_eq(copies[0].amount, arrow.amount * share, 0.0001,
						"the copy on %s is the arrow's amount × %.2f" % [n.name, share])
	assert_eq(_copies(hits).size(), arrows * reached.size(), "and no copy anywhere else")


# ── 1 · the reach spreads every arrow ───────────────────────────────────────

func test_a_fire_reach_copies_every_arrow_onto_each_hostile_node_in_the_disc() -> void:
	_sturdy([_f.target])
	var reached := _hostiles_in_disc(_FIRE_POINTS)
	assert_true(reached.has(_near), "fixture: a hostile node is inside the disc")
	assert_false(reached.has(_deep), "fixture: and one is outside it")
	var plan := _plan(3)
	assert_true(plan.set_reach(&"fire", _FIRE_POINTS))
	var hits := _resolved(plan)
	_assert_each_arrow_copies_onto(hits, 3, reached, _disc.share)


func test_a_lightning_reach_copies_every_arrow_onto_each_hostile_node_within_its_level() -> void:
	_sturdy([_f.target])
	var points := 3
	var level := EdgeGoOff.level_for_points(points)
	assert_eq(level, 2, "fixture: the points buy two hops")
	var reached := _hostiles_within(level)
	assert_true(reached.has(_near) and reached.has(_deep), "fixture: hostile nodes at 1 and 2 hops")
	assert_false(reached.has(_deeper), "fixture: and one a hop past the level")
	var plan := _plan(3)
	assert_true(plan.set_reach(&"lightning", points))
	var hits := _resolved(plan)
	_assert_each_arrow_copies_onto(hits, 3, reached, _edge.share)


# ── 2 · only hostile nodes take a copy ──────────────────────────────────────

func test_a_reach_copies_onto_no_node_of_the_attacker_or_an_ally() -> void:
	_sturdy([_f.target])
	var ally := _f.world.add_entity("Ally", TestBoards.flat_entity_board(), _PLAYER_FACTION)
	await get_tree().process_frame
	var allied := _f.add_node(&"allied", _f.target.position + Vector2(0, 60), ally)
	var mine := _f.leaves[0]
	assert_eq(mine.ownership_bit(_f.attacker), SkillNode.Ownership.MINE, "fixture: a node of the attacker's")
	assert_eq(allied.ownership_bit(_f.attacker), SkillNode.Ownership.ALLY, "fixture: a node of an ally's")
	for n: SkillNode in [mine, allied, _near]:
		assert_true(_in_disc(n, _FIRE_POINTS), "fixture: %s is inside the disc" % n.name)
	var plan := _plan(1)
	assert_true(plan.set_reach(&"fire", _FIRE_POINTS))
	var hits := _resolved(plan)
	var arrow := _arrows(hits)[0]
	assert_eq(_copies_on(hits, arrow, _near).size(), 1, "the hostile node inside the shape takes a copy")
	for h in _copies(hits):
		assert_true(_is_hostile(h.target), "no copy lands on %s" % h.target.name)


# ── 3 · the riders spread with their arrow ──────────────────────────────────

func test_a_poison_arrows_copies_carry_its_poison() -> void:
	_sturdy([_f.target])
	var reached := _hostiles_in_disc(_FIRE_POINTS)
	assert_true(reached.has(_near), "fixture: a hostile node is inside the disc")
	var plan := _plan(3, _POISON)
	assert_true(plan.set_reach(&"fire", _FIRE_POINTS))
	var hits := _resolved(plan)
	var arrows := _arrows(hits)
	assert_eq(arrows.size(), 3, "the volley's 3 poison arrows")
	for arrow in arrows:
		var own := _poison_on(hits, arrow, _f.target)
		assert_eq(own.size(), 1, "fixture: the arrow plants its own poison")
		for n in reached:
			assert_eq(_copies_on(hits, arrow, n).size(), 1, "sanity: the arrow copies onto %s" % n.name)
			var rows := _poison_on(hits, arrow, n)
			assert_eq(rows.size(), 1, "the copy on %s carries the poison rider" % n.name)
			if rows.size() == 1 and own.size() == 1:
				assert_eq(rows[0].power, ceilf(own[0].power * _disc.share), "at the go-off's share")


# ── 4 · the stacks ride every arrow ─────────────────────────────────────────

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


func test_a_reach_leaves_the_stacks_on_every_node_it_copies_onto() -> void:
	_sturdy([_f.target])
	var heat := _heat_after_one_arrow(1)
	for n in heat:
		assert_eq(heat[n], 1, "one stack's Heat on %s" % n.name)


# ── 5 · the volley's shape share ────────────────────────────────────────────

func test_the_volley_share_scales_every_copy_a_reach_makes_and_never_the_arrow() -> void:
	_sturdy([_f.target])
	var whole := _arrows(_resolved(_plan(1)))[0]
	var reached := _hostiles_in_disc(_FIRE_POINTS)
	assert_true(reached.has(_near), "fixture: a hostile node is inside the disc")
	_volley_share(0.5)
	var plan := _plan(3)
	assert_true(plan.set_reach(&"fire", _FIRE_POINTS))
	var hits := _resolved(plan)
	_assert_each_arrow_copies_onto(hits, 3, reached, _disc.share * 0.5)
	for arrow in _arrows(hits):
		assert_almost_eq(arrow.amount, whole.amount, 0.0001, "the arrow's own amount is whole")
		assert_almost_eq(arrow.effective_amount, whole.effective_amount, 0.0001,
				"and so is what it lands")


func test_the_volley_share_reaches_the_nodes_a_reach_lands_a_hop_later() -> void:
	_sturdy([_f.target])
	var points := 3
	var reached := _hostiles_within(EdgeGoOff.level_for_points(points))
	assert_true(reached.has(_deep), "fixture: a hostile node 2 hops out, landed a generation later")
	_volley_share(0.5)
	var plan := _plan(2)
	assert_true(plan.set_reach(&"lightning", points))
	var hits := _resolved(plan)
	_assert_each_arrow_copies_onto(hits, 2, reached, _edge.share * 0.5)


func test_the_volley_share_rounds_a_copys_poison_up() -> void:
	_sturdy([_f.target])
	# An authored power of 1 rounds back up to 1 at any share: plant 3.
	_poison_rider.power = 3.0
	_volley_share(0.5)
	var plan := _plan(2, _POISON)
	assert_true(plan.set_reach(&"fire", _FIRE_POINTS))
	var hits := _resolved(plan)
	var arrows := _arrows(hits)
	assert_eq(arrows.size(), 2, "the volley's 2 poison arrows")
	for arrow in arrows:
		var own := _poison_on(hits, arrow, _f.target)
		var rows := _poison_on(hits, arrow, _near)
		assert_eq(own.size(), 1, "fixture: the arrow plants its own poison")
		assert_eq(rows.size(), 1, "the copy carries the poison rider")
		if own.size() == 1 and rows.size() == 1:
			var p := own[0].power
			assert_gt(p, 1.0, "fixture: a poison power the half share can shrink")
			assert_eq(rows[0].power, ceilf(p * _disc.share * 0.5),
					"the copy's poison is ceil(p × share × volley share)")


func test_the_volley_share_rounds_a_reached_nodes_stacks_up() -> void:
	_sturdy([_f.target])
	_volley_share(0.5)
	for points: int in [1, 4]:
		var heat := _heat_after_one_arrow(points)
		for n in heat:
			var want := points if n == _f.target else ceili(points * _disc.share * 0.5)
			assert_eq(heat[n], want, "%d points of stacks leave %d on %s" % [points, want, n.name])


func test_the_volley_share_leaves_a_casts_shape_copies_whole() -> void:
	_sturdy([_f.target])
	_f.attacker.stat_board.get_stat(&"crit_chance").base_value = 0.0
	# Beside the target and in the attacker's territory, so a real cast reaches.
	_f.add_node(&"caster", Vector2(300, -100), _f.attacker, [_f.target, _f.hub])
	await get_tree().process_frame
	_volley_share(0.5)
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


func test_the_volley_share_leaves_a_reachless_volley_at_a_primed_node_alone() -> void:
	_sturdy([_f.target])
	var slice := _c(_f.target)
	slice.add_terrain(_fire, slice.terrain_threshold() + 2 - slice.terrain_t())
	_volley_share(0.5)
	var hits := _resolved(_plan(1))
	var arrow := _arrows(hits)[0]
	var copies := _copies_on(hits, arrow, _near)
	assert_eq(copies.size(), 1, "fixture: the burning target goes off onto the node beside it")
	for h in _copies(hits):
		assert_almost_eq(h.amount, arrow.amount * _disc.share, 0.0001,
				"a primed node's own go-off copies at its share alone")


func test_the_volley_share_scales_a_go_off_that_sums_the_reach_with_a_primed_node() -> void:
	_sturdy([_f.target])
	var slice := _c(_f.target)
	slice.add_terrain(_fire, slice.terrain_threshold() + 2 - slice.terrain_t())
	_volley_share(0.5)
	var plan := _plan(1)
	assert_true(plan.set_reach(&"fire", _FIRE_POINTS))
	var hits := _resolved(plan)
	var arrow := _arrows(hits)[0]
	# Only the go-off at the target: one a copy sets off elsewhere is whole.
	var summed: Array[HitInstance] = []
	for h in _copies(hits):
		if h.blast_mark.centre == _f.target:
			summed.append(h)
	assert_eq(_marks(summed).size(), 1, "fixture: the reach and the burning target go off once, summed")
	assert_true(summed.any(func(h: HitInstance) -> bool: return h.target == _f.target),
			"fixture: the primed target takes its centre copy, so its own band took part")
	assert_true(summed.any(func(h: HitInstance) -> bool: return h.target == _near),
			"fixture: and the go-off reaches the node beside it")
	for h in summed:
		assert_almost_eq(h.amount, arrow.amount * _disc.share * 0.5, 0.0001,
				"every copy of the summed go-off, the centre copy included, lands at share × the volley's")


# ── 6 · nothing after the kill ──────────────────────────────────────────────

func test_no_arrow_after_the_kill_makes_a_copy_and_the_bill_is_paid_whole() -> void:
	_sturdy(_f.cluster + [_near])
	VolleyBoardFixture.set_stat(_f.target, &"node_health", 2.0)
	var bs := _battle_system()
	var held := _held()
	var hits := await _launched(bs, 7)
	var arrows := _arrows(hits)
	assert_eq(arrows.size(), 7, "the volley's 7 arrows")
	var landed := arrows.filter(func(h: HitInstance) -> bool: return h.landed())
	assert_false(_is_hostile(_f.target), "fixture: the target died")
	assert_gt(landed.size(), 0, "fixture: an arrow landed")
	assert_lt(landed.size(), 7, "fixture: and the arrows after the kill were vetoed")
	assert_eq(_marks(hits).size(), landed.size(),
			"one go-off per arrow that landed, none for an arrow after the kill")
	assert_eq(_held(), [held[0] - _FIRE_POINTS, held[1], held[2]], "the reach was paid whole, once")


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
		for row in _paired_to(rows, arrow):
			assert_eq(row.landed(), arrow.landed(), "a stack lands iff its arrow does")


func test_the_stacks_are_paid_whole_with_the_reach_when_an_arrow_kills() -> void:
	_sturdy(_f.cluster + [_near])
	VolleyBoardFixture.set_stat(_f.target, &"node_health", 2.0)
	var bs := _battle_system()
	var held := _held()
	var hits := await _launched(bs, 7, 1)
	assert_false(_is_hostile(_f.target), "fixture: the target died")
	assert_eq(_terrain_rows(hits, _fire).size(), 7, "every arrow was loosed with its stacks")
	assert_eq(_held(), [held[0] - _FIRE_POINTS - 1, held[1], held[2]], "reach and stacks paid whole, once")


# ── 7 · a reach's copies use no leaf shot ───────────────────────────────────

func test_a_three_arrow_volley_with_a_reach_uses_three_leaf_shots() -> void:
	_sturdy([_f.target])
	var bs := _battle_system()
	var before := 0
	for leaf in _f.leaves:
		before += leaf.shots_left()
	var hits := await _launched(bs, 3)
	assert_gt(_copies(hits).size(), 3, "sanity: the reach made more copies than there are arrows")
	var after := 0
	for leaf in _f.leaves:
		after += leaf.shots_left()
	assert_eq(before - after, 3, "three arrows, three leaf shots, whatever the reach copied")
