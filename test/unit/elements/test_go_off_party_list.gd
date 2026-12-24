extends GutTest

## A head's incoming parties are a list (ADR 0104; ADR 0084 §3, §5; ADR 0098):
## the copy its [method HitInstance.go_off_source] answers AND the shape stamped
## on it, each when present. Per element the gather fires ONE go-off at the
## head's node with the node's read and every listed party that contributes in
## that element: Lightning adds the levels, Fire one root per party. The node
## and the copy each pay their solo bill, a shape pays nothing, and the effect
## lands while any party is primed, never on the node the copy was copied from.
##
## Heads are stamped directly: a contact given a real blade copy and a shape.
## Counts are relative to T, never literals.

const _FAR := 20000.0

## A contact whose second store is a real blade copy, handed as
## [BladeDamageInstance] hands its own.
class _Contact:
	extends DamageInstance
	var blade: BladeState = null

	func go_off_source() -> GoOffSource:
		if blade == null:
			return null
		var s := blade
		return GoOffSource.new(s, 1, s.copy_read(1),
				func(e: Element, n: int) -> void: s.spend_copy(1, e, n))


var _w: TestWorld
var _red: Entity
var _blue: Entity
var _fire: Element
var _light: Element
var _disc: DiscGoOff
var _edge: EdgeGoOff
var _was: Array = []
var _sources := 0


func before_each() -> void:
	CombatWorld.reset_live()
	_w = TestWorld.create(self)
	_red = _w.add_entity("Red")
	_blue = _w.add_entity("Blue")
	await get_tree().process_frame
	_fire = ElementRoster.shared().by_id(&"fire")
	_light = ElementRoster.shared().by_id(&"lightning")
	_disc = _fire.bands[0].go_off as DiscGoOff
	_edge = _light.bands[0].go_off as EdgeGoOff
	_was = [_disc.damage_per_power]
	_disc.damage_per_power = 0.0
	_sources = 0


func after_each() -> void:
	_disc.damage_per_power = _was[0]
	CombatWorld.reset_live()


# --- fixture -----------------------------------------------------------------

## A node at [param pos] with one far anchor of its own (a T without company).
func _at(id: String, pos: Vector2) -> SkillNode:
	var n := _w.add_node(StringName(id), pos)
	_w.link(n, _w.add_node(StringName(id + "_anchor"), pos + Vector2(0.0, _FAR)))
	return n


## A hub X at [param origin] with [param arms] chains of [param length] nodes,
## 3000 px a step: k hops out of X is `arms × k` nodes. `[X, the rest...]`.
func _arms(prefix: String, origin: Vector2, arms: int, length: int) -> Array[SkillNode]:
	var x := _w.add_node(StringName(prefix + "X"), origin)
	var out: Array[SkillNode] = [x]
	for i in arms:
		var prev := x
		for d in length:
			var n := _w.add_node(StringName("%sA%d_%d" % [prefix, i, d]),
					origin + Vector2.from_angle(TAU * i / arms) * 3000.0 * (d + 1))
			_w.link(prev, n)
			out.append(n)
			prev = n
	await _own(out)
	return out


## A hub X with [param k] linked neighbours fanned at 60 px steps out from it
## (the disc's reach splits them by distance), each with a far anchor.
func _fan(prefix: String, origin: Vector2, k: int) -> Array[SkillNode]:
	var x := _w.add_node(StringName(prefix + "X"), origin)
	var out: Array[SkillNode] = [x]
	for i in k:
		var n := _at("%sF%d" % [prefix, i], origin + Vector2.from_angle(TAU * i / k) * (60.0 * (i + 1)))
		_w.link(x, n)
		out.append(n)
	await _own(out)
	return out


func _own(nodes: Array) -> void:
	_w.allocate(_red, nodes)
	await get_tree().process_frame


func _c(n: SkillNode) -> NodeCombat:
	return CombatWorld.live().combat_for(n) as NodeCombat


func _read(n: SkillNode) -> TerrainRead:
	return TerrainRead.of(_c(n), n)


func _t(n: SkillNode) -> int:
	return _c(n).terrain_threshold()


func _heat(n: SkillNode) -> int:
	return _c(n).terrain_t()


func _charge(n: SkillNode) -> int:
	return _c(n).charge()


func _set_charge(n: SkillNode, to: int) -> void:
	_c(n).add_terrain(_light, to - _charge(n))


func _set_t(n: SkillNode, to: int) -> void:
	_c(n).add_terrain(_fire, to - _heat(n))


## A Charge count on [param n]'s T at arc level 1, at least [param least].
func _l1(n: SkillNode, least := 4) -> int:
	return clampi(maxi(_t(n) + 1, least), _t(n) + 1, 4 * _t(n))


## A blade whose vertex 1 copies a fresh source node primed by [param prime]
## (`(SkillNode) -> void`), filled as a swing fills.
func _blade(prime: Callable) -> BladeState:
	_sources += 1
	var pivot := _at("pivot%d" % _sources, Vector2(-90000.0, 9000.0 * _sources))
	var src := _at("src%d" % _sources, Vector2(-60000.0, 9000.0 * _sources))
	_w.allocate(_blue, [pivot, src])
	await get_tree().process_frame
	prime.call(src)
	var positions: Array[Vector2] = [Vector2(-400, 0), Vector2(430, 0)]
	var radii: Array[float] = [16.0, 16.0]
	var edges: Array[Vector2i] = [Vector2i(0, 1)]
	var s := BladeState.build(positions, 0, edges, radii)
	var nodes: Array[SkillNode] = [pivot, src]
	BladeVertexFill.new().fill(s, nodes)
	return s


## A copy that copied nothing primed: it answers a party, in no band.
func _inert() -> BladeState:
	return await _blade(func(_src: SkillNode) -> void: pass)


## A Lightning copy at arc level 1.
func _shocked() -> BladeState:
	return await _blade(func(src: SkillNode) -> void:
		_set_charge(src, clampi(_t(src) + 4, _t(src) + 1, 4 * _t(src))))


## A Fire copy at T + [param over].
func _burning(over: int) -> BladeState:
	return await _blade(func(src: SkillNode) -> void: _set_t(src, _t(src) + over))


## An inert copy that holds exactly T of both Charge and Heat, in no band, so a
## bill on either would show.
func _laden() -> BladeState:
	return await _blade(func(src: SkillNode) -> void:
		_fill_to_t(src, _light)
		_fill_to_t(src, _fire))


## Bring [param n] to exactly T of [param e]: held, so a bill would show, and
## not primed.
func _fill_to_t(n: SkillNode, e: Element) -> void:
	_c(n).add_terrain(e, _t(n) - _c(n).terrain_count(e))
	assert_gt(_c(n).terrain_count(e), 0, "fixture: %s holds something to bill" % n.name)
	assert_eq(_edge.level_of(_read(n)) + _disc.power_at(n, _read(n)), 0, "fixture: %s is not primed" % n.name)


func _head(d: DamageInstance, at: SkillNode, amount := 1.0) -> Array[HitInstance]:
	d.amount = amount
	d.type = DamageInstance.Type.TRUE
	d.is_head = true
	d.target = at
	d.attacker = _blue
	d.schedule_index = 0
	d.structural_key = 0.0
	var span: Array[HitInstance] = [d]
	return span


## A contact head at [param at] carrying [param s]'s copy and, with
## [param e] set, a stamped shape of [param points] beside it.
func _contact(s: BladeState, at: SkillNode, e: Element = null, points := 0,
		source_node: SkillNode = null) -> Array[HitInstance]:
	var d := _Contact.new()
	d.blade = s
	d.cast_shape = e
	d.cast_shape_points = points
	d.read_node = source_node
	return _head(d, at)


## A head with a shape and no copy: a cast's seed, or an arrow at [param share].
func _shaped(at: SkillNode, e: Element, points: int, share := 1.0, amount := 1.0) -> Array[HitInstance]:
	var d := DamageInstance.new()
	d.cast_shape = e
	d.cast_shape_points = points
	d.cast_shape_share = share
	return _head(d, at, amount)


func _land(span: Array[HitInstance]) -> Array[HitInstance]:
	var all: Array[HitInstance] = span.duplicate()
	HitGather.stage_one(span.duplicate(), CombatWorld.live(), HitQueue.over(all))
	return all


func _marks(all: Array, centre: SkillNode) -> Array:
	var out: Array = []
	for h: HitInstance in all:
		if h is DamageInstance and h.blast_mark != null and h.blast_mark.centre == centre \
				and not out.has(h.blast_mark):
			out.append(h.blast_mark)
	return out


func _copies_of(all: Array, mark: BlastMark) -> Array:
	var out: Array = []
	for h: HitInstance in all:
		if h is DamageInstance and h.blast_mark == mark and h.target != mark.centre and not out.has(h.target):
			out.append(h.target)
	return out


## The entries of [param all] on [param n], the head included.
func _on(all: Array, n: SkillNode) -> Array:
	return all.filter(func(h: HitInstance) -> bool: return h.target == n)


func _ball(x: SkillNode, hops: int) -> Array:
	var mirror: GraphMirror = x.get_graph().navigator
	return mirror.nodes_within(x, hops).keys().filter(func(n: SkillNode) -> bool: return n != x)


func _snap(nodes: Array, of: Callable) -> Dictionary:
	var out := {}
	for n: SkillNode in nodes:
		out[n] = int(of.call(n))
	return out


func _same(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for n in a:
		if not b.has(n):
			return false
	return true


func _solo_disc(x: SkillNode, read: TerrainRead) -> Array:
	var out: Array = []
	for r in _disc.fire_in(null, x, read).reached:
		out.append(r.node)
	return out


## A × (the roots of [param powers] + B) × [param x]'s radius, written out.
func _radius(x: SkillNode, powers: Array) -> float:
	var roots := 0.0
	for p: float in powers:
		roots += sqrt(p)
	return _disc.radius_a * (roots + _disc.radius_b) * x.radius


# 1 ─────────────────────────────────────────────────────────────────────────────
func test_1_a_shape_beside_an_inert_copy_reaches_its_one_hop() -> void:
	var g := await _arms("a", Vector2.ZERO, 2, 3)
	var x := g[0]
	var s := await _inert()
	assert_eq(_edge.level_of(s.copy_read(1)), 0, "fixture: the copy is inert")
	assert_eq(EdgeGoOff.level_for_points(1), 1, "fixture: 1 point is 1 hop")
	var all := _land(_contact(s, x, _light, 1))
	var marks := _marks(all, x)
	assert_eq(marks.size(), 1, "the shape goes off beside the inert copy")
	if marks.is_empty():
		return
	assert_eq((marks[0] as BlastMark).power, 1, "1 hop")
	assert_true(_same(_copies_of(all, marks[0]), _ball(x, 1)), "a copy on each hostile node within 1 hop")


# 2 ─────────────────────────────────────────────────────────────────────────────
func test_2_a_shape_beside_an_inert_copy_adds_no_stack_lands_no_centre_and_bills_nothing() -> void:
	var g := await _arms("b", Vector2.ZERO, 2, 3)
	var x := g[0]
	_fill_to_t(x, _light)
	var s := await _laden()
	var c0 := s.vertex_charge[1]
	var t0 := s.vertex_t[1]
	assert_gt(mini(c0, t0), 0, "fixture: the copy holds Charge and Heat")
	assert_eq(_edge.level_of(s.copy_read(1)), 0, "fixture: and is inert")
	var before := _snap(g, _charge)
	var all := _land(_contact(s, x, _light, 1))
	for n: SkillNode in g:
		assert_eq(_charge(n), before[n], "%s: no Charge added or taken" % n.name)
	assert_eq(_marks(all, x).size(), 1, "fixture: the shape goes off")
	assert_eq(_on(all, x).size(), 1, "the head alone on its node: no centre copy")
	assert_eq(s.vertex_charge[1], c0, "the copy's Charge is not billed")
	assert_eq(s.vertex_t[1], t0, "nor its Heat")


# 3 ─────────────────────────────────────────────────────────────────────────────
func test_3_a_shocked_copy_and_a_shape_are_one_go_off_at_two_hops() -> void:
	var g := await _arms("c", Vector2.ZERO, 2, 4)
	var x := g[0]
	_fill_to_t(x, _light)
	var s := await _shocked()
	var c0 := s.vertex_charge[1]
	assert_eq(_edge.level_of(s.copy_read(1)), 1, "fixture: the copy at L1")
	var ring := _ball(x, 1)
	var reach := _ball(x, 2)
	assert_eq([ring.size(), reach.size()], [2, 4], "fixture: 2 a hop")
	var source: SkillNode = ring[0]
	var before := _snap(g, _charge)
	var all := _land(_contact(s, x, _light, 1, source))
	var marks := _marks(all, x)
	assert_eq(marks.size(), 1, "one go-off, not two of 1")
	if marks.is_empty():
		return
	assert_eq((marks[0] as BlastMark).power, 2, "the levels add: 1 + 1")
	assert_true(_same(_copies_of(all, marks[0]), reach), "it reaches 2 hops")
	assert_eq(s.vertex_charge[1], maxi(0, c0 - _edge.void_floor - ring.size()),
			"the copy pays its solo bill: its floor and its own 1 hop")
	assert_eq(_charge(x), before[x], "the shape pays nothing, and the unprimed node nothing")
	for n: SkillNode in reach:
		assert_eq(_charge(n), before[n] + (0 if n == source else 1),
				"%s: +1 Charge, never on the copy's source node" % n.name)
	assert_eq(_on(all, x).size(), 1, "the node is not primed: no centre copy")


# 4 ─────────────────────────────────────────────────────────────────────────────
func test_4_a_shocked_node_a_shocked_copy_and_a_shape_are_one_go_off_at_three_hops() -> void:
	var g := await _arms("d", Vector2.ZERO, 2, 4)
	var x := g[0]
	_set_charge(x, _l1(x))
	var h0 := _charge(x)
	assert_eq(_edge.level_of(_read(x)), 1, "fixture: the node at L1")
	var s := await _shocked()
	var c0 := s.vertex_charge[1]
	assert_eq(_edge.level_of(s.copy_read(1)), 1, "fixture: the copy at L1")
	var ring := _ball(x, 1)
	var reach := _ball(x, 3)
	assert_eq([ring.size(), reach.size()], [2, 6], "fixture: 2 a hop")
	var before := _snap(reach, _charge)
	var all := _land(_contact(s, x, _light, 1))
	var marks := _marks(all, x)
	assert_eq(marks.size(), 1, "one go-off")
	if marks.is_empty():
		return
	assert_eq((marks[0] as BlastMark).power, 3, "node 1 + copy 1 + shape 1")
	assert_true(_same(_copies_of(all, marks[0]), reach), "it reaches 3 hops")
	assert_eq(_charge(x), maxi(0, h0 - _edge.void_floor - ring.size()), "the node pays its solo bill for its own 1 hop")
	assert_eq(s.vertex_charge[1], maxi(0, c0 - _edge.void_floor - ring.size()), "the copy pays its own")
	for n: SkillNode in reach:
		assert_eq(_charge(n), before[n] + 1, "%s: exactly +1 Charge" % n.name)


# 5 ─────────────────────────────────────────────────────────────────────────────
func test_5_a_fire_shape_beside_a_shocked_copy_is_two_go_offs_and_both_lists_land() -> void:
	var g := await _fan("e", Vector2.ZERO, 12)
	var x := g[0]
	var s := await _shocked()
	var c0 := s.vertex_charge[1]
	var ring := _ball(x, 1)
	var heat := _snap(g, _heat)
	var charge := _snap(g, _charge)
	var all := _land(_contact(s, x, _fire, 3))
	var marks := _marks(all, x)
	assert_eq(marks.size(), 2, "one go-off per element")
	if marks.size() != 2:
		return
	var first := _copies_of(all, marks[0])
	var both := _copies_of(all, marks[1]).filter(func(n: SkillNode) -> bool: return first.has(n))
	assert_gt(both.size(), 0, "fixture: a node both reach")
	var want := 1 if HitGather.tunables.dedupe_dual_reach else 2
	for n: SkillNode in both:
		assert_eq(_on(all, n).size(), want, "%s: both lists land" % n.name)
	assert_eq(s.vertex_charge[1], maxi(0, c0 - _edge.void_floor - ring.size()), "the Shocked copy pays as alone")
	for n: SkillNode in g:
		assert_eq(_heat(n), heat[n], "%s: a shape alone lands no Heat" % n.name)
	for n: SkillNode in ring:
		assert_eq(_charge(n), charge[n] + 1, "%s: the copy's arc lands +1 Charge" % n.name)


# 6 ─────────────────────────────────────────────────────────────────────────────
func test_6_a_burning_copy_and_a_fire_shape_are_one_disc_of_both_roots() -> void:
	var g := await _fan("f", Vector2.ZERO, 12)
	var x := g[0]
	_fill_to_t(x, _fire)
	var s := await _burning(9)
	var c := _disc.power_at(null, s.copy_read(1))
	assert_gt(c, 0, "fixture: the copy Burning")
	var shape := _fire.shape_power(3)
	var copy_solo := _solo_disc(x, s.copy_read(1))
	var c0 := s.vertex_t[1]
	var t0 := _heat(x)
	var everyone := g.slice(1)
	var before := _snap(everyone, _heat)
	var all := _land(_contact(s, x, _fire, 3))
	var marks := _marks(all, x)
	assert_eq(marks.size(), 1, "one disc")
	if marks.is_empty():
		return
	var mark: BlastMark = marks[0]
	assert_almost_eq(mark.reach, _radius(x, [shape, float(c)]), 0.001, "A × (√shape power + √c + B) × R")
	var reached := _copies_of(all, mark)
	assert_gt(reached.size(), copy_solo.size(), "fixture: the shape widens the copy's disc")
	assert_eq(s.vertex_t[1], maxi(0, c0 - _disc.void_floor - copy_solo.size()), "the copy pays 1 + its own disc")
	assert_eq(_heat(x), t0, "the unprimed node pays nothing")
	for n: SkillNode in reached:
		assert_eq(_heat(n), before[n] + 1, "%s: +1 Heat" % n.name)


func test_6_a_burning_node_adds_its_own_root_to_the_copy_and_the_shape() -> void:
	var g := await _fan("g", Vector2.ZERO, 12)
	var x := g[0]
	_set_t(x, _t(x) + 4)
	var n_excess := _disc.power_at(x, _read(x))
	assert_gt(n_excess, 0, "fixture: the node Burning")
	var s := await _burning(9)
	var c := _disc.power_at(null, s.copy_read(1))
	var shape := _fire.shape_power(3)
	var node_solo := _solo_disc(x, _read(x))
	var copy_solo := _solo_disc(x, s.copy_read(1))
	var t0 := _heat(x)
	var c0 := s.vertex_t[1]
	var all := _land(_contact(s, x, _fire, 3))
	var marks := _marks(all, x)
	assert_eq(marks.size(), 1, "one disc")
	if marks.is_empty():
		return
	var mark: BlastMark = marks[0]
	assert_almost_eq(mark.reach, _radius(x, [shape, float(c), float(n_excess)]), 0.001,
			"the radius gains √n")
	assert_eq(mark.power, n_excess, "power stays the node's excess")
	assert_eq(_heat(x), maxi(0, t0 - _disc.void_floor - node_solo.size()), "the node pays 1 + its own disc")
	assert_eq(s.vertex_t[1], maxi(0, c0 - _disc.void_floor - copy_solo.size()), "the copy pays 1 + its own disc")


# 7 ─────────────────────────────────────────────────────────────────────────────
func test_7_a_seed_head_with_a_shape_alone_only_reaches() -> void:
	var g := await _arms("h", Vector2.ZERO, 2, 3)
	var x := g[0]
	_fill_to_t(x, _light)
	var before := _snap(g, _charge)
	var all := _land(_shaped(x, _light, 1))
	var marks := _marks(all, x)
	assert_eq(marks.size(), 1, "one go-off")
	if marks.is_empty():
		return
	assert_eq((marks[0] as BlastMark).power, 1, "1 hop")
	assert_true(_same(_copies_of(all, marks[0]), _ball(x, 1)), "it reaches its 1 hop")
	for n: SkillNode in g:
		assert_eq(_charge(n), before[n], "%s: no cost, no effect" % n.name)
	assert_eq(_on(all, x).size(), 1, "no centre copy")


func test_7_an_arrow_head_lands_its_reach_at_its_share() -> void:
	var whole := await _arms("i", Vector2.ZERO, 2, 2)
	var half := await _arms("j", Vector2(0.0, 40000.0), 2, 2)
	var full := _land(_shaped(whole[0], _light, 1, 1.0, 64.0))
	var cut := _land(_shaped(half[0], _light, 1, 0.5, 64.0))
	var marks := _marks(cut, half[0])
	assert_eq(marks.size(), 1, "one go-off")
	assert_eq(_marks(full, whole[0]).size(), 1, "and one at the full share")
	if marks.is_empty() or _marks(full, whole[0]).is_empty():
		return
	assert_true(_same(_copies_of(cut, marks[0]), _ball(half[0], 1)), "it reaches its 1 hop")
	assert_eq([_on(full, whole[1]).size(), _on(cut, half[1]).size()], [1, 1], "a copy each on the first ring")
	if _on(full, whole[1]).is_empty() or _on(cut, half[1]).is_empty():
		return
	var at_full: DamageInstance = _on(full, whole[1])[0]
	var at_half: DamageInstance = _on(cut, half[1])[0]
	assert_gt(at_full.amount, 0.0, "fixture: a full-share copy hurts")
	assert_almost_eq(at_half.amount, at_full.amount * 0.5, 0.001, "its copies land at half a cast's")


func test_7_a_blade_contact_with_no_shape_goes_off_on_its_copy_alone() -> void:
	var g := await _arms("k", Vector2.ZERO, 2, 3)
	var x := g[0]
	_fill_to_t(x, _light)
	var s := await _shocked()
	var c0 := s.vertex_charge[1]
	var ring := _ball(x, 1)
	var before := _snap(g, _charge)
	var all := _land(_contact(s, x))
	var marks := _marks(all, x)
	assert_eq(marks.size(), 1, "one go-off")
	if marks.is_empty():
		return
	assert_eq((marks[0] as BlastMark).power, 1, "the copy's own level")
	assert_true(_same(_copies_of(all, marks[0]), ring), "it reaches the copy's 1 hop")
	assert_eq(s.vertex_charge[1], maxi(0, c0 - _edge.void_floor - ring.size()), "the copy pays its floor and its ring")
	for n: SkillNode in ring:
		assert_eq(_charge(n), before[n] + 1, "%s: +1 Charge" % n.name)
	assert_eq(_charge(x), before[x], "the unprimed node pays nothing")


func test_7_an_inert_copy_with_no_shape_is_no_go_off() -> void:
	var g := await _arms("l", Vector2.ZERO, 2, 2)
	var x := g[0]
	var s := await _inert()
	var all := _land(_contact(s, x))
	assert_eq(_marks(all, x).size(), 0, "nothing goes off")
	assert_eq(all.size(), 1, "the head alone")
