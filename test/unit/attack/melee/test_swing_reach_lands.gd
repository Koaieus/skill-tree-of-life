extends GutTest

## A swing's reach at the resolve: every vertex contact lands on its node and,
## through its own go-off, once on every hostile node the reach takes in, its
## addon stacks with it, at the go-off's share times
## [member HitGatherTunables.swing_shape_share]. The plan's half (verbs, bill,
## refusals, wire) is test_swing_reach_plan.gd's.
##
## Board: a star blade of the attacker's, pivot Source with V1 on a short
## spoke and V2, V3 on long ones, each driven off the pivot, so none whips.
## Hostile X and Y stand where a free swing took V1 and V2. X - Y are linked;
## X also links A and B, Y also C and D, all four parked far off.

const _HEAT := preload("res://skill_node/addons/defs/heat_addon.tscn")
const _CATALOG := preload("res://attack/melee/temp_upgrade_catalog.tres")
const _PLAYER_FACTION := preload("res://entity/factions/player.tres")
const _ELEMENTS: Array[StringName] = [&"fire", &"ice", &"lightning"]
## Large, so the whole hit points a landing rounds to blur no share.
const _DAMAGE := 1000.0
const _STURDY := 1000000.0
const _FIRE_POINTS := 5

var _graph: Graph
var _bs: BattleSystem
var _attacker: Entity
var _source: SkillNode
var _v: Array[SkillNode]
var _x: SkillNode
var _y: SkillNode
var _a: SkillNode
var _b: SkillNode
var _c: SkillNode
var _d: SkillNode
var _light: Element
var _fire: Element
var _was_tunables: HitGatherTunables
## Where the free swing took V1 and V2 at its middle sample: every test's
## board is the same, so it is swung once.
var _spots: Array[Vector2] = []


func before_each() -> void:
	CombatWorld.reset_live()
	_was_tunables = HitGather.tunables
	_light = ElementRoster.shared().by_id(&"lightning")
	_fire = ElementRoster.shared().by_id(&"fire")
	var world := TestWorld.create(self)
	_graph = world.graph
	_source = world.add_node(&"Source", Vector2.ZERO)
	_v = []
	var spokes: Array[Vector2] = [
			Vector2(150, 0), Vector2.from_angle(0.5) * 320.0, Vector2.from_angle(1.0) * 320.0]
	for i in 3:
		_v.append(world.add_node(StringName("V%d" % (i + 1)), spokes[i]))
		world.link(_source, _v[i])
	_x = world.add_node(&"X", Vector2(5000, 5000))
	_y = world.add_node(&"Y", Vector2(6000, 5000))
	_a = world.add_node(&"A", Vector2(5000, 7000))
	_b = world.add_node(&"B", Vector2(5000, 9000))
	_c = world.add_node(&"C", Vector2(7000, 7000))
	_d = world.add_node(&"D", Vector2(7000, 9000))
	for pair: Array in [[_x, _y], [_x, _a], [_x, _b], [_y, _c], [_y, _d]]:
		world.link(pair[0], pair[1])
	var alloc := world.allocator()
	var tm: TurnManager = autofree(TurnManager.new())
	add_child(tm)
	_bs = autofree(BattleSystem.new())
	FastPresentation.on_battle_system(_bs)
	_bs.temp_upgrade_catalog = _CATALOG
	_bs.spell_catalog = TestSpells.CATALOG
	_bs.turn_manager = tm
	_bs.allocation_system = alloc
	_bs.graph = _graph
	_bs.instant_mutation = true
	add_child(_bs)

	_attacker = world.add_entity("Attacker", _board())
	var hostile := world.add_entity("Hostile", _board(), _PLAYER_FACTION)
	await get_tree().process_frame
	alloc.force_allocate(_attacker, _source)
	_attacker.core_location = _source
	for v in _v:
		alloc.force_allocate(_attacker, v)
		VolleyBoardFixture.set_stat(v, &"blade_damage", _DAMAGE)
	for n in _hostiles():
		alloc.force_allocate(hostile, n)
		VolleyBoardFixture.set_stat(n, &"node_health", _STURDY)
	hostile.core_location = _d
	tm.start_turn(_attacker)
	TestPools.hold_all(self, _attacker, 5, 0, 5)
	await _place_targets()


func after_each() -> void:
	HitGather.tunables = _was_tunables
	CombatWorld.reset_live()


# ── Fixture ─────────────────────────────────────────────────────────────────

func _board() -> EntityStatBoard:
	var board := TestBoards.flat_entity_board()
	board.get_stat(&"crit_chance").base_value = 0.0
	board.blade_size.base_value = 10.0
	return board


func _hostiles() -> Array[SkillNode]:
	return [_x, _y, _a, _b, _c, _d]


## X and Y moved onto points a swing that met nothing took V1 and V2 through.
func _place_targets() -> void:
	if _spots.is_empty():
		await _physics()
		var free := _plan()
		assert_eq(_contacts(free, _resolved(free)), [], "fixture: the free swing meets nothing")
		var samples := free.last_trajectory.samples
		var mid: PackedVector2Array = samples[roundi(samples.size() * 0.5)]
		_spots = [mid[1], mid[2]]
		free.reset()
	_x.global_position = _spots[0]
	_y.global_position = _spots[1]
	await _physics()


## The swing's sweep queries the physics space, which moves a tick later.
func _physics() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame


func _held() -> Array[int]:
	var out: Array[int] = []
	for element in _ELEMENTS:
		out.append(ElementPool.held(_attacker, element))
	return out


func _plan(element: StringName = &"", points := 0) -> MeleeAttackPlan:
	var plan := _bs.new_plan(BattleSystem.AttackMode.MELEE, _attacker) as MeleeAttackPlan
	plan.set_pivot(_source)
	for v in _v:
		plan.toggle_member(v)
	assert_eq(plan.blade_nodes, _v, "fixture: every vertex is on the blade")
	if points > 0:
		assert_true(plan.set_reach(element, points), "fixture: the reach is taken")
	return plan


## [param plan] landed on [param world], or on a shadow of its own; asserted
## valid first: a plan that is not valid resolves to nothing.
func _resolved(plan: MeleeAttackPlan, world: CombatWorld = null) -> Array[HitInstance]:
	assert_eq(plan.validate(), [] as Array[String], "fixture: the swing is valid")
	var on := world if world != null else CombatWorld.shadow()
	var hits := plan.resolve_against(on).hits
	if world == null:
		on.free_shadow()
	return hits


## `[vertex, node]` of every vertex contact of [param plan]'s last resolve,
## in vertex order. [param _hits] only orders the resolve before the read.
func _contacts(plan: MeleeAttackPlan, _hits: Array[HitInstance]) -> Array:
	var out: Array = []
	for ev in plan.last_events:
		if not ev.is_edge_hit():
			out.append([ev.particle_idx, String((ev.target as SkillNode).name)])
	out.sort()
	return out


func _assert_met(plan: MeleeAttackPlan, hits: Array[HitInstance]) -> void:
	assert_eq(_contacts(plan, hits), [[1, "X"], [2, "Y"], [3, "Y"]],
			"fixture: V1 meets X, V2 and V3 meet Y, and nothing else is met")


func _damage(hits: Array[HitInstance]) -> Array[HitInstance]:
	return hits.filter(func(h: HitInstance) -> bool: return h is DamageInstance and h.landed())


## Landings on X, Y, A, B, C, D, in that order.
func _counts(hits: Array[HitInstance]) -> Array[int]:
	var out: Array[int] = []
	for n in _hostiles():
		out.append(_damage(hits).filter(
				func(h: HitInstance) -> bool: return h.target == n).size())
	return out


func _heads(hits: Array[HitInstance]) -> Array[HitInstance]:
	return _damage(hits).filter(func(h: HitInstance) -> bool: return h is BladeDamageInstance \
			and h.blast_mark == null)


func _copies(hits: Array[HitInstance]) -> Array[HitInstance]:
	return _damage(hits).filter(func(h: HitInstance) -> bool: return h.blast_mark != null)


## The go-offs centred on [param node] that left a copy in [param hits].
func _marks(hits: Array[HitInstance], node: SkillNode) -> Array[BlastMark]:
	var out: Array[BlastMark] = []
	for h in _copies(hits):
		if h.blast_mark.centre == node and not out.has(h.blast_mark):
			out.append(h.blast_mark)
	return out


func _swing_share(share: float) -> void:
	var t := _was_tunables.duplicate() as HitGatherTunables
	t.swing_shape_share = share
	HitGather.tunables = t


## `[t, charge]` of every node of the board as [param world] holds it.
func _terrain(world: CombatWorld) -> Dictionary[StringName, Array]:
	var out: Dictionary[StringName, Array] = {}
	var nodes := _hostiles()
	nodes.append(_source)
	nodes.append_array(_v)
	for n in nodes:
		var c := world.combat_for(n)
		out[n.name] = [c.terrain_t(), c.charge()]
	return out


func _health(world: CombatWorld) -> Array[float]:
	var out: Array[float] = []
	for n in _hostiles():
		out.append(world.combat_for(n).get_current_hp())
	return out


## V1's node set to Charge T + 1, so its vertex's copy arcs at level 1.
func _shock_v1() -> void:
	var c := _v[0].get_combat()
	c.add_terrain(_light, c.terrain_threshold() + 1 - c.charge())
	var arc := _light.bands[0].go_off as EdgeGoOff
	assert_eq(arc.level_of(TerrainRead.of(c, _v[0])), 1, "fixture: V1's source arcs at level 1")


# ── The reach spreads every contact ─────────────────────────────────────────

func test_every_contact_lands_on_its_node_and_across_the_reach() -> void:
	var plan := _plan(&"lightning", 1)
	var hits := _resolved(plan)
	_assert_met(plan, hits)
	assert_eq(_heads(hits).size(), 3, "three contacts")
	assert_eq(_counts(hits), [3, 3, 1, 1, 2, 2] as Array[int], "X, Y, A, B, C, D")
	assert_eq(_damage(hits).size(), 12, "and no landing anywhere else")
	plan.reset()


func test_with_no_reach_each_contact_lands_once() -> void:
	var plan := _plan()
	var hits := _resolved(plan)
	_assert_met(plan, hits)
	assert_eq(_counts(hits), [1, 2, 0, 0, 0, 0] as Array[int])
	assert_eq(_damage(hits).size(), 3)
	plan.reset()


func test_a_fire_reach_spreads_over_its_disc() -> void:
	await _a_beside_x()
	var plan := _plan(&"fire", _FIRE_POINTS)
	var hits := _resolved(plan)
	_assert_met(plan, hits)
	assert_eq(_marks(hits, _x).size(), 1, "V1's contact goes off once")
	assert_true(_copies(hits).any(func(h: HitInstance) -> bool: return h.target == _a), "over A")
	for far: SkillNode in [_b, _c, _d]:
		assert_false(_damage(hits).any(func(h: HitInstance) -> bool: return h.target == far),
				"%s is linked, and far outside the disc" % far.name)
	plan.reset()


## A on X's spoke, between the pivot and V1's track: inside a Fire reach's
## disc around X, met by no vertex.
func _a_beside_x() -> void:
	_a.global_position = _x.global_position * 0.45
	await _physics()
	var disc := _fire.bands[0].go_off as DiscGoOff
	var r := disc.shape_disc_radius(_fire.shape_power(_FIRE_POINTS), 0.0, _x.radius)
	assert_lt(_a.global_position.distance_to(_x.global_position), r, "fixture: A is in the disc")


# ── Riders and terrain ──────────────────────────────────────────────────────

## Only a contact's own landing plants its addon's stacks (ADR 0105): the nodes
## its reach covers take the copy and none of the stacks.
func test_an_addons_stacks_land_on_its_own_contact_and_ride_no_copy() -> void:
	var plan := _plan(&"lightning", 1)
	assert_true(plan.apply_temp_upgrade(_v[0], _HEAT), "fixture: Heat is on V1")
	var world := CombatWorld.shadow()
	var hits := _resolved(plan, world)
	_assert_met(plan, hits)
	var heat: Array[int] = []
	for n in _hostiles():
		heat.append(world.combat_for(n).terrain_t())
	world.free_shadow()
	for n: SkillNode in [_y, _a, _b]:
		assert_true(_copies(hits).any(func(h: HitInstance) -> bool:
			return h.target == n and h.blast_mark.centre == _x),
				"fixture: the reach copies V1's contact onto %s" % n.name)
	assert_eq(heat, [1, 0, 0, 0, 0, 0] as Array[int],
			"X alone: the nodes one hop from it hold none of the addon's Heat")
	plan.reset()


func test_a_reach_alone_adds_no_stack_anywhere() -> void:
	var plan := _plan(&"lightning", 1)
	var before := _terrain(CombatWorld.live())
	var world := CombatWorld.shadow()
	var hits := _resolved(plan, world)
	assert_eq(_damage(hits).size(), 12, "fixture: the reach landed")
	assert_eq(_terrain(world), before)
	world.free_shadow()
	plan.reset()


# ── The swing's share ───────────────────────────────────────────────────────

func test_the_swing_share_scales_what_the_reach_adds_and_never_a_contact() -> void:
	var arc := _light.bands[0].go_off as EdgeGoOff
	var bare := _plan()
	var own := _amounts(_heads(_resolved(bare)))
	bare.reset()
	for share: float in [1.0, 0.5]:
		_swing_share(share)
		var plan := _plan(&"lightning", 1)
		var hits := _resolved(plan)
		assert_eq(_amounts(_heads(hits)), own, "each contact lands whole at %.1f" % share)
		assert_eq(_copies(hits).size(), 9, "fixture: the reach added its nine")
		for copy in _copies(hits):
			assert_gt(copy.paired.amount, 100.0, "fixture: a contact big enough to halve")
			assert_almost_eq(copy.amount, copy.paired.amount * arc.share * share, 1.0,
					"the copy on %s at %.1f" % [copy.target.name, share])
		plan.reset()


func _amounts(hits: Array[HitInstance]) -> Array[float]:
	var out: Array[float] = []
	for h in hits:
		out.append(h.amount)
	return out


func test_the_swing_share_leaves_a_primed_copys_own_arc_whole() -> void:
	_shock_v1()
	_swing_share(0.5)
	var arc := _light.bands[0].go_off as EdgeGoOff
	var plan := _plan()
	var copies := _copies(_resolved(plan))
	assert_eq(copies.size(), 3, "fixture: V1's copy arcs from X onto Y, A and B")
	for copy in copies:
		assert_almost_eq(copy.amount, copy.paired.amount * arc.share, 1.0)
	plan.reset()


# ── Beside a primed copy ────────────────────────────────────────────────────

func test_a_lightning_reach_joins_a_shocked_copy_in_one_go_off() -> void:
	_shock_v1()
	var before := _terrain(CombatWorld.live())
	var plan := _plan(&"lightning", 1)
	var world := CombatWorld.shadow()
	var hits := _resolved(plan, world)
	_assert_met(plan, hits)
	var after := _terrain(world)
	world.free_shadow()
	assert_eq(_marks(hits, _x).size(), 1, "one go-off at V1's contact")
	var reached: Array[String] = []
	for h in _copies(hits):
		if h.blast_mark.centre == _x:
			reached.append(String(h.target.name))
	reached.sort()
	assert_eq(reached, ["A", "B", "C", "D", "Y"] as Array[String], "two hops out, each once")
	for n: SkillNode in [_source, _v[0], _v[1], _v[2]]:
		assert_eq(after[n.name], before[n.name], "%s's terrain is the swing's to read only" % n.name)
	plan.reset()


func test_a_fire_reach_goes_off_beside_a_shocked_copy() -> void:
	_shock_v1()
	await _a_beside_x()
	var plan := _plan(&"fire", _FIRE_POINTS)
	var hits := _resolved(plan)
	_assert_met(plan, hits)
	assert_eq(_marks(hits, _x).size(), 2, "the copy's arc and the reach's disc")
	plan.reset()


# ── A node that went off takes no stack back (ADR 0105) ─────────────────────

func _set_heat(n: SkillNode, to: int) -> void:
	var c := n.get_combat()
	c.add_terrain(_fire, to - c.terrain_t())


## [param n]'s own disc as it fires holding [param heat], on the live board
## (left as it was).
func _disc_at(n: SkillNode, heat: int) -> GoOffResult:
	var c := n.get_combat()
	var was := c.terrain_t()
	_set_heat(n, heat)
	var none: Array[GoOffSource] = []
	var result := _fire.bands[0].go_off.fire_with(
			CombatWorld.live(), n, TerrainRead.of(c, n), none)
	_set_heat(n, was)
	return result


## A blade of V1 alone, its source Burning, so its vertex's copy fires at its
## one contact, X. X and A are Burning too, each inside the other's own disc, A
## outside V1's track. X must be: only a node's own band counts as gone off,
## never the copy firing at it. Resolved on a shadow: its `outcome`, the
## terrain it `left` and the Heat the rule `want`s on X and A.
func _swing_on_two_burning() -> Dictionary:
	_a.global_position = _x.global_position + _x.global_position.normalized() * _x.radius * 2.75
	await _physics()
	var x0 := _x.get_combat().terrain_threshold() + 3
	var a0 := _a.get_combat().terrain_threshold() + 3
	var from_x := _disc_at(_x, x0)
	var onto_a := int(from_x.effect.get(_a, 0))
	assert_gt(onto_a, 0, "fixture: A is inside X's disc")
	var from_a := _disc_at(_a, a0 + onto_a)
	assert_gt(int(from_a.cost.get(_x, 0)), 0, "fixture: X is inside A's disc, at a cost to A")
	assert_gt(int(from_a.effect.get(_x, 0)), 0, "fixture: and A's go-off has a stack for it")
	var want := {&"X": x0 - from_x.spend(), &"A": a0 + onto_a - from_a.spend()}
	for id: StringName in want:
		assert_gt(int(want[id]), 0, "fixture: %s's spend is not clamped" % id)
	_set_heat(_x, x0)
	_set_heat(_a, a0)
	_set_heat(_v[0], _v[0].get_combat().terrain_threshold() + 2)

	var plan := _bs.new_plan(BattleSystem.AttackMode.MELEE, _attacker) as MeleeAttackPlan
	plan.set_pivot(_source)
	plan.toggle_member(_v[0])
	assert_eq(plan.validate(), [] as Array[String], "fixture: the swing is valid")
	var world := CombatWorld.shadow()
	var outcome := plan.resolve_against(world)
	var left := _terrain(world)
	world.free_shadow()
	assert_eq(_contacts(plan, outcome.hits), [[1, "X"]], "fixture: V1 meets X and nothing else")
	assert_eq(_heads(outcome.hits).size(), 1, "fixture: one hit, no spoke's beside it")
	var centres: Array[String] = []
	for n in _hostiles():
		for mark in _marks(outcome.hits, n):
			centres.append(String(n.name))
	assert_eq(centres, ["X", "A"] as Array[String], "fixture: X goes off, and A after it, once each")
	for mark in _marks(outcome.hits, _x):
		assert_gt(mark.reach, from_x.reach, "fixture: V1's copy fires in X's go-off")
	plan.reset()
	return {"outcome": outcome, "left": left, "want": want}


func test_a_burning_contact_that_went_off_takes_nothing_back_from_the_node_it_set_off() -> void:
	var swing := await _swing_on_two_burning()
	assert_eq(swing.left[&"X"][0], swing.want[&"X"], "X: its Heat less its own spend, nothing from A")
	assert_eq(swing.left[&"A"][0], swing.want[&"A"],
			"A: X's stack less its whole spend: it still pays for X")


func test_a_peer_rebuilds_a_primed_swings_heat_off_the_record() -> void:
	var swing := await _swing_on_two_burning()
	assert_ne(swing.left, _terrain(CombatWorld.live()), "fixture: the swing moved some Heat")
	var wired: Dictionary = bytes_to_var(var_to_bytes(AttackRecord.capture(swing.outcome, _graph)))
	var peer := CombatWorld.shadow()
	OutcomeApplier.apply(AttackRecord.rebuild(wired, _graph), peer)
	var got := _terrain(peer)
	peer.free_shadow()
	for id: StringName in got:
		assert_eq(got[id], swing.left[id], "%s: the replay lands the resolve's terrain" % id)


# ── Host and peer ───────────────────────────────────────────────────────────

func test_a_peer_lands_the_hosts_reach_off_the_record() -> void:
	var plan := _plan(&"lightning", 1)
	var full := _health(CombatWorld.live())
	var shadow := CombatWorld.shadow()
	_assert_met(plan, _resolved(plan, shadow))
	var host := _health(shadow)
	shadow.free_shadow()
	for i in full.size():
		assert_lt(host[i], full[i], "the host's reach hurts %s" % _hostiles()[i].name)
	var cmd := _bs.build_launch_command(plan)
	assert_true(_bs.prepare_launch_command(cmd), "fixture: the host computes a record")
	plan.reset()
	var landed: Array[AttackOutcome] = []
	_bs.attack_committed.connect(func(o: AttackOutcome, _by: Entity) -> void: landed.append(o))
	# What a peer rebuilds the reach from is the record alone: its own share
	# would land the copies at nothing.
	_swing_share(0.0)
	var applied: bool = await _bs.apply_launch_command(LaunchAttackCommand.from_dict(cmd.to_dict()))
	await get_tree().process_frame
	assert_true(applied, "fixture: the replay applies")
	assert_eq(landed.size(), 1, "fixture: one launch")
	assert_eq(_health(CombatWorld.live()), host, "the peer's nodes end where the host's did")
	assert_eq(_held(), [5, 0, 4] as Array[int], "and one Lightning point is paid")
