extends GutTest

## A volley's reach in the aim-time highlight: [RangedAttackPlan] draws it on
## the committed target as a cast draws its shape. Fire is one
## [RangeVisual.Ring] of [method DiscGoOff.shape_disc_radius] of the reach
## alone, carrying Fire's identity, and PROPAGATION on every hostile, seen node
## the disc's own gather ([method DiscGoOff.within]) takes in; Lightning is
## PROPAGATION on every hostile, seen node within
## [method EdgeGoOff.level_for_points] hops. What a fogged node answers is
## pinned here too: no role at all, reach or none.
##
## Fixture: [VolleyBoardFixture] (a hostile target linked to `hostile_a` and
## `hostile_b`), plus `deep` / `deeper` / `far` hostile 2, 3 and 4 hops out, and
## three nodes one hop from the target that a volley cannot land on: `mine`,
## `ally`, `neutral`.

const _PLAYER_FACTION := preload("res://entity/factions/player.tres")

const _NONE := HighlightProvider.HighlightRole.NONE
const _IN_RANGE := HighlightProvider.HighlightRole.IN_RANGE
const _PROPAGATION := HighlightProvider.HighlightRole.PROPAGATION
const _HOSTILE_TARGET := HighlightProvider.HighlightRole.HOSTILE_TARGET

var _f: VolleyBoardFixture
var _deep: SkillNode
var _deeper: SkillNode
var _far: SkillNode
var _mine: SkillNode
var _ally: SkillNode
var _neutral: SkillNode


## A fog stub: a node in [member hidden] is unseen, and sensed when its value
## is true.
class _Fog extends VisionSystem:
	var hidden: Dictionary[SkillNode, bool] = {}

	func is_visible(node: SkillNode) -> bool:
		return not hidden.has(node)

	func is_sensed(node: SkillNode) -> bool:
		return hidden.get(node, true)


func before_each() -> void:
	CombatWorld.reset_live()
	_f = await VolleyBoardFixture.build(self, true)
	_deep = _f.add_node(&"deep", Vector2(3000, 0), _f.hostile, [_f.cluster[0]])
	_deeper = _f.add_node(&"deeper", Vector2(6000, 0), _f.hostile, [_deep])
	_far = _f.add_node(&"far", Vector2(9000, 0), _f.hostile, [_deeper])
	# Two links inside the territory: one would make it a shooter, and this
	# way leaf_0 stops being one, which leaves two.
	_mine = _f.add_node(&"mine", Vector2(300, 3000), _f.attacker, [_f.hub, _f.leaves[0], _f.target])
	_neutral = _f.add_node(&"neutral", Vector2(0, 3000), null, [_f.target])
	var friend := _f.world.add_entity("Friend", TestBoards.flat_entity_board(), _PLAYER_FACTION)
	await get_tree().process_frame
	_ally = _f.add_node(&"ally", Vector2(0, 6000), friend, [_f.target])
	assert_eq(_ally.ownership_bit(_f.attacker), SkillNode.Ownership.ALLY, "fixture: an ally's node")
	_f.assert_firing_positions(2)


func after_each() -> void:
	CombatWorld.reset_live()


func _plan() -> RangedAttackPlan:
	var p := RangedAttackPlan.new()
	autofree(p)
	p.attacker = _f.attacker
	assert_true(p.set_target(_f.target), "fixture: the target is legal")
	return p


func _fog(plan: RangedAttackPlan, hidden: Dictionary[SkillNode, bool]) -> void:
	var fog := _Fog.new()
	autofree(fog)
	fog.hidden = hidden
	plan.viewer_vision = fog


func _rings(plan: RangedAttackPlan) -> Array:
	var visual := plan.get_range_visual()
	return [] if visual == null else visual.rings


## The names of the nodes [param plan] paints PROPAGATION, sorted.
func _painted(plan: RangedAttackPlan) -> Array[String]:
	var out: Array[String] = []
	for id in _f.nodes:
		if plan.get_node_role(_f.nodes[id]) == _PROPAGATION:
			out.append(String(id))
	out.sort()
	return out


func _names(ids: Array) -> Array[String]:
	var out: Array[String] = []
	for id in ids:
		out.append(String(id))
	out.sort()
	return out


func _fire() -> Element:
	return ElementRoster.shared().by_id(&"fire")


func _disc() -> DiscGoOff:
	for band in _fire().bands:
		if band != null and band.go_off is DiscGoOff:
			return band.go_off
	return null


func _fire_radius(points: int, of: SkillNode) -> float:
	var disc := _disc()
	return -1.0 if disc == null else disc.shape_disc_radius(_fire().shape_power(points), 0.0, of.radius)


## What a Fire reach of [param points] takes in around the target, read from
## the query the disc's go-off runs at the strike.
func _fire_gather(points: int) -> Array[SkillNode]:
	return _disc().within(_f.target, _fire_radius(points, _f.target))


## The names of the hostile nodes in [method _fire_gather], sorted.
func _fire_hostiles(points: int) -> Array[String]:
	var out: Array[String] = []
	for n in _fire_gather(points):
		if n.ownership_bit(_f.attacker) == SkillNode.Ownership.HOSTILE:
			out.append(String(_f.nodes.find_key(n)))
	out.sort()
	return out


# ── Fire ────────────────────────────────────────────────────────────────────

func test_a_fire_reach_puts_one_ring_on_the_target() -> void:
	var plan := _plan()
	for points: int in [1, 4]:
		plan.set_reach(&"fire", points)
		var rings := _rings(plan)
		assert_eq(rings.size(), 1, "%d points: exactly one ring" % points)
		if rings.size() != 1:
			continue
		var ring: RangeVisual.Ring = rings[0]
		assert_eq(ring.position, _f.target.global_position, "centred on the target")
		assert_almost_eq(ring.radius, _fire_radius(points, _f.target), 0.001,
				"%d points: the reach's own disc" % points)
	assert_eq(_rings(plan).size(), 1, "a repaint still draws exactly one")


func test_a_fire_reach_paints_the_hostiles_its_disc_takes_in() -> void:
	var plan := _plan()
	for points: int in [1, 3]:
		plan.set_reach(&"fire", points)
		var want := _fire_hostiles(points)
		assert_gt(want.size(), 0, "fixture: %d points take a hostile in" % points)
		assert_eq(_painted(plan), want, "%d points: the disc's own gather" % points)
	assert_ne(_fire_hostiles(1), _fire_hostiles(3), "fixture: a wider reach takes more in")
	assert_false(_fire_gather(3).has(_deep), "fixture: deep is outside the disc")
	assert_eq(plan.get_node_role(_deep), _IN_RANGE, "a hostile outside it stays a candidate")
	assert_eq(plan.get_node_role(_f.target), _HOSTILE_TARGET, "the target keeps its role")


func test_a_fire_reach_paints_only_what_the_volley_lands_on_and_the_viewer_sees() -> void:
	# Unlinked, so the firing squad and the hop sets stay as the fixture built
	# them; added before the plan's first read, which caches the gather.
	var near_ally := _f.add_node(&"near_ally", _f.target.position + Vector2(0, -120), _ally.owned_by)
	var near_neutral := _f.add_node(&"near_neutral", _f.target.position + Vector2(80, -120))
	var plan := _plan()
	plan.set_reach(&"fire", 3)
	var gather := _fire_gather(3)
	for n: SkillNode in [near_ally, near_neutral, _f.cluster[0], _f.cluster[1]]:
		assert_true(gather.has(n), "fixture: %s is inside the disc" % n.name)
	var own := 0
	for n in gather:
		if n.owned_by == _f.attacker:
			own += 1
			assert_ne(plan.get_node_role(n), _PROPAGATION, "%s: the attacker's own" % n.name)
	assert_gt(own, 0, "fixture: the disc takes in a node of the attacker's")
	assert_eq(plan.get_node_role(near_ally), _NONE, "an ally's node reads no reach role")
	assert_eq(plan.get_node_role(near_neutral), _NONE, "nor an unowned one")
	assert_eq(plan.get_node_role(_f.cluster[0]), _PROPAGATION, "control: a seen hostile paints")
	assert_eq(plan.get_node_role(_f.cluster[1]), _PROPAGATION, "control: and the other")
	_fog(plan, {_f.cluster[0]: false, _f.cluster[1]: true})
	assert_eq(plan.get_node_role(_f.cluster[0]), _NONE, "a dark one has no role")
	assert_eq(plan.get_node_role(_f.cluster[1]), _NONE, "nor has a sensed one")


## A leaf's range circle is no [RangeVisual.Ring] at all (the node overlay
## draws it); the ring a finder answers is the range circle that is one.
func test_the_ring_says_whose_shape_it_is() -> void:
	var plan := _plan()
	plan.set_reach(&"fire", 2)
	assert_not_null(_fire().identity, "fixture: Fire has an identity")
	var rings := _rings(plan)
	assert_eq(rings.size(), 1, "one ring")
	if rings.size() == 1:
		assert_eq((rings[0] as RangeVisual.Ring).identity, _fire().identity, "Fire's identity")
	assert_eq(ShapeReach.of(_fire(), 2, _f.target).element, _fire(), "the reach carries its element")
	var finder := EuclideanRangeFinder.new()
	var circles := finder.get_visual(_f.attacker, _f.hub).rings
	assert_eq(circles.size(), 1, "fixture: a finder's range circle")
	if circles.size() == 1:
		assert_null(circles[0].identity, "a range circle carries none")


func test_the_ring_follows_the_target() -> void:
	var plan := _plan()
	plan.set_reach(&"fire", 2)
	_rings(plan)
	plan.set_target(_deep)
	var rings := _rings(plan)
	assert_eq(rings.size(), 1, "one ring")
	if rings.size() == 1:
		assert_eq((rings[0] as RangeVisual.Ring).position, _deep.global_position, "on the new target")


func test_a_burning_target_draws_the_reach_alone() -> void:
	var plan := _plan()
	var fire := ElementRoster.shared().by_id(&"fire")
	var c := _f.target.get_combat()
	c.add_terrain(fire, c.terrain_threshold() + 4)
	assert_not_null(c.terrain_band(fire), "fixture: the target is Burning")
	plan.set_reach(&"fire", 3)
	var rings := _rings(plan)
	assert_eq(rings.size(), 1, "one ring")
	if rings.size() == 1:
		assert_almost_eq((rings[0] as RangeVisual.Ring).radius, _fire_radius(3, _f.target), 0.001,
				"no add-up with the target's own excess")


# ── Lightning ───────────────────────────────────────────────────────────────

## Points between two paid levels reach what the lower one buys.
func test_a_lightning_reach_paints_the_hostiles_within_its_level() -> void:
	var plan := _plan()
	var one := [&"hostile_a", &"hostile_b"]
	var two := one + [&"deep"]
	var three := two + [&"deeper"]
	var want := {1: one, 2: one, 3: two, 5: two, 6: three, 10: three + [&"far"]}
	for points: int in want:
		plan.set_reach(&"lightning", points)
		assert_eq(_painted(plan), _names(want[points]), "%d points" % points)
	assert_eq(plan.get_node_role(_f.target), _HOSTILE_TARGET, "the target keeps its role")
	assert_eq(_rings(plan).size(), 0, "a Lightning reach draws no ring")


func test_a_hostile_past_the_reach_stays_a_candidate() -> void:
	var plan := _plan()
	plan.set_reach(&"lightning", 1)
	assert_eq(plan.get_node_role(_f.cluster[0]), _PROPAGATION, "1 hop")
	assert_eq(plan.get_node_role(_deep), _IN_RANGE, "2 hops")


## The drawing against the resolve itself, not against the formula.
func test_what_is_painted_is_what_the_volley_lands_on() -> void:
	var plan := _plan()
	_f.attacker.stat_board.arrows.add(&"arrow", 1)
	plan.ammo = [{"type": &"arrow", "count": 1}]
	TestPools.hold(self, _f.attacker, &"lightning", 3)
	for n: SkillNode in _f.nodes.values():
		if n.ownership_bit(_f.attacker) == SkillNode.Ownership.HOSTILE:
			VolleyBoardFixture.set_stat(n, &"node_health", 1000.0)
	for points: int in [2, 3]:
		plan.set_reach(&"lightning", points)
		assert_true(plan.is_valid(), "fixture: a valid volley: %s" % str(plan.validate()))
		var landed: Dictionary[String, bool] = {}
		for hit in plan.resolve().hits:
			if hit is DamageInstance and hit.target != _f.target:
				landed[String(_f.nodes.find_key(hit.target))] = true
		assert_gt(landed.size(), 0, "fixture: the reach lands")
		assert_eq(_painted(plan), _names(landed.keys()), "%d points" % points)


# ── Fog ─────────────────────────────────────────────────────────────────────

func test_a_fogged_node_inside_the_reach_gets_no_role() -> void:
	var plan := _plan()
	plan.set_reach(&"lightning", 3)
	_fog(plan, {_f.cluster[1]: false, _deep: true})
	assert_eq(_painted(plan), _names([&"hostile_a"]), "only the seen one paints")
	assert_eq(plan.get_node_role(_f.cluster[1]), _NONE, "a dark one has no role")
	assert_eq(plan.get_node_role(_deep), _NONE, "nor has a sensed one")


func test_a_fogged_hostile_is_no_candidate_without_a_reach() -> void:
	var plan := _plan()
	_fog(plan, {_deep: false})
	assert_eq(plan.get_node_role(_f.cluster[0]), _IN_RANGE, "a seen hostile is a candidate")
	assert_eq(plan.get_node_role(_deep), _NONE, "a fogged one is not")


# ── Nothing to draw ─────────────────────────────────────────────────────────

func test_clearing_the_reach_clears_the_drawing() -> void:
	var plan := _plan()
	assert_null(plan.get_range_visual(), "no reach, no visual")
	plan.set_reach(&"lightning", 1)
	assert_eq(_painted(plan).size(), 2, "control: the reach paints")
	plan.set_reach(&"fire", 1)
	assert_eq(_painted(plan), _fire_hostiles(1), "another element replaces it")
	assert_eq(_fire_hostiles(1).size(), 1, "fixture: with a set of its own")
	assert_eq(_rings(plan).size(), 1, "control: the reach rings")
	plan.clear_reach()
	assert_eq(_rings(plan).size(), 0, "cleared: no ring")
	assert_eq(_painted(plan).size(), 0, "cleared: no node")


func test_no_target_draws_nothing() -> void:
	var plan := _plan()
	plan.set_reach(&"fire", 2)
	assert_eq(_rings(plan).size(), 1, "control: a target draws")
	plan.reset()
	assert_eq(_rings(plan).size(), 0, "no target, no ring")
	plan.set_reach(&"lightning", 3)
	assert_eq(_painted(plan).size(), 0, "no target, no node")


func test_a_scout_shot_draws_nothing() -> void:
	var plan := _plan()
	plan.set_reach(&"lightning", 3)
	assert_eq(_painted(plan).size(), 3, "control: a visible target draws")
	_fog(plan, {_f.target: true})
	assert_true(plan.is_scout_shot(), "fixture: the target is sensed only")
	assert_eq(_painted(plan).size(), 0, "a scout shot paints no node")
	plan.set_reach(&"fire", 3)
	assert_eq(_rings(plan).size(), 0, "nor a ring")
